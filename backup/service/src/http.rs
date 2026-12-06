use crate::config::Config;
use crate::storage::{valid_ident, Storage};
use serde_json::{json, Value};
use std::io::{Cursor, Read};
use std::sync::Arc;
use tiny_http::{Header, Method, Request, Response};

type Reply = Response<Cursor<Vec<u8>>>;

fn json_reply(code: u16, body: Value) -> Reply {
    Response::from_string(body.to_string())
        .with_status_code(code)
        .with_header(
            Header::from_bytes(&b"Content-Type"[..], &b"application/json; charset=utf-8"[..])
                .unwrap(),
        )
}

fn header_value(req: &Request, name: &str) -> Option<String> {
    req.headers()
        .iter()
        .find(|h| h.field.as_str().as_str().eq_ignore_ascii_case(name))
        .map(|h| h.value.as_str().to_string())
}

fn authorized(req: &Request, token: &str) -> bool {
    match header_value(req, "x-backup-token") {
        Some(value) => {
            let a = value.as_bytes();
            let b = token.as_bytes();

            if a.len() != b.len() {
                return false;
            }

            let mut diff = 0u8;

            for i in 0..a.len() {
                diff |= a[i] ^ b[i];
            }

            diff == 0
        }
        None => false,
    }
}

fn split_url(url: &str) -> (String, String) {
    match url.split_once('?') {
        Some((path, query)) => (path.to_string(), query.to_string()),
        None => (url.to_string(), String::new()),
    }
}

fn query_param(query: &str, key: &str) -> Option<String> {
    for pair in query.split('&') {
        let (name, value) = match pair.split_once('=') {
            Some(parts) => parts,
            None => continue,
        };

        if name == key {
            return Some(value.replace("%20", " "));
        }
    }

    None
}

fn read_body(req: &mut Request, limit: u64) -> Result<Vec<u8>, String> {
    let mut buffer = Vec::new();

    req.as_reader()
        .take(limit + 1)
        .read_to_end(&mut buffer)
        .map_err(|e| format!("не удалось прочитать тело запроса: {e}"))?;

    if buffer.len() as u64 > limit {
        return Err("backup_too_large".to_string());
    }

    Ok(buffer)
}

fn list_reply(storage: &Storage, query: &str) -> Reply {
    let source = query_param(query, "source");
    let items = storage.list(source.as_deref());

    let payload: Vec<Value> = items
        .iter()
        .map(|item| {
            json!({
                "source": item.source,
                "name": item.name,
                "size": item.size,
                "modified": item.modified
            })
        })
        .collect();

    json_reply(200, json!({"status": "ok", "count": payload.len(), "items": payload}))
}

fn upload_reply(req: &mut Request, cfg: &Config, storage: &Storage) -> Reply {
    let source = match header_value(req, "x-backup-source") {
        Some(value) => value,
        None => return json_reply(400, json!({"code": "source_missing"})),
    };

    let name = match header_value(req, "x-backup-name") {
        Some(value) => value,
        None => return json_reply(400, json!({"code": "name_missing"})),
    };

    if !valid_ident(&source, 32) {
        return json_reply(400, json!({"code": "source_invalid"}));
    }

    let data = match read_body(req, cfg.max_backup_bytes) {
        Ok(data) => data,
        Err(code) => {
            let status = if code == "backup_too_large" { 413 } else { 400 };
            return json_reply(status, json!({"code": code}));
        }
    };

    if data.is_empty() {
        return json_reply(400, json!({"code": "backup_empty"}));
    }

    match storage.save(&source, &name, &data) {
        Ok(size) => {
            println!("[upload] источник: {source}, файл: {name}, размер: {size}");

            json_reply(200, json!({
                "status": "ok",
                "source": source,
                "name": name,
                "size": size
            }))
        }
        Err(code) => {
            eprintln!("[upload] отказ источнику {source}: {code}");
            json_reply(400, json!({"code": code}))
        }
    }
}

fn delete_reply(storage: &Storage, query: &str) -> Reply {
    let source = match query_param(query, "source") {
        Some(value) => value,
        None => return json_reply(400, json!({"code": "source_missing"})),
    };

    let name = match query_param(query, "name") {
        Some(value) => value,
        None => return json_reply(400, json!({"code": "name_missing"})),
    };

    match storage.remove(&source, &name) {
        Ok(()) => json_reply(200, json!({"status": "ok", "source": source, "name": name})),
        Err(message) => {
            eprintln!("[delete] {message}");
            json_reply(404, json!({"code": "backup_not_found"}))
        }
    }
}

pub fn handle(mut req: Request, cfg: Arc<Config>, storage: Arc<Storage>) {
    let method = req.method().clone();
    let (path, query) = split_url(req.url());

    let reply = match (&method, path.as_str()) {
        (Method::Get, "/health") => {
            json_reply(200, json!({"status": "ok", "service": "backup-service"}))
        }
        (Method::Get, "/") => json_reply(200, json!({"service": "backup-service", "version": "1.0.0"})),
        (Method::Get, "/api/backups") => {
            if !authorized(&req, &cfg.token) {
                json_reply(401, json!({"code": "not_authorized"}))
            } else {
                list_reply(&storage, &query)
            }
        }
        (Method::Post, "/api/backup") => {
            if !authorized(&req, &cfg.token) {
                json_reply(401, json!({"code": "not_authorized"}))
            } else {
                upload_reply(&mut req, &cfg, &storage)
            }
        }
        (Method::Delete, "/api/backup") => {
            if !authorized(&req, &cfg.token) {
                json_reply(401, json!({"code": "not_authorized"}))
            } else {
                delete_reply(&storage, &query)
            }
        }
        _ => json_reply(404, json!({"code": "not_found"})),
    };

    let _ = req.respond(reply);
}