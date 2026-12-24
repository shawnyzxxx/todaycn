use serde::{Deserialize, Serialize};
use std::{
    fs,
    io::{self, Write},
    path::PathBuf,
    time::{Duration, Instant},
};

#[derive(Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Message {
    pub text: String,
    pub attachment: Option<PathBuf>,
    pub tier: usize,
    pub vote: i8,
    pub stamp: String,
}
impl Message {
    pub fn content(&self) -> String {
        match &self.attachment {
            Some(p) => format!(
                "{}\n[附件] {}",
                self.text,
                p.file_name().unwrap_or_default().to_string_lossy()
            )
            .trim()
            .to_owned(),
            None => self.text.clone(),
        }
    }
    pub fn label(&self) -> String {
        if self.text.is_empty() {
            self.attachment
                .as_ref()
                .and_then(|p| p.file_name())
                .unwrap_or_default()
                .to_string_lossy()
                .into_owned()
        } else {
            self.text
                .lines()
                .next()
                .unwrap_or_default()
                .chars()
                .take(64)
                .collect()
        }
    }
}
#[derive(Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Conversation {
    pub id: u64,
    pub title: String,
    pub messages: Vec<Message>,
    pub draft: String,
    pub attachment: Option<PathBuf>,
}
impl Conversation {
    pub fn name(&self) -> &str {
        if self.title.is_empty() {
            "新对话"
        } else {
            &self.title
        }
    }
    pub fn record(&mut self, mut msg: Message) {
        msg.stamp = chrono::Local::now().format("%m/%d %H:%M").to_string();
        msg.vote = 0;
        if self.title.is_empty() {
            self.title = msg.label().chars().take(36).collect();
        }
        self.messages.push(msg);
    }
}
#[derive(Serialize, Deserialize)]
#[serde(default)]
pub struct Data {
    pub endpoint: crate::settings::Endpoint,
    pub lists: [Vec<crate::desk::Entry>; 3],
    pub chats: Vec<Conversation>,
    pub active: usize,
    pub sequence: u64,
    pub model: usize,
    pub onboarded: bool,
    pub size: [f32; 2],
    pub ctrl_enter: bool,
    pub hide_nav: bool,
    pub hide_panel: bool,
}
impl Default for Data {
    fn default() -> Self {
        Self {
            endpoint: Default::default(),
            lists: Default::default(),
            chats: vec![Conversation::default()],
            active: 0,
            sequence: 0,
            model: 0,
            onboarded: false,
            size: [1195., 799.],
            ctrl_enter: false,
            hide_nav: false,
            hide_panel: false,
        }
    }
}
impl Data {
    pub fn current(&self) -> &Conversation {
        &self.chats[self.active]
    }
    pub fn edit(&mut self) -> &mut Conversation {
        &mut self.chats[self.active]
    }
    pub fn create(&mut self) {
        self.sequence += 1;
        self.chats.insert(
            0,
            Conversation {
                id: self.sequence,
                ..Default::default()
            },
        );
        self.active = 0;
    }
    pub fn remove(&mut self, i: usize) {
        self.chats.remove(i);
        if self.chats.is_empty() {
            self.create()
        } else if i < self.active || self.active == self.chats.len() {
            self.active -= 1;
        }
    }
    pub fn send(&mut self) {
        let tier = self.model;
        let c = self.edit();
        if c.draft.trim().is_empty() && c.attachment.is_none() {
            return;
        }
        let msg = Message {
            text: c.draft.trim().to_owned(),
            attachment: c.attachment.take(),
            tier,
            ..Default::default()
        };
        c.record(msg);
        c.draft.clear();
    }
}

#[derive(Default)]
pub struct Storage {
    pub root: PathBuf,
    lock: Option<fs::File>,
    pending: Option<Instant>,
    pub error: String,
}
impl Storage {
    pub fn open() -> (Self, Data) {
        let mut s = Self::default();
        let mut load = || -> io::Result<Data> {
            use std::os::windows::fs::OpenOptionsExt;
            s.root = if let Some(dir) = std::env::var_os("TODAY_WORKDIR").filter(|v| !v.is_empty())
            {
                dir.into()
            } else {
                PathBuf::from(std::env::var_os("LOCALAPPDATA").ok_or(io::ErrorKind::NotFound)?)
                    .join("TodayCN")
                    .join("Private")
            };
            fs::create_dir_all(&s.root)?;
            let lock = fs::OpenOptions::new()
                .write(true)
                .create(true)
                .truncate(false)
                .share_mode(0)
                .open(s.root.join("desktop.lock"))?;
            let mut db = match fs::read(s.root.join("desktop-v1.json")) {
                Ok(bytes) => serde_json::from_slice::<Data>(&bytes)?,
                Err(e) if e.kind() == io::ErrorKind::NotFound => Data::default(),
                Err(e) => return Err(e),
            };
            if db.chats.is_empty() {
                db.create()
            };
            db.active = db.active.min(db.chats.len() - 1);
            db.model = db.model.min(2);
            db.size[0] = db.size[0].clamp(600., 7680.);
            db.size[1] = db.size[1].clamp(400., 4320.);
            s.lock = Some(lock);
            Ok(db)
        };
        let db = match load() {
            Ok(d) => d,
            Err(e) => {
                s.error =
                    format!("工作区无法打开，未覆盖原文件。请检查目录或关闭其他实例后重启：{e}");
                Data::default()
            }
        };
        (s, db)
    }
    pub fn dirty(&mut self) {
        if self.lock.is_some() {
            self.pending.get_or_insert_with(Instant::now);
        }
    }
    pub fn save(&mut self, db: &Data, force: bool) {
        if self.lock.is_none()
            || !self
                .pending
                .is_some_and(|at| force || at.elapsed() >= Duration::from_millis(320))
        {
            return;
        }
        let write = || -> io::Result<()> {
            let part = self.root.join("desktop-v1.part");
            let mut file = fs::File::create(&part)?;
            file.write_all(&serde_json::to_vec(db)?)?;
            file.sync_all()?;
            drop(file);
            fs::rename(part, self.root.join("desktop-v1.json"))
        };
        match write() {
            Ok(()) => {
                self.error.clear();
                self.pending = None
            }
            Err(e) => {
                self.error = format!("保存失败，保留在内存中：{e}");
                self.pending = Some(Instant::now());
            }
        }
    }
    pub fn waiting(&self) -> bool {
        self.pending.is_some()
    }
}
