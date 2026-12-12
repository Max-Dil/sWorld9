use serde_json::{json, Value};
use std::time::Duration;

pub enum SendFailure {
    Retry(u64),
    Fatal(String),
}

pub struct Api {
    agent: ureq::Agent,
    base: String,
    token: String,
}

impl Api {
    pub fn new(base: &str, token: &str, timeout_sec: u64) -> Api {
        let agent = ureq::AgentBuilder::new()
            .timeout(Duration::from_secs(timeout_sec))
            .build();

        Api {
            agent,
            base: base.trim_end_matches('/').to_string(),
            token: token.to_string(),
        }
    }

    fn method_url(&self, method: &str) -> String {
        format!("{}/bot{}/{}", self.base, self.token, method)
    }

    pub fn send_message(&self, chat_id: i64, text: &str) -> Result<(), SendFailure> {
        let body = json!({
            "chat_id": chat_id,
            "text": text,
            "disable_web_page_preview": true
        })
        .to_string();

        let response = self
            .agent
            .post(&self.method_url("sendMessage"))
            .set("Content-Type", "application/json")
            .send_string(&body)
            .map_err(|e| self.describe(e))?;

        self.expect_ok(response)
    }

    pub fn get_updates(&self, offset: i64, timeout_sec: u64) -> Result<Vec<Value>, String> {
        let url = format!(
            "{}?offset={}&timeout={}&allowed_updates=%5B%22message%22%5D",
            self.method_url("getUpdates"),
            offset,
            timeout_sec
        );

        let response = self
            .agent
            .get(&url)
            .timeout(Duration::from_secs(timeout_sec + 10))
            .call()
            .map_err(|e| match self.describe(e) {
                SendFailure::Fatal(message) => message,
                SendFailure::Retry(seconds) => format!("повторить через {seconds} сек"),
            })?;

        let body = response
            .into_string()
            .map_err(|e| format!("ответ getUpdates не прочитан: {e}"))?;

        let value: Value = serde_json::from_str(&body)
            .map_err(|e| format!("ответ getUpdates не JSON: {e}"))?;

        if value.get("ok").and_then(Value::as_bool) != Some(true) {
            return Err(telegram_error(&value));
        }

        match value.get("result").and_then(Value::as_array) {
            Some(updates) => Ok(updates.clone()),
            None => Ok(Vec::new()),
        }
    }

    fn expect_ok(&self, response: ureq::Response) -> Result<(), SendFailure> {
        let body = response
            .into_string()
            .map_err(|e| SendFailure::Fatal(format!("ответ Telegram не прочитан: {e}")))?;

        let value: Value = serde_json::from_str(&body)
            .map_err(|e| SendFailure::Fatal(format!("ответ Telegram не JSON: {e}")))?;

        if value.get("ok").and_then(Value::as_bool) == Some(true) {
            return Ok(());
        }

        if value.get("error_code").and_then(Value::as_i64) == Some(429) {
            let retry_after = value
                .get("parameters")
                .and_then(|parameters| parameters.get("retry_after"))
                .and_then(Value::as_u64)
                .unwrap_or(1);

            return Err(SendFailure::Retry(retry_after.max(1)));
        }

        Err(SendFailure::Fatal(telegram_error(&value)))
    }

    fn describe(&self, error: ureq::Error) -> SendFailure {
        let text = match error {
            ureq::Error::Status(code, response) => {
                let body = response.into_string().unwrap_or_default();
                match serde_json::from_str::<Value>(&body) {
                    Ok(value) if value.get("description").is_some() => {
                        format!("http_{code}: {}", telegram_error(&value))
                    }
                    _ => format!("http_{code}"),
                }
            }
            ureq::Error::Transport(transport) => format!("transport: {transport}"),
        };

        SendFailure::Fatal(text.replace(&self.token, "***"))
    }
}

fn telegram_error(value: &Value) -> String {
    let description = value
        .get("description")
        .and_then(Value::as_str)
        .unwrap_or("неизвестная ошибка Telegram");

    match value.get("error_code").and_then(Value::as_i64) {
        Some(code) => format!("{code}: {description}"),
        None => description.to_string(),
    }
}