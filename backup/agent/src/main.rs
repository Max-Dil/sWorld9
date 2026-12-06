mod clock;
mod collect;
mod config;
mod transport;

use collect::Backup;
use config::Config;
use std::fs;
use std::path::PathBuf;
use std::thread::sleep;
use std::time::Duration;
use transport::Transport;

fn store_local(cfg: &Config, backup: &Backup) -> Result<PathBuf, String> {
    fs::create_dir_all(&cfg.work_dir)
        .map_err(|e| format!("не удалось создать {}: {e}", cfg.work_dir))?;

    let path = PathBuf::from(&cfg.work_dir).join(&backup.name);

    fs::write(&path, &backup.data).map_err(|e| format!("не удалось записать {path:?}: {e}"))?;

    Ok(path)
}

fn prune_local(cfg: &Config) {
    let entries = match fs::read_dir(&cfg.work_dir) {
        Ok(entries) => entries,
        Err(_) => return,
    };

    let mut names: Vec<String> = entries
        .flatten()
        .filter(|entry| entry.path().is_file())
        .filter_map(|entry| entry.file_name().to_str().map(|name| name.to_string()))
        .collect();

    if names.len() <= cfg.keep_local {
        return;
    }

    names.sort_by(|a, b| b.cmp(a));

    for name in names.iter().skip(cfg.keep_local) {
        let path = PathBuf::from(&cfg.work_dir).join(name);

        if let Err(e) = fs::remove_file(&path) {
            eprintln!("[agent] не удалось удалить локальную копию {path:?}: {e}");
        }
    }
}

fn publish(cfg: &Config, transport: &Transport, backup: Backup) {
    let local = match store_local(cfg, &backup) {
        Ok(path) => path,
        Err(e) => {
            eprintln!("[agent] локальная копия не сохранена: {e}");
            return;
        }
    };

    let url = cfg.endpoint("/api/backup");

    match transport.upload(&url, &backup.source, &backup.name, &backup.data) {
        Ok(()) => println!(
            "[agent] отправлен бекап {} ({} байт) в {}",
            backup.name,
            backup.data.len(),
            url
        ),
        Err(e) => eprintln!(
            "[agent] бекап {} не отправлен ({e}), копия осталась в {:?}",
            backup.name, local
        ),
    }

    prune_local(cfg);
}

fn cycle(cfg: &Config, transport: &Transport) {
    if !transport.healthy(&cfg.main_health_url) {
        println!(
            "[agent] main недоступен ({}), бекап не выполняется",
            cfg.main_health_url
        );
        return;
    }

    if !transport.healthy(&cfg.game_health_url) {
        println!(
            "[agent] game недоступен ({}), бекап не выполняется",
            cfg.game_health_url
        );
        return;
    }

    match collect::game_archive(cfg, transport) {
        Ok(Some(backup)) => publish(cfg, transport, backup),
        Ok(None) => println!("[agent] снимок game ещё не готов, архив не запрошен"),
        Err(e) => eprintln!("[agent] архив game не получен: {e}"),
    }

    match collect::main_archive(cfg) {
        Ok(Some(backup)) => publish(cfg, transport, backup),
        Ok(None) => println!("[agent] скрипт main не вернул архив"),
        Err(e) => eprintln!("[agent] архив main не получен: {e}"),
    }
}

fn main() {
    let cfg = match Config::load() {
        Ok(cfg) => cfg,
        Err(e) => {
            eprintln!("[agent] конфигурация не загружена: {e}");
            std::process::exit(1);
        }
    };

    let transport = Transport::new(
        cfg.request_timeout_sec,
        cfg.token.clone(),
        cfg.max_backup_bytes,
    );

    println!(
        "[agent] запущен, сервис: {}, интервал: {} мин, main: {}, game: {}",
        cfg.service_url, cfg.interval_minutes, cfg.main_health_url, cfg.game_health_url
    );

    let mut first = true;

    loop {
        if !first || cfg.run_on_start {
            cycle(&cfg, &transport);
        }

        first = false;

        sleep(Duration::from_secs(cfg.interval_minutes * 60));
    }
}