#![windows_subsystem = "windows"]
mod offscreen;
mod theme;

use eframe::egui::{self, Align, Align2, Color32, FontId, Frame, Id, Layout, Margin, RichText, Sense, Stroke, Vec2};
use std::time::Instant;

#[derive(Clone)]
struct Conversation { title: String, preview: String, messages: Vec<String> }

#[derive(Clone, Copy, PartialEq)]
enum Workspace { Chat, Dashboard, Tasks, Journal, Memory }

struct TodayApp {
    conversations: Vec<Conversation>,
    active: usize,
    workspace: Workspace,
    draft: String,
    sidebar_open: bool,
    compact_sidebar_open: bool,
    artifact_open: bool,
    settings_open: bool,
    search_open: bool,
    search: String,
    model: usize,
    status: String,
    last_change: Instant,
    first_run: bool,
}

impl Default for TodayApp {
    fn default() -> Self {
        Self {
            conversations: Vec::new(), active: 0, workspace: Workspace::Chat,
            draft: String::new(), sidebar_open: true, compact_sidebar_open: false, artifact_open: true,
            settings_open: false, search_open: false, search: String::new(), model: 0,
            status: "本地工作区 · 数据保存在此设备".into(),
            last_change: Instant::now(), first_run: true,
        }
    }
}

impl TodayApp {
    fn new_conversation(&mut self) {
        self.conversations.insert(0, Conversation { title: "新对话".into(), preview: "刚刚 · 尚无消息".into(), messages: Vec::new() });
        self.active = 0; self.workspace = Workspace::Chat; self.draft.clear();
        self.status = "已创建本地会话".into();
    }
    fn send(&mut self) {
        let value = self.draft.trim().to_owned();
        if value.is_empty() { return; } if self.active >= self.conversations.len() { self.new_conversation(); }
        if let Some(c) = self.conversations.get_mut(self.active) {
            if c.title == "新对话" { c.title = value.chars().take(24).collect(); }
            c.preview = format!("刚刚 · {}", value.chars().take(32).collect::<String>());
            c.messages.push(value);
        }
        self.draft.clear(); self.status = "消息已保存在本地草稿记录；未连接模型".into();
        self.last_change = Instant::now();
    }

    fn icon_button(ui: &mut egui::Ui, glyph: &str, tip: &str) -> egui::Response {
        ui.add_sized([34.0, 34.0], egui::Button::new(RichText::new(glyph).size(16.0).color(theme::color::ICON_SECONDARY)).frame(false)).on_hover_text(tip)
    }
    fn section_label(ui: &mut egui::Ui, s: &str) { ui.add_space(10.0); ui.label(RichText::new(s).size(11.0).strong().color(theme::color::TEXT_SECONDARY)); ui.add_space(4.0); }

    fn sidebar(&mut self, ui: &mut egui::Ui) {
        ui.add_space(10.0);
        ui.horizontal(|ui| {
            ui.add_space(10.0);
            ui.label(RichText::new("today").size(20.0).strong().color(theme::color::TEXT_PRIMARY));
            ui.label(RichText::new("私人版").size(11.0).color(theme::color::TEXT_SECONDARY));
        });
        ui.add_space(12.0);
        ui.horizontal(|ui| {
            ui.add_space(8.0);
            if ui.add_sized([ui.available_width()-16.0, 36.0], egui::Button::new(RichText::new("＋  新建对话").size(13.0).color(theme::color::ON_ACCENT)).fill(theme::color::ACCENT)).clicked() { self.new_conversation(); }
        });
        ui.add_space(4.0);
        ui.horizontal(|ui| {
            ui.add_space(8.0);
            if ui.add_sized([ui.available_width()-16.0, 34.0], egui::Button::new(RichText::new("⌕  搜索会话").color(theme::color::TEXT_SECONDARY)).frame(false)).clicked() { self.search_open = !self.search_open; }
        });
        if self.search_open {
            ui.add_space(2.0);
            ui.add(egui::TextEdit::singleline(&mut self.search).hint_text("按标题筛选").desired_width(ui.available_width()-18.0));
        }
        Self::section_label(ui, "工作区");
        for (label, icon, target) in [("对话", "◌", Workspace::Chat), ("概览", "▦", Workspace::Dashboard), ("任务", "✓", Workspace::Tasks), ("日记", "▤", Workspace::Journal), ("记忆", "◈", Workspace::Memory)] {
            let selected = self.workspace == target;
            let response = ui.add_sized([ui.available_width(), 34.0], egui::Button::new(RichText::new(format!("  {}   {}", icon, label)).size(13.0).color(if selected {theme::color::TEXT_PRIMARY} else {theme::color::TEXT_SECONDARY})).fill(if selected {theme::color::BACKGROUND_MUTED} else {Color32::TRANSPARENT}));
            if response.clicked() { self.workspace = target; self.settings_open = false; }
        }
        Self::section_label(ui, "最近会话");
        if self.conversations.is_empty() {
            ui.label(RichText::new("会话会显示在这里").size(12.0).color(theme::color::TEXT_SECONDARY));
            ui.label(RichText::new("新建对话即可开始，内容仅保存在本机。 ").size(11.0).color(theme::color::TEXT_DISABLED));
        } else {
            let query = self.search.to_lowercase();
            let matches: Vec<usize> = self.conversations.iter().enumerate().filter(|(_, c)| query.is_empty() || c.title.to_lowercase().contains(&query)).map(|(i,_)| i).collect();
            if matches.is_empty() { ui.label(RichText::new("没有匹配的会话").size(12.0).color(theme::color::TEXT_SECONDARY)); }
            for i in matches {
                let c = &self.conversations[i];
                let response = ui.add_sized([ui.available_width(), 44.0], egui::Button::new(RichText::new(format!("  {}\n  {}", c.title, c.preview)).size(11.5).color(if i == self.active {theme::color::TEXT_PRIMARY} else {theme::color::TEXT_SECONDARY})).fill(if i == self.active {theme::color::BACKGROUND_MUTED} else {Color32::TRANSPARENT}));
                if response.clicked() { self.active = i; self.workspace = Workspace::Chat; }
            }
        }
        ui.with_layout(Layout::bottom_up(Align::Min), |ui| {
            ui.add_space(6.0);
            ui.horizontal(|ui| {
                ui.add_space(8.0);
                let settings = ui.add_sized([ui.available_width()-16.0, 38.0], egui::Button::new(RichText::new("⚙  设置").size(13.0).color(theme::color::TEXT_SECONDARY)).frame(false));
                if settings.clicked() { self.settings_open = true; }
            });
            ui.horizontal(|ui| { ui.add_space(13.0); ui.label(RichText::new("本地模式").size(11.0).color(theme::color::TEXT_SECONDARY)); ui.label(RichText::new("●").size(9.0).color(theme::color::SUCCESS)); });
            ui.add_space(10.0);
        });
    }

    fn chat(&mut self, ui: &mut egui::Ui) {
        let width = ui.available_width();
        let compact_screen = ui.ctx().screen_rect().width() < 680.0;
        ui.horizontal(|ui| {
            if compact_screen {
                if Self::icon_button(ui, "☰", "展开会话侧栏").clicked() { self.compact_sidebar_open = true; }
                ui.label(RichText::new("Today").size(14.0).strong().color(theme::color::TEXT_PRIMARY));
            } else {
                if Self::icon_button(ui, "☰", if self.sidebar_open {"收起会话侧栏"} else {"展开会话侧栏"}).clicked() { self.sidebar_open = !self.sidebar_open; }
                ui.label(RichText::new(if self.active < self.conversations.len() { self.conversations[self.active].title.as_str() } else { "Today" }).size(14.0).strong().color(theme::color::TEXT_PRIMARY));
            }
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                if !compact_screen && Self::icon_button(ui, "▣", if self.artifact_open {"关闭工作面板"} else {"打开工作面板"}).clicked() { self.artifact_open = !self.artifact_open; }
                if Self::icon_button(ui, "…", "更多操作").clicked() { self.status = "更多操作可在会话条目菜单中使用".into(); }
            });
        });
        ui.separator();
        let avail = ui.available_size();
        let compact = compact_screen || avail.y < 500.0;
        let composer_h: f32 = (if compact { 104.0_f32 } else { 128.0_f32 }).min((avail.y * 0.38).max(96.0));
        let content_h = (avail.y - composer_h - 6.0).max(64.0);
        egui::ScrollArea::vertical().id_source("chat_messages").auto_shrink([false,false]).max_height(content_h).show(ui, |ui| {
            ui.add_space(if compact { 8.0 } else { 20.0 });
            let inner = ui.available_width().min(theme::size::CONTENT_MAX);
            ui.allocate_ui_with_layout(Vec2::new(inner, ui.available_height()), Layout::top_down(Align::Min), |ui| {
        let messages = self.conversations.get(self.active).map(|c| c.messages.clone()).unwrap_or_default();
        let has_messages = !messages.is_empty();
        if !has_messages {
                    if !compact {
                        ui.add_space((content_h * 0.19).clamp(20.0, 110.0));
                    }
                    ui.vertical_centered(|ui| {
                        ui.label(RichText::new("今天，想先处理什么？").size(if compact { 20.0 } else { 27.0 }).strong().color(theme::color::TEXT_PRIMARY));
                        if !compact {
                            ui.add_space(8.0);
                            ui.label(RichText::new("写下一个问题或任务，内容会留在这台设备上。可先用本地草稿整理思路。 ").size(13.0).color(theme::color::TEXT_SECONDARY));
                        }
                    });
                    if !compact {
                        ui.add_space(28.0);
                        ui.horizontal_wrapped(|ui| {
                            ui.add_space(8.0);
                            for (title, sub) in [("整理今天的优先事项", "把待办梳理成清晰顺序"), ("写一段日记", "记录今天值得记住的事"), ("回顾近期计划", "从本地任务开始检查") ] {
                                let (rect, response) = ui.allocate_exact_size(Vec2::new((ui.available_width()-16.0).min(205.0), 66.0), Sense::click());
                                ui.painter().rect_filled(rect, theme::rounding(theme::radius::CONTAINER), theme::color::BACKGROUND_SURFACE);
                                ui.painter().rect_stroke(rect, theme::rounding(theme::radius::CONTAINER), theme::stroke());
                                ui.painter().text(rect.left_top()+Vec2::new(13.0,15.0), Align2::LEFT_CENTER, title, FontId::proportional(12.5), theme::color::TEXT_PRIMARY);
                                ui.painter().text(rect.left_bottom()+Vec2::new(13.0,-15.0), Align2::LEFT_CENTER, sub, FontId::proportional(10.5), theme::color::TEXT_SECONDARY);
                                if response.clicked() { self.draft = format!("{}：", title); }
                                if response.hovered() { ui.painter().rect_stroke(rect, theme::rounding(theme::radius::CONTAINER), Stroke::new(1.0_f32, theme::color::BORDER_EMPHASIZED)); }
                                ui.add_space(8.0);
                            }
                        });
                        ui.add_space(25.0);
                        ui.vertical_centered(|ui| ui.label(RichText::new("离线可用 · 不会请求外部服务").size(11.0).color(theme::color::TEXT_DISABLED)));
                    }
                } else {
                    ui.add_space(18.0);
                    let mut remove_index = None;
                    let mut quote_message: Option<String> = None;
                    for (index, message) in messages.iter().enumerate() {
                        ui.with_layout(Layout::right_to_left(Align::Min), |ui| {
                            Frame::none().fill(theme::color::ACCENT_MUTED).inner_margin(Margin::symmetric(14.0, 10.0)).show(ui, |ui| {
                                ui.set_max_width(ui.available_width().min(500.0));
                                ui.label(RichText::new(message).size(14.0).color(theme::color::TEXT_PRIMARY));
                            });
                        });
                        ui.add_space(14.0);
                        ui.horizontal(|ui| {
                            ui.label(RichText::new("本地草稿").size(11.0).strong().color(theme::color::TEXT_SECONDARY));
                            ui.label(RichText::new("未连接模型 · 此内容未发送到网络").size(11.0).color(theme::color::TEXT_DISABLED));
                            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                                if Self::icon_button(ui, "⌫", "删除本条草稿").clicked() { remove_index = Some(index); }
                                if Self::icon_button(ui, "⧉", "复制").clicked() { ui.ctx().copy_text(message.clone()); self.status = "已复制到剪贴板".into(); }
                                if Self::icon_button(ui, "↩", "引用到输入框").clicked() { quote_message = Some(message.clone()); }
                            });
                        });
                        ui.add_space(20.0);
                    }
                    if let Some(index) = remove_index { if let Some(c) = self.conversations.get_mut(self.active) { c.messages.remove(index); c.preview = c.messages.last().map(|m| format!("刚刚 · {}", m.chars().take(32).collect::<String>())).unwrap_or_else(|| "刚刚 · 尚无消息".into()); } }
                    if let Some(message) = quote_message { self.draft = format!("> {}\n\n", message); self.status = "已引用到本地输入框，可继续编辑".into(); }
                }
            });
        });
        ui.with_layout(Layout::bottom_up(Align::Min), |ui| {
            ui.add_space(4.0);
            let frame = Frame::none().fill(theme::color::BACKGROUND_SURFACE).stroke(theme::emphasized_stroke()).inner_margin(Margin::same(if compact { 8.0 } else { 12.0 }));
            frame.show(ui, |ui| {
                let id=Id::new("compose"); let enter=ui.memory(|m|m.has_focus(id)) && ui.input_mut(|i|i.consume_key(egui::Modifiers::NONE,egui::Key::Enter)); ui.add(egui::TextEdit::multiline(&mut self.draft).id(id).hint_text("给 Today 写点什么…").desired_rows(2).desired_width(ui.available_width()).frame(false));
                ui.horizontal(|ui| {
                    if enter { self.send(); } if Self::icon_button(ui, "＋", "添加本地附件（尚未选择文件）").clicked() { self.status = "附件将在文件选择接入后添加；当前不会读取外部文件".into(); }
                    let model_label = ["平衡", "快速", "深入"][self.model];
                    egui::ComboBox::from_id_source("model_tier").selected_text(RichText::new(format!("{}  ▾", model_label)).size(11.5).color(theme::color::TEXT_SECONDARY)).width(90.0).show_ui(ui, |ui| { for (i, name) in ["平衡", "快速", "深入"].iter().enumerate() { if ui.selectable_label(self.model == i, *name).clicked() { self.model = i; } } });
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        let enabled = !self.draft.trim().is_empty();
                        let button = ui.add_enabled(enabled, egui::Button::new(RichText::new("↑").size(16.0).strong().color(if enabled {theme::color::ON_ACCENT} else {theme::color::TEXT_DISABLED})).fill(if enabled {theme::color::ACCENT} else {theme::color::BACKGROUND_MUTED}).min_size(Vec2::splat(36.0)));
                        if button.on_hover_text("保存在本地草稿（Enter 发送，Shift+Enter 换行）").clicked() { self.send(); }
                    });
                });
            });
            ui.add_space(5.0);
            ui.vertical_centered(|ui| ui.label(RichText::new("本地草稿模式 · 不会连接或调用 AI 服务").size(10.5).color(theme::color::TEXT_DISABLED)));
        });

        let _ = width;
    }

    fn artifact(&mut self, ui: &mut egui::Ui) {
        ui.horizontal(|ui| {
            ui.label(RichText::new(if self.workspace == Workspace::Dashboard {"今日概览"} else {"工作面板"}).size(14.0).strong().color(theme::color::TEXT_PRIMARY));
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| if Self::icon_button(ui, "×", "关闭工作面板").clicked() { self.artifact_open = false; });
        });
        let compact = ui.available_height() < 560.0;
        ui.add_space(8.0);
        ui.label(RichText::new("本机工作区").size(11.0).strong().color(theme::color::TEXT_SECONDARY));
        ui.add_space(6.0);
        let card_height = if compact { 62.0 } else { 82.0 };
        let (rect, _) = ui.allocate_exact_size(Vec2::new(ui.available_width(), card_height), Sense::hover());
        ui.painter().rect_filled(rect, theme::rounding(theme::radius::CONTAINER), theme::color::BACKGROUND_MUTED);
        ui.painter().text(rect.left_top()+Vec2::new(13.0,if compact { 15.0 } else { 19.0 }), Align2::LEFT_CENTER, "当前会话", FontId::proportional(11.0), theme::color::TEXT_SECONDARY);
        ui.painter().text(rect.left_top()+Vec2::new(13.0,if compact { 40.0 } else { 46.0 }), Align2::LEFT_CENTER, format!("{:02} 条本地草稿", self.conversations.get(self.active).map(|c| c.messages.len()).unwrap_or(0)), FontId::proportional(17.0), theme::color::TEXT_PRIMARY);
        ui.add_space(if compact { 8.0 } else { 20.0 });
        ui.label(RichText::new("快捷入口").size(11.0).strong().color(theme::color::TEXT_SECONDARY));
        ui.add_space(4.0);
        for (label, target) in [("任务与提醒", Workspace::Tasks), ("日记", Workspace::Journal), ("记忆", Workspace::Memory)] {
            let r = ui.add_sized([ui.available_width(), if compact { 30.0 } else { 38.0 }], egui::Button::new(RichText::new(format!("{}    ›", label)).size(12.5).color(theme::color::TEXT_PRIMARY)).frame(false));
            if r.clicked() { self.workspace = target; }
        }
        if compact {
            ui.add_space(4.0);
            let r = ui.add_sized([ui.available_width(), 32.0], egui::Button::new(RichText::new("打开设置  ›").size(12.0).color(theme::color::TEXT_ACCENT)).frame(false));
            if r.clicked() { self.settings_open = true; self.artifact_open = false; }
            return;
        }
        ui.add_space(15.0);
        ui.separator(); ui.add_space(12.0);
        ui.label(RichText::new("离线状态").size(11.0).strong().color(theme::color::TEXT_SECONDARY));
        ui.add_space(8.0);
        ui.label(RichText::new("未配置模型服务").size(13.0).strong().color(theme::color::TEXT_PRIMARY));
        ui.add_space(4.0);
        ui.label(RichText::new("Today 当前仅提供本地草稿与工作区界面。可在设置中查看本地配置入口。 ").size(11.5).color(theme::color::TEXT_SECONDARY));
        ui.add_space(10.0);
        if ui.button(RichText::new("打开设置").size(12.0).color(theme::color::TEXT_ACCENT)).clicked() { self.settings_open = true; }
        ui.with_layout(Layout::bottom_up(Align::Min), |ui| { ui.label(RichText::new("数据仅保存在此设备").size(10.5).color(theme::color::TEXT_DISABLED)); });
    }

    fn workspace_page(&mut self, ui: &mut egui::Ui) {
        let (title, desc, action) = match self.workspace {
            Workspace::Dashboard => ("今日概览", "从本机开始整理你的工作，不依赖网络。", "新建一条任务"),
            Workspace::Tasks => ("任务与提醒", "任务尚未创建。先写下下一步，后续可补充时间与提醒。", "创建任务"),
            Workspace::Journal => ("日记", "今天还没有日记。记录一件具体的小事，作为本地日记的第一条。", "写今天的日记"),
            Workspace::Memory => ("记忆", "记忆库为空。你可以先添加一条希望 Today 在本机记住的偏好。", "添加记忆"),
            _ => ("Today", "开始一个新的本地工作区。", "新建对话"),
        };
        ui.add_space(20.0);
        ui.horizontal(|ui| { if Self::icon_button(ui, "☰", "收起或展开侧栏").clicked() { self.sidebar_open = !self.sidebar_open; } ui.label(RichText::new(title).size(16.0).strong()); });
        ui.separator();
        ui.vertical_centered(|ui| {
            ui.add_space((ui.available_height()*0.27).max(55.0));
            ui.label(RichText::new(title).size(25.0).strong().color(theme::color::TEXT_PRIMARY));
            ui.add_space(10.0);
            ui.label(RichText::new(desc).size(13.0).color(theme::color::TEXT_SECONDARY));
            ui.add_space(22.0);
            if ui.add_sized([170.0, 38.0], egui::Button::new(RichText::new(action).color(theme::color::ON_ACCENT)).fill(theme::color::ACCENT)).clicked() {
                if self.workspace == Workspace::Dashboard || self.workspace == Workspace::Tasks { self.status = "已打开任务草稿入口；任务存储尚未配置".into(); }
                else if self.workspace == Workspace::Journal { self.workspace = Workspace::Chat; self.draft = "今天的日记：".into(); }
                else if self.workspace == Workspace::Memory { self.status = "记忆草稿入口已准备；不会自动保存账户信息".into(); }
                else { self.new_conversation(); }
            }
            ui.add_space(12.0);
            ui.label(RichText::new("当前数据仅保存在本机 · 未连接外部服务").size(11.0).color(theme::color::TEXT_DISABLED));
        });
    }

    fn settings(&mut self, ctx: &egui::Context) {
        egui::CentralPanel::default().frame(Frame::none().fill(theme::color::BACKGROUND_BODY)).show(ctx, |ui| {
            egui::ScrollArea::vertical().auto_shrink([false,false]).show(ui, |ui| {
            ui.add_space(24.0);
            ui.horizontal(|ui| { ui.add_space(24.0); if Self::icon_button(ui, "←", "返回工作区").clicked() { self.settings_open = false; } ui.label(RichText::new("设置").size(23.0).strong().color(theme::color::TEXT_PRIMARY)); });
            ui.add_space(8.0);
            ui.horizontal(|ui| { ui.add_space(70.0); ui.vertical(|ui| {
                ui.label(RichText::new("偏好设置").size(16.0).strong()); ui.add_space(5.0); ui.label(RichText::new("这些设置仅影响本机 Today 界面。没有配置 API，也不会发起请求。 ").size(12.0).color(theme::color::TEXT_SECONDARY)); ui.add_space(24.0);
                ui.separator(); ui.add_space(12.0); ui.label(RichText::new("外观").size(14.0).strong()); ui.add_space(10.0);
                ui.horizontal(|ui| { ui.vertical(|ui| { ui.label(RichText::new("主题").size(13.0)); ui.label(RichText::new("Neutral · 克制中性色").size(11.0).color(theme::color::TEXT_SECONDARY)); }); ui.with_layout(Layout::right_to_left(Align::Center), |ui| { egui::ComboBox::from_id_source("theme_settings").selected_text("浅色").show_ui(ui, |ui| { let _ = ui.selectable_label(true,"浅色"); let _ = ui.selectable_label(false,"跟随系统"); }); }); });
                ui.add_space(16.0); ui.separator(); ui.add_space(12.0); ui.label(RichText::new("本地数据").size(14.0).strong()); ui.add_space(10.0);
                ui.label(RichText::new("会话草稿").size(13.0)); ui.label(RichText::new("当前运行期间保留在内存中；重启持久化仍待接入。不会同步到云端。 ").size(11.0).color(theme::color::TEXT_SECONDARY));
                ui.add_space(16.0); ui.separator(); ui.add_space(12.0); ui.label(RichText::new("模型服务").size(14.0).strong()); ui.add_space(7.0);
                ui.label(RichText::new("未配置 · 网络调用已关闭").size(12.0).color(theme::color::TEXT_SECONDARY)); ui.add_space(4.0); ui.label(RichText::new("API 配置表单将在本地设置模块接入后启用；此版本不会发送请求。 ").size(11.0).color(theme::color::TEXT_SECONDARY));
                ui.add_space(24.0); if ui.button("完成").clicked() { self.settings_open = false; }
            }); });
            });
        });
    }
}

impl eframe::App for TodayApp { fn update(&mut self,ctx:&egui::Context,_:&mut eframe::Frame){self.paint(ctx)} } impl TodayApp { fn paint(&mut self,ctx:&egui::Context){
        if ctx.input(|i| i.key_pressed(egui::Key::N) && i.modifiers.command) { self.new_conversation(); }
        if ctx.input(|i| i.key_pressed(egui::Key::K) && i.modifiers.command) { self.search_open = true; self.sidebar_open = true; }
        let width = ctx.screen_rect().width();
        let page = std::env::var("TODAY_SCREENSHOT_PAGE").unwrap_or_default();
        if ctx.input(|i| i.key_pressed(egui::Key::Escape)) {
            if self.settings_open { self.settings_open = false; }
            else if self.compact_sidebar_open { self.compact_sidebar_open = false; }
            else if width < 980.0 && self.artifact_open { self.artifact_open = false; }
        }
        if self.settings_open { self.settings(ctx); return; }
        if width < 760.0 && page != "artifact" { self.artifact_open = false; }
        if width >= 680.0 {
            egui::SidePanel::left("sidebar").resizable(true).default_width(theme::size::SIDEBAR).width_range(210.0..=300.0).show_animated(ctx, self.sidebar_open, |ui| self.sidebar(ui));
        }
        if width < 680.0 && self.compact_sidebar_open {
            egui::Area::new(Id::new("compact_sidebar")).fixed_pos(egui::pos2(0.0, 0.0)).show(ctx, |ui| {
                Frame::popup(&ctx.style()).fill(theme::color::BACKGROUND_SURFACE).stroke(theme::emphasized_stroke()).inner_margin(Margin::same(8.0)).show(ui, |ui| {
                    ui.set_width((width * 0.82).min(280.0));
                    ui.horizontal(|ui| {
                        ui.label(RichText::new("today").size(18.0).strong().color(theme::color::TEXT_PRIMARY));
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| { if Self::icon_button(ui, "×", "关闭会话侧栏").clicked() { self.compact_sidebar_open = false; } });
                    });
                    ui.separator();
                    if ui.add_sized([ui.available_width(), 36.0], egui::Button::new(RichText::new("＋  新建对话").color(theme::color::ON_ACCENT)).fill(theme::color::ACCENT)).clicked() { self.new_conversation(); self.compact_sidebar_open = false; }
                    ui.add_space(8.0);
                    Self::section_label(ui, "工作区");
                    for (label, target) in [("对话", Workspace::Chat), ("概览", Workspace::Dashboard), ("任务", Workspace::Tasks), ("日记", Workspace::Journal), ("记忆", Workspace::Memory)] {
                        if ui.add_sized([ui.available_width(), 34.0], egui::Button::new(label).frame(false)).clicked() { self.workspace = target; self.compact_sidebar_open = false; }
                    }
                });
            });
        }
        if width >= 980.0 && self.artifact_open {
            egui::SidePanel::right("artifact").resizable(true).default_width(theme::size::ARTIFACT).width_range(260.0..=360.0).frame(Frame::none().fill(theme::color::BACKGROUND_SURFACE).stroke(Stroke::new(1.0_f32,theme::color::BORDER)).inner_margin(Margin::same(16.0))).show(ctx, |ui| self.artifact(ui));
        }
        egui::CentralPanel::default().frame(Frame::none().fill(theme::color::BACKGROUND_SURFACE).inner_margin(Margin::symmetric(if ctx.screen_rect().width() < 680.0 { 12.0 } else { 20.0 }, 14.0))).show(ctx, |ui| {
            if width < 680.0 && self.workspace != Workspace::Chat {
                ui.horizontal(|ui| {
                    if Self::icon_button(ui, "☰", "展开会话侧栏").clicked() { self.compact_sidebar_open = true; }
                    ui.label(RichText::new("Today").size(14.0).strong().color(theme::color::TEXT_PRIMARY));
                });
                ui.separator();
            }
            if self.workspace == Workspace::Chat { self.chat(ui); } else { self.workspace_page(ui); }

            ui.with_layout(Layout::bottom_up(Align::Min), |ui| { ui.label(RichText::new(&self.status).size(10.0).color(theme::color::TEXT_DISABLED)); });
        });
        if self.artifact_open && width < 760.0 {
            egui::Area::new(Id::new("artifact_compact")).anchor(Align2::CENTER_CENTER, Vec2::ZERO).show(ctx, |ui| {
                Frame::popup(&ctx.style()).fill(theme::color::BACKGROUND_POPOVER).stroke(theme::emphasized_stroke()).inner_margin(Margin::same(14.0)).show(ui, |ui| {
                    ui.set_width((width - 48.0).max(280.0));
                    ui.allocate_ui_with_layout(Vec2::new(ui.available_width(), (ctx.screen_rect().height() - 56.0).max(220.0)), Layout::top_down(Align::Min), |ui| {
                        egui::ScrollArea::vertical().auto_shrink([false, false]).show(ui, |ui| self.artifact(ui));
                    });
                });
            });
        }
        if self.artifact_open && (760.0..980.0).contains(&width) {
            egui::Area::new(Id::new("artifact_drawer")).anchor(Align2::RIGHT_TOP, Vec2::new(-12.0, 58.0)).show(ctx, |ui| {
                Frame::popup(&ctx.style()).fill(theme::color::BACKGROUND_POPOVER).stroke(theme::emphasized_stroke()).inner_margin(Margin::same(14.0)).show(ui, |ui| {
                    ui.set_width(250.0);
                    ui.allocate_ui_with_layout(Vec2::new(ui.available_width(), (ctx.screen_rect().height() - 72.0).max(220.0)), Layout::top_down(Align::Min), |ui| {
                        egui::ScrollArea::vertical().auto_shrink([false, false]).show(ui, |ui| self.artifact(ui));
                    });
                });
            });
        }
        if self.first_run {
            egui::Window::new("首次使用 · 本地模式").collapsible(false).resizable(false).anchor(Align2::CENTER_CENTER, Vec2::ZERO).show(ctx, |ui| {
                ui.set_min_width(if width < 680.0 { 330.0_f32.min(width - 28.0) } else { 360.0 });
                ui.label(RichText::new("欢迎使用 Today 私人版").size(20.0).strong().color(theme::color::TEXT_PRIMARY));
                ui.add_space(8.0); ui.label(RichText::new("当前为本地界面预览。不会联网，也不会请求 API。会话内容尚未持久化，关闭程序后将清空。 ").size(12.0).color(theme::color::TEXT_SECONDARY));
                ui.add_space(14.0); ui.horizontal(|ui| { if ui.button("先看看工作区").clicked() { self.first_run = false; } if ui.button("打开设置").clicked() { self.first_run = false; self.settings_open = true; } });
            });
        }
        let fade = ((Instant::now() - self.last_change).as_secs_f32() / 0.18).min(1.0);
        if fade < 1.0 { ctx.request_repaint(); }
    }
}

fn main() -> eframe::Result<()> {
    let args: Vec<String> = std::env::args().collect();
    if args.iter().any(|arg| arg.starts_with("--screenshot")) { if let Err(e)=offscreen::capture(&args){eprintln!("{e}");std::process::exit(2)} return Ok(());
    }
    let options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default().with_title("Today 私人版").with_inner_size([1195.0, 799.0]).with_min_inner_size([600.0, 400.0]),
        ..Default::default()
    };
    eframe::run_native("Today 私人版", options, Box::new(|cc| {theme::apply(&cc.egui_ctx); Ok(Box::<TodayApp>::default())}))
}





