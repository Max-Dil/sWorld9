use serde::Deserialize;
use std::fs;

#[derive(Deserialize, Clone)]
pub struct Config {
    pub service_url: String,
    pub token: String,
    #[serde(default = "default_interval")]
    pub interval_minutes: u64,
    #[serde(default = "default_timeout")]
    pub request_timeout_sec: u64,
    pub main_health_url: String,
    pub game_health_url: String,
    pub game_status_url: String,
    pub game_archive_url: String,
    pub internal_secret: String,
    pub main_backup_script: String,
    #[serde(default = "default_work_dir")]
    pub work_dir: String,
    #[serde(default = "default_keep_local")]
    pub keep_local: usize,
    #[serde(default = "default_max_bytes")]
    pub max_backup_bytes: u64,
    #[serde(default = "default_true")]
    pub run_on_start: bool,
}

fn default_interval() -> u64 {
    360
}

fn default_timeout() -> u64 {
    600
}

fn default_work_dir() -> String {
    "work".to_string()
}

fn default_keep_local() -> usize {
    2
}

fn default_max_bytes() -> u64 {
    512 * 1024 * 1024
}

fn default_true() -> bool {
    true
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

    pub fn endpoint(&self, path: &str) -> String {
        format!("{}{}", self.service_url.trim_end_matches('/'), path)
    }

    fn validate(&self) -> Result<(), String> {
        if !self.service_url.starts_with("http://") && !self.service_url.starts_with("https://") {
            return Err("service_url должен начинаться с http:// или https://".to_string());
        }

        if self.token.len() < 16 {
            return Err("token короче 16 символов".to_string());
        }

        if self.internal_secret.is_empty() {
            return Err("не задан internal_secret".to_string());
        }

        if self.interval_minutes < 1 {
            return Err("interval_minutes должен быть не меньше 1".to_string());
        }

        if self.request_timeout_sec < 5 {
            return Err("request_timeout_sec должен быть не меньше 5".to_string());
        }

        if self.main_backup_script.is_empty() {
            return Err("не задан main_backup_script".to_string());
        }

        if self.max_backup_bytes < 1024 {
            return Err("max_backup_bytes слишком мал".to_string());
        }

        Ok(())
    }
}