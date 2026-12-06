mod config;
mod http;
mod storage;

use config::Config;
use std::sync::Arc;
use std::thread;
use storage::Storage;
use tiny_http::Server;

fn main() {
    let cfg = match Config::load() {
        Ok(cfg) => cfg,
        Err(e) => {
            eprintln!("[backup-service] конфигурация не загружена: {e}");
            std::process::exit(1);
        }
    };

    let storage = match Storage::new(&cfg.dir, cfg.keep, cfg.max_backup_bytes) {
        Ok(storage) => storage,
        Err(e) => {
            eprintln!("[backup-service] хранилище не готово: {e}");
            std::process::exit(1);
        }
    };

    let address = format!("{}:{}", cfg.host, cfg.port);

    let server = match Server::http(&address) {
        Ok(server) => server,
        Err(e) => {
            eprintln!("[backup-service] не удалось занять {address}: {e}");
            std::process::exit(1);
        }
    };

    println!(
        "[backup-service] запущен на http://{address}, каталог: {}, храним на источник: {}",
        cfg.dir, cfg.keep
    );

    let cfg = Arc::new(cfg);
    let storage = Arc::new(storage);

    for request in server.incoming_requests() {
        let cfg = Arc::clone(&cfg);
        let storage = Arc::clone(&storage);

        thread::spawn(move || http::handle(request, cfg, storage));
    }
}