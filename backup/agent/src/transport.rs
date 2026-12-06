use serde_json::Value;
use std::io::Read;
use std::time::Duration;

pub struct Transport {
    agent: ureq::Agent,
    token: String,
    limit: u64,
}

impl Transport {
    pub fn new(timeout_sec: u64, token: String, limit: u64) -> Transport {
        let agent = ureq::AgentBuilder::new()
            .timeout(Duration::from_secs(timeout_sec))
            .build();

        Transport {
            agent,
            token,
            limit,
        }
    }

    pub fn healthy(&self, url: &str) -> bool {
        match self.agent.get(url).call() {
            Ok(response) => {
                if response.status() != 200 {
                    return false;
                }

                match response.into_string() {
                    Ok(body) => body.contains("\"ok\""),
                    Err(_) => false,
                }
            }
            Err(e) => {
                eprintln!("[agent] проверка {url} не прошла: {e}");
                false
            }
        }
    }

    pub fn status_json(&self, url: &str, secret: &str) -> Result<Value, String> {
        let response = self
            .agent
            .get(url)
            .set("x-internal-token", secret)
            .call()
            .map_err(|e| describe(e))?;

        let body = response
            .into_string()
            .map_err(|e| format!("ответ статуса не прочитан: {e}"))?;

        serde_json::from_str(&body).map_err(|e| format!("ответ статуса не JSON: {e}"))
    }

    pub fn fetch(&self, url: &str, secret: &str) -> Result<Vec<u8>, String> {
        let response = self
            .agent
            .get(url)
            .set("x-internal-token", secret)
            .call()
            .map_err(|e| describe(e))?;

        let mut buffer = Vec::new();

        response
            .into_reader()
            .take(self.limit + 1)
            .read_to_end(&mut buffer)
            .map_err(|e| format!("тело ответа не прочитано: {e}"))?;

        if buffer.len() as u64 > self.limit {
            return Err("backup_too_large".to_string());
        }

        Ok(buffer)
    }

    pub fn upload(&self, url: &str, source: &str, name: &str, data: &[u8]) -> Result<(), String> {
        let response = self
            .agent
            .post(url)
            .set("x-backup-token", &self.token)
            .set("x-backup-source", source)
            .set("x-backup-name", name)
            .set("Content-Type", "application/octet-stream")
            .send_bytes(data)
            .map_err(|e| describe(e))?;

        if response.status() != 200 {
            return Err(format!("сервис ответил {}", response.status()));
        }

        Ok(())
    }
}

fn describe(error: ureq::Error) -> String {
    match error {
        ureq::Error::Status(code, response) => {
            let body = response.into_string().unwrap_or_default();
            format!("http_{code}: {body}")
        }
        ureq::Error::Transport(transport) => format!("transport: {transport}"),
    }
}