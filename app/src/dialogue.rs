use super::*;
impl TodayApp{
 pub(super) fn chat(&mut self,ui:&mut Ui){
 let mut rect=ui.available_rect_before_wrap().shrink2(vec2(6.,0.));let id=self.db.current().id;
 let footer=rect.bottom()-24.;let empty=self.db.current().messages.is_empty();
 let top=if empty{rect.top()+((rect.height()-124.)*0.48).max(72.)}else{footer-120.};
 let composer=Rect::from_min_max(pos2(rect.left(),top),pos2(rect.right(),top+112.));rect.max.y=top-10.;
 if empty{
 let r=rect;let y=r.bottom()-if r.height()>132.{75.}else{45.};
 let p=ui.painter();p.text(pos2(r.center().x,y),Align2::CENTER_CENTER,"今天，想先处理什么？",FontId::proportional(if r.height()>132.{28.}else{23.}),c::TEXT_PRIMARY);
 p.text(pos2(r.center().x,y+34.),Align2::CENTER_CENTER,"写下一个想法，或从本机工作区开始。",FontId::proportional(13.),c::TEXT_SECONDARY);
 if footer-composer.bottom()>46.{let mut quick=child(ui,Rect::from_min_max(composer.left_bottom()+vec2(0.,10.),pos2(rect.right(),footer)),"quick");quick.horizontal(|ui|{ui.add_space(((ui.available_width()-278.)*0.5).max(0.));for (label,w) in [("整理任务",Workspace::Tasks),("写日记",Workspace::Journal),("回顾今天",Workspace::Dashboard)]{if ui.add_sized([84.,34.],Button::new(label).rounding(8.)).clicked(){self.go(w)}}});}
 }else{
 ScrollArea::vertical().id_source(("history",id)).stick_to_bottom(true).auto_shrink([false,false]).show(&mut child(ui,rect,"history"),|ui|{
 let mut del=None;let mut again=None;
 for k in 0..self.db.current().messages.len(){
 let msg=&self.db.current().messages[k];
 let bubble=ui.with_layout(Layout::right_to_left(Align::Min),|ui|{
 Frame::none().fill(c::BACKGROUND_BODY).rounding(12.).inner_margin(Margin::symmetric(14.,10.)).show(ui,|ui|{
 ui.set_max_width((rect.width()*0.78).min(540.));ui.vertical(|ui|{
 if !msg.text.is_empty(){ui.add(Label::new(&msg.text).wrap().selectable(true));}
 if let Some(path)=&msg.attachment{ui.add(Label::new(muted(path.file_name().unwrap_or_default().to_string_lossy())).truncate()).on_hover_text(path.display().to_string());}
 });});});
 if self.jump==Some(k){bubble.response.scroll_to_me(Some(Align::Center));self.jump=None;}
 let vote=msg.vote;let stamp=format!("{} · {}",msg.stamp,TIERS[msg.tier.min(2)]);
 ui.spacing_mut().item_spacing.x=2.;
 ui.with_layout(Layout::right_to_left(Align::Center),|ui|{
 if Self::icon_button(ui,"×","删除消息").clicked(){del=Some(k)}
 for (v,g,t) in [(-1,"−","踩"),(1,"+","赞")]{if ui.add(Button::new(RichText::new(g).size(16.).color(if vote==v{c::ACCENT}else{c::TEXT_SECONDARY})).min_size(Vec2::splat(32.)).frame(vote==v)).on_hover_text(t).clicked(){self.db.edit().messages[k].vote=if vote==v{0}else{v};self.store.dirty()}}
 if Self::icon_button(ui,"↻","按原档位在本机重发").clicked(){again=Some(k)}
 if Self::icon_button(ui,"↩","引用到输入框").clicked(){let quote=self.db.current().messages[k].content().replace('\n',"\n> ");self.db.edit().draft.insert_str(0,&format!("> {quote}\n\n"));self.focus_draft=true;self.store.dirty();}
 if Self::icon_button(ui,"⧉","复制消息").clicked(){ui.ctx().copy_text(self.db.current().messages[k].content());self.tell("已复制消息");}
 ui.label(muted(stamp));});ui.add_space(12.);
 }
 if let Some(k)=del{self.db.edit().messages.remove(k);self.store.dirty();}
 if let Some(k)=again{let msg=self.db.current().messages[k].clone();self.db.edit().record(msg);self.store.dirty();self.tell("已重发到本地会话");}
 });}
 let input_id=Id::new(("draft",id));let focused=ui.memory(|m|m.has_focus(input_id));
 let modifiers=if self.db.ctrl_enter{Modifiers::CTRL}else{Modifiers::NONE};
 let mut submit=focused&&ui.input_mut(|i|i.consume_key(modifiers,Key::Enter));
 ui.painter().add(theme::shadow().as_shape(composer,12.));
 ui.painter().rect(composer,12.,c::BACKGROUND_SURFACE,if focused{Stroke::new(1.0_f32,c::ACCENT)}else{theme::emphasized_stroke()});
 let mut area=composer.shrink2(vec2(14.,10.));area.max.y=area.top()+48.;
 ScrollArea::vertical().id_source(("edit",id)).show(&mut child(ui,area,"editor"),|ui|{
 let r=ui.add(TextEdit::multiline(&mut self.db.edit().draft).id(input_id).frame(false).desired_rows(2).desired_width(f32::INFINITY).hint_text("给 Today 写点什么…"));
 if std::mem::take(&mut self.focus_draft){r.request_focus();}if r.changed(){self.store.dirty();}});
 let mut tools=composer.shrink2(vec2(10.,9.));tools.min.y=tools.bottom()-36.;
 child(ui,tools,"tools").horizontal(|ui|{
 egui::ComboBox::from_id_source("tier").width(92.).selected_text(TIERS[self.db.model]).show_ui(ui,|ui|{for (k,name) in TIERS.iter().enumerate(){if ui.selectable_value(&mut self.db.model,k,*name).changed(){self.store.dirty();}}}).response.on_hover_text("档位随消息记录，不调用模型");
 self.attachments(ui,focused);ui.with_layout(Layout::right_to_left(Align::Center),|ui|{let ok=!self.db.current().draft.trim().is_empty()||self.db.current().attachment.is_some();
 submit|=ui.add_enabled(ok,Button::new(RichText::new("↑").color(c::ON_ACCENT).size(19.)).min_size(Vec2::splat(36.)).fill(if ok{c::ACCENT}else{c::TEXT_DISABLED}).rounding(10.)).on_hover_text(if self.db.ctrl_enter{"本地发送 · Ctrl+Enter"}else{"本地发送 · Enter，Shift+Enter 换行"}).on_disabled_hover_text("先输入消息或添加附件").clicked();});});
 if submit{self.db.send();self.store.dirty();self.focus_draft=true;}
 let note=if self.notice.is_some_and(|t|t.elapsed()<Duration::from_secs(3)){ui.ctx().request_repaint_after(Duration::from_secs(3));self.status.as_str()}else{"仅保存在此设备 · 未连接模型"};
 let mut info=ui.available_rect_before_wrap();info.min.y=footer;child(ui,info,"note").vertical_centered(|ui|{ui.add(Label::new(muted(note)).truncate()).on_hover_text(note);});
 }
}

