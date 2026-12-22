use super::*;
fn row(ui:&mut Ui,text:&str,selected:bool,suffix:&str)->bool{
 let (r,response)=ui.allocate_exact_size(vec2(ui.available_width(),36.),Sense::click());
 let t=ui.ctx().animate_bool_with_time_and_easing(response.id.with("hover"),response.hovered()||response.has_focus(),0.16,|x|1.-(1.-x).powi(3));
 if selected {ui.painter().rect_filled(r,8.,c::BACKGROUND_SURFACE);}else if t>0.{ui.painter().rect_filled(r,8.,c::OVERLAY_HOVER.gamma_multiply(t));}
 if response.has_focus(){ui.painter().rect_stroke(r,8.,Stroke::new(1.0_f32,c::ACCENT));}
 ui.painter().text(r.left_center()+vec2(12.,0.),Align2::LEFT_CENTER,text,FontId::proportional(14.),if selected{c::ACCENT}else{c::TEXT_PRIMARY});
 ui.painter().text(r.right_center()-vec2(12.,0.),Align2::RIGHT_CENTER,suffix,FontId::monospace(11.),c::TEXT_SECONDARY);
 response.on_hover_cursor(CursorIcon::PointingHand).clicked()
}
impl TodayApp {
 pub(super) fn open_search(&mut self,compact:bool){self.search_open=true;self.focus_search=true;self.compact_sidebar_open=compact; self.narrow_panel=false;self.db.hide_nav=false;self.store.dirty();}
 pub(super) fn sidebar(&mut self,ui:&mut Ui){
 let compact=self.compact_sidebar_open;
 ui.horizontal(|ui|{
 let (r,_)=ui.allocate_exact_size(Vec2::splat(26.),Sense::hover());let p=ui.painter();p.rect_filled(r,7.,c::ACCENT);
 let s=Stroke::new(2.2_f32,c::ON_ACCENT);p.hline(r.x_range().shrink(6.),r.top()+8.,s);p.vline(r.center().x,r.y_range().shrink(8.),s);p.circle_filled(r.right_bottom()-vec2(6.,6.),1.5,c::ON_ACCENT);
 ui.label(RichText::new("Today").size(20.).strong());ui.label(muted("私人版"));
 ui.with_layout(Layout::right_to_left(Align::Center),|ui|if Self::icon_button(ui,if compact{"×"}else{"‹"},"收起导航 · Ctrl+B").clicked(){self.toggle_nav(ui.ctx())});});
 ui.add_space(5.);
 if row(ui,"＋   新建对话",false,"Ctrl N"){self.new_chat();return;}
 if self.search_open{
 ui.horizontal(|ui|{let r=ui.add(TextEdit::singleline(&mut self.search).hint_text("搜索标题或消息").desired_width(ui.available_width()-58.).margin(Margin::same(7.)));
 if std::mem::take(&mut self.focus_search){r.request_focus()}
 if Self::icon_button(ui,"×","退出搜索 · Esc").clicked(){self.search_open=false;self.search.clear();}});
 }else if row(ui,"搜索会话",false,"Ctrl K"){self.open_search(compact)}
 let mut body=ui.available_rect_before_wrap();body.max.y-=48.;
 ScrollArea::vertical().auto_shrink([false,false]).id_source(("navigation",self.search_open)).show(&mut child(ui,body,"entries"),|ui|{
 ui.spacing_mut().item_spacing.y=3.;
 if !self.search_open{
 ui.add_space(12.);ui.label(muted("工作区"));ui.add_space(5.);
 for w in [Workspace::Chat,Workspace::Dashboard,Workspace::Tasks,Workspace::Journal,Workspace::Memory]{if row(ui,w.label(),self.workspace==w,""){self.go(w);}}
 ui.add_space(18.);ui.label(muted("最近会话"));ui.add_space(5.);}
 let q=if self.search_open{self.search.trim().to_lowercase()}else{String::new()};let mut count=0;
 for i in 0..self.db.chats.len(){
 let conv=&self.db.chats[i];if conv.id==0&&conv.messages.is_empty()&&conv.draft.is_empty()&&conv.attachment.is_none()&&conv.title.is_empty(){continue;}
 let hit=if q.is_empty(){None}else{conv.messages.iter().rposition(|m|m.text.to_lowercase().contains(&q)||m.label().to_lowercase().contains(&q))};
 if hit.is_none()&&!conv.name().to_lowercase().contains(&q)&&!conv.draft.to_lowercase().contains(&q){continue;}
 count+=1;
 let name=conv.name().to_owned();let preview=hit.map(|k|conv.messages[k].label()).unwrap_or_else(||if !conv.draft.is_empty(){format!("草稿 · {}",conv.draft.lines().next().unwrap_or_default())}else{conv.messages.last().map(|m|m.label()).unwrap_or_else(||"写下第一条消息".into())});
 let mut select=false;let mut remove=false;
 ui.push_id(conv.id,|ui|{
 if let Some((idx,value))=self.rename.as_mut().filter(|(idx,_)|*idx==i){
 let r=ui.add(TextEdit::singleline(value).id_source(("name",*idx)).char_limit(120).desired_width(f32::INFINITY));
 let mut save=r.lost_focus()&&ui.input(|i|i.key_pressed(Key::Enter));let mut cancel=false;
 ui.horizontal(|ui|{save|=ui.add_enabled(!value.trim().is_empty(),Button::new("保存")).clicked();cancel=ui.button("取消").clicked();});
 if save&&!value.trim().is_empty(){self.db.chats[i].title=value.trim().to_owned();self.store.dirty();self.rename=None;}else if cancel{self.rename=None;}
 }else if self.delete==Some(i){ui.add(Label::new(format!("删除「{name}」？")).truncate()).on_hover_text(&name);ui.horizontal(|ui|{remove=ui.button(RichText::new("确认删除").color(c::ERROR)).clicked();if ui.button("取消").clicked(){self.delete=None;}});
 }else{
 ui.horizontal(|ui|{
 let (r,res)=ui.allocate_exact_size(vec2(ui.available_width()-45.,50.),Sense::click());
 if i==self.db.active&&self.workspace==Workspace::Chat||res.hovered()||res.has_focus(){ui.painter().rect_filled(r,8.,c::BACKGROUND_SURFACE);}
 let mut item=child(ui,r.shrink2(vec2(9.,4.)),"details");item.spacing_mut().item_spacing.y=2.;item.add(Label::new(&name).truncate().selectable(false));item.add(Label::new(muted(&preview)).truncate().selectable(false));
 select=res.on_hover_text(format!("{name}\n{preview}")).clicked();
 ui.menu_button("…",|ui|{if ui.button("重命名").clicked(){self.rename=Some((i,name.clone()));self.delete=None;ui.close_menu();}if ui.button("删除会话").clicked(){self.delete=Some(i);self.rename=None;ui.close_menu();}}).response.on_hover_text("会话操作");
 });}
 });
 if remove{self.db.remove(i);self.delete=None;self.jump=None;self.store.dirty();break;}
 if select{self.db.active=i;self.go(Workspace::Chat);self.jump=hit;self.store.dirty();break;}
 }
 if count==0{if q.is_empty(){ui.label(muted("写下第一条消息后，在这里继续对话。"));}else{ui.label("没有匹配的会话或消息");if ui.button("清空搜索").clicked(){self.search.clear();self.focus_search=true;}}}
 });
 let mut footer=ui.max_rect();footer.min.y=footer.bottom()-38.;if row(&mut child(ui,footer,"footer"),"设置",false,"Ctrl ,"){self.compact_sidebar_open=false;self.settings_open=true;}
 }
}
