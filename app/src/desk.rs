use super::*;
use chrono::{Local, NaiveDateTime, TimeZone};
use serde::{Deserialize, Serialize};
#[derive(Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Entry {
    body: String,
    created: String,
    due: Option<i64>,
    done: bool,
    daily: bool,
}
#[derive(Default)]
pub struct Editor {
    focus: bool,
    reveal: Option<usize>,
    body: String,
    when: String,
    daily: bool,
    edit: Option<usize>,
    remove: Option<usize>,
    filter: String,
}
const FORMAT: &str = "%Y-%m-%d %H:%M";
fn date(ts: i64) -> String {
    Local
        .timestamp_opt(ts, 0)
        .single()
        .map(|t| t.format(FORMAT).to_string())
        .unwrap_or_default()
}
fn parse(s: &str) -> Option<i64> {
    NaiveDateTime::parse_from_str(s.trim(), FORMAT)
        .ok()?
        .and_local_timezone(Local)
        .single()
        .map(|t| t.timestamp())
}
impl Entry {
    fn overdue(&self) -> bool {
        !self.done && self.due.is_some_and(|d| d <= Local::now().timestamp())
    }
    fn toggle(&mut self) {
        if self.daily && !self.done {
            if let Some(old) = self.due.and_then(|ts| Local.timestamp_opt(ts, 0).single()) {
                let now = Local::now();
                let mut next = old.date_naive().max(now.date_naive()).and_time(old.time());
                if next <= now.naive_local() || next <= old.naive_local() {
                    next += chrono::Duration::days(1)
                }
                if let Some(next) = next.and_local_timezone(Local).earliest() {
                    self.due = Some(next.timestamp());
                    return;
                }
            }
        }
        self.done = !self.done;
    }
}
fn section(ui: &mut Ui, s: &str) {
    ui.add_space(16.);
    ui.label(RichText::new(s).size(16.).strong());
    ui.add_space(2.);
}
fn snippet(ui: &mut Ui, text: &str) -> Response {
    let (r, response) = ui.allocate_exact_size(
        vec2(ui.available_width(), theme::size::MEDIUM),
        Sense::click(),
    );
    if response.hovered() || response.has_focus() {
        ui.painter()
            .rect_filled(r, theme::rounding(theme::radius::ELEMENT), c::OVERLAY_HOVER);
    }
    let mut line = child(ui, r.shrink2(vec2(4., 0.)), "snippet");
    line.horizontal_centered(|ui| {
        ui.add(
            Label::new(text.lines().next().unwrap_or_default())
                .selectable(false)
                .truncate(),
        );
    });
    response
        .on_hover_text(text)
        .on_hover_cursor(CursorIcon::PointingHand)
}
fn panel_title(ui: &mut Ui, glyph: Glyph, title: &str, count: usize) {
    ui.add_space(if ui.ctx().screen_rect().height() < 480. {
        6.
    } else {
        18.
    });
    ui.horizontal(|ui| {
        let (r, _) = ui.allocate_exact_size(Vec2::splat(20.), Sense::hover());
        glyph.paint(ui.painter(), r.center(), c::ICON_SECONDARY);
        ui.label(RichText::new(title).size(15.).strong());
        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
            ui.label(muted(count.to_string()).monospace());
        });
    });
}
impl TodayApp {
    fn open_entries(&mut self, idx: usize, reveal: Option<usize>, focus: bool) {
        let editor = &mut self.editors[idx];
        editor.filter.clear();
        editor.remove = None;
        editor.reveal = reveal;
        editor.focus = focus;
        self.go([Workspace::Tasks, Workspace::Journal, Workspace::Memory][idx]);
    }
    pub(super) fn reminders(&mut self, ctx: &Context) {
        let tasks = &self.db.lists[0];
        let now = Local::now().timestamp();
        if let Some(next) = tasks
            .iter()
            .filter(|t| !t.done)
            .filter_map(|t| t.due)
            .filter(|d| *d > now)
            .min()
        {
            ctx.request_repaint_after(Duration::from_secs((next - now).min(30) as u64));
        }
        let count = tasks.iter().filter(|t| t.overdue()).count();
        if count == 0 {
            return;
        }
        let mut jump = false;
        let mut complete = false;
        let first = tasks
            .iter()
            .enumerate()
            .filter(|(_, t)| t.overdue())
            .min_by_key(|(_, t)| t.due)
            .map(|(i, _)| i)
            .unwrap_or_default();
        TopBottomPanel::top("alerts")
            .frame(
                Frame::none()
                    .inner_margin(Margin::symmetric(16., 5.))
                    .fill(c::BACKGROUND_BODY),
            )
            .show(ctx, |ui| {
                ui.horizontal(|ui| {
                    ui.colored_label(c::ACCENT, format!("到期提醒 · {count}"));
                    ui.allocate_ui(vec2(ui.available_width() - 200., 34.), |ui| {
                        jump = snippet(ui, &tasks[first].body).clicked();
                    });
                    jump |= ui.button("查看任务").clicked();
                    complete = ui
                        .button(if tasks[first].daily {
                            "今日完成"
                        } else {
                            "完成"
                        })
                        .clicked();
                });
            });
        if complete {
            self.db.lists[0][first].toggle();
            self.store.dirty();
        }
        if jump {
            self.settings_open = false;
            self.open_entries(0, Some(first), false)
        }
    }
    pub(super) fn artifact(&mut self, ui: &mut Ui) {
        let split = ui.available_width() >= 540.;
        ui.horizontal(|ui| {
            ui.label(RichText::new("工作面板").strong().size(16.));
            if split {
                ui.label(muted(Local::now().format("%m 月 %d 日").to_string()));
            }
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                if Glyph::Close.button(ui, "关闭工作面板 · Esc").clicked() {
                    self.close_panel()
                }
            });
        });
        if !split {
            ui.label(muted(Local::now().format("%Y 年 %m 月 %d 日").to_string()));
        }
        ScrollArea::vertical()
            .id_source(("inspector", split, self.workspace, self.db.current().id))
            .auto_shrink([false, false])
            .show(ui, |ui| {
                if split {
                    ui.spacing_mut().item_spacing.x = 32.;
                    ui.columns(2, |cols| {
                        for col in &mut *cols {
                            col.spacing_mut().item_spacing.x = theme::space::XS;
                        }
                        self.extract(&mut cols[0]);
                        self.panel_tasks(&mut cols[0]);
                        self.library(&mut cols[1]);
                    });
                } else {
                    self.extract(ui);
                    if self.workspace == Workspace::Dashboard {
                        self.drafts(ui);
                    } else {
                        if self.workspace != Workspace::Tasks {
                            self.panel_tasks(ui);
                        }
                        self.library(ui);
                    }
                }
                ui.add_space(8.);
            });
    }
    fn drafts(&mut self, ui: &mut Ui) {
        let drafts = self
            .db
            .chats
            .iter()
            .enumerate()
            .filter(|(_, c)| !c.draft.trim().is_empty() || c.attachment.is_some());
        let count = drafts.clone().count();
        if count != 0 {
            panel_title(ui, Glyph::Journal, "未发送的草稿", count);
            let mut open = None;
            for (i, chat) in drafts {
                let title = if chat.draft.trim().is_empty() {
                    chat.name()
                } else {
                    chat.draft.trim()
                };
                if snippet(ui, title).clicked() {
                    open = Some(i);
                }
            }
            if let Some(i) = open {
                self.db.active = i;
                self.go(Workspace::Chat);
                self.focus_draft = true;
                self.store.dirty();
            }
        }
    }
    fn extract(&mut self, ui: &mut Ui) {
        let conv = self.db.current();
        let n = conv.messages.len();
        panel_title(ui, Glyph::Chat, "当前对话", n);
        if n == 0 {
            let draft = !conv.draft.is_empty() || conv.attachment.is_some();
            ui.label(muted(if !draft {
                "还没有消息"
            } else {
                "有一份未发送的草稿"
            }));
            if theme::action(
                ui,
                Glyph::Chat,
                if draft {
                    "继续撰写"
                } else {
                    "开始对话"
                },
                110.,
            )
            .clicked()
            {
                self.go(Workspace::Chat);
                self.focus_draft = true;
            }
        } else {
            ui.add(Label::new(muted(format!("{}  ·  {n} 条消息", conv.name()))).truncate())
                .on_hover_text(conv.name());
            let k = self
                .selected
                .filter(|(id, i)| *id == conv.id && *i < n)
                .map(|v| v.1)
                .unwrap_or(n - 1);
            ui.horizontal_wrapped(|ui| {
                if ui.add_enabled(k > 0, Button::new("上一条")).clicked() {
                    self.selected = Some((conv.id, k - 1));
                }
                ui.monospace(format!("{} / {n}", k + 1));
                if ui.add_enabled(k + 1 < n, Button::new("下一条")).clicked() {
                    self.selected = Some((conv.id, k + 1));
                }
            });
            let content = conv.messages[k].content();
            ScrollArea::vertical()
                .id_source(("extract", conv.id, k))
                .max_height(175.)
                .show(ui, |ui| {
                    ui.add(Label::new(&content).wrap().selectable(true));
                });
            ui.horizontal_wrapped(|ui| {
                if ui.button("定位").clicked() {
                    self.go(Workspace::Chat);
                    self.jump = Some(k)
                }
                for (idx, w, title) in [
                    (0, Workspace::Tasks, "转为任务"),
                    (1, Workspace::Journal, "写入日记"),
                    (2, Workspace::Memory, "转为记忆"),
                ] {
                    if ui
                        .add_enabled(self.editors[idx].edit.is_none(), Button::new(title))
                        .on_disabled_hover_text("请先保存当前编辑")
                        .clicked()
                    {
                        let ed = &mut self.editors[idx];
                        if !ed.body.is_empty() {
                            ed.body.push('\n');
                        }
                        ed.body.push_str(&content);
                        ed.focus = true;
                        self.go(w);
                    }
                }
            });
        }
    }
    fn panel_tasks(&mut self, ui: &mut Ui) {
        let count = self.db.lists[0].iter().filter(|e| !e.done).count();
        panel_title(ui, Glyph::Tasks, "待办与提醒", count);
        self.upcoming(ui, 3);
    }
    fn library(&mut self, ui: &mut Ui) {
        for (i, w, icon, empty, label) in [
            (
                1,
                Workspace::Journal,
                Glyph::Journal,
                "还没有日记",
                "写日记",
            ),
            (
                2,
                Workspace::Memory,
                Glyph::Memory,
                "还没有保存的记忆",
                "添加记忆",
            ),
        ] {
            if self.workspace == w && !self.narrow_panel {
                continue;
            }
            let list = &self.db.lists[i];
            panel_title(ui, icon, w.label(), list.len());
            let mut open = false;
            if let Some(e) = list.first() {
                open = snippet(ui, &e.body).clicked();
            } else {
                ui.label(muted(empty));
            }
            let create = theme::action(
                ui,
                Glyph::New,
                if self.editors[i].edit.is_some() {
                    "继续编辑"
                } else {
                    label
                },
                110.,
            )
            .clicked();
            if open || create {
                self.open_entries(i, open.then_some(0), create);
            }
        }
        ui.add_space(16.);
        if self.workspace != Workspace::Dashboard
            && theme::action(ui, Glyph::Dashboard, "今日概览", ui.available_width()).clicked()
        {
            self.go(Workspace::Dashboard)
        }
    }
    fn upcoming(&mut self, ui: &mut Ui, limit: usize) {
        let mut active: Vec<_> = self.db.lists[0]
            .iter()
            .enumerate()
            .filter(|(_, e)| !e.done)
            .collect();
        active.sort_by_key(|(_, e)| e.due.unwrap_or(i64::MAX));
        let overview = self.workspace == Workspace::Dashboard && !self.narrow_panel;
        let mut target = None;
        if active.is_empty() {
            ui.label(muted(if self.db.lists[0].is_empty() {
                "还没有任务"
            } else {
                "所有任务已完成"
            }));
        } else {
            for &(index, t) in active.iter().take(limit) {
                if snippet(ui, &t.body).clicked() {
                    target = Some(index);
                }
                if let Some(d) = t.due {
                    if t.overdue() {
                        ui.colored_label(c::ERROR, format!("已到期 · {}", date(d)));
                    } else {
                        ui.label(muted(date(d)));
                    }
                }
            }
        }
        let empty = active.is_empty();
        let action = if empty {
            if self.editors[0].edit.is_some() {
                "继续编辑"
            } else {
                "添加任务"
            }
        } else {
            "全部任务"
        };
        let clicked = if overview && empty {
            primary(ui, action, true)
        } else {
            theme::action(
                ui,
                if empty { Glyph::New } else { Glyph::Tasks },
                action,
                110.,
            )
            .clicked()
        };
        if clicked || target.is_some() {
            self.open_entries(0, target, empty)
        }
    }
    fn overview(&mut self, ui: &mut Ui) {
        let now = Local::now();
        let today = now.format("%Y-%m-%d").to_string();
        let tasks = &self.db.lists[0];
        let total = tasks.len();
        let done = tasks.iter().filter(|e| e.done).count();
        let notes = self.db.lists[1]
            .iter()
            .filter(|e| e.created.starts_with(&today))
            .count();
        let memories = self.db.lists[2].len();
        let weekday = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
            [chrono::Datelike::weekday(&now).num_days_from_monday() as usize];
        ui.horizontal(|ui| {
            ui.heading(now.format("%-m 月 %-d 日").to_string());
            ui.label(muted(weekday));
        });
        ui.add_space(10.);
        ui.horizontal_wrapped(|ui| {
            for (v, key) in [
                (total - done, "待办"),
                (done, "已完成"),
                (notes, "今日日记"),
                (memories, "全部记忆"),
            ] {
                ui.horizontal(|ui| {
                    ui.label(RichText::new(v.to_string()).monospace().size(21.));
                    ui.label(muted(key));
                    ui.add_space(12.);
                });
            }
        });
        if total > 0 {
            ui.add(
                ProgressBar::new(done as f32 / total as f32)
                    .fill(c::ACCENT)
                    .desired_height(5.),
            );
        }
        section(ui, "待办与提醒");
        self.upcoming(ui, 5);
        ui.add_space(10.);
        ui.columns(2, |cols| {
            for (idx, w, empty, action) in [
                (
                    1,
                    Workspace::Journal,
                    "写一段今天值得留下的经历。",
                    "写日记",
                ),
                (2, Workspace::Memory, "保存偏好，方便下次引用。", "添加记忆"),
            ] {
                let ui = &mut cols[idx - 1];
                section(ui, w.label());
                let mut open = false;
                if let Some(e) = self.db.lists[idx].first() {
                    open = snippet(ui, &e.body).clicked();
                } else {
                    ui.label(muted(empty));
                }
                let create = theme::action(
                    ui,
                    Glyph::New,
                    if self.editors[idx].edit.is_some() {
                        "继续编辑"
                    } else {
                        action
                    },
                    110.,
                )
                .clicked();
                if create || open {
                    self.open_entries(idx, open.then_some(0), create)
                }
            }
        });
    }
    pub(super) fn workspace_page(&mut self, ui: &mut Ui) {
        let w = self.workspace;
        ui.add_space(16.);
        ScrollArea::vertical()
            .id_source(("desk", w))
            .auto_shrink([false, false])
            .show(ui, |ui| {
                let (idx, title, hint, action) = match w {
                    Workspace::Tasks => (0, "下一件事", "输入任务内容", "添加任务"),
                    Workspace::Journal => (1, "记录今天", "今天发生了什么？", "保存日记"),
                    Workspace::Memory => (
                        2,
                        "值得记住的事",
                        "写下偏好或常用信息，按需引用到对话",
                        "保存记忆",
                    ),
                    _ => return self.overview(ui),
                };
                let tasks = idx == 0;
                let ed = &mut self.editors[idx];
                let list = &mut self.db.lists[idx];
                ui.heading(if ed.edit.is_some() {
                    "编辑内容"
                } else {
                    title
                });
                let focus = std::mem::take(&mut ed.focus);
                if focus {
                    ui.scroll_to_rect(ui.min_rect(), Some(Align::Min));
                }
                ScrollArea::vertical()
                    .id_source(("write", w))
                    .max_height(138.)
                    .show(ui, |ui| {
                        let field = ui.add(
                            TextEdit::multiline(&mut ed.body)
                                .id_source(("entry", w))
                                .desired_width(f32::INFINITY)
                                .desired_rows(if tasks { 2 } else { 4 })
                                .margin(Margin::same(10.))
                                .hint_text(hint),
                        );
                        if focus {
                            field.request_focus();
                        }
                    });
                if tasks {
                    ui.horizontal_wrapped(|ui| {
                        ui.add(
                            TextEdit::singleline(&mut ed.when)
                                .desired_width(185.)
                                .margin(Margin::same(7.))
                                .hint_text("YYYY-MM-DD HH:MM"),
                        );
                        if ui.button("10 分钟后").clicked() {
                            ed.when = date(Local::now().timestamp() + 600)
                        }
                        ui.scope(|ui| {
                            theme::choice_style(ui);
                            ui.checkbox(&mut ed.daily, "每天重复");
                        });
                    });
                }
                let due = parse(&ed.when);
                let valid = !tasks || due.is_some() || ed.when.trim().is_empty() && !ed.daily;
                if tasks {
                    if !valid {
                        ui.colored_label(
                            c::ERROR,
                            "请填写有效的本地日期与时间，每天重复时不能留空。",
                        );
                    } else {
                        ui.label(muted("时间可留空。运行时提醒，错过的提醒下次打开时显示。"));
                    }
                }
                ui.horizontal(|ui| {
                    if primary(
                        ui,
                        if ed.edit.is_some() {
                            "保存更改"
                        } else {
                            action
                        },
                        valid && !ed.body.trim().is_empty(),
                    ) {
                        let mut new = Entry {
                            created: Local::now().format(FORMAT).to_string(),
                            body: ed.body.trim().to_owned(),
                            daily: ed.daily,
                            due,
                            done: false,
                        };
                        if let Some(i) = ed.edit {
                            new.created = list[i].created.clone();
                            new.done = list[i].done && new.due == list[i].due && !new.daily;
                            list[i] = new;
                        } else {
                            list.insert(0, new);
                        }
                        *ed = Editor::default();
                        self.store.dirty();
                    }
                    if (ed.edit.is_some() || !ed.body.is_empty() || !ed.when.is_empty() || ed.daily)
                        && ui.button("取消").clicked()
                    {
                        *ed = Editor::default();
                    }
                });
                ui.add_space(18.);
                ui.label(muted(format!("{}  ·  {}", w.label(), list.len())));
                if list.is_empty() {
                    ui.label(muted(
                        ["还没有安排任务", "今天还没有日记", "还没有保存的记忆"][idx],
                    ));
                    return;
                }
                ui.add(
                    TextEdit::singleline(&mut ed.filter)
                        .hint_text("筛选内容")
                        .margin(Margin::same(7.))
                        .desired_width(f32::INFINITY),
                );
                let query = ed.filter.trim().to_lowercase();
                let reveal = ed.reveal.take();
                let mut hits = 0;
                let mut remove = None;
                let mut quote = None;
                for (i, e) in list.iter_mut().enumerate() {
                    if !e.body.to_lowercase().contains(&query) {
                        continue;
                    }
                    hits += 1;
                    ui.push_id(i, |ui| {
                        ui.add_space(8.);
                        if reveal == Some(i) {
                            ui.scroll_to_cursor(Some(Align::Min));
                        }
                        ui.add(
                            Label::new(RichText::new(&e.body).color(if e.done {
                                c::TEXT_SECONDARY
                            } else {
                                c::TEXT_PRIMARY
                            }))
                            .wrap()
                            .selectable(true),
                        );
                        ui.label(muted(if tasks {
                            format!(
                                "{}  ·  {}{}",
                                if e.done {
                                    "已完成"
                                } else if e.overdue() {
                                    "已到期"
                                } else {
                                    "待办"
                                },
                                e.due.map(date).unwrap_or_else(|| "不提醒".into()),
                                if e.daily { "  ·  每天" } else { "" }
                            )
                        } else {
                            e.created.clone()
                        }));
                        ui.horizontal_wrapped(|ui| {
                            if ed.remove == Some(i) {
                                if ui
                                    .button(RichText::new("确认删除").color(c::ERROR))
                                    .clicked()
                                {
                                    remove = Some(i)
                                }
                                if ui.button("取消").clicked() {
                                    ed.remove = None;
                                }
                                return;
                            }
                            if tasks
                                && ui
                                    .button(if e.done {
                                        "恢复"
                                    } else if e.daily {
                                        "今日完成"
                                    } else {
                                        "完成"
                                    })
                                    .clicked()
                            {
                                e.toggle();
                                self.store.dirty();
                            }
                            if ui
                                .add_enabled(
                                    ed.body.is_empty()
                                        && ed.when.is_empty()
                                        && !ed.daily
                                        && ed.edit.is_none(),
                                    Button::new("编辑"),
                                )
                                .on_disabled_hover_text("请先保存或取消当前编辑")
                                .clicked()
                            {
                                ed.body = e.body.clone();
                                ed.edit = Some(i);
                                ed.when = e.due.map(date).unwrap_or_default();
                                ed.daily = e.daily;
                                ed.remove = None;
                                ed.focus = true;
                                ui.ctx().request_repaint();
                            }
                            if ui.button("引用到对话").clicked() {
                                quote = Some(e.body.clone());
                            }
                            if ui.button("删除").clicked() {
                                ed.remove = Some(i);
                            }
                        });
                    });
                }
                if hits == 0 {
                    ui.label("没有匹配的记录");
                    if ui.button("清除筛选").clicked() {
                        ed.filter.clear();
                    }
                }
                if let Some(i) = remove {
                    list.remove(i);
                    ed.remove = None;
                    if ed.edit == Some(i) {
                        *ed = Editor::default()
                    } else if let Some(k) = ed.edit.as_mut() {
                        if *k > i {
                            *k -= 1
                        }
                    }
                    self.store.dirty();
                }
                if let Some(text) = quote {
                    self.db
                        .edit()
                        .draft
                        .insert_str(0, &format!("> {}\n\n", text.replace('\n', "\n> ")));
                    self.store.dirty();
                    self.go(Workspace::Chat);
                    self.focus_draft = true;
                }
            });
    }
}
