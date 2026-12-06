use crate::clock::utc_stamp;
use crate::config::Config;
use crate::transport::Transport;
use serde_json::Value;
use std::fs;
use std::path::Path;
use std::process::Command;

pub struct Backup {
    pub source: String,
    pub name: String,
    pub data: Vec<u8>,
}

fn snapshot_ready(status: &Value) -> bool {
    match status.get("snapshot") {
        Some(Value::String(name)) => !name.is_empty(),
        _ => false,
    }
}

pub fn game_archive(cfg: &Config, transport: &Transport) -> Result<Option<Backup>, String> {
    let status = transport.status_json(&cfg.game_status_url, &cfg.internal_secret)?;

    if !snapshot_ready(&status) {
        return Ok(None);
    }

    let data = transport.fetch(&cfg.game_archive_url, &cfg.internal_secret)?;

    if data.is_empty() {
        return Err("game вернул пустой архив".to_string());
    }

    Ok(Some(Backup {
        source: "game".to_string(),
        name: format!("game-{}.zip", utc_stamp()),
        data,
    }))
}

pub fn main_archive(cfg: &Config) -> Result<Option<Backup>, String> {
    let output = Command::new("bash")
        .arg(&cfg.main_backup_script)
        .output()
        .map_err(|e| format!("скрипт {} не запущен: {e}", cfg.main_backup_script))?;

    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr);

        return Err(format!(
            "скрипт вернул {}: {}",
            output.status,
            stderr.trim()
        ));
    }

    let stdout = String::from_utf8_lossy(&output.stdout);

    let line = stdout
        .lines()
        .rev()
        .find(|line| line.trim_start().starts_with('{'))
        .ok_or_else(|| "скрипт не вернул JSON с путём архива".to_string())?;

    let value: Value = serde_json::from_str(line.trim())
        .map_err(|e| format!("JSON скрипта не разобран: {e}"))?;

    let path = value
        .get("path")
        .and_then(|item| item.as_str())
        .ok_or_else(|| "в JSON скрипта нет поля path".to_string())?;

    let name = Path::new(path)
        .file_name()
        .and_then(|item| item.to_str())
        .ok_or_else(|| format!("не удалось получить имя файла из {path}"))?
        .to_string();

    let size = fs::metadata(path)
        .map_err(|e| format!("архив {path} недоступен: {e}"))?
        .len();

    if size == 0 {
        return Err(format!("архив {path} пуст"));
    }

    if size > cfg.max_backup_bytes {
        return Err(format!("архив {path} больше допустимого размера"));
    }

    let data = fs::read(path).map_err(|e| format!("архив {path} не прочитан: {e}"))?;

    Ok(Some(Backup {
        source: "main".to_string(),
        name,
        data,
    }))
}