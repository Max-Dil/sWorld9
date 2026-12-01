use lettre::{
    message::header::ContentType, transport::smtp::authentication::Credentials, Message,
    SmtpTransport, Transport,
};
use serde::Deserialize;
use serde_json::{json, Value};
use std::{fs, io::Cursor, io::Read, sync::Arc, thread};
use tiny_http::{Header, Method, Request, Response, Server};

#[derive(Deserialize, Default)]
struct Config {
    email: String,
    email_password: String,
}

#[derive(Deserialize)]
struct EmailRequest {
    recipient_email: String,
    subject: String,
    message: String,
    sender_email: Option<String>,
}

fn load_config() -> Result<Config, String> {
    let content = fs::read_to_string("config.env")
        .map_err(|e| format!("Config file not found: config.env ({e})"))?;
    let cfg: Config = serde_json::from_str(content.trim())
        .map_err(|e| format!("Invalid JSON format in config file: {e}"))?;
    if cfg.email.is_empty() || cfg.email_password.is_empty() {
        return Err("Email or email_password not found in config file".into());
    }
    Ok(cfg)
}

fn send_email(cfg: &Config, req: &EmailRequest) -> Result<(), String> {
    let from_email = req
        .sender_email
        .as_deref()
        .filter(|s| !s.is_empty())
        .unwrap_or(&cfg.email);

    if from_email.is_empty() || cfg.email_password.is_empty() {
        return Err("Email и пароль отправителя не настроены".into());
    }

    let email = Message::builder()
        .from(from_email.parse().map_err(|e| format!("Некорректный отправитель: {e}"))?)
        .to(req
            .recipient_email
            .parse()
            .map_err(|e| format!("Некорректный получатель: {e}"))?)
        .subject(req.subject.clone())
        .header(ContentType::TEXT_PLAIN)
        .body(req.message.clone())
        .map_err(|e| e.to_string())?;

    let mailer = SmtpTransport::starttls_relay("smtp.yandex.ru")
        .map_err(|e| e.to_string())?
        .port(587)
        .credentials(Credentials::new(
            from_email.to_string(),
            cfg.email_password.clone(),
        ))
        .build();

    mailer.send(&email).map(|_| ()).map_err(|e| e.to_string())
}

fn json_resp(code: u16, v: Value) -> Response<Cursor<Vec<u8>>> {
    Response::from_string(v.to_string())
        .with_status_code(code)
        .with_header(
            Header::from_bytes(&b"Content-Type"[..], &b"application/json; charset=utf-8"[..])
                .unwrap(),
        )
}

fn handle(mut req: Request, cfg: &Config) {
    let method = req.method().clone();
    let path = req.url().split('?').next().unwrap_or("/").to_string();

    let resp = match (&method, path.as_str()) {
        (Method::Get, "/") => json_resp(200, json!({"message": "Email Service API"})),
        (Method::Get, "/health") => json_resp(200, json!({"status": "healthy"})),
        (Method::Post, "/api/send") => {
            let mut body = String::new();
            let read = req
                .as_reader()
                .take(1_000_000)
                .read_to_string(&mut body);
            if read.is_err() {
                json_resp(400, json!({"detail": "Invalid request body"}))
            } else {
                match serde_json::from_str::<EmailRequest>(&body) {
                    Err(e) => json_resp(422, json!({"detail": e.to_string()})),
                    Ok(er) => match send_email(cfg, &er) {
                        Ok(()) => json_resp(
                            200,
                            json!({"status": "success", "message": "Email успешно отправлен"}),
                        ),
                        Err(e) => {
                            eprintln!("Error: Could not send email: {e}");
                            json_resp(
                                500,
                                json!({"detail": format!("Ошибка при отправке email: {e}")}),
                            )
                        }
                    },
                }
            }
        }
        _ => json_resp(404, json!({"detail": "Not Found"})),
    };

    let _ = req.respond(resp);
}

fn main() {
    let cfg = match load_config() {
        Ok(c) => {
            println!("Configuration loaded successfully. Email: {}", c.email);
            c
        }
        Err(e) => {
            eprintln!("Warning: Failed to load configuration: {e}");
            Config::default()
        }
    };
    let cfg = Arc::new(cfg);

    let server = Server::http("127.0.0.1:9087").expect("failed to bind 127.0.0.1:9087");
    println!("Listening on http://127.0.0.1:9087");

    for req in server.incoming_requests() {
        let cfg = Arc::clone(&cfg);
        thread::spawn(move || handle(req, &cfg));
    }
}