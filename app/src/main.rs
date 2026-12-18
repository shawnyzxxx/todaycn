// Private rebuild of the "Today" desktop companion.
// Visual language: 温润蓝 (warm blue gradient, semi-transparent bubbles, token-driven design).
//
// Release builds hide the console window: double-clicking the exe must not open a
// black terminal. Debug keeps it so panics and readback stay visible.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod api;
mod offscreen;
mod platform;
mod sessions;
mod store;
mod theme;

use api::StreamChunk;
use eframe::egui;
use egui::{Color32, FontFamily, FontId, RichText, Rounding, Stroke, TextStyle, Vec2};
use std::collections::HashMap;
use std::sync::Arc;
use store::{Attachment, Data, ImageData, Message, Sender};
use theme as T;
use tray_icon::{TrayIconBuilder, TrayIcon, TrayIconEvent, Icon as TrayIconIcon};
use tray_icon::menu::{Menu, MenuItem, MenuEvent};

/// 系统托盘图标（主线程持有，thread_local 避免 Send 约束）
use std::cell::RefCell;
thread_local! {
    static TRAY: RefCell<Option<TrayIcon>> = const { RefCell::new(None) };
}
/// 托盘菜单项 ID
const MI_SHOW: &str = "show";
const MI_QUIT: &str = "quit";

// Single-instance guard — our own addition. FUN_140004210, credited by an earlier draft, is
// the updater lock (CreateFileW on ".today-update.lock"), not a mutex; the original has no
// mutex-based single-instance code at all. Here: CreateMutexW + FindWindowW.
#[link(name = "kernel32")]
extern "system" {
    fn CreateMutexW(attrs: *mut u8, owner: i32, name: *const u16) -> isize;
    fn GetLastError() -> u32;
    fn FindWindowW(class: *const u16, name: *const u16) -> isize;
    fn GetLocalTime(out: *mut SYSTEMTIME);
}

/// The layout Win32 uses for GetLocalTime; the field order and widths matter.
#[repr(C)]
#[derive(Default, Clone, Copy)]
struct SYSTEMTIME {
    w_year: u16,
    w_month: u16,
    w_day_of_week: u16,
    w_day: u16,
    w_hour: u16,
    w_minute: u16,
    w_second: u16,
    w_milliseconds: u16,
}

// These two live in user32, not kernel32.
#[link(name = "user32")]
extern "system" {
    fn ShowWindow(hwnd: isize, cmd: i32) -> i32;
    fn SetForegroundWindow(hwnd: isize) -> i32;
}

mod layout;
use layout as L;

const ERROR_ALREADY_EXISTS: u32 = 183;
const SW_RESTORE: i32 = 9;

// ── 配色与布局全部走 theme.rs token 表 ──
// 裸色值、魔法数字一律删除，统一引用 T::<TOKEN>。
#[derive(Clone, Copy, PartialEq, Eq)]
enum Pending {
    Idle,
    Streaming,
}

/// 气泡操作：复制直接执行（Copy 不进此枚举）；其余动作收集后统一处理。
#[derive(Clone, Copy)]
enum BubbleOp {
    Resend,
    Delete,
    Reply(usize),
}

struct App {
    data: Data,
    draft: String,
    pending: Pending,
    /// 流式响应接收端：API 线程发送，主线程 poll 消费。
    stream_rx: Option<std::sync::mpsc::Receiver<StreamChunk>>,
    // 切换会话或追加附件时，流式回复仍写入原来的占位消息。
    stream_target: Option<(String, usize)>,
    stream_started: Option<std::time::Instant>,
    show_settings: bool,
    prefs: store::Settings,
    clear_session: Option<String>,
    probe: Option<(bool, std::sync::mpsc::Receiver<Result<Vec<String>,String>>)>,
    settings_tab: u8,
    session_store: sessions::SessionStore,
    rename_session: Option<(String, String)>,
    shot: Option<String>,
    shot_frames: u32,
    shot_asked: u32,
    shot_start: std::time::Instant,
    launch_id: String,
    update_ticks: u32,
    img_cache: HashMap<String, egui::TextureHandle>,
    attach_seq: u64,
    confirm_delete: Option<(usize, f64)>,
    /// 设置页：模型列表
    model_list: Vec<String>,
    model_list_loading: bool,
    model_list_error: Option<String>,
    /// 设置页：连接测试结果 (is_ok, message)
    test_conn: Option<(bool, String)>,
    /// 消息搜索
    search_query: String,
    /// 消息搜索栏是否展开
    show_search: bool,
    /// 滚动回底：上一条已知消息数
    rail_last_msg_count: usize,
    /// 滚动回底：本帧需执行回底
    rail_scroll_to_bottom: bool,
    /// 托盘是否已初始化
    tray_ready: bool,
    /// 左侧会话栏是否折叠
    sidebar_collapsed: bool,
    /// Artifact 面板是否展开
    artifact_open: bool,
    /// 快捷键面板是否打开
    onboarding: bool,
    dashboard: bool,
    hotkeys_open: bool,
    /// 设置页搜索
    settings_search: String,
    /// 会话搜索
    session_search: String,
}

impl App {
    /// TASK-11（ADR-0017）：构造从 `&eframe::CreationContext` 解耦为 `&egui::Context`，
    /// 使 offscreen 离屏渲染（无 eframe）与正常 eframe 交互共用同一套字体/样式初始化。
    fn new(ctx: &egui::Context) -> Self {
        let mut fonts = egui::FontDefinitions::default();
        if let Some(path) = cjk_font() {
            if let Ok(bytes) = std::fs::read(&path) {
                fonts
                    .font_data
                    .insert("cjk".to_owned(), egui::FontData::from_owned(bytes));
                for family in [FontFamily::Proportional, FontFamily::Monospace] {
                    fonts
                        .families
                        .entry(family)
                        .or_default()
                        .insert(0, "cjk".to_owned());
                }
            }
        }
        ctx.set_fonts(fonts);
        let mut style = (*ctx.style()).clone();
        style
            .text_styles
            .insert(TextStyle::Body, FontId::new(13.0, FontFamily::Proportional));
        style.text_styles.insert(
            TextStyle::Button,
            FontId::new(13.0, FontFamily::Proportional),
        );
        style.text_styles.insert(
            TextStyle::Heading,
            FontId::new(15.0, FontFamily::Proportional),
        );
        style.spacing.item_spacing = Vec2::new(6.0, 6.0);
        style.visuals = T::visuals();
        ctx.set_style(style);

        // TASK-11（2026-12-17）：启动时取回上次持久化的草稿（sidecar data.draft，
        // 旧 sidecar 无该字段则 serde default 给空串），重开应用即恢复输入内容。
        // 用 clone 而非 take：make_app 紧随其后的启动 save() 会把空 draft 用
        // skip_serializing_if 省略掉，导致 sidecar 的 draft 字段被静默抹除——
        // 用户重开后未打字即退出，草稿在第二次重开就丢了。clone 保留原值，
        // 启动 save() 依旧把草稿写回 sidecar，符合「未发送不清空」语义。
        let data = Data::load();
        let draft = data.draft.clone();
        let onboarding = data.settings.api_key.trim().is_empty();
        let prefs = if onboarding { data.settings.clone() } else { store::Settings::default() };
        let session_store = sessions::SessionStore::load_or_seed(&data.messages);

        Self {
            data,
            draft,
            pending: Pending::Idle,
            stream_rx: None,
            stream_target: None,
            stream_started: None,
            show_settings: false,
            prefs,
            onboarding,
            clear_session: None,
            probe: None,
            settings_tab: 0,
            session_store,
            rename_session: None,
            shot: None,
            shot_frames: 0,
            shot_asked: 0,
            shot_start: std::time::Instant::now(),
            launch_id: String::new(),
            update_ticks: 0,
            img_cache: HashMap::new(),
            attach_seq: 0,
            confirm_delete: None,
            model_list: Vec::new(),
            model_list_loading: false,
            model_list_error: None,
            test_conn: None,
            search_query: String::new(),
            show_search: false,
            rail_last_msg_count: 0,
            rail_scroll_to_bottom: false,
            tray_ready: false,
            sidebar_collapsed: false,
            artifact_open: false,
            dashboard: false,
            hotkeys_open: false,
            settings_search: String::new(),
            session_search: String::new(),
        }
    }

    /// B-1 附件·图片粘贴：读剪贴板位图 DIB → RGBA → PNG 落盘
    /// `%LOCALAPPDATA%\Today\attachments\`，作为一条 user 图片消息插入会话。
    /// 尺寸上限 16MP 像素（约 4000×4000），超出放弃（防内存爆炸）。
    fn paste_clipboard_image(&mut self) {
        const MAX_PX: u64 = 16_000_000;
        let (png_bytes, w, h) = match platform::clipboard_bitmap_to_png(MAX_PX) {
            Ok(v) => v,
            Err(_) => return,
        };
        self.attach_seq += 1;
        let dir = store::config_dir().join("attachments");
        let _ = std::fs::create_dir_all(&dir);
        let path = dir.join(format!("paste-{}-{}.png", self.launch_id, self.attach_seq));
        let path_str = path.to_string_lossy().to_string();
        if std::fs::write(&path, &png_bytes).is_err() {
            return;
        }
        self.data.messages.push(Message {
            timestamp: wall_secs() as u64,
            from: Sender::User,
            text: String::new(), // 图片单独成条，正文留空
            image: Some(ImageData {
                path: path_str,
                w,
                h,
            }),
            ..Default::default()
        });
        self.data.save();
    }

    /// B-1 图片纹理缓存幂等加载：遍历消息，把未缓存的 image.path 解码为
    /// TextureHandle。解码失败（文件被删）只跳过，不让 UI 崩。
    fn load_img_cache(&mut self, ctx: &egui::Context) {
        let mut todo: Vec<String> = Vec::new();
        for m in &self.data.messages {
            if let Some(im) = &m.image {
                if !self.img_cache.contains_key(&im.path) {
                    todo.push(im.path.clone());
                }
            }
        }
        for path in todo {
            if let Some(tex) = load_png_texture(ctx, &path) {
                self.img_cache.insert(path, tex);
            }
        }
    }

    /// B-1 附件·文件选择：打开系统文件对话框，把选中的本地文件作为一条
    /// user 消息插入会话（仅记录文件名+大小，「本地引用」不上传）。
    fn pick_attachment(&mut self) {
        if let Some((path, name, size)) = platform::pick_file_dialog() {
            self.data.messages.push(Message {
                timestamp: wall_secs() as u64,
                from: Sender::User,
                text: format!("（附件）{name}"),
                attachment: Some(Attachment { name, size, path }),
                ..Default::default()
            });
            self.data.save();
        }
    }

    fn send(&mut self) {
        if self.pending != Pending::Idle { return; }
        let text = self.draft.trim().to_string();
        if text.is_empty() {
            return;
        }
        self.draft.clear();
        // TASK-11：发送即清空持久化草稿（经 send_text 内的 save() 一起落盘成缺省/空串），
        // 不等 30 帧同步，避免同步窗口内退出留下过期草稿。
        self.data.draft.clear();
        self.send_text(text);
    }

    /// 把给定文本作为「用户消息」走既有发送链路。B-1 气泡重发复用此入口：
    /// 原消息内容被复制一份作为新的用户消息发出（不删原条）。
    fn send_text(&mut self, text: String) {
        if !matches!(self.pending, Pending::Idle) {
            return;
        }
        self.data.messages.push(Message {
            timestamp: wall_secs() as u64,
            from: Sender::User,
            text,
            ..Default::default()
        });
        self.data.save();
        let enabled: Vec<_> = self
            .data
            .tasks
            .iter()
            .filter(|t| t.enabled)
            .map(|t| t.title.clone())
            .collect();
        let settings = self.data.settings.clone();
        let about = self.data.profile_about.clone();
        let mut history = self.data.messages.clone();
        if !enabled.is_empty() {
            let brief = enabled.join("；");
            history.insert(
                0,
                Message {
                    timestamp: wall_secs() as u64,
                    from: Sender::User,
                    text: format!("（正在为我做的定时任务：{brief}）"),
                    ..Default::default()
                },
            );
        }
        // 预创建 Agent 空消息，流式文本将追加到它上面
        self.data.messages.push(Message {
            timestamp: wall_secs() as u64,
            from: Sender::Agent,
            text: String::new(),
            ..Default::default()
        });
        self.stream_target = Some((self.session_store.active_id.clone(), self.data.messages.len() - 1));
        self.stream_started = None;
        self.pending = Pending::Streaming;
        let (tx, rx) = std::sync::mpsc::channel();
        self.stream_rx = Some(rx);
        std::thread::spawn(move || {
            api::ask_stream(&settings, &history, &about, tx);
        });
    }

    fn poll(&mut self) {
        let rx = match self.stream_rx.as_ref() {
            Some(rx) => rx,
            None => return,
        };
        let Some((session, index)) = &self.stream_target else { return };
        let mut target = if *session == self.session_store.active_id {
            self.data.messages.get_mut(*index)
        } else {
            self.session_store.sessions.iter_mut().find(|s| s.id == *session)
                .and_then(|s| s.messages.get_mut(*index))
        }.filter(|m| m.from == Sender::Agent);
        loop {
            match rx.try_recv() {
                Ok(StreamChunk::Text(chunk)) => {
                    if let Some(m) = target.as_mut() {
                        if !chunk.is_empty() && m.text.is_empty() {
                            self.stream_started = Some(std::time::Instant::now());
                        }
                        m.text.push_str(&chunk);
                    }
                }
                Ok(StreamChunk::Done) => break,
                Ok(StreamChunk::Error(e)) => {
                    if let Some(m) = target.as_mut() {
                        m.text = format!("❌ {e}");
                        m.error = true;
                    }
                    break;
                }
                Err(std::sync::mpsc::TryRecvError::Empty) => return,
                Err(std::sync::mpsc::TryRecvError::Disconnected) => {
                    if let Some(m) = target.as_mut() {
                        m.text.push_str("\n连接中断，请重试。");
                        m.error = true;
                    }
                    break;
                }
            }
        }
        self.stream_rx = None;
        self.pending = Pending::Idle;
        self.session_store.sync_now(&self.data.messages);
        self.data.save();
    }

    fn active_reply(&self) -> Option<usize> {
        self.stream_target.as_ref().and_then(|(id, idx)| {
            (id == &self.session_store.active_id).then_some(*idx)
        })
    }

    fn cancel_reply(&mut self) {
        self.stream_target = None;
        self.stream_started = None;
        self.stream_rx = None;
        self.pending = Pending::Idle;
    }

    /// Scheduler tick, called from `update` every 30 frames. `update_ticks` counts frames,
    /// not seconds, so the real cadence follows the frame rate: while the window sits idle
    /// `request_repaint_after(1s)` means roughly one check every 30 s, and while the user
    /// moves the mouse or types egui repaints at 60 fps and a check lands about every half
    /// second. Worst case is therefore one check every 30 s when idle, so a task can land up
    /// to 30 s late; interacting can only make it earlier.
    ///
    /// A task fires once its clock time has passed today and it has not fired today yet.
    /// `last_fired` stores the date, not a flag, so it survives a restart and the same task
    /// fires again tomorrow. A task whose time passed while the app was closed fires at the
    /// next tick after launch.
    ///
    /// This is our own design; the original has no matching code. No task-firing routine was
    /// located in TodayCN.exe at all — FUN_140003950, which an earlier draft of this file
    /// credited with the schedule, is update-result validation and recovery (.today-latest
    /// GUID, [update] id/result/build, .today.recovered, .today.shown). Since there is no
    /// original behaviour to match, "fires when passed, once per day" is chosen on its own
    /// merits: a bounded window would silently drop any task whose window elapsed with the
    /// machine off or the app closed, and lateness is the only visible cost.
    fn tick_schedule(&mut self) {
        let (y, m, d, secs) = now_local();
        let today = date_key(y, m, d);
        let hm = now_hm((y, m, d, secs));
        for i in 0..self.data.tasks.len() {
            let (enabled, schedule, title, detail, done_today) = {
                let t = &self.data.tasks[i];
                (
                    t.enabled,
                    t.schedule.clone(),
                    t.title.clone(),
                    t.detail.clone(),
                    t.last_fired.as_deref() == Some(today.as_str()),
                )
            };
            if !enabled || done_today {
                continue;
            }
            let Some(start) = schedule_window(&schedule) else {
                continue;
            };
            if secs < start {
                continue;
            }
            self.data.tasks[i].last_fired = Some(today.clone());
            self.data.messages.push(Message {
                timestamp: wall_secs() as u64,
                from: Sender::Agent,
                text: format!("（{hm} 到点了：{title} —— {detail}）"),
                ..Default::default()
            });
            self.data.save();
        }
    }

    /// egui has no window-close hook, so the last-known geometry is folded into
    /// `Data` on the same 30-frame cadence as `tick_schedule`; `Data::save` then
    /// lands it in the `launch-<id>.json` sidecar, and the next launch restores
    /// it from there. Both rects are in points (monitor space, UI-point scale),
    /// the exact unit `ViewportBuilder` speaks, so no DPI conversion is needed:
    /// `inner_rect.size()` feeds `with_inner_size` and `outer_rect.min` feeds
    /// `with_position` (the outer-frame position Windows restores). The first
    /// frame often has no rect yet (`None`), which simply skips the write.
    fn sync_window(&mut self, ctx: &egui::Context) {
        let info = ctx.input(|i| i.viewport().clone());
        match (info.inner_rect, info.outer_rect) {
            (Some(inner), Some(outer)) => {
                let s = inner.size();
                self.data.window.inner_size = [s.x, s.y];
                self.data.window.outer_pos = Some([outer.min.x, outer.min.y]);
            }
            _ => return, // not laid out yet this frame; try again in 30 frames
        }
        self.data.save();
    }

    fn chat_landing(&mut self, ui: &mut egui::Ui) {
        let key = egui::Id::new(("category", &self.session_store.active_id));
        let mut selected = ui.ctx().data_mut(|d| d.get_temp::<usize>(key));
        let topics = [
            [("撰写商务邮件", "为指定收件人写一封简明得体的邮件"), ("润色文字", "改善这段文字的语气、逻辑与表达"), ("起草项目提案", "列出项目目标、时间表和交付物"), ("总结文档", "提炼文档中的要点和行动项")],
            [("定位错误", "分析报错并给出最小修复方案"), ("解释代码", "逐步解释代码的执行流程"), ("补充测试", "为以下函数设计边界测试"), ("优化性能", "找出性能瓶颈并给出验证方法")],
            [("概念入门", "用直观的例子解释一个概念"), ("比较方案", "按成本、风险和收益对比方案"), ("研究提纲", "列出研究问题和资料来源"), ("梳理证据", "区分给定材料中的事实与推测")],
            [("故事开头", "写一个有悬念的故事开头"), ("头脑风暴", "提出五个不同方向的创意"), ("设计角色", "构思角色的动机与成长经历"), ("旅行灵感", "设计一个轻松的周末行程")],
        ];
        let top = ((ui.available_height() - Self::composer_height(ui) - 160.0) * 0.36).max(6.0);
        egui::ScrollArea::vertical().id_source("landing").auto_shrink([false,false]).show(ui, |ui| {
            ui.add_space(top);
            let name = self.data.settings.profile_name.trim();
            ui.label(RichText::new(if name.is_empty() { "你好".to_owned() } else { format!("你好，{}",name) }).size(18.0).color(T::TEXT_SECONDARY));
            ui.label(RichText::new("今天从哪里开始？").size(if ui.available_width()<360.0 {23.0} else {32.0}).strong().color(T::INK));
            ui.add_space(12.0);
            self.composer(ui);
            ui.add_space(10.0);
            let w = ((ui.available_width()-18.0)/4.0).clamp(50.0,106.0);
            ui.horizontal_wrapped(|ui| {
                for (n,label) in ["写作","编程","研究","创意"].iter().enumerate() {
                    let active = selected == Some(n);
                    if ui.add_sized([w,32.0],egui::Button::new(*label).fill(if active {T::ACCENT_LIGHT} else {T::CARD}).stroke(Stroke::new(1.0_f32,if active {T::ACCENT} else {T::BORDER})).rounding(16.0)).clicked() {
                        selected = (!active).then_some(n);
                        ui.ctx().data_mut(|d| if active {d.remove::<usize>(key)} else {d.insert_temp(key,n)});
                    }
                }
            });
            if let Some(n) = selected {
                ui.add_space(6.0);
                let cols = if ui.available_width()>470.0 {2} else {1};
                for row in topics[n].chunks(cols) {
                    ui.columns(cols, |uis| for (ui,(title,desc)) in uis.iter_mut().zip(row) {
                        let (rect,r) = ui.allocate_exact_size(egui::vec2(ui.available_width(),68.0), egui::Sense::click());
                        ui.painter().rect(rect, T::RADIUS_MD, if r.hovered(){T::ACCENT_LIGHT}else{T::CARD}, Stroke::new(1.0_f32,T::BORDER));
                        let mut body=ui.child_ui(rect.shrink(10.0),egui::Layout::top_down(egui::Align::Min),None);
                        body.add(egui::Label::new(RichText::new(*title).strong()).truncate().selectable(false));
                        body.add(egui::Label::new(RichText::new(*desc).size(12.0).color(T::TEXT_SECONDARY)).truncate().selectable(false));
                        if r.clicked() {
                            self.draft.push_str(&format!("请帮我{}：",desc));
                            ui.memory_mut(|m|m.request_focus(egui::Id::new("composer_draft")));
                        }
                    });
                }
            }
        });
    }

    fn chat_messages(&mut self, ui: &mut egui::Ui) {
        // 消息搜索栏（带动画）
        let search_active = self.show_search || !self.search_query.is_empty();
        let search_anim = ui.ctx().animate_bool_with_time(
            egui::Id::new("search_bar"),
            search_active,
            0.25,
        );
        if search_anim > 0.01 {
            let alpha = |c: Color32| -> Color32 {
                Color32::from_rgba_premultiplied(
                    (c.r() as f32 * search_anim) as u8,
                    (c.g() as f32 * search_anim) as u8,
                    (c.b() as f32 * search_anim) as u8,
                    (c.a() as f32 * search_anim) as u8,
                )
            };
            ui.horizontal(|ui| {
                ui.add_space(8.0);
                let mut q = self.search_query.clone();
                let resp = ui.add(
                    egui::TextEdit::singleline(&mut q)
                        .hint_text("搜索消息…")
                        .desired_width(ui.available_width() - 28.0),
                );
                if self.show_search && ui.ctx().data_mut(|d| d.remove_temp::<bool>(egui::Id::new("focus_find"))).unwrap_or(false) {
                    resp.request_focus();
                }
                if resp.changed() && self.show_search {
                    self.search_query = q;
                }
                if ui.button("✕").clicked() {
                    self.search_query.clear();
                    self.show_search = false;
                }
            });
            ui.add_space(4.0);
            // 匹配计数
            if !self.search_query.is_empty() {
                let q_lower = self.search_query.to_lowercase();
                let hits = self.data.messages.iter()
                    .filter(|m| m.text.to_lowercase().contains(&q_lower))
                    .count();
                ui.label(
                    RichText::new(format!("{} 条匹配", hits))
                        .size(11.0)
                        .color(alpha(T::TEXT_SECONDARY)),
                );
                ui.add_space(2.0);
            }
        }

        // ── AI Chat Landing：零状态入口 ──
        if self.data.messages.is_empty() && self.search_query.is_empty() {
            self.chat_landing(ui);
            return;
        }

        let scroll = egui::ScrollArea::vertical()
            .id_source(("rail_scroll", &self.session_store.active_id, self.show_search))
            .stick_to_bottom(!self.show_search)
            .auto_shrink([false, false])
            .show(ui, |ui| {
                ui.add_space(10.0);
                ui.vertical(|ui| {
                    ui.set_width(ui.available_width());
                    // B-1：气泡操作收集（复制/删除/重发/赞踩），循环后再统一落到 data，
                    // 避免在遍历 self.data.messages 的同时改它。
                    let mut ops: Vec<(usize, BubbleOp)> = Vec::new();
                    let now = wall_secs();
                    let q_lower = self.search_query.to_lowercase();
                    for i in 0..self.data.messages.len() {
                        let from = self.data.messages[i].from;
                        let text = self.data.messages[i].text.clone();
                        let ts = self.data.messages[i].timestamp;
                        let err = self.data.messages[i].error;
                        let active = self.active_reply() == Some(i);
                        if active && self.pending == Pending::Streaming && text.is_empty() {continue;}
                        let fade = if active && !err {
                            self.stream_started.map_or(1.0, |t|(t.elapsed().as_secs_f32()/0.24).min(1.0))
                        } else {1.0};
                        if fade<1.0 {ui.ctx().request_repaint();}
                        // 消息搜索过滤
                        if !q_lower.is_empty() && !text.to_lowercase().contains(&q_lower) {
                            continue;
                        }
                        let att = self.data.messages[i].attachment.clone();
                        let img = self.data.messages[i].image.clone();
                        let tex = img
                            .as_ref()
                            .and_then(|im| self.img_cache.get(&im.path))
                            .cloned();
                        let confirm = self
                            .confirm_delete
                            .map(|(ci, t)| ci == i && now - t < 3.0)
                            .unwrap_or(false);
                        ui.vertical(|ui| {
                            ui.set_opacity(fade);
                            if from == Sender::User {
                                ui.with_layout(
                                    egui::Layout::right_to_left(egui::Align::TOP),
                                    |ui| {
                                        bubble_row(
                                            ui,
                                            &text,
                                            ts,
                                            err,
                                            true,
                                            tex.as_ref(),
                                            att.as_ref(),
                                            confirm,
                                            i,
                                            &mut ops,
                                        );
                                    },
                                );
                            } else {
                                bubble_row(
                                    ui,
                                    &text,
                                    ts,
                                    err,
                                    false,
                                    tex.as_ref(),
                                    att.as_ref(),
                                    confirm,
                                    i,
                                    &mut ops,
                                );
                            }
                            ui.add_space(L::RAIL_MSG_GAP);
                        });
                    }
                    // 统一结算气泡操作（删除要防误删：第一次点进入确认态，3 秒内再点才删）。
                    for (i, op) in ops {
                        match op {
                            BubbleOp::Resend => {
                                if i < self.data.messages.len() {
                                    let t = self.data.messages[i].text.clone();
                                    self.send_text(t);
                                }
                            }
                            BubbleOp::Delete => match self.confirm_delete {
                                Some((ci, t)) if ci == i && now - t < 3.0 => {
                                    if i < self.data.messages.len() {
                                        if let Some(target) = self.active_reply() {
                                            if i == target { self.cancel_reply(); }
                                            else if i < target {
                                                if let Some((_, idx)) = &mut self.stream_target { *idx -= 1; }
                                            }
                                        }
                                        self.data.messages.remove(i);
                                        self.session_store.sync_now(&self.data.messages);
                                        self.data.save();
                                    }
                                    self.confirm_delete = None;
                                }
                                _ => {
                                    self.confirm_delete = Some((i, now));
                                }
                            },
                            BubbleOp::Reply(ri) => {
                                if ri < self.data.messages.len() {
                                    let quoted = &self.data.messages[ri].text;
                                    // 截取前 60 字作为引用预览
                                    let preview: String = quoted
                                        .chars()
                                        .take(60)
                                        .chain(if quoted.chars().count() > 60 { Some('…') } else { None })
                                        .collect();
                                    self.draft.insert_str(0,&format!("> 「{preview}」\n\n"));
                                    ui.memory_mut(|m|m.request_focus(egui::Id::new("composer_draft")));
                                }
                            },
                        }
                    }
                    if self.pending == Pending::Streaming && self.active_reply().is_some() && self.stream_started.is_none() && q_lower.is_empty() {
                        let t = ui.ctx().input(|i| i.time) as f64;
                        let phase = ((t % 1.5) / 0.5) as usize % 3;
                        let dots = match phase {
                            0 => "● ○ ○",
                            1 => "○ ● ○",
                            _ => "○ ○ ●",
                        };
                        ui.label(
                            RichText::new(format!("{dots}  正在想…"))
                                .color(T::TEXT_SECONDARY)
                                .size(12.0),
                        );
                    }
                });
                ui.add_space(6.0);
            });
        // 回底滚动指令
        if self.rail_scroll_to_bottom {
            self.rail_scroll_to_bottom = false;
            ui.ctx().request_repaint();
            let mut st = scroll.state;
            st.offset.y = scroll.content_size.y;
            st.store(ui.ctx(), scroll.id);
        }

        // 检测是否显示回底浮动按钮
        let inner_rect = scroll.inner_rect;
        let visible_h = inner_rect.height();
        let offset_y = scroll.state.offset.y;
        let content_h = scroll.content_size.y;
        let away_from_bottom = content_h > visible_h && offset_y + visible_h + 50.0 < content_h;

        let msg_count = self.data.messages.len();
        let has_new = msg_count > self.rail_last_msg_count;
        self.rail_last_msg_count = msg_count;
        // 新消息来了且用户本来就停在底部，自动回底
        if has_new && !away_from_bottom {
            let mut st = scroll.state;
            st.offset.y = scroll.content_size.y;
            st.store(ui.ctx(), scroll.id);
        }

        // 浮动回底按钮（弹簧动效）
        let raw = ui.ctx().animate_bool_with_time(
            egui::Id::new("rail_back_bottom"),
            away_from_bottom,
            0.45,
        );
        let spring = if raw < 0.01 { 0.0 } else {
            let t = raw;
            // 临界阻尼弹簧近似 → 轻微 overshoot 后收敛
            1.0 - (-7.0 * t).exp() * (1.0 + 7.0 * t + 18.0 * t * t)
        };
        if spring > 0.01 {
            let scale = 0.5 + 0.5 * spring;
            let alpha = spring;
            let size = 36.0 * scale;
            let btn_rect = egui::Rect::from_min_size(
                egui::pos2(inner_rect.right() - size - 8.0, inner_rect.bottom() - size - 8.0),
                egui::vec2(size, size),
            );
            let bg = T::ACCENT;
            let bg = Color32::from_rgba_premultiplied(
                (bg.r() as f32 * alpha) as u8,
                (bg.g() as f32 * alpha) as u8,
                (bg.b() as f32 * alpha) as u8,
                (bg.a() as f32 * alpha) as u8,
            );
            let fg = Color32::from_rgba_premultiplied(255, 255, 255, (255.0 * alpha) as u8);
            let resp = ui.put(
                btn_rect,
                egui::Button::new(RichText::new("↓").size(18.0 * scale).color(fg))
                    .fill(bg)
                    .rounding(egui::Rounding::same(18.0 * scale))
                    .min_size(egui::vec2(size, size)),
            );
            if resp.clicked() {
                self.rail_scroll_to_bottom = true;
            }
        }
    }

    fn composer_height(ui: &egui::Ui) -> f32 {
        if ui.ctx().screen_rect().height() < 540.0 { L::COMPOSER_COMPACT_H } else { L::COMPOSER_H }
    }

    fn composer(&mut self, ui: &mut egui::Ui) {
        let id = egui::Id::new("composer_draft");
        let focused = ui.memory(|m| m.has_focus(id));
        let entered = focused && !self.show_settings && !self.hotkeys_open && ui.input_mut(|i| {
            i.modifiers.is_none() && i.consume_key(egui::Modifiers::NONE, egui::Key::Enter)
        });
        let size = egui::vec2(ui.available_width(), Self::composer_height(ui));
        let (card, _) = ui.allocate_exact_size(size, egui::Sense::hover());
        let radius = Rounding::same(T::RADIUS_LG);
        ui.painter().rect_filled(card.translate(egui::vec2(0.0, 3.0)), radius, T::SHADOW_CARD);
        ui.painter().rect(card, radius, T::INPUT, Stroke::new(1.0_f32, if focused { T::ACCENT } else { T::BORDER }));
        let inner = card.shrink2(egui::vec2(12.0, 10.0));
        let mut field = inner.shrink2(egui::vec2(3.0, 0.0));
        field.max.y -= 40.0;
        let mut editor = ui.child_ui(field, egui::Layout::top_down(egui::Align::Min), None);
        let hint = format!("和 {} 说点什么…", self.data.settings.agent_name);
        let response = egui::ScrollArea::vertical().id_source("draft_scroll").auto_shrink([false, false])
            .show(&mut editor, |ui| {
                ui.add(egui::TextEdit::multiline(&mut self.draft).id(id).hint_text(hint)
                    .font(egui::FontId::proportional(15.0)).frame(false).margin(Vec2::ZERO)
                    .desired_width(ui.available_width()).min_size(field.size()).desired_rows(1))
            }).inner;
        let bar = egui::Rect::from_min_max(egui::pos2(inner.left(), inner.bottom() - 34.0), inner.max);
        let mut tools = ui.child_ui(bar, egui::Layout::left_to_right(egui::Align::Center), None);
        let ui = &mut tools;
        let compact = bar.width() < 280.0;
        ui.spacing_mut().item_spacing.x = if compact { 3.0 } else { 8.0 };
        let attach = egui::Button::new(if compact { "＋" } else { "＋ 附件" }).frame(false);
        if ui.add(attach).on_hover_text("添加本地附件").clicked() && self.shot.is_none() {
            self.pick_attachment();
        }
        if ui.button("灵感").clicked() {
            self.draft = inspiration();
            response.request_focus();
        }
        let current = self.current_tier();
        egui::ComboBox::from_id_source("composer_tier").width(72.0)
            .selected_text(self.tier_label(current)).show_ui(ui, |ui| {
                for t in 0..3 {
                    if ui.selectable_label(current == t, self.tier_label(t)).clicked() {
                        self.switch_tier(t as u8);
                    }
                }
            });
        let ready = self.pending == Pending::Idle && !self.draft.trim().is_empty();
        let rect = egui::Rect::from_min_size(bar.right_top() - egui::vec2(34.0, 0.0), Vec2::splat(34.0));
        let fill = if !ready { T::TEXT_TERTIARY } else if ui.rect_contains_pointer(rect) { T::ACCENT_HOVER } else { T::ACCENT };
        let send = ui.put(rect, egui::Button::new(RichText::new("↑").size(19.0).color(Color32::WHITE))
            .fill(fill).rounding(Rounding::same(17.0)));
        let hint = if self.pending == Pending::Streaming { "正在生成回复，草稿将保留" } else { "Enter 发送，Shift+Enter 换行" };
        if (send.on_hover_text(hint).clicked() || entered) && ready {
            self.send();
            response.request_focus();
        }
    }

    fn dashboard_ui(&mut self, ui: &mut egui::Ui) {
        let area = ui.available_rect_before_wrap().shrink2(egui::vec2(16.0, 12.0));
        let bounds = egui::Rect::from_center_size(area.center(), egui::vec2(area.width().min(L::CHAT_MAX_W), area.height()));
        let mut panel = ui.child_ui(bounds, egui::Layout::top_down(egui::Align::Min), None);
        panel.horizontal_wrapped(|ui| {
            if ui.button("返回对话").clicked() { self.dashboard = false; }
            if ui.button("设置").clicked() { self.begin_settings(); }
        });
        panel.add_space(12.0);
        let mut changed = false;
        egui::ScrollArea::vertical().id_source("dashboard").auto_shrink([false,false]).show(&mut panel, |ui| {
            ui.label(RichText::new("今日概览").size(26.0).strong().color(T::TEXT_PRIMARY));
            let enabled = self.data.tasks.iter().filter(|t| t.enabled).count();
            ui.label(RichText::new(format!("{}    ·    {} 个会话    ·    {} 项提醒已开启", chrono::Local::now().format("%m 月 %d 日"), self.session_store.sessions.len(), enabled)).color(T::TEXT_SECONDARY));
            ui.add_space(16.0);
            card(ui, |ui| {
                ui.heading("定时提醒");
                if self.data.tasks.is_empty() { ui.weak("暂无定时提醒"); }
                for (index, task) in self.data.tasks.iter_mut().enumerate() {
                    ui.push_id(index, |ui| {
                        ui.add_space(6.0);
                        ui.horizontal(|ui| {
                            ui.allocate_ui_with_layout(egui::vec2((ui.available_width()-62.0).max(40.0),31.0), egui::Layout::top_down(egui::Align::Min), |ui| {
                                ui.strong(&task.title);
                                ui.colored_label(T::ACCENT, &task.schedule);
                            });
                            changed |= switch(ui, &mut task.enabled).changed();
                        });
                        ui.label(RichText::new(&task.detail).color(T::TEXT_SECONDARY));
                    });
                }
            });
            ui.add_space(12.0);
            card(ui, |ui| {
                ui.heading("关于我");
                ui.label(&self.data.profile_about);
                ui.add_space(8.0);
                ui.heading("记忆");
                if self.data.memories.is_empty() { ui.weak("还没有保存的记忆"); }
                for memory in &self.data.memories {
                    ui.strong(&memory.title);
                    ui.label(&memory.body);
                    ui.weak(&memory.meta);
                }
            });
            ui.add_space(12.0);
            card(ui, |ui| {
                ui.heading("最近日记");
                if self.data.diary.is_empty() { ui.weak("还没有日记"); }
                for entry in self.data.diary.iter().rev().take(7) {
                    ui.colored_label(T::ACCENT, &entry.date);
                    ui.label(&entry.body);
                }
            });
            ui.add_space(12.0);
        });
        if changed { self.data.save(); }
    }

    fn chat_header(&mut self, ui: &mut egui::Ui) {
        ui.add_space(10.0);
        ui.horizontal(|ui| {
            ui.add_space(16.0);
            let title = self.session_store.active()
                .map(|s| s.title.clone())
                .unwrap_or_else(|| "新对话".into());
            ui.label(RichText::new(&title).size(15.0).strong());
            ui.add_space(8.0);
            let tier = self.tier_label(self.current_tier());
            let model_short = {
                let m = &self.data.settings.model;
                if m.len() > 25 { format!("{}…", m.chars().take(25).collect::<String>()) } else { m.clone() }
            };
            ui.label(RichText::new(format!("{tier} · {model_short}"))
                .size(11.0).color(T::TEXT_SECONDARY));
            ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                if ui.add(egui::Button::new(RichText::new("⚙").size(16.0).color(T::TEXT_SECONDARY)).frame(false)).clicked() {
                    self.begin_settings();
                }
            });
        });
        ui.add_space(6.0);
        ui.separator();
    }

    fn shortcuts(&mut self, ctx: &egui::Context) {
        use egui::Key;
        if self.onboarding || self.show_settings { return; }
        let key = ctx.input(|i| i.events.iter().find_map(|e| match e {
            egui::Event::Key { key, pressed: true, repeat: false, modifiers: m, .. }
                if !m.alt && !m.shift && ((m.ctrl || m.command) || *key == Key::Escape) => Some(*key),
            _ => None,
        }));
        let Some(key) = key else { return; };
        if key == Key::Slash || (self.hotkeys_open && key == Key::Escape) {
            self.hotkeys_open = !self.hotkeys_open;
            if self.hotkeys_open { ctx.memory_mut(|m| if let Some(id) = m.focused() { m.surrender_focus(id); }); }
            return;
        }
        if self.hotkeys_open || self.rename_session.is_some() { return; }
        match key {
            Key::N => self.open_session(None),
            _ if self.dashboard => return,
            Key::F if !self.data.messages.is_empty() => {
                self.show_search = !self.show_search;
                self.search_query.clear();
                if self.show_search { ctx.data_mut(|d| d.insert_temp(egui::Id::new("focus_find"), true)); }
                else { ctx.memory_mut(|m| m.request_focus(egui::Id::new("composer_draft"))); }
            }
            Key::Escape if self.show_search => {
                self.show_search = false;
                self.search_query.clear();
                ctx.memory_mut(|m| m.request_focus(egui::Id::new("composer_draft")));
            }
            Key::Num1 => self.switch_tier(0),
            Key::Num2 => self.switch_tier(1),
            Key::Num3 => self.switch_tier(2),
            _ => {}
        }
    }

    fn shortcuts_window(&mut self, ctx: &egui::Context) {
        if !self.hotkeys_open { return; }
        egui::Window::new("键盘快捷键").open(&mut self.hotkeys_open)
            .anchor(egui::Align2::CENTER_CENTER, Vec2::ZERO).collapsible(false).resizable(false)
            .show(ctx, |ui| {
                ui.set_width(334.0);
                egui::Grid::new("hotkey_grid").spacing([30.0, 12.0]).show(ui, |ui| {
                    for (keys, label) in [("Ctrl + N", "新建对话"), ("Ctrl + F", "搜索当前对话"),
                        ("Ctrl + 1 / 2 / 3", "快速 / 默认 / 强力"), ("Enter", "发送消息"),
                        ("Shift + Enter", "插入换行"), ("Ctrl + V", "粘贴文字或图片"),
                        ("Ctrl + /", "显示或隐藏快捷键"), ("Esc", "关闭弹窗或搜索")] {
                        ui.label(RichText::new(keys).monospace().color(T::ACCENT_HOVER));
                        ui.label(label);
                        ui.end_row();
                    }
                });
            });
    }

    fn begin_settings(&mut self) {
        self.prefs = self.data.settings.clone();
        self.settings_search.clear();
        self.clear_session = None;
        self.reset_probe();
        self.show_settings = true;
    }

    fn settings_window(&mut self, ctx: &egui::Context) {
        if !self.show_settings { return; }
        let mut open = true;
        let mut apply = false;
        let mut cancel = ctx.input(|i| i.key_pressed(egui::Key::Escape));
        let width = (ctx.screen_rect().width()-56.0).min(570.0);
        let height = (ctx.screen_rect().height()-170.0).clamp(160.0,365.0);
        egui::Window::new("设置").open(&mut open).collapsible(false).resizable(false)
            .anchor(egui::Align2::CENTER_CENTER, Vec2::ZERO).show(ctx, |ui| {
                ui.set_width(width);
                ui.add(egui::TextEdit::singleline(&mut self.settings_search).hint_text("搜索设置，例如模型、托盘、导出").desired_width(f32::INFINITY));
                let q = self.settings_search.trim().to_lowercase();
                let items = [("API", "接口 地址 密钥 key 模型 连接 称呼"), ("档位", "模型 快速 默认 强力"),
                    ("外观", "启动 开机 自启 托盘 关闭 窗口 最小化"), ("会话", "管理 新建 搜索 重命名 删除"), ("数据", "存储 目录 文件夹 清空 会话 导出 markdown")];
                let hits: Vec<_> = items.iter().enumerate().filter(|(_, (label, keys))| format!("{label} {keys}").to_lowercase().contains(&q)).collect();
                if !hits.iter().any(|(i,_)| *i == self.settings_tab as usize) {
                    if let Some((idx,_)) = hits.first() { self.settings_tab = *idx as u8; }
                }
                ui.horizontal_top(|ui| {
                    ui.allocate_ui(egui::vec2(100.0,height), |ui| {
                        ui.set_min_height(height);
                        for (i,(label,_)) in &hits {
                            if ui.add_sized([94.0,28.0],egui::SelectableLabel::new(self.settings_tab == *i as u8,*label)).clicked() { self.settings_tab = *i as u8; }
                        }
                    });
                    ui.separator();
                    ui.vertical(|ui| {
                        ui.set_width(ui.available_width());
                        if self.settings_tab != 4 || hits.is_empty() { self.clear_session = None; }
                        egui::ScrollArea::vertical().id_source(("prefs",self.settings_tab)).max_height(height).auto_shrink([false,false]).show(ui,|ui| {
                            if hits.is_empty() { ui.label("没有匹配的设置"); return; }
                            match self.settings_tab {
                                0 => self.settings_tab_api(ui), 1 => self.settings_tab_tiers(ui),
                                2 => self.settings_tab_appearance(ui), 3 => self.sessions_sidebar(ui),
                                _ => self.settings_tab_data(ui),
                            }
                        });
                    });
                });
                ui.separator();
                ui.with_layout(egui::Layout::right_to_left(egui::Align::Center),|ui| {
                    apply = ui.add_sized([78.0,30.0],egui::Button::new(RichText::new("保存").color(Color32::WHITE)).fill(T::ACCENT)).clicked();
                    cancel |= ui.button("取消").clicked();
                    if self.settings_tab >= 3 { ui.weak("会话与文件操作立即生效"); }
                });
            });
        if apply && open && !cancel {
            let startup_changed = self.prefs.auto_start != self.data.settings.auto_start;
            self.data.settings = self.prefs.clone();
            self.data.save();
            if startup_changed { self.sync_auto_start(); }
        }
        if apply || !open || cancel {
            self.show_settings = false;
            self.prefs = store::Settings::default();
            self.reset_probe();
            self.clear_session = None;
        }
    }

    fn settings_tab_api(&mut self, ui: &mut egui::Ui) {
        ui.label(RichText::new("第三方模型 API（OpenAI 兼容）").strong());
        ui.label(RichText::new("获取模型和测试会联系接口。发送消息时会提交对话上下文。").size(12.0).color(T::TEXT_SECONDARY));
        ui.add_space(6.0);
        ui.label("接口地址");
        let changed = ui.add(egui::TextEdit::singleline(&mut self.prefs.base_url).desired_width(f32::INFINITY)).changed();
        ui.label("API Key");
        if ui.add(egui::TextEdit::singleline(&mut self.prefs.api_key).password(true).desired_width(f32::INFINITY)).changed() || changed { self.reset_probe(); }
        ui.label("模型名");
        ui.add(egui::TextEdit::singleline(&mut self.prefs.model).desired_width(f32::INFINITY));
        ui.add_space(6.0);
        ui.horizontal(|ui| {
            let loading = self.model_list_loading;
            let btn_text = if loading { "获取中..." } else { "获取模型列表" };
            if ui.add_enabled(!loading, egui::Button::new(btn_text).min_size(egui::vec2(120.0, 26.0))).clicked() {
                self.start_probe(true);
            }
            if let Some(ref e) = self.model_list_error {
                ui.label(RichText::new(e).size(12.0).color(Color32::RED));
            }
        });
        if !self.model_list.is_empty() {
            ui.add_space(4.0);
            ui.label(RichText::new(format!("可用模型（{} 个）：", self.model_list.len())).size(12.0).color(T::TEXT_SECONDARY));
            egui::ScrollArea::vertical().max_height(120.0).show(ui, |ui| {
                for m in &self.model_list.clone() {
                    if ui.button(m.as_str()).clicked() { self.prefs.model = m.clone(); }
                }
            });
        }
        ui.add_space(6.0);
        ui.horizontal(|ui| {
            if ui.add_enabled(!self.model_list_loading, egui::Button::new("测试连接")).clicked() { self.start_probe(false); }
            if let Some((ok, ref msg)) = self.test_conn {
                ui.label(if ok {
                    RichText::new(format!("● {}", msg)).color(Color32::GREEN)
                } else {
                    RichText::new(format!("● {}", msg)).color(Color32::RED)
                }.size(12.0));
            }
        });
        ui.add_space(6.0);
        ui.label("称呼");
        ui.horizontal(|ui| {
            ui.add(egui::TextEdit::singleline(&mut self.prefs.profile_name).desired_width(90.0));
            ui.label("的我，和");
            ui.add(egui::TextEdit::singleline(&mut self.prefs.agent_name).desired_width(90.0));
            ui.label("这个助理");
        });
        ui.label(RichText::new(format!("配置：{}", store::config_path().display())).size(11.0).color(T::TEXT_SECONDARY));
    }

    fn settings_tab_tiers(&mut self, ui: &mut egui::Ui) {
        ui.label(RichText::new("模型档位").strong());
        ui.label(RichText::new("不同档位用不同模型，聊天时快速切换。输入框旁下拉或 Ctrl+1/2/3 切换。").size(12.0).color(T::TEXT_SECONDARY));
        ui.add_space(8.0);
        if self.model_list.is_empty() { ui.weak("可手动输入模型名，也可先在 API 页获取列表。"); }
        let s = &mut self.prefs;
        for (title, model) in [("快速", &mut s.model_fast),("默认", &mut s.model_default),("强力", &mut s.model_pro)] {
            ui.push_id(title,|ui| {
                ui.label(title);
                ui.horizontal(|ui| {
                    ui.add(egui::TextEdit::singleline(model).desired_width(ui.available_width()-88.0).hint_text("未配置"));
                    if !self.model_list.is_empty() {
                        egui::ComboBox::from_id_source("pick").width(70.0).selected_text("选择").show_ui(ui, |ui| {
                            for m in &self.model_list { ui.selectable_value(model,m.clone(),m); }
                        });
                    }
                });
            });
        }
    }

    fn settings_tab_appearance(&mut self, ui: &mut egui::Ui) {
        ui.label(RichText::new("外观与行为").strong());
        ui.add_space(8.0);
        // 启动行为：三档统一入口
        ui.label("启动行为：");
        let behaviors = ["正常窗口启动", "启动后最小化到托盘", "开机自启"];
        egui::ComboBox::new("startup_behavior", "")
            .selected_text(behaviors[self.prefs.startup_behavior.min(2) as usize])
            .width(200.0)
            .show_ui(ui, |ui| {
                for (i, label) in behaviors.iter().enumerate() {
                    if ui.selectable_label(i as u8 == self.prefs.startup_behavior, *label).clicked() {
                        self.prefs.startup_behavior = i as u8;
                        if i == 2 { self.prefs.auto_start = true; }
                    }
                }
            });
        ui.add_space(8.0);
        if ui.checkbox(&mut self.prefs.auto_start, "开机自启（Windows 启动时自动运行）").changed() && !self.prefs.auto_start && self.prefs.startup_behavior == 2 {
            self.prefs.startup_behavior = 0;
        }
        ui.label(RichText::new("开启后写入注册表启动项，关闭后自动清理。").size(11.0).color(T::TEXT_SECONDARY));
        ui.add_space(8.0);
        ui.checkbox(&mut self.prefs.minimize_to_tray, "关闭窗口时最小化到托盘");
        ui.label(RichText::new("开启后点 [x] 不退出，右键托盘图标退出。").size(11.0).color(T::TEXT_SECONDARY));
    }

    fn settings_tab_data(&mut self, ui: &mut egui::Ui) {
        ui.label(RichText::new("数据管理").strong());
        ui.label(RichText::new("本地保存会话。发送消息时会向所选接口提交上下文。").size(12.0).color(T::TEXT_SECONDARY));
        ui.add_space(8.0);
        if ui.button("📤 导出当前会话（Markdown）").clicked() { self.export_chat_markdown(); }
        ui.add_space(4.0);
        if self.clear_session.as_ref() == Some(&self.session_store.active_id) {
            ui.label("将永久删除当前会话的全部消息，无法撤销。");
            ui.horizontal(|ui| {
                if ui.button("取消清空").clicked() { self.clear_session = None; }
                if ui.button(RichText::new("确认清空").color(Color32::DARK_RED)).clicked() {
                    if self.active_reply().is_some() { self.cancel_reply(); }
                    self.confirm_delete = None;
                    self.clear_session = None;
                    self.data.messages.clear();
                    self.session_store.sync_now(&self.data.messages);
                    self.data.save();
                }
            });
        } else if ui.add_enabled(!self.data.messages.is_empty(),egui::Button::new("清空当前会话消息")).clicked() {
            self.clear_session = Some(self.session_store.active_id.clone());
        }
        ui.add_space(8.0);
        ui.separator();
        ui.label(RichText::new("数据目录：").strong());
        ui.label(RichText::new(store::config_dir().to_string_lossy().as_ref()).size(12.0).color(T::TEXT_SECONDARY));
        if ui.button("📂 打开文件夹").clicked() {
            let _ = std::process::Command::new("explorer").arg(store::config_dir()).spawn();
        }
    }

    fn reset_probe(&mut self) {
        self.probe = None;
        self.model_list.clear();
        self.model_list_loading = false;
        self.model_list_error = None;
        self.test_conn = None;
    }

    fn start_probe(&mut self, list: bool) {
        if self.probe.is_some() { return; }
        let url = models_url(self.prefs.base_url.trim());
        let key = self.prefs.api_key.trim().to_owned();
        let (tx,rx) = std::sync::mpsc::channel();
        self.probe = Some((list,rx));
        self.model_list_loading = true;
        self.model_list_error = None;
        self.test_conn = None;
        std::thread::spawn(move || {
            let result = (|| {
                let r = ureq::get(&url).timeout(std::time::Duration::from_secs(15)).set("Authorization",&format!("Bearer {key}")).call().map_err(|e|e.to_string())?;
                let body: serde_json::Value = r.into_json().map_err(|_|"接口未返回 JSON".to_owned())?;
                let data = body["data"].as_array().ok_or("未找到模型列表")?;
                Ok(data.iter().filter_map(|v|v["id"].as_str()).filter(|s| !s.trim().is_empty()).map(str::to_owned).collect())
            })();
            let _ = tx.send(result);
        });
    }

    fn poll_model_list(&mut self) {
        let Some((list,rx)) = &self.probe else { return; };
        let result = match rx.try_recv() {
            Err(std::sync::mpsc::TryRecvError::Empty) => return,
            Err(_) => Err("连接中断".to_owned()), Ok(result) => result,
        };
        match (*list,result) {
            (true,Ok(models)) if models.is_empty() => self.model_list_error = Some("没有可用模型".into()),
            (true,Ok(models)) => self.model_list = models,
            (true,Err(e)) => self.model_list_error = Some(e),
            (false,Ok(_)) => self.test_conn = Some((true,"已连接".into())),
            (false,Err(e)) => self.test_conn = Some((false,e)),
        }
        self.model_list_loading = false;
        self.probe = None;
    }

    fn export_chat_markdown(&self) {
        let mut md = String::from("# 会话导出\n\n");
        for m in &self.data.messages {
            let who = match m.from { Sender::User => "我", Sender::Agent => "薛芝喵" };
            md.push_str(&format!("**{}**：{}\n\n", who, m.text));
        }
        let _ = std::fs::write(store::config_dir().join("export_chat.md"), &md);
    }

    fn switch_tier(&mut self, tier: u8) {
        let m = match tier {
            0 => &self.data.settings.model_fast,
            1 => &self.data.settings.model_default,
            2 => &self.data.settings.model_pro,
            _ => return,
        };
        if !m.trim().is_empty() && self.data.settings.model != m.trim() {
            self.data.settings.model = m.trim().to_owned();
            self.data.save();
        }
    }

    /// 当前激活的是哪个档位：0 快速 / 1 默认 / 2 强力。无法匹配时返回 1。
    fn current_tier(&self) -> usize {
        let cur = &self.data.settings.model;
        if !self.data.settings.model_fast.is_empty() && cur == &self.data.settings.model_fast { return 0; }
        if !self.data.settings.model_pro.is_empty() && cur == &self.data.settings.model_pro { return 2; }
        1
    }

    /// 档位显示名称
    fn tier_label(&self, tier: usize) -> &str {
        match tier {
            0 => "⚡ 快速",
            2 => "🚀 强力",
            _ => "• 默认",
        }
    }

    fn sync_auto_start(&mut self) {
        let exe = match std::env::current_exe() {
            Ok(p) => format!(r#""{}""#, p.display()),
            Err(_) => return,
        };
        let key_path = r"Software\Microsoft\Windows\CurrentVersion\Run";
        let key_name = "TodayCN";
        if self.data.settings.auto_start {
            let _ = winreg::RegKey::predef(winreg::enums::HKEY_CURRENT_USER)
                .create_subkey(key_path)
                .and_then(|(k, _)| k.set_value(key_name, &exe));
        } else {
            let _ = winreg::RegKey::predef(winreg::enums::HKEY_CURRENT_USER)
                .open_subkey_with_flags(key_path, winreg::enums::KEY_SET_VALUE)
                .and_then(|k| k.delete_value(key_name));
        }
    }

    /// 会话侧边栏（常驻左侧面板，替代原弹出框 sessions_ui）
    fn open_session(&mut self, existing: Option<&str>) {
        self.dashboard = false;
        self.session_store.stash(&self.data.messages);
        let id = existing.map(str::to_owned).unwrap_or_else(|| {
            self.session_search.clear();
            self.session_store.add(&[])
        });
        self.data.messages = self.session_store.switch(&id);
        self.draft.clear();
        self.data.draft.clear();
        self.search_query.clear();
        self.show_search = false;
        self.confirm_delete = None;
        self.rail_scroll_to_bottom = !self.data.messages.is_empty();
        self.session_store.save();
        self.data.save();
    }

    fn sessions_sidebar(&mut self, ui: &mut egui::Ui) {
        let ids: Vec<String> = self.session_store.sessions.iter().map(|s| s.id.clone()).collect();
        let active = self.session_store.active_id.clone();

        // 新建会话按钮
        ui.add_space(8.0);
        ui.horizontal(|ui| {
            ui.allocate_space(egui::vec2(ui.available_width() - 100.0, 0.0));
            if ui.add_sized([100.0, 28.0],
                egui::Button::new(RichText::new("+ 新会话").color(Color32::WHITE))
                    .fill(T::ACCENT).rounding(Rounding::same(8.0))
            ).clicked() {
                self.open_session(None);
            }
        });
        ui.add_space(4.0);

        // 搜索
        let mut q = self.session_search.clone();
        let resp = ui.add(egui::TextEdit::singleline(&mut q)
            .hint_text("搜索…").desired_width(ui.available_width()));
        if resp.changed() { self.session_search = q; }
        let search_lower = self.session_search.to_lowercase();
        ui.add_space(4.0);

        // 重命名内联
        if let Some((rid, mut draft)) = self.rename_session.clone() {
            ui.horizontal(|ui| {
                ui.add(egui::TextEdit::singleline(&mut draft).desired_width(120.0));
                if ui.button("✓").clicked() {
                    let name = draft.trim().to_string();
                    if !name.is_empty() {
                        if let Some(s) = self.session_store.sessions.iter_mut().find(|s| s.id == rid) {
                            s.title = name;
                        }
                        self.session_store.save();
                    }
                    self.rename_session = None;
                }
                if ui.button("✕").clicked() { self.rename_session = None; }
            });
            ui.separator();
        }

        // 会话列表
        egui::ScrollArea::vertical().show(ui, |ui| {
            let filtered: Vec<String> = if search_lower.is_empty() {
                ids.clone()
            } else {
                ids.iter().filter(|id|
                    self.session_store.sessions.iter().any(|s| &s.id == *id && s.title.to_lowercase().contains(&search_lower))
                ).cloned().collect()
            };
            if filtered.is_empty() && !search_lower.is_empty() {
                ui.label(RichText::new("无匹配").size(12.0).color(T::TEXT_TERTIARY));
            }
            // 时间分组
            let now_secs = wall_secs() as u64;
            let today_start = now_secs - (now_secs % 86400);
            let yesterday_start = today_start - 86400;
            let week_start = today_start - 7 * 86400;
            let mut last_cat: u8 = 255;
            for id in &filtered {
                let is_active = id == &active;
                let (title, msg_count, preview, last_ts) = self.session_store.sessions.iter()
                    .find(|s| &s.id == id)
                    .map(|s| {
                        let last = s.messages.last();
                        let preview = last.map(|m| m.text.chars().take(30).collect::<String>()).unwrap_or_default();
                        let ts = last.map(|m| m.timestamp).unwrap_or(0);
                        (s.title.clone(), s.messages.len(), preview, ts)
                    }).unwrap_or_default();

                // 时间分组标题
                let cat: u8 = if last_ts == 0 || last_ts >= today_start { 0 }
                    else if last_ts >= yesterday_start { 1 }
                    else if last_ts >= week_start { 2 }
                    else { 3 };
                if cat != last_cat {
                    last_cat = cat;
                    let label = match cat { 0 => "今天", 1 => "昨天", 2 => "本周", _ => "更早" };
                    ui.add_space(if cat == 0 { 0.0 } else { 8.0 });
                    ui.label(RichText::new(label).size(11.0).color(T::TEXT_TERTIARY));
                    ui.add_space(2.0);
                }

                // 活动项高亮背景
                let row_h = 52.0;
                let row_w = ui.available_width();
                let (rect, row_resp) = ui.allocate_exact_size(
                    egui::vec2(row_w, row_h), egui::Sense::click()
                );
                if row_resp.clicked() {
                    if is_active { self.dashboard = false; } else { self.open_session(Some(id)); }
                }
                // hover 检测：整行（含潜在按钮区）
                let hovering = ui.ctx().pointer_hover_pos()
                    .map(|p| rect.contains(p) || (p.x > rect.left() && p.x < rect.right()
                        && p.y >= rect.top() && p.y <= rect.bottom() + 18.0))
                    .unwrap_or(false);
                if hovering || is_active {
                    let bg = if is_active { T::ACCENT_LIGHT } else { Color32::from_rgba_premultiplied(0, 0, 0, 12) };
                    let r = if is_active { 8.0 } else { 6.0 };
                    ui.painter().rect_filled(rect, Rounding::same(r), bg);
                }
                // 左侧指示线
                if is_active {
                    let line_x = rect.left() + 2.0;
                    ui.painter().rect_filled(
                        egui::Rect::from_min_max(
                            egui::pos2(line_x, rect.top() + 6.0),
                            egui::pos2(line_x + 3.0, rect.bottom() - 6.0),
                        ),
                        Rounding::same(1.5), T::ACCENT,
                    );
                }
                // 文本：用 painter 直接绘制，不拦截点击
                let _font_id = egui::FontId::proportional(13.0);
                ui.painter().text(
                    egui::pos2(rect.left() + 12.0, rect.top() + 10.0),
                    egui::Align2::LEFT_TOP,
                    &title,
                    egui::FontId::proportional(13.0),
                    if is_active { T::TEXT_PRIMARY } else { T::TEXT_PRIMARY },
                );
                // 预览
                let preview_text = if preview.is_empty() { "新会话".to_string() } else { preview };
                ui.painter().text(
                    egui::pos2(rect.left() + 12.0, rect.top() + 28.0),
                    egui::Align2::LEFT_TOP,
                    &preview_text,
                    egui::FontId::proportional(11.0),
                    T::TEXT_SECONDARY,
                );
                // 消息计数
                ui.painter().text(
                    egui::pos2(rect.right() - 8.0, rect.top() + 10.0),
                    egui::Align2::RIGHT_TOP,
                    &format!("{msg_count}条"),
                    egui::FontId::proportional(10.0),
                    T::TEXT_TERTIARY,
                );
                // hover 操作按钮 — 改用 hover 变量（含按钮区）
                if hovering {
                    let btn_y = rect.top() + 30.0;
                    if ui.put(egui::Rect::from_min_size(egui::pos2(rect.right() - 56.0, btn_y), egui::vec2(24.0, 16.0)),
                        egui::Button::new(RichText::new("改").size(10.0))).clicked() {
                        self.rename_session = Some((id.clone(), title.clone()));
                    }
                    if ui.put(egui::Rect::from_min_size(egui::pos2(rect.right() - 30.0, btn_y), egui::vec2(24.0, 16.0)),
                        egui::Button::new(RichText::new("删").size(10.0))).clicked() {
                        let was_active = self.session_store.active_id == *id;
                        if self.session_store.remove(id) {
                            if self.stream_target.as_ref().is_some_and(|(sid, _)| sid == id) {
                                self.cancel_reply();
                            }
                            if was_active {
                                let next = self.session_store.active_id.clone();
                                self.data.messages = self.session_store.switch(&next);
                                self.open_session(Some(&next));
                            } else {
                                self.session_store.sync_now(&self.data.messages);
                            }
                        }
                    }
                }
                ui.add_space(2.0);
            }
        });
    }

    
}

fn cjk_font() -> Option<String> {
    const CANDIDATES: [&str; 4] = [
        "C:/Windows/Fonts/msyh.ttc",
        "C:/Windows/Fonts/simhei.ttf",
        "C:/Windows/Fonts/Deng.ttf",
        "/System/Library/Fonts/PingFang.ttc",
    ];
    CANDIDATES
        .iter()
        .find(|p| std::path::Path::new(p).exists())
        .map(|p| p.to_string())
}

/// 气泡渲染（含操作行）。`ops` 收集点击动作，由 rail() 循环后统一结算；
/// 复制直接就地执行（写入系统剪贴板），不占用结算通道。
/// 图片/附件显示在文本前后。
#[allow(clippy::too_many_arguments)]
fn bubble_row(
    ui: &mut egui::Ui,
    text: &str,
    ts: u64,
    err: bool,
    mine: bool,
    tex: Option<&egui::TextureHandle>,
    att: Option<&Attachment>,
    confirm: bool,
    idx: usize,
    ops: &mut Vec<(usize, BubbleOp)>,
) {
    let max_w = (ui.available_width() * 0.88 - 30.0).max(150.0);
    let frame = egui::Frame::none()
        .fill((if mine { T::BUBBLE_USER } else { T::CARD }).gamma_multiply(0.91))
        .rounding(Rounding::same(T::RADIUS_LG))
        .stroke(Stroke::new(0.5_f32, T::BORDER))
        .inner_margin(egui::Margin::symmetric(14.0, 10.0));
    let bubble = frame.show(ui, |ui| {
        ui.with_layout(egui::Layout::top_down(egui::Align::Min), |ui| {
        ui.set_max_width(max_w);
        if let Some(tex) = tex {
            let size = tex.size_vec2();
            let scale = (max_w.min(220.0) / size.x).min(160.0 / size.y).min(1.0);
            ui.add(
                egui::Image::from_texture(tex).max_size(Vec2::new(size.x * scale, size.y * scale)),
            );
            ui.add_space(4.0);
        }
        if let Some(a) = att {
            ui.label(
                RichText::new(format!("📎 {}（{} B · 本地引用）", a.name, a.size))
                    .size(12.0)
                    .color(T::TEXT_SECONDARY),
            );
            ui.add_space(2.0);
        }
        if !text.is_empty() {
            let text_color = if err { Color32::from_rgb(0xCC, 0x33, 0x33) } else { T::TEXT_PRIMARY };
            ui.label(RichText::new(text).color(text_color).size(14.0));
            ui.add_space(2.0);
        }
        // 时间戳
        if ts > 0 {
            let local = chrono::Local;
            if let Some(dt) = chrono::DateTime::from_timestamp(ts as i64, 0) {
                let local_dt = dt.with_timezone(&local);
                ui.label(
                    RichText::new(local_dt.format("%H:%M").to_string())
                        .size(10.0)
                        .color(T::TEXT_TERTIARY),
                );
            }
        }
        });
    }).response;
    let width = 166.0;
    let x = if mine {bubble.rect.right() - width} else {bubble.rect.left()};
    let rect = egui::Rect::from_min_size(egui::pos2(x,bubble.rect.bottom()+2.0),egui::vec2(width,21.0));
    ui.allocate_rect(rect,egui::Sense::hover());
    let hover = ui.rect_contains_pointer(bubble.rect.union(rect)) || confirm;
    let alpha = ui.ctx().animate_bool_with_time(bubble.id.with(idx),hover,0.14);
    if alpha>0.01 {
        let mut actions = ui.child_ui(rect,egui::Layout::left_to_right(egui::Align::Center),None);
        actions.set_opacity(alpha);
        if !hover { actions.disable(); }
        actions.spacing_mut().item_spacing.x=2.0;
        let ui=&mut actions;
            let tiny = |ui: &mut egui::Ui, label: &str| -> bool {
                ui.add(
                    egui::Button::new(RichText::new(label).size(11.0).color(T::TEXT_SECONDARY))
                        .frame(false)
                        .small(),
                )
                .clicked()
            };
            if tiny(ui, "复制") {
                ui.ctx().copy_text(text.to_string());
            }
            if mine && !text.is_empty() && tiny(ui, "重发") && ops.iter().all(|(i, _)| *i != idx) {
                ops.push((idx, BubbleOp::Resend));
            }
            if tiny(ui, if confirm { "确认删？" } else { "删除" }) {
                ops.push((idx, BubbleOp::Delete));
            }
            if tiny(ui, "回复") && ops.iter().all(|(i, _)| *i != idx) {
                ops.push((idx, BubbleOp::Reply(idx)));
            }
    }
}

fn inspiration() -> String {
    const POOL: [&str; 5] = [
        "帮我把这周想做的事排个先后。",
        "陪我复盘一下昨天，找出最该改的一点。",
        "结合我最近在读的书，给我三个能马上用上的想法。",
        "我有点卡住了，先问我三个问题帮我说清楚。",
        "把这个月的目标拆成今天能做的一步。",
    ];
    let i = (std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
        % POOL.len() as u64) as usize;
    POOL[i].to_string()
}

fn switch(ui: &mut egui::Ui, on: &mut bool) -> egui::Response {
    // iOS 开关：51×31，轨道半圆，白色圆钮 27px，带柔和投影。
    let size = Vec2::new(51.0, 31.0);
    let (rect, mut resp) = ui.allocate_exact_size(size, egui::Sense::click());
    if resp.clicked() {
        *on = !*on;
        resp.mark_changed();
    }
    let track = if *on {
        T::ACCENT
    } else {
        Color32::from_rgb(0xe5, 0xe5, 0xea)
    };
    ui.painter().rect_filled(rect, Rounding::same(15.5), track);
    let knob_r = 13.5;
    let cx = if *on {
        rect.right() - 15.5
    } else {
        rect.left() + 15.5
    };
    let center = egui::pos2(cx, rect.center().y);
    ui.painter()
        .circle_filled(center + Vec2::new(0.0, 1.0), knob_r, T::SHADOW_CARD);
    ui.painter().circle_filled(center, knob_r, Color32::WHITE);
    resp
}

fn card(ui: &mut egui::Ui, add: impl FnOnce(&mut egui::Ui)) {
    egui::Frame::none()
        .fill(T::CARD)
        .rounding(Rounding::same(16.0))
        .stroke(Stroke::new(0.5_f32, T::BORDER))
        .inner_margin(egui::Margin::symmetric(16.0, 14.0))
        .shadow(egui::epaint::Shadow {
            offset: Vec2::new(0.0, 2.0),
            blur: 8.0,
            spread: 0.0,
            color: T::SHADOW_CARD,
        })
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            add(ui);
        });

}

impl eframe::App for App {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        // ── 系统托盘 ──
        if !self.tray_ready {
            // 延迟初始化：等 eframe 窗口创建完毕后再建托盘（避免 winit 崩溃）
            if let Some(icon_data) = product_icon() {
                // 缩到 32×32 适合托盘
                let tray_icon = TrayIconIcon::from_rgba(icon_data.rgba, icon_data.width, icon_data.height)
                    .unwrap_or_else(|_| {
                        // 降级：创建纯色 1×1 托盘图标
                        TrayIconIcon::from_rgba(vec![0x5B, 0x8D, 0xEF, 0xFF], 1, 1).unwrap()
                    });
                let menu = Menu::with_items(&[
                    &MenuItem::with_id(MI_SHOW, "显示 TodayCN", true, None),
                    &MenuItem::with_id(MI_QUIT, "退出", true, None),
                ]).unwrap();
                match TrayIconBuilder::new()
                    .with_icon(tray_icon)
                    .with_menu(Box::new(menu))
                    .with_tooltip("TodayCN")
                    .build()
                {
                    Ok(tray) => {
                        TRAY.with(|t| *t.borrow_mut() = Some(tray));
                        if self.data.settings.startup_behavior == 1 && !self.data.settings.api_key.is_empty() && self.shot.is_none() {
                            ctx.send_viewport_cmd(egui::ViewportCommand::Visible(false));
                        }
                    }
                    Err(e) => {
                        eprintln!("系统托盘创建失败: {e}");
                    }
                }
            }
            self.tray_ready = true;
        }

        // 处理托盘事件
        if let Ok(event) = TrayIconEvent::receiver().try_recv() {
            match event {
                TrayIconEvent::Click { button: tray_icon::MouseButton::Left, .. } => {
                    ctx.send_viewport_cmd(egui::ViewportCommand::Visible(true));
                    ctx.send_viewport_cmd(egui::ViewportCommand::Focus);
                }
                _ => {}
            }
        }
        if let Ok(event) = MenuEvent::receiver().try_recv() {
            match event.id.0.as_str() {
                MI_SHOW => {
                    ctx.send_viewport_cmd(egui::ViewportCommand::Visible(true));
                    ctx.send_viewport_cmd(egui::ViewportCommand::Focus);
                }
                MI_QUIT => {
                    TRAY.with(|t| *t.borrow_mut() = None); // 先回收托盘
                    std::process::exit(0);
                }
                _ => {}
            }
        }
        // 关闭按钮 → 根据设置决定行为
        if ctx.input(|i| i.viewport().close_requested()) {
            if self.data.settings.minimize_to_tray && TRAY.with(|t|t.borrow().is_some()) {
                ctx.send_viewport_cmd(egui::ViewportCommand::CancelClose);
                ctx.send_viewport_cmd(egui::ViewportCommand::Visible(false));
            }
        }


        self.shortcuts(ctx);

        self.poll();
        self.poll_model_list();
        if self.probe.is_some() { ctx.request_repaint_after(std::time::Duration::from_millis(100)); }

        if let Some(path) = self.shot.clone() {
            self.shot_frames += 1; // Look for the picture the viewport sends back, inside the frame.
            // 零窗口纪律（M0 E-061+）：隔离不在此处做。曾用首帧
            // ViewportCommand::Visible(false) 隐藏窗口——实测 winit 隐藏窗口
            // 不派发渲染帧，Screenshot 永远拿不到画面，进程挂死（30s 超时在
            // update 内不触发）。窗口不可见不得作为截图前置条件：窗口维持
            // 正常可见渲染，隔离交给验证侧独立桌面（CreateDesktop）。
            let img = ctx.input(|i| {
                i.events.iter().find_map(|e| match e {
                    egui::Event::Screenshot { image, .. } => Some(image.clone()),
                    _ => None,
                })
            });
            if let Some(img) = img {
                if save_png(&path, &img) {
                    std::process::exit(0);
                }
                std::process::exit(2);
            }
            if self.shot_frames >= 120 && self.shot_asked < 60 {
                ctx.send_viewport_cmd(egui::ViewportCommand::Screenshot);
                self.shot_asked += 1;
            }
            if self.shot_start.elapsed() > std::time::Duration::from_secs(30) {
                std::process::exit(1);
            }
            ctx.request_repaint();
        }


        if self.shot.is_none() && !self.onboarding && !self.dashboard && !self.show_settings && !self.hotkeys_open && self.rename_session.is_none() {
            let paste = ctx.input(|i| i.modifiers.command && i.key_pressed(egui::Key::V));
            if paste && platform::clipboard_has_bitmap() {
                self.paste_clipboard_image();
            }
        }

        if self.update_ticks % 30 == 0 {
            if !self.onboarding { self.tick_schedule(); }
            // 低频同步会话内容：data.messages 是唯一真相，定期写回 active 会话并落盘，
            // 避免发消息后直接退出导致 sessions.json 落后于 sidecar。
            self.session_store.sync_now(&self.data.messages);
            // 窗口几何同频同步：egui 无退出钩子，靠这每 30 帧一次的落盘把
            // 上次尺寸/位置带进下一次启动。--screenshot 无头模式不参与，
            // 避免把隐藏窗口的几何写进真实记录。
            if self.shot.is_none() {
                // TASK-11：单会话草稿与 Data 同频同步（与窗口几何同一 30 帧节拍），
                // 随 sync_window 内的 save() 落盘：打字/灵感填入约每 0.5 s 持久化一次，
                // 关闭重开即恢复。--screenshot 无头模式跳过，不写真实数据目录。
                self.data.draft = self.draft.clone();
                self.sync_window(ctx);
            }
        }
        self.update_ticks = self.update_ticks.wrapping_add(1);

        // TASK-11（ADR-0017 C2）：UI 绘制共享函数——offscreen 离屏渲染与正常
        // eframe 交互共用同一套绘制逻辑，杜绝两条路径 UI 漂移。
        self.paint_ui(ctx);

        // 流式响应时本帧立即申请重绘，确保逐 chunk 可见。
        if matches!(self.pending, Pending::Streaming) {
            ctx.request_repaint();
        }
        // One repaint a second keeps the clock moving even when nothing else happens,
        // which is what lets a due task be noticed on time. While a reply is on its
        // way the poll in `update` wakes the frame up sooner anyway.
        ctx.request_repaint_after(std::time::Duration::from_secs(1));
    }

    fn clear_color(&self, _visuals: &egui::Visuals) -> [f32; 4] {
        egui::Color32::from_rgb(0xf5, 0xf5, 0xf5).to_normalized_gamma_f32()
    }
}

impl App {
    /// TASK-11（ADR-0017 C2）：UI 绘制共享函数。
    ///
    /// 只包含「绘制 + 绘制前置」（load_img_cache 幂等缓存纹理），不含输入、网络、
    /// 时钟等副作用；正常 eframe 交互路径与 offscreen 离屏渲染路径调用同一份实现，
    /// 保证两条路径渲染结果一致（像素级验证可复现）。
    /// 归置于 `impl App`（非 `impl eframe::App`）：它是 App 的伴生方法，不是
    /// eframe::App trait 成员，允许 offscreen 模块与 update() 共同调用。
    fn paint_ui(&mut self, ctx: &egui::Context) {
        // B-1: 图片消息纹理缓存：幂等加载，无副作用（只读文件），两路径照常执行。
        self.load_img_cache(ctx);

        self.paint_bg(ctx);
        if self.onboarding {
            egui::CentralPanel::default().frame(egui::Frame::none()).show(ctx, |ui| {
                let rect = ui.available_rect_before_wrap().shrink2(egui::vec2(24.0,16.0));
                let bounds = egui::Rect::from_center_size(rect.center(),egui::vec2(rect.width().min(490.0),rect.height().min(558.0)));
                let mut wizard = ui.child_ui(bounds, egui::Layout::top_down(egui::Align::Min), None);
                let mut save = false;
                let mut skip = ctx.input(|i| i.key_pressed(egui::Key::Escape));
                card(&mut wizard, |ui| {
                    ui.label(RichText::new("欢迎使用 TodayCN").size(24.0).strong());
                    ui.weak("连接模型后即可开始对话。也可以稍后在设置中配置。");
                    ui.separator();
                    egui::ScrollArea::vertical().id_source("setup_form").max_height(bounds.height()-157.0).auto_shrink([false,false]).show(ui,|ui| self.settings_tab_api(ui));
                    ui.separator();
                    let address = self.prefs.base_url.trim();
                    let ready = (address.starts_with("https://") || address.starts_with("http://")) && !self.prefs.api_key.trim().is_empty() && !self.prefs.model.trim().is_empty();
                    ui.horizontal(|ui| {
                        save = ui.add_enabled(ready,egui::Button::new(RichText::new("保存并开始").color(Color32::WHITE)).fill(T::ACCENT).min_size(egui::vec2(112.0,32.0))).clicked();
                        skip |= ui.button("稍后设置").clicked();
                    });
                });
                if save || skip {
                    if save && !skip {
                        self.data.settings = self.prefs.clone();
                        self.data.save();
                    }
                    self.prefs = store::Settings::default();
                    self.reset_probe();
                    self.onboarding = false;
                    ctx.request_repaint();
                }
            });
            return;
        }

        let modal = self.show_settings || self.hotkeys_open;
        // ── 左侧边栏：会话列表 ──
        if self.sidebar_collapsed {
            egui::SidePanel::left("sessions_collapsed")
                .frame(egui::Frame::none().fill(T::RAIL_WASH))
                .default_width(32.0).min_width(32.0).max_width(32.0)
                .resizable(false)
                .show(ctx, |ui| {
                    if modal { ui.disable(); }
                    ui.vertical_centered(|ui| {
                        ui.add_space(12.0);
                        if ui.add_sized([24.0, 24.0], egui::Button::new(RichText::new("☰").size(14.0).color(T::TEXT_SECONDARY)).frame(false)).clicked() {
                            self.sidebar_collapsed = false;
                        }
                    });
                });
        } else {
            egui::SidePanel::left("sessions")
                .frame(egui::Frame::none().fill(T::RAIL_WASH))
                .default_width(260.0)
                .min_width(200.0)
                .max_width(400.0)
                .resizable(true)
                .show(ctx, |ui| {
                    if modal { ui.disable(); }
                    ui.horizontal(|ui| {
                        if ui.add_sized([24.0, 24.0], egui::Button::new(RichText::new("◀").size(12.0).color(T::TEXT_SECONDARY)).frame(false)).clicked() {
                            self.sidebar_collapsed = true;
                        }
                        ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                            if ui.add_sized([24.0, 24.0], egui::Button::new(RichText::new("+").size(16.0).color(T::ACCENT)).frame(false)).clicked() {
                                self.open_session(None);
                            }
                        });
                    });
                    if ui.add_sized([ui.available_width(), 32.0], egui::SelectableLabel::new(self.dashboard, "今日概览")).clicked() {
                        self.dashboard = !self.dashboard;
                    }
                    ui.add_space(6.0);
                    self.sessions_sidebar(ui);
                });
        }

        // ── 右侧 Artifact 面板（附件预览 / 会话详情）──
        egui::SidePanel::right("artifact")
            .frame(egui::Frame::none().fill(T::RAIL_WASH))
            .default_width(260.0)
            .min_width(180.0)
            .max_width(500.0)
            .resizable(true)
            .show_animated(ctx, self.artifact_open && !self.dashboard, |ui| {
                if modal { ui.disable(); }
                ui.add_space(12.0);
                ui.label(RichText::new("会话详情").size(13.0).strong());
                ui.add_space(8.0);
                let active = self.session_store.active();
                let msg_count = active.map(|s| s.messages.len()).unwrap_or(0);
                let last_ts = active.and_then(|s| s.messages.last().map(|m| m.timestamp)).unwrap_or(0);
                ui.label(RichText::new(format!("消息数：{msg_count}")).size(12.0).color(T::TEXT_SECONDARY));
                if last_ts > 0 {
                    let local = chrono::Local::now().offset().clone();
                    if let Some(dt) = chrono::DateTime::from_timestamp(last_ts as i64, 0) {
                        ui.label(RichText::new(format!("最近活动：{}", dt.with_timezone(&local).format("%m/%d %H:%M")))
                            .size(12.0).color(T::TEXT_TERTIARY));
                    }
                }
                let model_short = {
                    let m = &self.data.settings.model;
                    if m.len() > 20 { format!("{}…", m.chars().take(20).collect::<String>()) } else { m.clone() }
                };
                ui.label(RichText::new(format!("模型：{model_short}")).size(12.0).color(T::TEXT_SECONDARY));
                ui.add_space(12.0);
                // 附件预览区
                let has_image = active.map(|s| s.messages.iter().any(|m| m.image.is_some())).unwrap_or(false);
                if has_image {
                    ui.label(RichText::new("📎 包含图片").size(12.0).color(T::ACCENT));
                }
                // 底部关闭按钮
                ui.with_layout(egui::Layout::bottom_up(egui::Align::Center), |ui| {
                    if ui.button("✕ 关闭").clicked() { self.artifact_open = false; }
                });
            });

        // 先分配两侧面板，输入卡片与消息共享剩余区域。
        egui::CentralPanel::default().frame(egui::Frame::none()).show(ctx, |ui| {
            if modal { ui.disable(); }
            if self.dashboard { self.dashboard_ui(ui); return; }
            self.chat_header(ui);
            let area = ui.available_rect_before_wrap().shrink2(egui::vec2(14.0, 8.0));
            let width = area.width().min(L::CHAT_MAX_W);
            let column = egui::Rect::from_center_size(area.center(), egui::vec2(width, area.height()));
            let mut chat = ui.child_ui(column, egui::Layout::top_down(egui::Align::Min), None);
            chat.set_clip_rect(column.expand(4.0).intersect(ui.clip_rect()));
            if self.data.messages.is_empty() {
                self.chat_landing(&mut chat);
            } else {
                let h = Self::composer_height(&chat);
                let mut list = column;
                list.max.y -= h + 12.0;
                let mut messages = chat.child_ui(list, *chat.layout(), None);
                messages.set_clip_rect(list);
                self.chat_messages(&mut messages);
                let mut bottom = column;
                bottom.min.y = bottom.max.y - h;
                let mut input = chat.child_ui(bottom, *chat.layout(), None);
                self.composer(&mut input);
            }
        });

        self.settings_window(ctx);
        self.shortcuts_window(ctx);
    }

    fn paint_bg(&self, ctx: &egui::Context) {
        ctx.layer_painter(egui::LayerId::background()).add(T::backdrop(ctx.screen_rect()));
    }
}

// --tab value -> page. Our own helper (the original has no such flag); it only decides which
// page a headless screenshot lands on. The short English name is always accepted, and so is the
// Chinese label for the three fixed tabs, case-insensitively. The fourth tab wears the user's
// own profile name, which is editable and therefore not a literal we can match, so only
// "profile" reaches it. Anything else is None, and None quietly leaves the app on Tab::Tasks,
// which is what App::new picks anyway.

// ── 产品图标（TASK-04 / DEF-03，R11 交付）────────────────────────────
// today.ico（E-010：372,526B，SHA256=E02C…A6AA54，由 gen_today_icon.py 生成，
// 含 16/24/32/48/64/128/256 七档 32bpp BGRA DIB，256 档在目录项中以 0 表示）。
// egui 0.28 的 ViewportBuilder 只收 IconData（RGBA 非预乘像素），eframe 的
// from_png_bytes 只解 PNG，ICO 无现成解码路径，故此处手写最小 ICO 容器解析：
// ICONDIR(6) + ICONDIRENTRY×n(16) + 图像块(BITMAPINFOHEADER(40) + BGRA 自底向上
// + AND mask)。选最大档（256px）转 RGBA。include_bytes! 把图标编进 exe，
// 部署无需随包携带 .ico，满足 TASK-08「干净目录启动」。解析失败返回 None，
// 调用方保持默认图标，不阻塞启动。
const TODAY_ICO: &[u8] = include_bytes!("../assets/today.ico");

/// 解析内嵌 today.ico 的最大一档 32bpp BGRA DIB，转为 egui::IconData（RGBA）。
fn product_icon() -> Option<egui::IconData> {
    let ico = TODAY_ICO;
    if ico.len() < 6 {
        return None;
    }
    let count = u16::from_le_bytes([ico[4], ico[5]]) as usize;
    if count == 0 || ico.len() < 6 + 16 * count {
        return None;
    }
    // 目录项：选面积最大的一档（width/height 字节 0 表示 256）。
    let mut best: Option<(usize, usize, usize)> = None; // (area, off, len)
    for i in 0..count {
        let e = 6 + i * 16;
        let w = if ico[e] == 0 { 256 } else { ico[e] as usize };
        let h = if ico[e + 1] == 0 {
            256
        } else {
            ico[e + 1] as usize
        };
        let len = u32::from_le_bytes([ico[e + 8], ico[e + 9], ico[e + 10], ico[e + 11]]) as usize;
        let off = u32::from_le_bytes([ico[e + 12], ico[e + 13], ico[e + 14], ico[e + 15]]) as usize;
        if best.map_or(true, |(a, _, _)| w * h > a) {
            best = Some((w * h, off, len));
        }
    }
    let (_, off, len) = best?;
    if off + len > ico.len() || len < 40 {
        return None;
    }
    let block = &ico[off..off + len];
    // BITMAPINFOHEADER；32bpp ICO 的 biHeight 含 AND mask 行，故 = 2×实际高。
    let bi_size = u32::from_le_bytes(block[0..4].try_into().ok()?) as usize;
    let w = i32::from_le_bytes(block[4..8].try_into().ok()?);
    let h2 = i32::from_le_bytes(block[8..12].try_into().ok()?);
    let planes = u16::from_le_bytes(block[12..14].try_into().ok()?);
    let bpp = u16::from_le_bytes(block[14..16].try_into().ok()?);
    let compress = u32::from_le_bytes(block[16..20].try_into().ok()?);
    if bi_size < 40
        || block.len() < bi_size
        || w <= 0
        || h2 <= 0
        || h2 % 2 != 0
        || planes != 1
        || bpp != 32
        || compress != 0
    {
        return None;
    }
    let (w, h) = (w as usize, (h2 / 2) as usize);
    let row = w * 4;
    if block.len() < bi_size + row * h {
        return None;
    }
    let px = &block[bi_size..bi_size + row * h]; // BGRA，自底向上：文件首行 = 图像底行
    let mut rgba = vec![0u8; row * h];
    for file_row in 0..h {
        // 底行放末尾：文件第 file_row 行对应图像 y = h-1-file_row。
        let src_line = &px[file_row * row..(file_row + 1) * row];
        let dst_line = &mut rgba[(h - 1 - file_row) * row..(h - file_row) * row];
        for x in 0..w {
            let i = x * 4;
            dst_line[i] = src_line[i + 2]; // B → R
            dst_line[i + 1] = src_line[i + 1]; // G
            dst_line[i + 2] = src_line[i]; // R → B
            dst_line[i + 3] = src_line[i + 3]; // A
        }
    }
    Some(egui::IconData {
        rgba,
        width: w as u32,
        height: h as u32,
    })
}


fn main() {
    let mut shot: Option<String> = None;
    let mut args = std::env::args().skip(1);
    while let Some(a) = args.next() {
        if a == "--screenshot" {
            shot = args.next();
        } else if let Some(rest) = a.strip_prefix("--screenshot=") {
            shot = Some(rest.to_string());
        }
    }

    // ADR-0017 方案 A（R06 签字）：--screenshot 走应用内离屏渲染（offscreen 模块），
    // 绕过 winit 事件循环与单实例守卫。此分流必须位于单实例守卫之前：
    // 守卫的 FindWindowW + ShowWindow + SetForegroundWindow 会抢焦点/弹窗，违禁。
    // 离屏模式全程不创建可见窗口（A02-11-7），截图后显式释放 GL 资源再按退出码结束。
    if let Some(path) = shot.clone() {
        std::env::set_var("TODAY_WORKDIR", store::config_dir());
        // 与正常路径相同的 launch 三段式选择（TODAY_LAUNCH > [update] previous > 新生成）。
        let launch = std::env::var("TODAY_LAUNCH")
            .ok()
            .filter(|s| store::valid_launch_id(s))
            .or_else(store::remembered_launch)
            .unwrap_or_else(store::launch_id);
        std::env::set_var("TODAY_LAUNCH", &launch);
        // FBO 尺寸继承 last_w/last_h（R06：默认回落到不小于 900×600，同正常窗口 min）。
        let last_window = Data::load().window;
        let (shot_w, shot_h) = (
            last_window.inner_size[0].max(900.0),
            last_window.inner_size[1].max(600.0),
        );
        let code = offscreen::render_screenshot(&path, &launch, [shot_w, shot_h]);
        std::process::exit(code);
    }

    // Single instance — our own addition. The original has no single-instance guard: the
    // function an earlier draft credited, FUN_140004210, is the updater lock (CreateFileW on
    // ".today-update.lock"), not a mutex. What is done here: a named mutex "Global\\today"
    // plus a window named "today"; a second launch that finds the window brings it forward
    // and exits.
    let mutex_name: Vec<u16> = "Global\\today\0".encode_utf16().collect();
    let window_name: Vec<u16> = "today\0".encode_utf16().collect();
    let second_instance = unsafe {
        let m = CreateMutexW(std::ptr::null_mut(), 0, mutex_name.as_ptr());
        let already = GetLastError() == ERROR_ALREADY_EXISTS;
        let hwnd = FindWindowW(std::ptr::null(), window_name.as_ptr());
        if hwnd != 0 {
            ShowWindow(hwnd, SW_RESTORE);
            SetForegroundWindow(hwnd);
        }
        let _ = m;
        already && hwnd != 0
    };
    if second_instance {
        std::process::exit(0);
    }

    // Both variables below are our own names, not copied from the original. FUN_1400020f0
    // only picks which exe to start (versions\<ver>\TodayCN.exe → TodayCN.runtime.exe,
    // .today-active → TodayLegacy.exe → .today-legacy-public); it sets no environment at all,
    // and the original's five TODAY_* variables belong to a child-process launch this build
    // never performs. TODAY_WORKDIR is a pure output we hand down: storage is fixed at
    // %LOCALAPPDATA%\Today, nothing here reads it back, so it cannot move the data folder.
    // TODAY_LAUNCH is a real input — it names the record.
    std::env::set_var("TODAY_WORKDIR", store::config_dir());
    // Three-level pick: a hand-set TODAY_LAUNCH wins (that is what makes an isolated
    // test possible), then the id the previous run wrote to [update] previous, then a
    // fresh one. FUN_140002550 only builds the INI file name (L"%ls.ini" → "Today CN.ini");
    // it never reads a launch id, so this pick order is ours.
    let launch = std::env::var("TODAY_LAUNCH")
        .ok()
        .filter(|s| store::valid_launch_id(s))
        .or_else(store::remembered_launch)
        .unwrap_or_else(store::launch_id);
    std::env::set_var("TODAY_LAUNCH", &launch);
    let shot_for_app = shot.clone();
    let boxed = move |cc: &eframe::CreationContext<'_>| {
        let app: Box<dyn eframe::App> = Box::new(make_app(
            &cc.egui_ctx,
            shot_for_app.clone(),
            launch.clone(),
        ));
        Ok(app)
    };

    // Window geometry persistence (TASK-03): the size and location the last run
    // synced into `Data` come back here. `ViewportBuilder` takes logical points,
    // which is exactly what `sync_window` stored, so units match without any DPI
    // math. Two guard rails: sizes below the minimum are lifted back to 900×600
    // (the sidecar could hold a stale small value from an older build), and a
    // missing position (`None`, e.g. first configuration-less run) leaves
    // placement to the OS instead of pinning the window to an arbitrary corner.
    let last_window = Data::load().window;
    let (last_w, last_h) = (
        last_window.inner_size[0].max(900.0),
        last_window.inner_size[1].max(600.0),
    );
    let mut viewport = egui::ViewportBuilder::default()
        .with_inner_size([last_w, last_h])
        .with_min_inner_size([600.0, 400.0])
        .with_title("Today");
    if let Some([x, y]) = last_window.outer_pos {
        viewport = viewport.with_position([x, y]);
    }
    if shot.is_some() {
        // 零窗口纪律（M0 强令 E-061+，2026-12-17）：无头 --screenshot 模式必须
        // 全程 0 个「用户主桌面可感知」窗口。三代实现实测结论（2026-12-17 R08）：
        // ① with_visible(false)：窗口不可见，但 winit 不再派发渲染帧 →
        //    Screenshot 拿不到画面，30s 超时也不触发（update 不跑）→ 挂死。
        // ② 屏外定位 (-32000,-32000)：DWM 认为窗口不可渲染 → 同样挂死、
        //    PNG 缺失、退出码 -1（40s 被外部 Kill）。
        // 结论：窗口必须「正常可见 + 正常渲染」，隔离不能在窗口位/可见性上做。
        // 最终方案：验证侧用独立桌面（CreateDesktop）启动 todaycn —— 应用窗口
        // 创建在独立桌面对象 TodayV 上，正常渲染/出图；用户主桌面 EnumWindows
        // 枚举不到任何该进程窗口（桌面对象隔离）→ 主桌面零感知。应用层仅保留
        // 被动兜底：不抢焦点、不置顶（若隔离创建失败回退主桌面时也不遮挡用户）。
        viewport = viewport.with_active(false);
        if cfg!(windows) {
            viewport = viewport.with_window_level(egui::WindowLevel::AlwaysOnBottom);
        }
    }
    // TASK-04（DEF-03）：产品图标。today.ico 经 include_bytes! 编译进 exe，
    // 运行时不依赖 assets 目录；解析失败则保留默认图标。
    if let Some(icon) = product_icon() {
        viewport = viewport.with_icon(Arc::new(icon));
    }

    let options = eframe::NativeOptions {
        viewport,
        ..Default::default()
    };

    let _ = eframe::run_native("Today", options, Box::new(boxed));
}

fn make_app(
    ctx: &egui::Context,
    shot: Option<String>,
    launch: String,
) -> App {
    let mut app = App::new(ctx);
    app.shot = shot;
    app.launch_id = if store::valid_launch_id(&launch) {
        launch
    } else {
        store::launch_id()
    };
    app.shot_start = std::time::Instant::now();
    store::remember_launch(&app.launch_id);
    // one record per run, the way the original writes launch-<id>.json on every start
    app.data.save();
    app
}

/// Local wall-clock time as (year, month, day, seconds since midnight).
///
/// This rebuild calls GetLocalTime directly, so the schedule fires in the machine's own time
/// zone and follows daylight saving instead of a hard-coded UTC+8 offset. Using the wall
/// clock rather than UTC is our own choice — a schedule written as 每天 HH:MM means the clock
/// on the wall, and a fixed offset would drift twice a year.
///
/// The original is not the source of this. An earlier draft credited FUN_140003950, which is
/// update-result validation and recovery (ev_6b6a3a93); its decompilation reads update
/// markers and never a time-of-day, and no other function was found that reads the clock for
/// scheduling, because no scheduling code was located in TodayCN.exe at all.
fn now_local() -> (u32, u32, u32, u32) {
    let mut st = SYSTEMTIME::default();
    unsafe { GetLocalTime(&mut st) };
    (
        st.w_year as u32,
        st.w_month as u32,
        st.w_day as u32,
        st.w_hour as u32 * 3600 + st.w_minute as u32 * 60 + st.w_second as u32,
    )
}

/// The day stamp stored in `Task.last_fired`, as YYYY-MM-DD.
fn date_key(y: u32, m: u32, d: u32) -> String {
    format!("{:04}-{:02}-{:02}", y, m, d)
}

fn now_hm(now: (u32, u32, u32, u32)) -> String {
    format!("{:02}:{:02}", now.3 / 3600, (now.3 % 3600) / 60)
}

/// 构建 /v1/models URL，避免 base_url 已含 /v1 时出现 /v1/v1/models。
fn models_url(base_url: &str) -> String {
    let base = base_url.trim_end_matches('/');
    if base.ends_with("/v1") {
        format!("{base}/models")
    } else {
        format!("{base}/v1/models")
    }
}

/// 墙钟秒（unix epoch），用于删除确认 3 秒窗口计时。
fn wall_secs() -> f64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs_f64())
        .unwrap_or(0.0)
}

/// Turns a schedule string into seconds since local midnight.
///
/// Both halves are this rebuild's own choice. `每天 HH:MM` is a grammar it defines, not one
/// recovered from the original: no scheduling code was located in TodayCN.exe at all, so
/// there is nothing to copy a format from. FUN_140003950, which an earlier draft of this
/// file credited with it, is update-result validation and recovery — it reads a `.today-latest`
/// GUID and the `[update] id/result/build` keys, and knows nothing about clocks
/// (ev_6b6a3a93). "Seconds since local midnight" is likewise just the representation this
/// file finds convenient; the original has no counterpart.
///
/// It reads the last whitespace-separated token, splits it on `:`, parses both halves and
/// rejects h > 23 or m > 59. Anything else (empty, no colon, not numbers) returns None, and
/// `tick_schedule` skips that task. No window is computed here: this rebuild fires a task
/// once its time has passed rather than inside a five-second slot.
pub fn schedule_window(schedule: &str) -> Option<u32> {
    let spec = schedule.trim();
    let clock = spec
        .trim_start_matches("每天")
        .trim()
        .split_whitespace()
        .next_back()?;
    let (h, m) = clock.split_once(':')?;
    let h: u32 = h.trim().parse().ok()?;
    let m: u32 = m.trim().parse().ok()?;
    if h > 23 || m > 59 {
        return None;
    }
    Some(h * 3600 + m * 60)
}

/// 读取 PNG 文件 → ColorImage → TextureHandle。B-1 图片消息渲染用。
/// 解码失败返回 None（不阻塞 UI）。
fn load_png_texture(ctx: &egui::Context, path: &str) -> Option<egui::TextureHandle> {
    let bytes = std::fs::read(path).ok()?;
    let decoder = png::Decoder::new(std::io::Cursor::new(bytes));
    let mut reader = decoder.read_info().ok()?;
    let mut buf = vec![0u8; reader.output_buffer_size()];
    let info = reader.next_frame(&mut buf).ok()?;
    let (w, h) = (info.width as usize, info.height as usize);
    let img = match info.color_type {
        png::ColorType::Rgba => egui::ColorImage::from_rgba_unmultiplied([w, h], &buf[..w * h * 4]),
        png::ColorType::Rgb => {
            let mut rgba = Vec::with_capacity(w * h * 4);
            for p in buf[..w * h * 3].chunks_exact(3) {
                rgba.extend_from_slice(&[p[0], p[1], p[2], 255]);
            }
            egui::ColorImage::from_rgba_unmultiplied([w, h], &rgba)
        }
        _ => return None,
    };
    Some(ctx.load_texture("clip-paste", img, egui::TextureOptions::LINEAR))
}

fn save_png(path: &str, img: &egui::ColorImage) -> bool {
    if let Some(dir) = std::path::Path::new(path).parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    let file = match std::fs::File::create(path) {
        Ok(f) => f,
        Err(_) => return false,
    };
    let mut enc = png::Encoder::new(
        std::io::BufWriter::new(file),
        img.width() as u32,
        img.height() as u32,
    );
    enc.set_color(png::ColorType::Rgba);
    enc.set_depth(png::BitDepth::Eight);
    let mut w = match enc.write_header() {
        Ok(w) => w,
        Err(_) => return false,
    };
    let mut bytes = Vec::with_capacity(img.pixels.len() * 4);
    for p in &img.pixels {
        bytes.extend_from_slice(&[p.r(), p.g(), p.b(), p.a()]);
    }
    if w.write_image_data(&bytes).is_err() {
        return false;
    }
    // Write the trailing chunk and flush before the process exits.
    w.finish().is_ok()
}

#[cfg(test)]
mod icon_tests {
    use super::*;

    // TASK-04：today.ico 内嵌为 32bpp BGRA DIB，解析后应得到 256×256 RGBA，
    // 且 BGRA→RGBA 的字节交换确实发生（取一个不透明像素断言 B/R 通道区别）。
    #[test]
    fn product_icon_parses_256_bgra_as_rgba() {
        let icon = product_icon().expect("today.ico should parse");
        assert_eq!((icon.width, icon.height), (256, 256));
        assert_eq!(icon.rgba.len(), 256 * 256 * 4);
        // 图标底部是深紫（BG_BOT=(126,95,222)），底部中心像素应 opacity=255。
        // 取 (cx=128, y≈223) 处：紫色渐变区，round 角仍覆盖得到。
        let (x, y) = (128, 223);
        let i = (y * 256 + x) * 4;
        let (r, g, b, a) = (
            icon.rgba[i],
            icon.rgba[i + 1],
            icon.rgba[i + 2],
            icon.rgba[i + 3],
        );
        assert_eq!(a, 255, "底部紫色区应不透明");
        assert!(
            b > r,
            "BGRA→RGBA 转换后蓝色通道值应大于红色（原 BGRA 中蓝色在前）"
        );
        assert!(g > 50 && g < 200, "绿色通道应在渐变范围内");
        let _ = (r, g);
    }
}
