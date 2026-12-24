use super::*;
fn row(ui: &mut Ui, glyph: Glyph, text: &str, selected: bool, suffix: &str) -> bool {
    let row_height = if ui.ctx().screen_rect().width() < 760. {
        34.
    } else {
        36.
    };
    let (r, response) =
        ui.allocate_exact_size(vec2(ui.available_width(), row_height), Sense::click());
    response.widget_info(|| WidgetInfo::labeled(WidgetType::Button, ui.is_enabled(), text));
    let t = ui.ctx().animate_bool_with_time_and_easing(
        response.id.with("hover"),
        response.hovered() || response.has_focus(),
        ui.style().animation_time,
        |x| 1. - (1. - x).powi(3),
    );
    if selected {
        ui.painter().rect_filled(
            r,
            theme::rounding(theme::radius::ELEMENT),
            c::BACKGROUND_SURFACE,
        );
    } else if t > 0. {
        ui.painter().rect_filled(
            r,
            theme::rounding(theme::radius::ELEMENT),
            c::OVERLAY_HOVER.gamma_multiply(t),
        );
    }
    if response.is_pointer_button_down_on() {
        ui.painter().rect_filled(
            r,
            theme::rounding(theme::radius::ELEMENT),
            c::OVERLAY_PRESSED,
        );
    }
    glyph.paint(
        ui.painter(),
        r.left_center() + vec2(20., 0.),
        if selected {
            c::ACCENT
        } else if response.hovered() {
            c::ICON_PRIMARY
        } else {
            c::ICON_SECONDARY
        },
    );
    if response.has_focus() {
        ui.painter().rect_stroke(
            r,
            theme::rounding(theme::radius::ELEMENT),
            Stroke::new(1.0_f32, c::ACCENT),
        );
    }
    ui.painter().text(
        r.left_center() + vec2(40., 0.),
        Align2::LEFT_CENTER,
        text,
        FontId::proportional(14.),
        if selected { c::ACCENT } else { c::TEXT_PRIMARY },
    );
    let response = if suffix.is_empty() {
        response
    } else {
        response.on_hover_text(format!("{text} · {suffix}"))
    };
    response.on_hover_cursor(CursorIcon::PointingHand).clicked()
}
impl TodayApp {
    pub(super) fn open_search(&mut self, compact: bool) {
        self.rename = None;
        self.delete = None;
        self.search_cursor = 0;
        self.search_open = true;
        self.focus_search = true;
        self.compact_sidebar_open = compact;
        self.narrow_panel = false;
        if !compact && self.db.hide_nav {
            self.db.hide_nav = false;
            self.store.dirty();
        }
    }
    pub(super) fn close_search(&mut self) {
        self.search_open = false;
        self.focus_search = false;
        self.search.clear();
        self.search_cursor = 0;
    }
    pub(super) fn sidebar(&mut self, ui: &mut Ui) {
        let compact = self.compact_sidebar_open;
        ui.horizontal(|ui| {
            self.show_brand(ui);
            ui.label(RichText::new("Today").size(20.).strong());
            ui.label(muted("私人版"));
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                if (if compact {
                    Glyph::Close
                } else {
                    Glyph::Collapse
                })
                .button(ui, "收起导航 · Ctrl+B")
                .clicked()
                {
                    self.toggle_nav(ui.ctx())
                }
            });
        });
        ui.add_space(5.);
        if row(ui, Glyph::New, "新建对话", false, "Ctrl N") {
            self.new_chat();
            return;
        }
        let mut reveal = false;
        let mut accept = false;
        if self.search_open {
            let id = Id::new("session-search");
            if !self.ime_busy && ui.memory(|m| m.has_focus(id) && !m.any_popup_open()) {
                if shortcut(ui.ctx(), Modifiers::NONE, Key::ArrowDown) {
                    self.search_cursor = self.search_cursor.saturating_add(1);
                    reveal = true;
                }
                if shortcut(ui.ctx(), Modifiers::NONE, Key::ArrowUp) {
                    self.search_cursor = self.search_cursor.saturating_sub(1);
                    reveal = true;
                }
                accept = shortcut(ui.ctx(), Modifiers::NONE, Key::Enter);
            }
            ui.horizontal(|ui| {
                let r = ui.add(
                    TextEdit::singleline(&mut self.search)
                        .id(id)
                        .hint_text("搜索标题或消息")
                        .desired_width(ui.available_width() - 58.)
                        .margin(Margin::same(7.)),
                );
                r.clone()
                    .on_hover_text("↑ / ↓ 选择结果 · Enter 打开 · Esc 退出");
                if r.changed() || self.focus_search {
                    self.search_cursor = 0;
                    reveal = true;
                }
                if r.gained_focus() || r.changed() {
                    self.rename = None;
                    self.delete = None;
                }
                if std::mem::take(&mut self.focus_search) {
                    r.request_focus()
                }
                if Glyph::Close.button(ui, "退出搜索 · Esc").clicked() {
                    self.close_search();
                }
            });
        } else if row(ui, Glyph::Search, "搜索会话", false, "Ctrl K") {
            self.open_search(compact)
        }
        let mut body = ui.available_rect_before_wrap();
        body.max.y -= 48.;
        ScrollArea::vertical()
            .auto_shrink([false, false])
            .id_source(("navigation", self.search_open))
            .show(&mut child(ui, body, "entries"), |ui| {
                ui.spacing_mut().item_spacing.y = 3.;
                if !self.search_open {
                    ui.add_space(if compact { 2. } else { 12. });
                    ui.label(muted("工作区"));
                    ui.add_space(5.);
                    let pages = [
                        (Workspace::Chat, Glyph::Chat),
                        (Workspace::Dashboard, Glyph::Dashboard),
                        (Workspace::Tasks, Glyph::Tasks),
                        (Workspace::Journal, Glyph::Journal),
                        (Workspace::Memory, Glyph::Memory),
                    ];
                    if compact {
                        for pair in pages.chunks(2) {
                            ui.columns(2, |cols| {
                                for (col, &(w, glyph)) in cols.iter_mut().zip(pair) {
                                    if row(col, glyph, w.label(), self.workspace == w, "") {
                                        self.go(w);
                                    }
                                }
                            });
                        }
                    } else {
                        for (w, glyph) in pages {
                            if row(ui, glyph, w.label(), self.workspace == w, "") {
                                self.go(w);
                            }
                        }
                    }
                    ui.add_space(if compact { 6. } else { 18. });
                    ui.label(muted("最近会话"));
                    ui.add_space(5.);
                }
                let q = if self.search_open {
                    self.search.trim().to_lowercase()
                } else {
                    String::new()
                };
                let mut results = Vec::new();
                for (i, conv) in self.db.chats.iter().enumerate() {
                    if conv.id == 0
                        && conv.messages.is_empty()
                        && conv.draft.is_empty()
                        && conv.attachment.is_none()
                        && conv.title.is_empty()
                    {
                        continue;
                    }
                    let hit = if q.is_empty() {
                        None
                    } else {
                        conv.messages.iter().rposition(|m| {
                            m.text.to_lowercase().contains(&q)
                                || m.attachment
                                    .as_ref()
                                    .and_then(|p| p.file_name())
                                    .is_some_and(|name| {
                                        name.to_string_lossy().to_lowercase().contains(&q)
                                    })
                        })
                    };
                    if !q.is_empty()
                        && hit.is_none()
                        && !conv.name().to_lowercase().contains(&q)
                        && !conv.draft.to_lowercase().contains(&q)
                    {
                        continue;
                    }
                    results.push((i, hit));
                }
                let count = results.len();
                self.search_cursor = self.search_cursor.min(count.saturating_sub(1));
                if self.search_open && count != 0 {
                    ui.label(muted(format!(
                        "匹配会话  ·  {} / {count}",
                        self.search_cursor + 1
                    )));
                }
                for (position, (i, hit)) in results.into_iter().enumerate() {
                    let highlighted = self.search_open && position == self.search_cursor;
                    let conv = &self.db.chats[i];
                    let conv_id = conv.id;
                    let name = conv.name().to_owned();
                    let preview = hit.map(|k| conv.messages[k].label()).unwrap_or_else(|| {
                        if !conv.draft.is_empty() {
                            format!("草稿 · {}", conv.draft.lines().next().unwrap_or_default())
                        } else {
                            conv.messages
                                .last()
                                .map(|m| m.label())
                                .unwrap_or_else(|| "写下第一条消息".into())
                        }
                    });
                    let mut select = false;
                    let mut remove = false;
                    ui.push_id(conv_id, |ui| {
                        if let Some((idx, value)) =
                            self.rename.as_mut().filter(|(idx, _)| *idx == i)
                        {
                            let r = ui.add(
                                TextEdit::singleline(value)
                                    .id_source(("name", *idx))
                                    .char_limit(120)
                                    .desired_width(f32::INFINITY),
                            );
                            if std::mem::take(&mut self.focus_rename) {
                                r.request_focus();
                            }
                            let mut save = !self.ime_busy
                                && r.lost_focus()
                                && ui.input(|i| i.key_pressed(Key::Enter));
                            let mut cancel = false;
                            ui.horizontal(|ui| {
                                save |= ui
                                    .add_enabled(!value.trim().is_empty(), Button::new("保存"))
                                    .clicked();
                                cancel = ui.button("取消").clicked();
                            });
                            if save && !value.trim().is_empty() {
                                self.db.chats[i].title = value.trim().to_owned();
                                self.store.dirty();
                                self.rename = None;
                            } else if cancel {
                                self.rename = None;
                            }
                        } else if self.delete == Some(i) {
                            ui.add(Label::new(format!("删除「{name}」？")).truncate())
                                .on_hover_text(&name);
                            ui.horizontal(|ui| {
                                remove = ui
                                    .button(RichText::new("确认删除").color(c::ERROR))
                                    .clicked();
                                if ui.button("取消").clicked() {
                                    self.delete = None;
                                }
                            });
                        } else {
                            ui.horizontal(|ui| {
                                let (r, res) = ui.allocate_exact_size(
                                    vec2(ui.available_width() - 45., 50.),
                                    Sense::click(),
                                );
                                if highlighted && reveal {
                                    res.scroll_to_me(None);
                                }
                                if highlighted
                                    || !self.search_open
                                        && i == self.db.active
                                        && self.workspace == Workspace::Chat
                                    || res.hovered()
                                    || res.has_focus()
                                {
                                    ui.painter().rect_filled(
                                        r,
                                        theme::rounding(theme::radius::ELEMENT),
                                        if highlighted {
                                            c::ACCENT_MUTED
                                        } else {
                                            c::BACKGROUND_SURFACE
                                        },
                                    );
                                }
                                let mut item = child(ui, r.shrink2(vec2(9., 4.)), "details");
                                item.spacing_mut().item_spacing.y = 2.;
                                item.add(Label::new(&name).truncate().selectable(false));
                                item.add(Label::new(muted(&preview)).truncate().selectable(false));
                                select = highlighted && accept
                                    || res
                                        .on_hover_text(format!("{name}\n{preview}"))
                                        .on_hover_cursor(CursorIcon::PointingHand)
                                        .clicked();
                                let id = ui.make_persistent_id(("conversation-menu", conv_id));
                                let open = ui.memory(|m| m.is_popup_open(id));
                                let more = Glyph::More.control(ui, "会话操作", open);
                                if more.clicked() {
                                    ui.memory_mut(|m| m.toggle_popup(id));
                                }
                                let side = if ui.ctx().screen_rect().bottom() - more.rect.bottom()
                                    < 100.
                                {
                                    AboveOrBelow::Above
                                } else {
                                    AboveOrBelow::Below
                                };
                                popup_above_or_below_widget(
                                    ui,
                                    id,
                                    &more,
                                    side,
                                    PopupCloseBehavior::CloseOnClick,
                                    |ui| {
                                        ui.set_min_width(104.);
                                        if ui.button("重命名").clicked() {
                                            self.rename = Some((i, name.clone()));
                                            self.focus_rename = true;
                                            self.delete = None;
                                            ui.memory_mut(|m| m.close_popup());
                                        }
                                        if ui.button("删除会话").clicked() {
                                            self.delete = Some(i);
                                            self.rename = None;
                                            ui.memory_mut(|m| m.close_popup());
                                        }
                                    },
                                );
                            });
                        }
                    });
                    if remove {
                        self.delete_message = None;
                        if self.selected.is_some_and(|(sid, _)| sid == conv_id) {
                            self.selected = None;
                        }
                        self.db.remove(i);
                        if self.latest == Some(conv_id) {
                            self.latest = None;
                        }
                        self.delete = None;
                        self.jump = None;
                        self.store.dirty();
                        break;
                    }
                    if select {
                        self.db.active = i;
                        self.go(Workspace::Chat);
                        self.jump = hit;
                        self.focus_draft = hit.is_none();
                        self.selected = hit.map(|k| (conv_id, k));
                        self.store.dirty();
                        break;
                    }
                }
                if count == 0 {
                    if q.is_empty() {
                        ui.label(muted("还没有会话"));
                        if self.search_open
                            && theme::action(ui, Glyph::New, "开始对话", 112.).clicked()
                        {
                            self.go(Workspace::Chat);
                            self.focus_draft = true;
                        }
                    } else {
                        ui.label("没有匹配的会话或消息");
                        if ui.button("清空搜索").clicked() {
                            self.search.clear();
                            self.focus_search = true;
                        }
                    }
                }
            });
        let mut footer = ui.max_rect();
        footer.min.y = footer.bottom() - 38.;
        if row(
            &mut child(ui, footer, "footer"),
            Glyph::Settings,
            "设置",
            false,
            "Ctrl ,",
        ) {
            self.compact_sidebar_open = false;
            self.settings_open = true;
        }
    }
}
