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
    #[serde(default = "default_dir")]
    pub dir: String,
    #[serde(default = "default_keep")]
    pub keep: usize,
    #[serde(default = "default_max_bytes")]
    pub max_backup_bytes: u64,
}

fn default_host() -> String {
    "127.0.0.1".to_string()
}

fn default_port() -> u16 {
    9090
}

fn default_dir() -> String {
    "storage".to_string()
}

fn default_keep() -> usize {
    7
}

fn default_max_bytes() -> u64 {
    512 * 1024 * 1024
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

        if self.token.len() < 16 {
            return Err("token короче 16 символов".to_string());
        }

        if self.host.trim().is_empty() {
            return Err("в config.env не задан host".to_string());
        }

        if self.port == 0 {
            return Err("в config.env не задан port".to_string());
        }

        if self.dir.trim().is_empty() {
            return Err("в config.env не задан dir".to_string());
        }

        if self.keep < 1 {
            return Err("keep должен быть не меньше 1".to_string());
        }

        if self.max_backup_bytes < 1024 {
            return Err("max_backup_bytes слишком мал".to_string());
        }

        Ok(())
    }
}