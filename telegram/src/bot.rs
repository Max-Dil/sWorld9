use crate::api::{Api, SendFailure};
use crate::config::Config;
use serde_json::Value;
use std::thread;
use std::time::Duration;

pub fn spawn(cfg: Config) {
    thread::spawn(move || run(cfg));
}

fn run(cfg: Config) {
    let api = Api::new(&cfg.api_base, &cfg.token, cfg.timeout_sec);
    let mut offset: i64 = 0;

    println!("[telegram-service] опрос обновлений бота запущен");

    loop {
        match api.get_updates(offset, cfg.poll_timeout_sec) {
            Ok(updates) => {
                for update in updates {
                    if let Some(update_id) = update.get("update_id").and_then(Value::as_i64) {
                        if update_id >= offset {
                            offset = update_id + 1;
                        }
                    }

                    answer(&api, &update);
                }
            }
            Err(e) => {
                eprintln!("[telegram-service] getUpdates не выполнен: {e}");
                thread::sleep(Duration::from_secs(5));
            }
        }
    }
}

fn answer(api: &Api, update: &Value) {
    let message = match update.get("message") {
        Some(message) => message,
        None => return,
    };

    let chat_id = match message
        .get("chat")
        .and_then(|chat| chat.get("id"))
        .and_then(Value::as_i64)
    {
        Some(chat_id) => chat_id,
        None => return,
    };

    let text = welcome(chat_id);

    match api.send_message(chat_id, &text) {
        Ok(()) => println!("[telegram-service] отправлен chat_id. chat_id: {chat_id}"),
        Err(SendFailure::Retry(seconds)) => eprintln!(
            "[telegram-service] ответ отложен лимитом Telegram. chat_id: {chat_id}, повторить через: {seconds} сек"
        ),
        Err(SendFailure::Fatal(message)) => eprintln!(
            "[telegram-service] не удалось ответить на сообщение. chat_id: {chat_id}, ошибка: {message}"
        ),
    }
}

fn welcome(chat_id: i64) -> String {
    format!(
        "Добро пожаловать в sWorld. Ваш chat_id: {chat_id}. Укажите его в профиле на сайте, чтобы получать уведомления об атаках, восстаниях вассалов, новых ходах и изгнании из клана.\n\nWelcome to sWorld. Your chat_id is {chat_id}. Enter it in your profile on the site to receive notifications about attacks, vassal revolts, new turns and clan expulsion."
    )
}