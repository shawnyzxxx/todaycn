use super::*;
use serde::{Deserialize, Serialize};

#[derive(Default, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Endpoint {
    url: String,
    model: String,
}
impl Endpoint {
    fn validate(&self) -> Result<(), &'static str> {
        if self.url.is_empty() && self.model.is_empty() {
            return Ok(());
        }
        let Some(authority) = self
            .url
            .strip_prefix("https://")
            .and_then(|s| s.split('/').next())
        else {
            return Err("服务地址须以 https:// 开头。");
        };
        if authority.is_empty()
            || authority.ends_with(':')
            || self.url.contains(['@', '?', '#', '\\'])
            || self
                .url
                .chars()
                .any(|v| v.is_control() || v.is_whitespace())
        {
            return Err("请输入完整主机名，不含凭据、空格、查询参数或片段。");
        }
        // request_url only parses the string. Never execute the request.
        let parsed = ureq::request("GET", &self.url)
            .request_url()
            .map_err(|_| "请检查主机名和端口格式。")?;
        if parsed.host().is_empty() || parsed.port() == Some(0) {
            return Err("请检查主机名和端口。");
        }
        if self.model.is_empty()
            || self
                .model
                .chars()
                .any(|v| v.is_whitespace() || v.is_control())
        {
            return Err("请填写不含空格的模型标识。");
        }
        Ok(())
    }
}

#[derive(Default)]
pub struct Preferences {
    pub tab: usize,
    draft: Option<Endpoint>,
    error: Option<&'static str>,
    copied: Option<Instant>,
}
const TABS: [&str; 3] = ["通用", "API 配置", "数据与隐私"];
fn group(ui: &mut Ui, name: &str) {
    ui.add_space(16.);
    ui.label(RichText::new(name).size(16.).strong());
}
fn choices(ui: &mut Ui, tab: &mut usize) {
    for (i, name) in TABS.iter().enumerate() {
        let active = *tab == i;
        if ui
            .add(
                Button::new(RichText::new(*name).color(if active {
                    c::ACCENT
                } else {
                    c::TEXT_PRIMARY
                }))
                .min_size(vec2(112., 36.))
                .fill(if active {
                    c::BACKGROUND_BODY
                } else {
                    c::BACKGROUND_SURFACE
                }),
            )
            .clicked()
        {
            *tab = i;
        }
    }
}
impl TodayApp {
    fn send_pref(&mut self, ui: &mut Ui) {
        ui.horizontal(|ui| {
            theme::choice_style(ui);
            for (ctrl, name) in [(false, "Enter 发送"), (true, "Ctrl+Enter 发送")] {
                if ui
                    .radio_value(&mut self.db.ctrl_enter, ctrl, name)
                    .changed()
                {
                    self.store.dirty()
                }
            }
        });
        ui.label(muted(if self.db.ctrl_enter {
            "Enter 换行。"
        } else {
            "Shift+Enter 换行。"
        }));
    }
    fn general_settings(&mut self, ui: &mut Ui, compact: bool) {
        if compact {
            ui.spacing_mut().item_spacing.y = theme::space::XXS;
            ui.label(RichText::new("对话").size(16.).strong());
        } else {
            group(ui, "对话");
        }
        self.send_pref(ui);
        ui.horizontal(|ui| {
            ui.label("当前档位");
            for (i, name) in TIERS.iter().enumerate() {
                if ui.selectable_value(&mut self.db.model, i, *name).changed() {
                    self.store.dirty();
                }
            }
        });
        ui.label(muted("档位随消息保存，不触发模型调用。"));
        group(ui, "窗口");
        let mut window_options = |ui: &mut Ui| {
            theme::choice_style(ui);
            let nav = ui.checkbox(&mut self.db.hide_nav, "收起桌面侧栏");
            let panel = ui.checkbox(&mut self.db.hide_panel, "隐藏宽屏工作面板");
            if nav.changed() || panel.changed() {
                self.store.dirty();
            }
        };
        if compact {
            ui.horizontal_wrapped(window_options);
        } else {
            ui.scope(&mut window_options);
        }
        let shortcuts = [
            ("Ctrl + N", "新建对话"),
            ("Ctrl + K", "搜索会话"),
            ("Ctrl + B", "切换侧栏"),
            ("Ctrl + ,", "打开设置"),
            ("Esc", "返回或取消"),
        ];
        let list = |ui: &mut Ui| {
            let columns = if ui.available_width() >= 440. { 2 } else { 1 };
            Grid::new("shortcut_guide")
                .spacing(vec2(theme::space::MD, theme::space::SM))
                .min_col_width(84.)
                .show(ui, |ui| {
                    for (i, (keys, action)) in shortcuts.iter().enumerate() {
                        ui.label(RichText::new(*keys).monospace().color(c::TEXT_SECONDARY));
                        ui.label(*action);
                        if (i + 1) % columns == 0 || i + 1 == shortcuts.len() {
                            ui.end_row();
                        }
                    }
                });
        };
        if ui.available_height() < 156. {
            ui.add_space(theme::space::XS);
            CollapsingHeader::new("快捷键").show(ui, list);
        } else {
            group(ui, "快捷键");
            list(ui);
        }
    }
    pub(super) fn preferences(&mut self, ui: &mut Ui) {
        if !self.db.onboarded {
            let ui = &mut centered(ui, 464.);
            ui.add_space(((ui.available_height() - 300.) * 0.43).max(0.));
            ui.horizontal(|ui| {
                self.show_brand(ui);
                ui.label(RichText::new("Today   /   私人版").size(15.).strong());
            });
            ui.add_space(8.);
            ui.heading("从你的第一条记录开始");
            ui.label("内容仅保存在这台电脑上，当前未连接模型服务。");
            group(ui, "选择发送方式");
            self.send_pref(ui);
            ui.add_space(16.);
            if primary(ui, "进入工作区", true) {
                self.db.onboarded = true;
                self.settings_open = false;
                self.store.dirty();
                self.focus_draft = true;
            }
            return;
        }
        let ui = &mut centered(ui, 880.);
        let slim = ui.available_width() < 700.;
        ui.horizontal(|ui| {
            if Glyph::Back.button(ui, "返回工作区 · Esc").clicked() {
                self.settings_open = false;
            }
            ui.heading("设置");
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                let status = if !self.store.error.is_empty() {
                    "未能保存"
                } else if self
                    .prefs
                    .draft
                    .as_ref()
                    .is_some_and(|e| *e != self.db.endpoint)
                {
                    "API 配置未保存"
                } else if self.store.waiting() {
                    "正在保存…"
                } else {
                    "仅此设备"
                };
                ui.label(muted(status));
            });
        });
        ui.add_space(if slim { 4. } else { 20. });
        if slim {
            ui.horizontal_wrapped(|ui| choices(ui, &mut self.prefs.tab));
            ui.add_space(4.);
        }
        let mut r = ui.available_rect_before_wrap();
        if !slim {
            let mut nav = r;
            nav.max.x = nav.left() + 150.;
            choices(&mut child(ui, nav, "tabs"), &mut self.prefs.tab);
            r.min.x += 180.;
        }
        let tab = self.prefs.tab;
        ScrollArea::vertical()
            .id_source(("settings", tab))
            .auto_shrink([false, false])
            .show(&mut child(ui, r, "preferences"), |ui| {
                if !slim {
                    ui.label(RichText::new(TABS[tab]).size(20.).strong());
                }
                match tab {
                    0 => self.general_settings(ui, slim),
                    1 => {
                        let e = self.prefs.draft.get_or_insert_with(|| self.db.endpoint.clone());
                        ui.label(muted("只保存服务地址和模型标识，不收集密钥，也不连接服务。"));
                        for (title, value, limit) in [
                            ("服务地址", &mut e.url, 512),
                            ("模型标识", &mut e.model, 128),
                        ] {
                            ui.label(title);
                            if ui
                                .add(TextEdit::singleline(value).char_limit(limit).desired_width(f32::INFINITY).margin(Margin::same(8.)))
                                .changed()
                            {
                                self.prefs.error = None;
                            }
                        }
                        let changed = *e != self.db.endpoint;
                        ui.horizontal(|ui| {
                            if primary(ui, "校验并保存", changed) {
                                e.url = e.url.trim().into();
                                e.model = e.model.trim().into();
                                self.prefs.error = e.validate().err();
                                if self.prefs.error.is_none() {
                                    self.db.endpoint = e.clone();
                                    self.store.dirty();
                                }
                            }
                            if ui.add_enabled(changed, Button::new("还原")).clicked() {
                                *e = self.db.endpoint.clone();
                                self.prefs.error = None;
                            }
                            if ui.add_enabled(!e.url.is_empty() || !e.model.is_empty(), Button::new("清空")).clicked() {
                                *e = Endpoint::default();
                                self.prefs.error = None;
                            }
                        });
                        if let Some(error) = self.prefs.error {
                            ui.colored_label(c::ERROR, error);
                        } else {
                            ui.label(muted(if *e != self.db.endpoint {
                                if e.url.is_empty() && e.model.is_empty() { "保存后将移除本机配置。" } else { "尚未保存" }
                            } else if !self.store.error.is_empty() {
                                "本机配置尚未写入磁盘"
                            } else if self.store.waiting() {
                                "正在写入本机…"
                            } else if e.url.is_empty() {
                                "尚未配置 · 仅支持 HTTPS"
                            } else {
                                "已配置 · 离线模式"
                            }));
                        }
                    }
                    _ => {
                        group(ui, "本机工作区");
                        ui.label("会话、草稿、任务、日记和记忆自动保存在本机，不上传或同步。数据文件未加密，请妥善管理此设备。 ");
                        if !self.store.root.as_os_str().is_empty() {
                            let dir = self.store.root.display().to_string();
                            ui.add(Label::new(muted(&dir)).truncate())
                                .on_hover_text(&dir);
                            ui.horizontal(|ui| {
                                if theme::action(ui, Glyph::Copy, "复制工作目录", 144.).clicked() {
                                    ui.ctx().copy_text(dir);
                                    self.prefs.copied = Some(Instant::now());
                                }
                                if let Some(left) = self.prefs.copied.and_then(|at| Duration::from_secs(2).checked_sub(at.elapsed())) {
                                    ui.label(muted("已复制"));
                                    ui.ctx().request_repaint_after(left);
                                }
                            });
                        }
                        group(ui, "附件");
                        ui.label("所选文件仅保存路径，粘贴的图片另存为 PNG。移除引用或删除会话不会删除文件。 ");
                        group(ui, "提醒");
                        ui.label("应用运行时检查到期任务。退出后暂停提醒，下次打开时显示未完成的到期任务。");
                    }
                }
            });
    }
}
