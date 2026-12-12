use crate::api::{Api, SendFailure};
use std::sync::mpsc::{sync_channel, Receiver, SyncSender, TrySendError};
use std::thread;
use std::time::{Duration, Instant};

const MAX_ATTEMPTS: u32 = 3;
const MAX_RETRY_SECONDS: u64 = 30;

pub struct Job {
    pub chat_id: i64,
    pub text: String,
}

pub enum Enqueue {
    Ok,
    Full,
    Closed,
}

pub struct Queue {
    sender: SyncSender<Job>,
}

impl Queue {
    pub fn new(capacity: usize, api: Api, rate_limit_per_sec: u32) -> Queue {
        let (sender, receiver) = sync_channel::<Job>(capacity);

        thread::spawn(move || run(receiver, api, rate_limit_per_sec));

        Queue { sender }
    }

    pub fn enqueue(&self, chat_id: i64, text: String) -> Enqueue {
        match self.sender.try_send(Job { chat_id, text }) {
            Ok(()) => Enqueue::Ok,
            Err(TrySendError::Full(_)) => Enqueue::Full,
            Err(TrySendError::Disconnected(_)) => Enqueue::Closed,
        }
    }
}

fn run(receiver: Receiver<Job>, api: Api, rate_limit_per_sec: u32) {
    let min_interval = Duration::from_millis(1000 / rate_limit_per_sec as u64);

    for job in receiver {
        let started = Instant::now();

        send(&api, &job);

        let elapsed = started.elapsed();

        if elapsed < min_interval {
            thread::sleep(min_interval - elapsed);
        }
    }
}

fn send(api: &Api, job: &Job) {
    let mut attempt: u32 = 1;

    loop {
        match api.send_message(job.chat_id, &job.text) {
            Ok(()) => {
                println!("[telegram-service] отправлено. chat_id: {}", job.chat_id);
                return;
            }
            Err(SendFailure::Retry(seconds)) => {
                if attempt >= MAX_ATTEMPTS {
                    eprintln!(
                        "[telegram-service] лимит попыток исчерпан. chat_id: {}, повторов: {}",
                        job.chat_id, attempt
                    );
                    return;
                }

                let wait = seconds.min(MAX_RETRY_SECONDS);

                eprintln!(
                    "[telegram-service] Telegram просит повторить. chat_id: {}, попытка: {}, пауза: {} сек",
                    job.chat_id, attempt, wait
                );

                attempt += 1;
                thread::sleep(Duration::from_secs(wait));
            }
            Err(SendFailure::Fatal(message)) => {
                eprintln!(
                    "[telegram-service] не отправлено. chat_id: {}, ошибка: {}",
                    job.chat_id, message
                );
                return;
            }
        }
    }
}