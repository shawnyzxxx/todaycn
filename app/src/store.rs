use serde::{Deserialize, Serialize};
use std::path::PathBuf;

/// Folder the original keeps its own state in, decompiled from TodayCN.exe.
/// FUN_140005520 opens `%LOCALAPPDATA%\Today` (SHGetFolderPathW CSIDL_LOCAL_APPDATA,
/// then the literal L"\\Today"), and FUN_140002550 / FUN_1400020f0 read the config
/// file from that folder. Mechanics: `config folder`.
pub fn config_dir() -> PathBuf {
    let base = std::env::var("LOCALAPPDATA")
        .map(PathBuf::from)
        .or_else(|_| {
            std::env::var("USERPROFILE").map(|h| PathBuf::from(h).join("AppData").join("Local"))
        })
        .unwrap_or_else(|_| std::env::temp_dir());
    base.join("Today")
}

/// Config file name. The original keeps `<folder>\<name>.ini` (FUN_140002550, "%ls.ini"),
/// where `<name>` is the install folder's base name ("Today CN"). Falling back to
/// "Today CN" keeps the name stable when the exe is moved. Mechanics: `config file name`.
pub const CONFIG_STEM: &str = "Today CN";

pub fn config_path() -> PathBuf {
    config_dir().join(format!("{CONFIG_STEM}.ini"))
}

#[derive(Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Sender {
    User,
    Agent,
}

/// 本地表现为一条气泡的完整内容。`like` / `attachment` / `image` 是
/// B-1（2026-12-11，功能补齐轮）新增字段，旧 sidecar 里不存在，
/// 全部带 `#[serde(default)]`，旧文件照常解析。
#[derive(Clone, Serialize, Deserialize)]
pub struct Message {
    /// 消息创建时的 Unix 秒时间戳。serde(default) 保证旧数据兼容。
    #[serde(default)]
    pub timestamp: u64,
    pub from: Sender,
    pub text: String,
    /// 赞/踩状态位：0=无 1=赞 2=踩。本地标记，不上报；u8 即可（≤3 状态）。
    #[serde(default)]
    pub like: u8,
    /// 附件（文件选择对话框选中的本地文件）：仅本地引用，不上传。
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub attachment: Option<Attachment>,
    /// 图片消息（剪贴板 Ctrl+V 粘贴）：PNG 已落盘 %LOCALAPPDATA%\Today\attachments\，
    /// 此字段只存引用路径与尺寸。
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub image: Option<ImageData>,
    /// 错误消息标记（API 异常等），UI 用红色文本区分。
    #[serde(default)]
    pub error: bool,
    /// 已发送引用的快照；不依赖原消息的列表索引，删除原消息后仍可读。
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub quote: Option<ReplyQuote>,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReplyQuote {
    pub author: String,
    pub preview: String,
}

impl Message {
    pub fn quoted_text(&self) -> std::borrow::Cow<'_, str> {
        match &self.quote {
            Some(quote) => format!("> {}：{}\n\n{}", quote.author, quote.preview, self.text).into(),
            None => self.text.as_str().into(),
        }
    }
}

impl Default for Message {
    fn default() -> Self {
        Self {
            timestamp: 0,
            from: Sender::Agent,
            text: String::new(),
            like: 0,
            attachment: None,
            image: None,
            error: false,
            quote: None,
        }
    }
}

/// 文件附件：只记录文件信息，做「本地引用」标记，不读取文件内容、不上传。
#[derive(Clone, Serialize, Deserialize, Debug)]
pub struct Attachment {
    pub name: String,
    pub size: u64,
    /// 文件的完整本地路径（仅本体机器引用）。
    pub path: String,
}

/// 剪贴板粘贴的图片：PNG 落盘后引用。
#[derive(Clone, Serialize, Deserialize, Debug)]
pub struct ImageData {
    /// 落盘 PNG 的完整路径（attachments 目录内）。
    pub path: String,
    pub w: u32,
    pub h: u32,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Task {
    pub title: String,
    pub detail: String,
    pub schedule: String,
    pub enabled: bool,
    /// Date (YYYY-MM-DD) this task last fired, so it fires once a day and not
    /// once a second. Absent in older sidecar files, hence the default.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last_fired: Option<String>,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Memory {
    pub title: String,
    pub body: String,
    pub meta: String,
}

#[derive(Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct Settings {
    pub base_url: String,
    pub api_key: String,
    pub model: String,
    /// 档位模型：快速/默认/强力
    pub model_fast: String,
    pub model_default: String,
    pub model_pro: String,
    /// 多个档位共用同一模型时，优先恢复用户的选择。
    pub preferred_tier: usize,
    pub profile_name: String,
    pub agent_name: String,
    /// 启动行为：0=正常窗口 1=最小化到托盘 2=开机自启
    #[serde(default)]
    pub startup_behavior: u8,
    /// 开机自启（注册表，保留兼容）
    #[serde(default)]
    pub auto_start: bool,
    /// 最小化到托盘（关窗口不退出，保留兼容）
    #[serde(default)]
    pub minimize_to_tray: bool,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            base_url: "https://api.openai.com/v1".to_string(),
            api_key: String::new(),
            model: "gpt-4o-mini".to_string(),
            model_fast: String::new(),
            model_default: String::new(),
            model_pro: String::new(),
            preferred_tier: 1,
            profile_name: "我".to_string(),
            agent_name: "薛芝喵".to_string(),
            auto_start: false,
            minimize_to_tray: false,
            startup_behavior: 0,
        }
    }
}

/// One day, one entry: the original keyed its diary by `[date]`, so writing the
/// same day again replaces that entry instead of adding a second one.
#[derive(Clone, Serialize, Deserialize)]
pub struct DiaryEntry {
    pub date: String,
    pub body: String,
}

/// Last window geometry, kept in the same JSON sidecar so a restart lands on the
/// size and position the window had when it closed. The original has no matching
/// record (TodayCN.exe has no window-persistence code), so this is our own field:
/// `[main]` re-reads it into the `ViewportBuilder` at launch, and `update()` folds
/// the live viewport rect back in every 30 frames.
///
/// Both numbers are logical points, which is exactly the unit `ViewportBuilder`
/// speaks — no DPI math needed. `inner_size` is the client-area size, `outer_pos`
/// the frame's top-left corner (`ViewportCommand::OuterPosition` semantics on
/// Windows). `None` for `outer_pos` means "let the OS place it", which is the
/// first-run story.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct WindowState {
    pub inner_size: [f32; 2],
    pub outer_pos: Option<[f32; 2]>,
}

impl Default for WindowState {
    fn default() -> Self {
        // `with_inner_size([1195.0, 799.0])` in main.rs is the matching default;
        // kept in sync there on purpose so a config-less first run falls back to it.
        Self {
            inner_size: [1195.0, 799.0],
            outer_pos: None,
        }
    }
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Data {
    pub settings: Settings,
    pub messages: Vec<Message>,
    pub tasks: Vec<Task>,
    pub memories: Vec<Memory>,
    pub profile_about: String,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub diary: Vec<DiaryEntry>,
    /// Sidecars written before this field existed carry no `window` key; the
    /// `#[serde(default)]` on `WindowState` turns that absence into the stock
    /// 1195×799 default instead of a parse error.
    #[serde(default)]
    pub window: WindowState,
    /// TASK-11（2026-12-17）：单会话草稿。非空时随 sidecar 落盘、重开恢复；
    /// 空串（初始/发送清空后）跳过序列化，旧 sidecar 缺字段由 serde default
    /// 兜底为空串，照常解析。
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub draft: String,
}

impl Default for Data {
    fn default() -> Self {
        Self {
            settings: Settings::default(),
            messages: Vec::new(),
            tasks: vec![
                Task {
                    title: "陪你每个月读完一本书".into(),
                    detail: "想一想这个月想读哪本书，读完有人一起聊，也更容易坚持。".into(),
                    schedule: "每天 14:36".into(),
                    enabled: false,
                    last_fired: None,
                },
                Task {
                    title: "一起深入研究一个行业".into(),
                    detail: "从你关注的那一点切入，每周研究一个具体问题，逐渐建立起判断。".into(),
                    schedule: "每天 14:36".into(),
                    enabled: false,
                    last_fired: None,
                },
                Task {
                    title: "找到适合你的自媒体方向".into(),
                    detail: "找到愿意表达的东西，从一件小作品开始试。".into(),
                    schedule: "每天 14:36".into(),
                    enabled: false,
                    last_fired: None,
                },
            ],
            memories: Vec::new(),
            profile_about: String::new(),
            diary: Vec::new(),
            window: WindowState::default(),
            draft: String::new(),
        }
    }
}

// --- the original's .ini dialect, decompiled ---------------------------------
// FUN_140002550 reads the previous-version pointer with
//   GetPrivateProfileStringW(L"update", L"previous", ...)
// so the file is a plain Windows INI with an [update] section. FUN_14000e200 and
// FUN_14000d1c0 read the secret store with the key names `apikey`, `api_key`,
// `api-key`, `private_key`, `private-key`, `privatekey`, and tstduart/bin look up
// `base_url`-style keys. Mechanics: `config file format`, `secret key names`.

/// Trim whitespace and strip one pair of surrounding quotes. It does not cut an inline `;`
/// comment: the write side never produces one, and the read side only skips whole-line
/// comments, so a value is taken as written between the first `=` and the end of the line.
fn ini_clean(v: &str) -> String {
    let t = v.trim().trim_matches('"');
    t.to_string()
}

fn ini_get(text: &str, section: &str, key: &str) -> Option<String> {
    let mut in_section = false;
    for line in text.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with(';') || line.starts_with('#') {
            continue;
        }
        if line.starts_with('[') && line.ends_with(']') {
            in_section = line[1..line.len() - 1].trim().eq_ignore_ascii_case(section);
            continue;
        }
        if !in_section {
            continue;
        }
        if let Some((k, v)) = line.split_once('=') {
            if k.trim().eq_ignore_ascii_case(key) {
                return Some(ini_clean(v));
            }
        }
    }
    None
}

fn ini_first(text: &str, section: &str, keys: &[&str]) -> Option<String> {
    keys.iter().find_map(|k| ini_get(text, section, k))
}

/// The same key first across the provider sections the strings name (the original
/// tries every spelling, so a file written by any build is understood).
fn ini_any_section(text: &str, keys: &[&str], sections: &[&str]) -> Option<String> {
    sections.iter().find_map(|s| ini_first(text, s, keys))
}

pub const SECRET_KEYS: [&str; 6] = [
    "apikey",
    "api_key",
    "api-key",
    "private_key",
    "private-key",
    "privatekey",
];

pub const PROVIDER_SECTIONS: [&str; 2] = ["model", "api"];

impl Data {
    pub fn load() -> Self {
        let path = config_path();
        // Read the INI once: it carries both the settings fields and the
        // `[update] previous` pointer, so there is no reason to open it twice.
        let ini = std::fs::read_to_string(&path).ok();
        let mut data = match ini.as_deref() {
            Some(text) => Self::from_ini(text),
            None => {
                let d = Data::default();
                d.save();
                d
            }
        };
        // Everything the INI doesn't carry lives in the JSON sidecar beside it: this
        // launch's record, else the record the `[update] previous` pointer names.
        let pointer = ini
            .as_deref()
            .and_then(|t| ini_get(t, "update", "previous"));
        let sidecar = std::fs::read_to_string(store_path()).ok().or_else(|| {
            let id = pointer?;
            if !valid_launch_id(&id) {
                return None;
            }
            std::fs::read_to_string(config_dir().join(format!("launch-{id}.json"))).ok()
        });
        if let Some(stored) = sidecar.and_then(|text| serde_json::from_str::<Data>(&text).ok()) {
            // The sidecar existing at all is the signal, not what is inside it.
            // It is written by this one app, its fields all carry
            // `#[serde(default)]`, and it is written whole every time — so a
            // present file is the complete record of the last state, and an empty
            // list in it means the person emptied that list, not "never written".
            // Guarding each field with `!is_empty()` resurrected the defaults over
            // every deletion: cleared 关于我 came back, deleted tasks came back,
            // deleted memories came back.
            data.messages = stored.messages;
            data.tasks = stored.tasks;
            data.memories = stored.memories;
            data.profile_about = stored.profile_about;
            data.diary = stored.diary;
            // Window geometry lives on the sidecar path: the INI never carries it,
            // and a missing field (older sidecar) already deserialised to the default.
            data.window = stored.window;
            // TASK-11：草稿随 sidecar 恢复；旧 sidecar 无该字段时 serde default 已给空串。
            data.draft = stored.draft;
            // Settings are the INI's business, not the sidecar's; the only thing
            // carried across is a key the INI did not have.
            if data.settings.api_key.is_empty() && ini.as_deref().and_then(|s|ini_get(s,"model","api_key")).is_none() {
                data.settings.api_key = stored.settings.api_key;
            }
        }
        data
    }

    /// Settings first (so `[update] previous` is written even if the body fails),
    /// then the body record.
    pub fn save(&self) {
        self.save_settings();
        if let Ok(text) = serde_json::to_string_pretty(self) {
            let _ = std::fs::create_dir_all(config_dir());
            let _ = std::fs::write(store_path(), text);
        }
    }

    /// Read the original's own config dialect: `[update] previous`, provider
    /// sections, any of the six secret spellings, and a base-URL/model setting.
    fn from_ini(text: &str) -> Self {
        let mut data = Data::default();
        if let Some(key) = ini_any_section(text, &SECRET_KEYS, &PROVIDER_SECTIONS) {
            data.settings.api_key = key;
        }
        if let Some(url) = ini_any_section(
            text,
            &[
                "base_url", "base-url", "baseurl", "endpoint", "api_url", "api-url",
            ],
            &PROVIDER_SECTIONS,
        ) {
            if !url.is_empty() {
                data.settings.base_url = url;
            }
        }
        if let Some(model) = ini_any_section(text, &["model", "default_model"], &PROVIDER_SECTIONS)
        {
            if !model.is_empty() {
                data.settings.model = model;
            }
        }
        if let Some(name) = ini_get(text, "profile", "name") {
            if !name.is_empty() {
                data.settings.profile_name = name;
            }
        }
        if let Some(agent) = ini_get(text, "profile", "agent_name") {
            if !agent.is_empty() {
                data.settings.agent_name = agent;
            }
        }
        let s = &mut data.settings;
        s.model_fast = ini_get(text,"model","model_fast").unwrap_or_default();
        s.model_default = ini_get(text,"model","model_default").unwrap_or_default();
        s.model_pro = ini_get(text,"model","model_pro").unwrap_or_default();
        s.preferred_tier = ini_get(text, "model", "preferred_tier")
            .and_then(|v| v.parse().ok()).filter(|v| *v < 3).unwrap_or(1);
        s.startup_behavior = ini_get(text,"window","startup_behavior").and_then(|v|v.parse().ok()).filter(|v|*v <= 2).unwrap_or(0);
        let flag = |key| ini_get(text,"window",key).is_some_and(|v|v == "1" || v.eq_ignore_ascii_case("true"));
        s.auto_start = flag("auto_start") || s.startup_behavior == 2;
        s.minimize_to_tray = flag("minimize_to_tray");
        data
    }

    /// Write only the settings back into the INI, keeping every other line (the
    /// original's `[update] previous` pointer included) so the two can share a file.
    pub fn save_settings(&self) {
        let path = config_path();
        let _ = std::fs::create_dir_all(config_dir());
        let mut text = std::fs::read_to_string(&path).unwrap_or_default();
        if let Ok(id) = std::env::var("TODAY_LAUNCH") {
            if valid_launch_id(&id) {
                text = set_ini(&text, "update", "previous", &id);
            }
        }
        text = set_ini(&text, "model", "base_url", &self.settings.base_url);
        text = set_ini(&text, "model", "api_key", &self.settings.api_key);
        text = set_ini(&text, "model", "model", &self.settings.model);
        text = set_ini(&text, "profile", "name", &self.settings.profile_name);
        text = set_ini(&text, "profile", "agent_name", &self.settings.agent_name);
        let s = &self.settings;
        for (key,value) in [("model_fast",&s.model_fast),("model_default",&s.model_default),("model_pro",&s.model_pro)] {
            text = set_ini(&text,"model",key,value);
        }
        text = set_ini(&text, "model", "preferred_tier", &s.preferred_tier.to_string());
        text = set_ini(&text,"window","startup_behavior",&s.startup_behavior.to_string());
        text = set_ini(&text,"window","auto_start",&s.auto_start.to_string());
        text = set_ini(&text,"window","minimize_to_tray",&s.minimize_to_tray.to_string());
        let _ = std::fs::write(&path, text);
    }
}

fn set_ini(text: &str, section: &str, key: &str, value: &str) -> String {
    let mut out: Vec<String> = Vec::new();
    let mut done = false;
    let mut in_section = false;
    for line in text.lines() {
        let t = line.trim();
        if t.starts_with('[') && t.ends_with(']') {
            if in_section && !done {
                out.push(format!("{key}={value}"));
                done = true;
            }
            in_section = t[1..t.len() - 1].trim().eq_ignore_ascii_case(section);
            out.push(line.to_string());
            continue;
        }
        if in_section {
            if let Some((k, _)) = t.split_once('=') {
                if k.trim().eq_ignore_ascii_case(key) {
                    if !done {
                        out.push(format!("{key}={value}"));
                        done = true;
                    }
                    continue;
                }
            }
        }
        out.push(line.to_string());
    }
    if !done {
        if in_section {
            out.push(format!("{key}={value}"));
        } else {
            if !out.is_empty() && !out.last().map(|l| l.trim().is_empty()).unwrap_or(true) {
                out.push(String::new());
            }
            out.push(format!("[{section}]"));
            out.push(format!("{key}={value}"));
        }
    }
    let mut s = out.join("\r\n");
    s.push_str("\r\n");
    s
}

/// Body records (chat, tasks, memories) stay in a JSON sidecar in the same folder,
/// named the way the original names its own per-launch record `<folder>\launch-<id>.json`
/// (FUN_140005520, L"%ls\\launch-%ls.json"). Mechanics: `launch record file`.
pub fn store_path() -> PathBuf {
    let id = std::env::var("TODAY_LAUNCH").unwrap_or_else(|_| "today".to_string());
    config_dir().join(format!("launch-{id}.json"))
}

/// Record this launch as the previous good one, so the `[update] previous` pointer the
/// original reads first (FUN_140002550) names a record that exists.
pub fn remember_launch(id: &str) {
    if !valid_launch_id(id) {
        return;
    }
    let path = config_path();
    let _ = std::fs::create_dir_all(config_dir());
    let text = std::fs::read_to_string(&path).unwrap_or_default();
    let _ = std::fs::write(&path, set_ini(&text, "update", "previous", id));
}

/// The id the previous run wrote to `[update] previous`. The original reads this
/// pointer before it composes the record name (FUN_140002550), so a restart lands on
/// the same `launch-<id>.json` instead of minting a fresh one. Both halves are live:
/// `remember_launch` writes the pointer, `remembered_launch` reads it back.
pub fn remembered_launch() -> Option<String> {
    let text = std::fs::read_to_string(config_path()).ok()?;
    let id = ini_get(&text, "update", "previous")?;
    if valid_launch_id(&id) {
        Some(id)
    } else {
        None
    }
}

/// A 36-char launch id of the original's shape: lowercase hex with '-' every
/// 8-4-4-4-12 (FUN_140005db0 CoCreateGuid + StringFromGUID2 + CharLowerBuffW, and the
/// acceptance check at 0x1400061ad demands exactly 0x24 characters, '-' at those
/// positions, otherwise [0-9a-f]). Mechanics: `launch id`.
pub fn launch_id() -> String {
    let mut bytes = [0u8; 16];
    let seed = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos() as u64)
        .unwrap_or(1)
        ^ (std::process::id() as u64) << 32;
    let mut x = seed | 1;
    for b in bytes.iter_mut() {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        *b = (x & 0xff) as u8;
    }
    let h: String = bytes.iter().map(|b| format!("{b:02x}")).collect();
    format!(
        "{}-{}-{}-{}-{}",
        &h[0..8],
        &h[8..12],
        &h[12..16],
        &h[16..20],
        &h[20..32]
    )
}

/// True when `id` is a launch id the original would accept.
pub fn valid_launch_id(id: &str) -> bool {
    if id.chars().count() != 0x24 {
        return false;
    }
    id.chars().enumerate().all(|(i, c)| {
        if matches!(i, 8 | 13 | 18 | 23) {
            c == '-'
        } else {
            c.is_ascii_digit() || ('a'..='f').contains(&c)
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_originals_ini_dialect() {
        let text = "[update]\r\nprevious=aaaaaaaa-1111-2222-3333-444444444444\r\n[model]\r\napi-key=sk-abc\r\nbase_url=https://example.test/v1\r\n";
        let d = Data::from_ini(text);
        assert_eq!(d.settings.api_key, "sk-abc");
        assert_eq!(d.settings.base_url, "https://example.test/v1");
        assert_eq!(
            ini_get(text, "update", "previous").unwrap(),
            "aaaaaaaa-1111-2222-3333-444444444444"
        );
    }

    #[test]
    fn keeps_unrelated_lines_when_saving() {
        let text = "[update]\r\nprevious=keep-me\r\n";
        let out = set_ini(text, "model", "api_key", "sk-1");
        assert!(out.contains("previous=keep-me"));
        assert!(out.contains("api_key=sk-1"));
        assert_eq!(ini_get(&out, "model", "api_key").unwrap(), "sk-1");
        // writing twice replaces rather than appends
        let out2 = set_ini(&out, "model", "api_key", "sk-2");
        assert_eq!(out2.matches("api_key=").count(), 1);
        assert_eq!(ini_get(&out2, "model", "api_key").unwrap(), "sk-2");
    }

    #[test]
    fn launch_id_matches_the_originals_shape() {
        for _ in 0..200 {
            let id = launch_id();
            assert_eq!(id.chars().count(), 36);
            assert!(valid_launch_id(&id), "{id}");
        }
        assert!(!valid_launch_id("not-a-real-id"));
    }

    #[test]
    fn window_state_roundtrips_through_json_and_defaults_when_absent() {
        // A sidecar written by this build keeps width, height and position.
        let no_pos = Data::default();
        let json_no_pos = serde_json::to_string(&no_pos).unwrap();
        let back: Data = serde_json::from_str(&json_no_pos).unwrap();
        assert_eq!(back.window.inner_size, [1195.0, 799.0]);
        assert_eq!(back.window.outer_pos, None);

        let moved = WindowState {
            inner_size: [1280.0, 860.0],
            outer_pos: Some([120.0, 96.0]),
        };
        let json = serde_json::to_string(&moved).unwrap();
        assert!(json.contains("\"inner_size\":[1280.0,860.0]"));
        let back: WindowState = serde_json::from_str(&json).unwrap();
        assert_eq!(back, moved);

        // Sidecars written before the window field existed must keep parsing.
        let old = r#"{"settings":{"base_url":"https://api.openai.com/v1","api_key":"","model":"gpt-4o-mini","profile_name":"我","agent_name":"Shawn"},"messages":[],"tasks":[],"memories":[],"profile_about":"","diary":[]}"#;
        let data: Data = serde_json::from_str(old).unwrap();
        assert_eq!(data.window, WindowState::default());
    }

    #[test]
    fn draft_roundtrips_through_json_and_defaults_when_absent() {
        // A sidecar written while a draft is pending keeps it across restarts,
        // including the embedded newline (TASK-11 多行草稿).
        let mut pending = Data::default();
        pending.draft = "第一行\n第二行".to_string();
        let json = serde_json::to_string(&pending).unwrap();
        assert!(json.contains("\"draft\":\"第一行\\n第二行\""));
        let back: Data = serde_json::from_str(&json).unwrap();
        assert_eq!(back.draft, "第一行\n第二行");

        // An empty draft (initial or cleared after send) is omitted from the file.
        let clean = Data::default();
        let json_clean = serde_json::to_string(&clean).unwrap();
        assert!(!json_clean.contains("\"draft\""));

        // Sidecars written before TASK-11 carry no draft field: serde default
        // yields "", the app must not panic and the draft is empty on launch.
        let old = r#"{"settings":{"base_url":"https://api.openai.com/v1","api_key":"","model":"gpt-4o-mini","profile_name":"我","agent_name":"Shawn"},"messages":[],"tasks":[],"memories":[],"profile_about":"","diary":[]}"#;
        let data: Data = serde_json::from_str(old).unwrap();
        assert_eq!(data.draft, "");
    }

    #[test]
    fn old_sidecar_messages_without_b1_fields_still_parse() {
        // A sidecar written before B-1 has messages with only from/text: the new
        // like/attachment/image fields must default instead of failing to parse.
        let old = r#"{"from":"User","text":"你好"}"#;
        let m: Message = serde_json::from_str(old).unwrap();
        assert_eq!(m.like, 0);
        assert!(m.attachment.is_none());
        assert!(m.image.is_none());

        // And a round-trip of a B-1 message keeps the new fields.
        let m2 = Message {
            from: Sender::User,
            text: "带附件".into(),
            like: 2,
            attachment: Some(Attachment {
                name: "笔记.txt".into(),
                size: 1024,
                path: r"C:\data\笔记.txt".into(),
            }),
            ..Default::default()
        };
        let json = serde_json::to_string(&m2).unwrap();
        let back: Message = serde_json::from_str(&json).unwrap();
        assert_eq!(back.like, 2);
        assert_eq!(back.attachment.unwrap().name, "笔记.txt");
    }

    #[test]
    fn like_state_is_three_values_max() {
        // like is a local 3-state bitfield (0/1/2); anything else is invalid and
        // must be clamped to 0 (no opinion) for rendering.
        assert_eq!(clamp_like(0), 0);
        assert_eq!(clamp_like(1), 1);
        assert_eq!(clamp_like(2), 2);
        assert_eq!(clamp_like(3), 0);
        assert_eq!(clamp_like(255), 0);
    }
}

/// B-1: 赞/踩状态位合法值域为 0..=2，越界一律按"无标记"处理（数据来自旧
/// sidecar 或手改 JSON 时不会把非法值画进 UI）。
#[allow(dead_code)]
pub fn clamp_like(v: u8) -> u8 {
    if v <= 2 {
        v
    } else {
        0
    }
}
