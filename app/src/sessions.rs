//! 多会话存储。独立的 sessions.json，不碰 Data 的 INI/sidecar 结构。
//! 每个会话有自己的标题与消息；正在编辑的会话用 active 标记，
//! 内容由 main.rs 在切换时 stash/load 到 data.messages（send/poll 仍只碰 data.messages）。
use crate::store;
use crate::Message;
use serde::{Deserialize, Serialize};

#[derive(Clone, Serialize, Deserialize)]
pub struct Session {
    pub id: String,
    pub title: String,
    #[serde(default)]
    pub messages: Vec<Message>,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct SessionStore {
    pub sessions: Vec<Session>,
    pub active_id: String,
}

fn path() -> std::path::PathBuf {
    store::config_dir().join("sessions.json")
}

fn new_id() -> String {
    use std::time::{SystemTime, UNIX_EPOCH};
    let n = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    format!("s{:x}", n)
}

impl SessionStore {
    /// 首次运行：把 data.messages 作为默认会话的种子。
    pub fn load_or_seed(seed: &[Message]) -> Self {
        if let Ok(text) = std::fs::read_to_string(path()) {
            if let Ok(mut st) = serde_json::from_str::<SessionStore>(&text) {
                if !st.sessions.is_empty() {
                    st.ensure_active();
                    return st;
                }
            }
        }
        let id = new_id();
        Self {
            sessions: vec![Session {
                id: id.clone(),
                title: "默认会话".into(),
                messages: seed.to_vec(),
            }],
            active_id: id,
        }
    }

    /// 保证 active_id 指向存在的会话。旧版或手工损坏的 JSON 可能保留无效 id。
    fn ensure_active(&mut self) {
        if !self.sessions.iter().any(|session| session.id == self.active_id) {
            self.active_id = self.sessions[0].id.clone();
        }
    }

    pub fn save(&self) {
        if let Ok(text) = serde_json::to_string_pretty(self) {
            let _ = std::fs::create_dir_all(store::config_dir());
            let _ = std::fs::write(path(), text);
        }
    }

    /// 把当前 data.messages 写回 active 会话。
    pub fn stash(&mut self, current: &[Message]) {
        if let Some(s) = self.sessions.iter_mut().find(|s| s.id == self.active_id) {
            s.messages = current.to_vec();
        }
    }

    /// 切到目标会话；未知 id 不改动当前会话。
    pub fn switch(&mut self, id: &str) -> Vec<Message> {
        if !self.sessions.iter().any(|session| session.id == id) {
            return self.active().map(|s| s.messages.clone()).unwrap_or_default();
        }
        // 调用方在换 id 前已 stash(&data.messages)；这里只做切换。
        self.active_id = id.to_string();
        self.active()
            .map(|s| s.messages.clone())
            .unwrap_or_default()
    }

    /// 定期把当前消息写回 active 会话并落盘，保证退出/崩溃不丢最近消息。
    pub fn sync_now(&mut self, current: &[Message]) {
        self.stash(current);
        self.save();
    }

    pub fn add(&mut self, seed: &[Message]) -> String {
        let id = new_id();
        self.sessions.push(Session {
            id: id.clone(),
            title: format!("新会话 {}", self.sessions.len() + 1),
            messages: seed.to_vec(),
        });
        id
    }

    pub fn remove(&mut self, id: &str) -> bool {
        if self.sessions.len() <= 1 {
            return false;
        }
        if let Some(i) = self.sessions.iter().position(|s| s.id == id) {
            self.sessions.remove(i);
            if self.active_id == id {
                self.active_id = self.sessions[0].id.clone();
            }
            return true;
        }
        false
    }

    pub fn active(&self) -> Option<&Session> {
        self.sessions.iter().find(|s| s.id == self.active_id)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn invalid_active_id_recovers_and_unknown_switch_is_ignored() {
        let _restore = crate::isolated_app_data();
        let mut store = SessionStore::load_or_seed(&[]);
        let first_id = store.sessions[0].id.clone();
        let second_id = store.add(&[]);
        store.active_id = "missing-session".into();
        store.save();

        let mut loaded = SessionStore::load_or_seed(&[]);
        assert_eq!(loaded.active_id, first_id);
        assert!(loaded.active().is_some());

        let before = loaded.active_id.clone();
        let messages = loaded.switch("missing-session");
        assert_eq!(loaded.active_id, before);
        assert!(messages.is_empty());

        loaded.active_id = second_id;
        assert!(loaded.remove(&loaded.active_id.clone()));
        assert!(loaded.active().is_some());
    }
}
