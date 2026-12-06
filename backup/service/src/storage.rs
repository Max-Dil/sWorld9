use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

pub struct Storage {
    root: PathBuf,
    keep: usize,
    max_bytes: u64,
}

pub struct Entry {
    pub source: String,
    pub name: String,
    pub size: u64,
    pub modified: u64,
}

pub fn valid_ident(value: &str, max_len: usize) -> bool {
    !value.is_empty()
        && value.len() <= max_len
        && value
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
}

fn valid_name(name: &str) -> bool {
    if name.is_empty() || name.len() > 160 || name.starts_with('.') || name.contains("..") {
        return false;
    }

    name.chars()
        .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-' || c == '.')
}

fn check_magic(name: &str, data: &[u8]) -> Result<(), String> {
    if name.ends_with(".zip") {
        if data.starts_with(b"PK\x03\x04") || data.starts_with(b"PK\x05\x06") {
            return Ok(());
        }

        return Err("invalid_zip".to_string());
    }

    if name.ends_with(".tar.gz") || name.ends_with(".tgz") || name.ends_with(".gz") {
        if data.starts_with(&[0x1f, 0x8b]) {
            return Ok(());
        }

        return Err("invalid_gzip".to_string());
    }

    if name.ends_with(".db") {
        if data.starts_with(b"SQLite format 3\0") {
            return Ok(());
        }

        return Err("invalid_sqlite".to_string());
    }

    Err("unsupported_backup_type".to_string())
}

fn modified_secs(path: &Path) -> u64 {
    fs::metadata(path)
        .and_then(|m| m.modified())
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

impl Storage {
    pub fn new(root: &str, keep: usize, max_bytes: u64) -> Result<Storage, String> {
        let root = PathBuf::from(root);

        fs::create_dir_all(&root)
            .map_err(|e| format!("не удалось создать каталог хранилища {}: {e}", root.display()))?;

        Ok(Storage {
            root,
            keep,
            max_bytes,
        })
    }

    pub fn save(&self, source: &str, name: &str, data: &[u8]) -> Result<u64, String> {
        if !valid_ident(source, 32) {
            return Err("source_invalid".to_string());
        }

        if !valid_name(name) {
            return Err("name_invalid".to_string());
        }

        if data.len() as u64 > self.max_bytes {
            return Err("backup_too_large".to_string());
        }

        check_magic(name, data)?;

        let dir = self.root.join(source);

        fs::create_dir_all(&dir)
            .map_err(|e| format!("не удалось создать каталог источника {source}: {e}"))?;

        let target = dir.join(name);
        let part = dir.join(format!("{name}.part"));

        let mut file =
            fs::File::create(&part).map_err(|e| format!("не удалось создать {part:?}: {e}"))?;

        file.write_all(data)
            .map_err(|e| format!("не удалось записать {part:?}: {e}"))?;

        file.sync_all()
            .map_err(|e| format!("не удалось синхронизировать {part:?}: {e}"))?;

        drop(file);

        fs::rename(&part, &target).map_err(|e| {
            let _ = fs::remove_file(&part);
            format!("не удалось переименовать {part:?}: {e}")
        })?;

        let removed = self.prune(source);

        if removed > 0 {
            println!("[storage] ротация источника {source}: удалено {removed}");
        }

        Ok(data.len() as u64)
    }

    pub fn list(&self, source: Option<&str>) -> Vec<Entry> {
        let mut items = Vec::new();

        match source {
            Some(name) => self.collect_source(name, &mut items),
            None => {
                let dirs = match fs::read_dir(&self.root) {
                    Ok(dirs) => dirs,
                    Err(e) => {
                        eprintln!("[storage] не удалось прочитать {}: {e}", self.root.display());
                        return items;
                    }
                };

                for dir in dirs.flatten() {
                    if dir.path().is_dir() {
                        if let Some(name) = dir.file_name().to_str() {
                            self.collect_source(name, &mut items);
                        }
                    }
                }
            }
        }

        items.sort_by(|a, b| {
            a.source
                .cmp(&b.source)
                .then_with(|| b.name.cmp(&a.name))
        });

        items
    }

    pub fn remove(&self, source: &str, name: &str) -> Result<(), String> {
        if !valid_ident(source, 32) {
            return Err("source_invalid".to_string());
        }

        if !valid_name(name) {
            return Err("name_invalid".to_string());
        }

        let path = self.root.join(source).join(name);

        fs::remove_file(&path).map_err(|e| format!("не удалось удалить {path:?}: {e}"))
    }

    fn collect_source(&self, source: &str, items: &mut Vec<Entry>) {
        if !valid_ident(source, 32) {
            return;
        }

        let dir = self.root.join(source);
        let entries = match fs::read_dir(&dir) {
            Ok(entries) => entries,
            Err(_) => return,
        };

        for entry in entries.flatten() {
            let path = entry.path();

            if !path.is_file() {
                continue;
            }

            let name = match path.file_name().and_then(|n| n.to_str()) {
                Some(name) => name,
                None => continue,
            };

            if name.ends_with(".part") {
                continue;
            }

            let size = entry.metadata().map(|m| m.len()).unwrap_or(0);

            items.push(Entry {
                source: source.to_string(),
                name: name.to_string(),
                size,
                modified: modified_secs(&path),
            });
        }
    }

    fn prune(&self, source: &str) -> usize {
        let dir = self.root.join(source);

        let entries = match fs::read_dir(&dir) {
            Ok(entries) => entries,
            Err(_) => return 0,
        };

        let mut items: Vec<(u64, String)> = entries
            .flatten()
            .filter(|e| e.path().is_file())
            .filter_map(|e| {
                let name = e.file_name().to_str().map(|n| n.to_string())?;

                if name.ends_with(".part") {
                    return None;
                }

                Some((modified_secs(&e.path()), name))
            })
            .collect();

        if items.len() <= self.keep {
            return 0;
        }

        items.sort();

        let mut removed = 0;

        for (_, name) in items.iter().take(items.len() - self.keep) {
            if fs::remove_file(dir.join(name)).is_ok() {
                removed += 1;
            } else {
                eprintln!("[storage] не удалось удалить {name} источника {source}");
            }
        }

        removed
    }
}