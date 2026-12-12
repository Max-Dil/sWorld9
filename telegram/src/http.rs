use crate::config::Config;
use crate::queue::{Enqueue, Queue};
use serde::Deserialize;
use serde_json::{json, Value};
use std::io::{Cursor, Read};
use std::sync::Arc;
use tiny_http::{Header, Method, Request, Response};

#[derive(Deserialize)]
struct SendRequest {
    chat_id: i64,
    text: String,
}

fn json_resp(code: u16, v: Value) -> Response<Cursor<Vec<u8>>> {
    Response::from_string(v.to_string())
        .with_status_code(code)
        .with_header(
            Header::from_bytes(&b"Content-Type"[..], &b"application/json; charset=utf-8"[..])
                .unwrap(),
        )
}

fn read_body(req: &mut Request) -> Result<String, ()> {
    let mut body = String::new();
    req.as_reader()
        .take(1_000_000)
        .read_to_string(&mut body)
        .map_err(|_| ())?;
    Ok(body)
}

fn send(req: &mut Request, cfg: &Config, queue: &Queue) -> Response<Cursor<Vec<u8>>> {
    let body = match read_body(req) {
        Ok(body) => body,
        Err(()) => return json_resp(400, json!({"detail": "Invalid request body"})),
    };

    let parsed: SendRequest = match serde_json::from_str(&body) {
        Ok(parsed) => parsed,
        Err(e) => return json_resp(422, json!({"detail": e.to_string()})),
    };

    if parsed.chat_id == 0 {
        return json_resp(400, json!({"detail": "chat_id не должен быть нулевым"}));
    }

    if parsed.text.trim().is_empty() {
        return json_resp(400, json!({"detail": "text не должен быть пустым"}));
    }

    if parsed.text.chars().count() > cfg.max_text_chars {
        return json_resp(
            400,
            json!({"detail": format!("text длиннее {} символов", cfg.max_text_chars)}),
        );
    }

    match queue.enqueue(parsed.chat_id, parsed.text) {
        Enqueue::Ok => json_resp(
            200,
            json!({"status": "queued", "chat_id": parsed.chat_id}),
        ),
        Enqueue::Full => json_resp(429, json!({"detail": "Очередь отправки переполнена"})),
        Enqueue::Closed => json_resp(503, json!({"detail": "Отправка недоступна"})),
    }
}

pub fn handle(mut req: Request, cfg: Arc<Config>, queue: Arc<Queue>) {
    let method = req.method().clone();
    let path = req.url().split('?').next().unwrap_or("/").to_string();

    let resp = match (&method, path.as_str()) {
        (Method::Get, "/") => json_resp(200, json!({"message": "Telegram Service API"})),
        (Method::Get, "/health") => json_resp(200, json!({"status": "healthy"})),
        (Method::Post, "/api/send") => send(&mut req, &cfg, &queue),
        _ => json_resp(404, json!({"detail": "Not Found"})),
    };

    let _ = req.respond(resp);
}