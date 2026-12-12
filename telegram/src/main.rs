mod api;
mod bot;
mod config;
mod http;
mod queue;

use api::Api;
use config::Config;
use queue::Queue;
use std::sync::Arc;
use std::thread;
use tiny_http::Server;

fn main() {
    let cfg = match Config::load() {
        Ok(cfg) => cfg,
        Err(e) => {
            eprintln!("[telegram-service] конфигурация не загружена: {e}");
            std::process::exit(1);
        }
    };

    let address = format!("{}:{}", cfg.host, cfg.port);

    let server = match Server::http(&address) {
        Ok(server) => server,
        Err(e) => {
            eprintln!("[telegram-service] не удалось занять {address}: {e}");
            std::process::exit(1);
        }
    };

    println!(
        "[telegram-service] запущен на http://{address}, лимит отправки: {}/сек, очередь: {}",
        cfg.rate_limit_per_sec, cfg.queue_capacity
    );

    let api = Api::new(&cfg.api_base, &cfg.token, cfg.timeout_sec);
    let queue = Arc::new(Queue::new(cfg.queue_capacity, api, cfg.rate_limit_per_sec));

    if cfg.poll_updates {
        bot::spawn(cfg.clone());
    } else {
        println!("[telegram-service] опрос обновлений бота отключён");
    }

    let cfg = Arc::new(cfg);

    for request in server.incoming_requests() {
        let cfg = Arc::clone(&cfg);
        let queue = Arc::clone(&queue);

        thread::spawn(move || http::handle(request, cfg, queue));
    }
}