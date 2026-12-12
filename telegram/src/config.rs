use serde::Deserialize;
use std::fs;

#[derive(Deserialize, Clone)]
pub struct Config {
    #[serde(default = "default_host")]
    pub host: String,
    #[serde(default = "default_port")]
    pub port: u16,
    #[serde(default)]
    pub token: String,
    #[serde(default = "default_api_base")]
    pub api_base: String,
    #[serde(default = "default_timeout_sec")]
    pub timeout_sec: u64,
    #[serde(default = "default_rate_limit")]
    pub rate_limit_per_sec: u32,
    #[serde(default = "default_queue_capacity")]
    pub queue_capacity: usize,
    #[serde(default = "default_poll_updates")]
    pub poll_updates: bool,
    #[serde(default = "default_poll_timeout_sec")]
    pub poll_timeout_sec: u64,
    #[serde(default = "default_max_text_chars")]
    pub max_text_chars: usize,
}

fn default_host() -> String {
    "127.0.0.1".to_string()
}

fn default_port() -> u16 {
    7555
}

fn default_api_base() -> String {
    "https://api.telegram.org".to_string()
}

fn default_timeout_sec() -> u64 {
    10
}

fn default_rate_limit() -> u32 {
    25
}

fn default_queue_capacity() -> usize {
    10000
}

fn default_poll_updates() -> bool {
    true
}

fn default_poll_timeout_sec() -> u64 {
    30
}

fn default_max_text_chars() -> usize {
    4096
}

impl Config {
    pub fn load() -> Result<Config, String> {
        let content = fs::read_to_string("config.env")
            .map_err(|e| format!("не удалось прочитать config.env: {e}"))?;

        let cfg: Config = serde_json::from_str(content.trim())
            .map_err(|e| format!("некорректный JSON в config.env: {e}"))?;

        cfg.validate()?;

        Ok(cfg)
    }

    fn validate(&self) -> Result<(), String> {
        if self.token.trim().is_empty() {
            return Err("в config.env не задан token".to_string());
        }

        if !self.token.contains(':') {
            return Err("token не похож на токен бота (нет символа ':' между id и секретом)".to_string());
        }

        if self.token.len() < 20 {
            return Err("token короче 20 символов".to_string());
        }

        if self.host.trim().is_empty() {
            return Err("в config.env не задан host".to_string());
        }

        if self.port == 0 {
            return Err("в config.env не задан port".to_string());
        }

        if !self.api_base.starts_with("http://") && !self.api_base.starts_with("https://") {
            return Err("api_base должен начинаться с http:// или https://".to_string());
        }

        if self.timeout_sec == 0 {
            return Err("timeout_sec должен быть не меньше 1".to_string());
        }

        if self.rate_limit_per_sec == 0 || self.rate_limit_per_sec > 100 {
            return Err("rate_limit_per_sec должен быть от 1 до 100".to_string());
        }

        if self.queue_capacity < 1 {
            return Err("queue_capacity должен быть не меньше 1".to_string());
        }

        if self.poll_timeout_sec < 1 || self.poll_timeout_sec > 120 {
            return Err("poll_timeout_sec должен быть от 1 до 120".to_string());
        }

        if self.max_text_chars < 1 || self.max_text_chars > 4096 {
            return Err("max_text_chars должен быть от 1 до 4096".to_string());
        }

        Ok(())
    }
}