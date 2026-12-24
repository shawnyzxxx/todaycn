use super::*;
impl TodayApp {
    pub(super) fn chat(&mut self, ui: &mut Ui) {
        let mut rect = ui.available_rect_before_wrap().shrink2(vec2(6., 0.));
        let id = self.db.current().id;
        let message_count = self.db.current().messages.len();
        let dragging = self.drop_attachment(ui);
        let footer = rect.bottom() - 24.;
        let empty = message_count == 0;
        // Consume only requests queued before layout. Resend queues the next frame.
        let jump = self.jump.take().filter(|&k| k < message_count);
        let latest = self.latest.take() == Some(id) && jump.is_none();
        let top = if empty {
            rect.top() + ((rect.height() - 130.) * 0.46).clamp(56., (rect.height() - 151.).max(56.))
        } else {
            footer - 120.
        };
        let composer = Rect::from_min_max(pos2(rect.left(), top), pos2(rect.right(), top + 112.));
        rect.max.y = top - 10.;
        if empty {
            let r = rect;
            let y = r.bottom() - if r.height() > 132. { 40. } else { 22. };
            let p = ui.painter();
            p.text(
                pos2(r.center().x, y),
                Align2::CENTER_CENTER,
                "今天想做什么？",
                FontId::proportional(if r.height() > 132. { 28. } else { 23. }),
                c::TEXT_PRIMARY,
            );
            if footer - composer.bottom() > 46. {
                let mut quick = child(
                    ui,
                    Rect::from_min_max(
                        composer.left_bottom() + vec2(0., 10.),
                        pos2(rect.right(), footer),
                    ),
                    "quick",
                );
                quick.horizontal(|ui| {
                    ui.add_space(((ui.available_width() - 340.) * 0.5).max(0.));
                    for (label, w, icon) in [
                        ("整理任务", Workspace::Tasks, Glyph::Tasks),
                        ("写日记", Workspace::Journal, Glyph::Journal),
                        ("回顾今天", Workspace::Dashboard, Glyph::Dashboard),
                    ] {
                        if theme::action(ui, icon, label, 108.).clicked() {
                            self.go(w)
                        }
                    }
                });
            }
        } else {
            let dock_id = Id::new(("return-to-latest", id));
            let docked = ui.data(|d| d.get_temp::<bool>(dock_id).unwrap_or_default());
            if docked {
                rect.max.y -= 44.;
            }
            let history = ScrollArea::vertical()
                .id_source(("history", id))
                .stick_to_bottom(jump.is_none())
                .animated(false)
                .auto_shrink([false, false]);
            let history = history.show(&mut child(ui, rect, "history"), |ui| {
                let mut del = None;
                let mut again = None;
                for k in 0..message_count {
                    let msg = &self.db.current().messages[k];
                    let bubble = ui.with_layout(Layout::right_to_left(Align::Min), |ui| {
                        Frame::none()
                            .fill(c::BACKGROUND_BODY)
                            .rounding(12.)
                            .inner_margin(Margin::symmetric(14., 10.))
                            .show(ui, |ui| {
                                ui.set_max_width((rect.width() * 0.78).min(540.));
                                ui.vertical(|ui| {
                                    if !msg.text.is_empty() {
                                        ui.add(Label::new(&msg.text).wrap().selectable(true));
                                    }
                                    if let Some(path) = &msg.attachment {
                                        ui.add(
                                            Label::new(muted(
                                                path.file_name()
                                                    .unwrap_or_default()
                                                    .to_string_lossy(),
                                            ))
                                            .truncate(),
                                        )
                                        .on_hover_text(path.display().to_string());
                                    }
                                });
                            });
                    });
                    if jump == Some(k) {
                        let align = if bubble.response.rect.height() > rect.height() {
                            Align::Min
                        } else {
                            Align::Center
                        };
                        bubble.response.scroll_to_me(Some(align));
                    }
                    let vote = msg.vote;
                    let stamp = format!("{} · {}", msg.stamp, TIERS[msg.tier.min(2)]);
                    // with_layout would center these controls in the remaining viewport.
                    ui.allocate_ui_with_layout(
                        vec2(ui.available_width(), theme::size::LARGE),
                        Layout::right_to_left(Align::Center),
                        |ui| {
                            if self.delete_message == Some((id, k)) {
                                if ui
                                    .button(RichText::new("确认删除").color(c::ERROR))
                                    .clicked()
                                {
                                    del = Some(k);
                                    self.delete_message = None;
                                }
                                if ui.button("取消").on_hover_text("取消删除 · Esc").clicked()
                                {
                                    self.delete_message = None;
                                }
                                ui.label(muted("删除这条消息？"));
                                return;
                            }
                            ui.spacing_mut().item_spacing.x = 2.;
                            if Glyph::Delete.button(ui, "删除消息").clicked() {
                                self.delete_message = Some((id, k));
                            }
                            for (v, g, t) in [(-1, Glyph::Dislike, "踩"), (1, Glyph::Like, "赞")]
                            {
                                if g.control(ui, t, vote == v).clicked() {
                                    self.db.edit().messages[k].vote = if vote == v { 0 } else { v };
                                    self.store.dirty()
                                }
                            }
                            if Glyph::Retry.button(ui, "按原档位在本机重发").clicked() {
                                again = Some(k)
                            }
                            if Glyph::Quote.button(ui, "引用到输入框").clicked() {
                                let quote = self.db.current().messages[k]
                                    .content()
                                    .replace('\n', "\n> ");
                                self.db
                                    .edit()
                                    .draft
                                    .insert_str(0, &format!("> {quote}\n\n"));
                                self.focus_draft = true;
                                self.store.dirty();
                            }
                            if Glyph::Copy.button(ui, "复制消息").clicked() {
                                ui.ctx().copy_text(self.db.current().messages[k].content());
                                self.tell("已复制消息");
                            }
                            ui.add(Label::new(muted(&stamp)).truncate())
                                .on_hover_text(stamp);
                        },
                    );
                    ui.add_space(12.);
                }
                if latest {
                    ui.scroll_to_cursor(Some(Align::Max));
                }
                if let Some(k) = del {
                    self.db.edit().messages.remove(k);
                    if let Some((sid, index)) = self.selected {
                        if sid == id && index >= k {
                            self.selected = (index != k).then_some((id, index.saturating_sub(1)));
                        }
                    }
                    self.store.dirty();
                } else if let Some(k) = again {
                    let msg = self.db.current().messages[k].clone();
                    self.db.edit().record(msg);
                    self.selected = None;
                    self.delete_message = None;
                    self.latest = Some(id);
                    self.store.dirty();
                    self.tell("已重发到本地会话");
                }
            });
            if latest || jump.is_some() || self.latest.is_some() {
                ui.ctx().request_repaint();
            }
            let gap = history.content_size.y - history.inner_rect.height() - history.state.offset.y;
            let show_dock = gap > if docked { 45. } else { 56. };
            if show_dock != docked {
                ui.data_mut(|d| d.insert_temp(dock_id, show_dock));
                ui.ctx().request_repaint();
            }
            if docked {
                let dock = Rect::from_center_size(
                    pos2(composer.center().x, composer.top() - 29.),
                    vec2(114., 36.),
                );
                let mut toolbar = child(ui, dock, "latest");
                if theme::action(&mut toolbar, Glyph::Latest, "最新消息", 114.).clicked() {
                    self.latest = Some(id);
                    self.selected = None;
                    ui.ctx().request_repaint();
                }
            }
        }
        let input_id = Id::new(("draft", id));
        let focused = ui.memory(|m| m.has_focus(input_id));
        let modifiers = if self.db.ctrl_enter {
            Modifiers::CTRL
        } else {
            Modifiers::NONE
        };
        let mut submit = focused
            && !self.ime_busy
            && !ui.memory(|m| m.any_popup_open())
            && shortcut(ui.ctx(), modifiers, Key::Enter);
        ui.painter().add(theme::shadow().as_shape(composer, 12.));
        ui.painter().rect(
            composer,
            12.,
            c::BACKGROUND_SURFACE,
            if focused || dragging {
                Stroke::new(1.0_f32, c::ACCENT)
            } else {
                theme::emphasized_stroke()
            },
        );
        let mut area = composer.shrink2(vec2(14., 10.));
        area.max.y = area.top() + 48.;
        ScrollArea::vertical()
            .id_source(("edit", id))
            .show(&mut child(ui, area, "editor"), |ui| {
                let r = ui.add(
                    TextEdit::multiline(&mut self.db.edit().draft)
                        .id(input_id)
                        .frame(false)
                        .desired_rows(2)
                        .desired_width(f32::INFINITY)
                        .hint_text("写下你的想法…"),
                );
                if std::mem::take(&mut self.focus_draft) {
                    r.request_focus();
                }
                if r.changed() {
                    self.store.dirty();
                }
            });
        let mut tools = composer.shrink2(vec2(10., 9.));
        tools.min.y = tools.bottom() - 36.;
        child(ui, tools, "tools").horizontal(|ui| {
            egui::ComboBox::from_id_source("tier")
                .width(92.)
                .selected_text(TIERS[self.db.model])
                .show_ui(ui, |ui| {
                    for (k, name) in TIERS.iter().enumerate() {
                        if ui.selectable_value(&mut self.db.model, k, *name).changed() {
                            self.store.dirty();
                        }
                    }
                })
                .response
                .on_hover_text("档位随消息记录，不调用模型");
            self.attachments(ui, focused);
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                let ok = !self.db.current().draft.trim().is_empty()
                    || self.db.current().attachment.is_some();
                let tip = if self.db.ctrl_enter {
                    "本地发送 · Ctrl+Enter"
                } else {
                    "本地发送 · Enter，Shift+Enter 换行"
                };
                submit |= ui
                    .add_enabled_ui(ok, |ui| Glyph::Send.button(ui, tip))
                    .inner
                    .on_disabled_hover_text("先输入消息或添加附件")
                    .clicked();
            });
        });
        if dragging {
            ui.painter()
                .rect_filled(composer.shrink(2.), 10., c::BACKGROUND_SURFACE);
            ui.painter().text(
                composer.center(),
                Align2::CENTER_CENTER,
                if self.db.current().attachment.is_some() {
                    "请先移除原附件"
                } else {
                    "松开以添加附件"
                },
                FontId::proportional(15.),
                c::ACCENT,
            );
        }
        if submit
            && (!self.db.current().draft.trim().is_empty()
                || self.db.current().attachment.is_some())
        {
            self.db.send();
            self.delete_message = None;
            self.selected = None;
            self.latest = Some(id);
            self.store.dirty();
            self.focus_draft = true;
        }
        let note = if self
            .notice
            .is_some_and(|t| t.elapsed() < Duration::from_secs(3))
        {
            ui.ctx().request_repaint_after(Duration::from_secs(3));
            self.status.as_str()
        } else {
            "本地会话 · 未连接模型"
        };
        let mut info = ui.available_rect_before_wrap();
        info.min.y = footer;
        child(ui, info, "note").vertical_centered(|ui| {
            ui.add(Label::new(muted(note)).truncate())
                .on_hover_text(note);
        });
    }
}
