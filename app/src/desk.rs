use super::*;
use chrono::{Local,TimeZone,NaiveDateTime};
use serde::{Deserialize,Serialize};
#[derive(Default,Serialize,Deserialize)]
#[serde(default)]
pub struct Entry{body:String,created:String,due:Option<i64>,done:bool,daily:bool}
#[derive(Default)]
pub struct Editor{body:String,when:String,daily:bool,edit:Option<usize>,remove:Option<usize>,filter:String}
const FORMAT:&str="%Y-%m-%d %H:%M";
fn date(ts:i64)->String{Local.timestamp_opt(ts,0).single().map(|t|t.format(FORMAT).to_string()).unwrap_or_default()}
fn parse(s:&str)->Option<i64>{NaiveDateTime::parse_from_str(s.trim(),FORMAT).ok()?.and_local_timezone(Local).single().map(|t|t.timestamp())}
impl Entry{
 fn overdue(&self)->bool{!self.done&&self.due.is_some_and(|d|d<=Local::now().timestamp())}
 fn toggle(&mut self){
 if self.daily&&!self.done{if let Some(old)=self.due.and_then(|ts|Local.timestamp_opt(ts,0).single()){
 let now=Local::now();let mut next=old.date_naive().max(now.date_naive()).and_time(old.time());if next<=now.naive_local()||next<=old.naive_local(){next+=chrono::Duration::days(1)}
 if let Some(next)=next.and_local_timezone(Local).earliest(){self.due=Some(next.timestamp());return}
 }}self.done=!self.done;
 }
}
fn section(ui:&mut Ui,s:&str){ui.add_space(16.);ui.label(RichText::new(s).size(16.).strong());ui.add_space(2.);}
fn snippet(ui:&mut Ui,text:&str)->Response{ui.add(Label::new(text.lines().next().unwrap_or_default()).selectable(false).truncate().sense(Sense::click())).on_hover_text(text).on_hover_cursor(CursorIcon::PointingHand)}
impl TodayApp{
 pub(super) fn reminders(&mut self,ctx:&Context){
 let tasks=&self.db.lists[0];let now=Local::now().timestamp();
 if let Some(next)=tasks.iter().filter(|t|!t.done).filter_map(|t|t.due).filter(|d|*d>now).min(){ctx.request_repaint_after(Duration::from_secs((next-now).min(30) as u64));}
 let count=tasks.iter().filter(|t|t.overdue()).count();if count==0{return}
 let mut jump=false;let mut complete=false;
 let first=tasks.iter().position(|t|t.overdue()).unwrap_or_default();
 TopBottomPanel::top("alerts").frame(Frame::none().inner_margin(Margin::symmetric(16.,5.)).fill(c::BACKGROUND_BODY)).show(ctx,|ui|{ui.horizontal(|ui|{ui.colored_label(c::ACCENT,format!("到期提醒 · {count}"));ui.allocate_ui(vec2(ui.available_width()-200.,34.),|ui|{jump=snippet(ui,&tasks[first].body).clicked();});jump|=ui.button("查看任务").clicked();complete=ui.button(if tasks[first].daily{"今日完成"}else{"完成"}).clicked();});});
 if complete{self.db.lists[0][first].toggle();self.store.dirty();}if jump{self.settings_open=false;self.go(Workspace::Tasks)}
 }
 pub(super) fn artifact(&mut self,ui:&mut Ui){
 ui.horizontal(|ui|{ui.label(RichText::new("工作面板").strong().size(16.));ui.with_layout(Layout::right_to_left(Align::Center),|ui|{if Self::icon_button(ui,"×","关闭工作面板").clicked(){self.close_panel()}});});
 ui.add_space(6.);ui.label(muted(Local::now().format("%Y 年 %m 月 %d 日").to_string()));
 section(ui,"当前对话");let conv=self.db.current();let n=conv.messages.len();
 if n==0{ui.label(muted("发送消息后，在这里选取内容，转为日记或记忆。"));if ui.button("回到输入框").clicked(){self.go(Workspace::Chat);self.focus_draft=true;}}
 else{
 ui.add(Label::new(muted(format!("{}  ·  {n} 条消息",conv.name()))).truncate()).on_hover_text(conv.name());
 let k=self.selected.filter(|(id,i)|*id==conv.id&&*i<n).map(|v|v.1).unwrap_or(n-1);
 ui.horizontal(|ui|{if ui.add_enabled(k>0,Button::new("上一条")).clicked(){self.selected=Some((conv.id,k-1));}ui.monospace(format!("{} / {n}",k+1));if ui.add_enabled(k+1<n,Button::new("下一条")).clicked(){self.selected=Some((conv.id,k+1));}});
 let content=conv.messages[k].content();ScrollArea::vertical().id_source(("extract",conv.id,k)).max_height(175.).show(ui,|ui|{ui.add(Label::new(&content).wrap().selectable(true));});
 ui.horizontal_wrapped(|ui|{if ui.button("定位").clicked(){self.go(Workspace::Chat);self.jump=Some(k)}for (idx,w,title) in [(1,Workspace::Journal,"写入日记"),(2,Workspace::Memory,"转为记忆")]{if ui.button(title).clicked(){let ed=&mut self.editors[idx];if !ed.body.is_empty(){ed.body.push('\n');}ed.body.push_str(&content);self.go(w);}}});
 }
 section(ui,"接下来");self.upcoming(ui,3);
 ui.add_space(12.);if ui.button("打开今日概览").clicked(){self.go(Workspace::Dashboard)}
 }
 fn upcoming(&mut self,ui:&mut Ui,limit:usize){
 let mut active:Vec<_>=self.db.lists[0].iter().filter(|e|!e.done).collect();active.sort_by_key(|e|e.due.unwrap_or(i64::MAX));let mut open=false;
 if active.is_empty(){ui.label(muted("没有待办。为下一件事设个提醒。"));}else{for t in active.iter().take(limit){open|=snippet(ui,&t.body).clicked();if let Some(d)=t.due{ui.label(muted(date(d)));}}}
 open|=ui.button(if active.is_empty(){"添加任务"}else{"全部任务"}).clicked();if open{self.go(Workspace::Tasks)}
 }
 fn overview(&mut self,ui:&mut Ui){
 let now=Local::now();let today=now.format("%Y-%m-%d").to_string();let tasks=&self.db.lists[0];let total=tasks.len();let done=tasks.iter().filter(|e|e.done).count();let notes=self.db.lists[1].iter().filter(|e|e.created.starts_with(&today)).count();let memories=self.db.lists[2].len();
 ui.heading(now.format("%m 月 %d 日").to_string());ui.add_space(12.);
 ui.horizontal_wrapped(|ui|{for (v,key) in [(total-done,"待办"),(done,"已完成"),(notes,"今日新日记"),(memories,"记忆")]{ui.label(RichText::new(v.to_string()).monospace().size(21.));ui.label(muted(key));ui.add_space(8.);}});
 if total>0{ui.add(ProgressBar::new(done as f32/total as f32).fill(c::ACCENT).desired_height(5.));}
 section(ui,"待办与提醒");self.upcoming(ui,5);
 for (idx,w,empty,action) in [(1,Workspace::Journal,"写一段今天值得留下的经历。","写日记"),(2,Workspace::Memory,"保存以后想在对话里引用的信息。","添加记忆")]{section(ui,w.label());let mut open=false;if let Some(e)=self.db.lists[idx].first(){open=snippet(ui,&e.body).clicked();}else{ui.label(muted(empty));}if ui.button(action).clicked()||open{self.go(w)}}
 }
 pub(super) fn workspace_page(&mut self,ui:&mut Ui){
 let w=self.workspace;ui.add_space(16.);
 ScrollArea::vertical().id_source(("desk",w)).auto_shrink([false,false]).show(ui,|ui|{
 let (idx,title,hint,action)=match w{Workspace::Tasks=>(0,"下一件事","输入任务内容","添加任务"),Workspace::Journal=>(1,"记录今天","今天发生了什么？","保存日记"),Workspace::Memory=>(2,"值得记住的事","写下偏好或常用信息，按需引用到对话","保存记忆"),_=>return self.overview(ui)};
 let tasks=idx==0;let ed=&mut self.editors[idx];let list=&mut self.db.lists[idx];ui.heading(if ed.edit.is_some(){"编辑内容"}else{title});
 ScrollArea::vertical().id_source(("write",w)).max_height(138.).show(ui,|ui|{ui.add(TextEdit::multiline(&mut ed.body).id_source(("entry",w)).desired_width(f32::INFINITY).desired_rows(if tasks{2}else{4}).margin(Margin::same(10.)).hint_text(hint));});
 let due=parse(&ed.when);let valid=!tasks||due.is_some()||ed.when.trim().is_empty()&&!ed.daily;
 if tasks{
 ui.horizontal_wrapped(|ui|{ui.add(TextEdit::singleline(&mut ed.when).desired_width(185.).margin(Margin::same(7.)).hint_text("YYYY-MM-DD HH:MM"));if ui.button("10 分钟后").clicked(){ed.when=date(Local::now().timestamp()+600)}ui.checkbox(&mut ed.daily,"每天重复");});
 if !valid{ui.colored_label(c::ERROR,"请填写有效的本地日期与时间，每天重复时不能留空。");}else{ui.label(muted("时间可留空。运行时提醒，错过的提醒下次打开时显示。"));}}
 ui.horizontal(|ui|{if primary(ui,if ed.edit.is_some(){"保存更改"}else{action},valid&&!ed.body.trim().is_empty()){
 let mut new=Entry{created:Local::now().format(FORMAT).to_string(),body:ed.body.trim().to_owned(),daily:ed.daily,due:parse(&ed.when),done:false};if let Some(i)=ed.edit{new.created=list[i].created.clone();new.done=list[i].done&&new.due==list[i].due&&!new.daily;list[i]=new;}else{list.insert(0,new);}*ed=Editor::default();self.store.dirty();}
 if (ed.edit.is_some()||!ed.body.is_empty()||!ed.when.is_empty())&&ui.button("取消").clicked(){*ed=Editor::default();}});
 ui.add_space(18.);ui.label(muted(format!("{}  ·  {}",w.label(),list.len())));
 if list.is_empty(){ui.label(muted(format!("在上方填写内容，点击「{action}」开始。")));return;}
 ui.add(TextEdit::singleline(&mut ed.filter).hint_text("筛选内容").margin(Margin::same(7.)).desired_width(f32::INFINITY));let query=ed.filter.trim().to_lowercase();let mut hits=0;let mut remove=None;let mut quote=None;
 for (i,e) in list.iter_mut().enumerate(){if !e.body.to_lowercase().contains(&query){continue}hits+=1;ui.push_id(i,|ui|{
 ui.add_space(8.);ui.add(Label::new(RichText::new(&e.body).color(if e.done{c::TEXT_SECONDARY}else{c::TEXT_PRIMARY})).wrap().selectable(true));
 ui.label(muted(if tasks{format!("{}  ·  {}{}",if e.done{"已完成"}else if e.overdue(){"已到期"}else{"待办"},e.due.map(date).unwrap_or_else(||"不提醒".into()),if e.daily{"  ·  每天"}else{""})}else{e.created.clone()}));
 ui.horizontal_wrapped(|ui|{if ed.remove==Some(i){if ui.button(RichText::new("确认删除").color(c::ERROR)).clicked(){remove=Some(i)}if ui.button("取消").clicked(){ed.remove=None;}return;}
 if tasks&&ui.button(if e.done{"恢复"}else if e.daily{"今日完成"}else{"完成"}).clicked(){e.toggle();self.store.dirty();}
 if ui.add_enabled(ed.body.is_empty()&&ed.edit.is_none(),Button::new("编辑")).on_disabled_hover_text("请先保存或取消当前编辑").clicked(){ed.body=e.body.clone();ed.edit=Some(i);ed.when=e.due.map(date).unwrap_or_default();ed.daily=e.daily;ui.scroll_to_rect(Rect::from_min_size(ui.min_rect().min-vec2(0.,100000.),Vec2::ZERO),Some(Align::Min));}
 if ui.button("引用到对话").clicked(){quote=Some(e.body.clone());}if ui.button("删除").clicked(){ed.remove=Some(i);}});
 });}
 if hits==0{ui.label("没有匹配的记录");if ui.button("清除筛选").clicked(){ed.filter.clear();}}
 if let Some(i)=remove{list.remove(i);ed.remove=None;if ed.edit==Some(i){*ed=Editor::default()}else if let Some(k)=ed.edit.as_mut(){if *k>i{*k-=1}}self.store.dirty();}
 if let Some(text)=quote{self.db.edit().draft.insert_str(0,&format!("> {}\n\n",text.replace('\n',"\n> ")));self.store.dirty();self.go(Workspace::Chat);self.focus_draft=true;}
 });
 }
}
