#![windows_subsystem="windows"]
mod data;
mod theme;
mod offscreen;
mod dialogue; mod attachments;
mod navigation;
use data::{Data,Storage};
use egui::{self,*,Frame};
use std::time::{Instant,Duration};
use theme::{color as c,text_secondary as muted};
const TIERS:[&str;3]=["平衡","快速","深入"];
#[derive(Clone,Copy,PartialEq,Eq,Hash,Default)]
enum Workspace {#[default] Chat,Dashboard,Tasks,Journal,Memory}
impl Workspace {fn label(self)->&'static str{match self{Self::Chat=>"对话",Self::Dashboard=>"今日概览",Self::Tasks=>"任务与提醒",Self::Journal=>"日记",Self::Memory=>"记忆"}}}
#[derive(Default)]
struct TodayApp {
 db:Data, store:Storage,workspace:Workspace,compact_sidebar_open:bool, narrow_panel:bool,settings_open:bool,
 search_open:bool,search:String,focus_search:bool,focus_draft:bool, rename:Option<(usize,String)>,delete:Option<usize>,jump:Option<usize>,
 status:String,notice:Option<Instant>,
}
fn child(ui:&mut Ui,r:Rect,key:&str)->Ui{
 let mut inner=ui.child_ui_with_id_source(r,Layout::top_down(Align::Min),key,None);inner.set_clip_rect(r.intersect(ui.clip_rect()));inner
}
fn primary(ui:&mut Ui,label:&str,enabled:bool)->bool{
 ui.add_enabled(enabled,Button::new(RichText::new(label).color(c::ON_ACCENT)).min_size(vec2(84.,36.)).fill(c::ACCENT)).clicked()
}
fn centered(ui:&mut Ui,max:f32)->Ui{
 let mut r=ui.available_rect_before_wrap();let pad=((r.width()-max)*0.5).max(0.);r=r.shrink2(vec2(pad,0.));child(ui,r,"column")
}
impl TodayApp {
 fn tell(&mut self,text:impl Into<String>){self.status=text.into();self.notice=Some(Instant::now());}
 fn go(&mut self,w:Workspace){self.workspace=w; self.compact_sidebar_open=false;self.narrow_panel=false;self.search_open=false;self.rename=None;self.delete=None;}
 fn new_chat(&mut self){self.db.create();self.go(Workspace::Chat);self.focus_draft=true;self.store.dirty();}
 fn toggle_nav(&mut self,ctx:&Context){if ctx.screen_rect().width()<760.{self.compact_sidebar_open=!self.compact_sidebar_open;}else{self.db.hide_nav=!self.db.hide_nav;self.store.dirty()}}
 fn close_panel(&mut self){if self.narrow_panel{self.narrow_panel=false}else{self.db.hide_panel=true;self.store.dirty()}}
 fn icon_button(ui:&mut Ui,glyph:&str,tip:&str)->Response{
 ui.add(Button::new(RichText::new(glyph).size(17.).color(c::ICON_SECONDARY)).min_size(Vec2::splat(34.)).frame(false)).on_hover_text(tip)
 }
 fn header(&mut self,ui:&mut Ui){
 ui.horizontal(|ui|{
 if Self::icon_button(ui,"☰","展开或收起导航 · Ctrl+B").clicked(){self.toggle_nav(ui.ctx());}
 let title=if self.workspace==Workspace::Chat {self.db.current().name()}else{self.workspace.label()};
 ui.allocate_ui(vec2(ui.available_width()-128.,34.),|ui|{ui.add(Label::new(RichText::new(title).strong().size(15.)).truncate()).on_hover_text(title);});
 ui.with_layout(Layout::right_to_left(Align::Center),|ui|{
 if Self::icon_button(ui,"◫","工作面板").clicked(){if ui.ctx().screen_rect().width()>=1080.{self.db.hide_panel=!self.db.hide_panel;self.store.dirty()}else{self.narrow_panel=true;}}
 if Self::icon_button(ui,"＋","新建对话 · Ctrl+N").clicked(){self.new_chat()}
 if Self::icon_button(ui,"⚙","设置 · Ctrl+,").clicked(){self.settings_open=true;}
 });});
 }
 fn preferences(&mut self,ui:&mut Ui){
 let intro=!self.db.onboarded;
 let ui=&mut centered(ui,620.);
 ui.add_space(if intro{(ui.available_height()*0.19).min(140.)}else{10.});
 ui.horizontal(|ui|{if !intro && Self::icon_button(ui,"←","返回 · Esc").clicked(){self.settings_open=false;}ui.heading(if intro{"欢迎使用 Today 私人版"}else{"设置"});});
 ui.add_space(16.);ui.label("对话、任务和笔记保存在本机，不连接模型服务。");
 if ui.checkbox(&mut self.db.ctrl_enter,"使用 Ctrl+Enter 保存消息").changed(){self.store.dirty()}
 if primary(ui,if intro{"进入工作区"}else{"完成"},true){self.db.onboarded=true;self.settings_open=false;self.store.dirty();}
 }
 fn paint(&mut self,ctx:&Context){
 let w=ctx.screen_rect().width();let compact=w<760.;let wide=w>=1080.;
 if !compact{self.compact_sidebar_open=false} if wide{self.narrow_panel=false}
 if ctx.input_mut(|i|i.consume_key(Modifiers::NONE,Key::Escape)){
 if self.settings_open{self.settings_open=false;}else if self.rename.take().is_some()||self.delete.take().is_some(){}else if self.search_open{self.search_open=false;}else{self.compact_sidebar_open=false;self.narrow_panel=false;}}
 if !self.db.onboarded||self.settings_open{
 CentralPanel::default().frame(Frame::none().fill(c::BACKGROUND_SURFACE).inner_margin(20.)).show(ctx,|ui|self.preferences(ui));return;
 }
 if ctx.input_mut(|i|i.consume_key(Modifiers::CTRL,Key::N)){self.new_chat()}
 if ctx.input_mut(|i|i.consume_key(Modifiers::CTRL,Key::Comma)){self.settings_open=true;}
 if ctx.input_mut(|i|i.consume_key(Modifiers::CTRL,Key::B)){self.toggle_nav(ctx);}
 if ctx.input_mut(|i|i.consume_key(Modifiers::CTRL,Key::K)){self.open_search(compact)}
 if self.compact_sidebar_open||self.narrow_panel{
 CentralPanel::default().frame(Frame::none().inner_margin(16.).fill(if self.compact_sidebar_open{c::BACKGROUND_BODY}else{c::BACKGROUND_SURFACE})).show(ctx,|ui|{
 let ui=&mut centered(ui,600.);if self.compact_sidebar_open{self.sidebar(ui)}else{ScrollArea::vertical().show(ui,|ui|self.artifact(ui));}});return;
 }
 if !compact&&!self.db.hide_nav{SidePanel::left("nav").exact_width(theme::size::SIDEBAR).resizable(false).show_separator_line(false).frame(Frame::none().inner_margin(14.).fill(c::BACKGROUND_BODY)).show(ctx,|ui|self.sidebar(ui));}
 if wide&&!self.db.hide_panel{SidePanel::right("panel").exact_width(theme::size::ARTIFACT).resizable(false).show_separator_line(false).frame(Frame::none().inner_margin(18.).fill(c::BACKGROUND_SURFACE)).show(ctx,|ui|{
 let r=ui.max_rect().expand(18.);ui.painter().vline(r.left(),r.y_range(),theme::stroke());ScrollArea::vertical().id_source("inspector").show(ui,|ui|self.artifact(ui));});}
 CentralPanel::default().frame(Frame::none().inner_margin(Margin::symmetric(16.,10.)).fill(c::BACKGROUND_SURFACE)).show(ctx,|ui|{
 self.header(ui);
 let ui=&mut centered(ui,theme::size::CONTENT_MAX);
 if self.workspace==Workspace::Chat {self.chat(ui);}else{self.workspace_page(ui);}
 });
 }
    fn artifact(&mut self, ui: &mut egui::Ui) {
        ui.horizontal(|ui| {
            ui.label(RichText::new(if self.workspace == Workspace::Dashboard {"今日概览"} else {"工作面板"}).size(14.0).strong().color(theme::color::TEXT_PRIMARY));
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| if Self::icon_button(ui, "×", "关闭工作面板").clicked() { self.close_panel(); });
        });
        let compact = ui.available_height() < 560.0;
        ui.add_space(8.0);
        ui.label(RichText::new("本机工作区").size(11.0).strong().color(theme::color::TEXT_SECONDARY));
        ui.add_space(6.0);
        let card_height = if compact { 62.0 } else { 82.0 };
        let (rect, _) = ui.allocate_exact_size(Vec2::new(ui.available_width(), card_height), Sense::hover());
        ui.painter().rect_filled(rect, theme::rounding(theme::radius::CONTAINER), theme::color::BACKGROUND_MUTED);
        ui.painter().text(rect.left_top()+Vec2::new(13.0,if compact { 15.0 } else { 19.0 }), Align2::LEFT_CENTER, "当前会话", FontId::proportional(11.0), theme::color::TEXT_SECONDARY);
        ui.painter().text(rect.left_top()+Vec2::new(13.0,if compact { 40.0 } else { 46.0 }), Align2::LEFT_CENTER, format!("{:02} 条本地草稿", self.db.current().messages.len()), FontId::proportional(17.0), theme::color::TEXT_PRIMARY);
        ui.add_space(if compact { 8.0 } else { 20.0 });
        ui.label(RichText::new("快捷入口").size(11.0).strong().color(theme::color::TEXT_SECONDARY));
        ui.add_space(4.0);
        for (label, target) in [("任务与提醒", Workspace::Tasks), ("日记", Workspace::Journal), ("记忆", Workspace::Memory)] {
            let r = ui.add_sized([ui.available_width(), if compact { 30.0 } else { 38.0 }], egui::Button::new(RichText::new(format!("{}    ›", label)).size(12.5).color(theme::color::TEXT_PRIMARY)).frame(false));
            if r.clicked() { self.go(target); }
        }
        if compact {
            ui.add_space(4.0);
            let r = ui.add_sized([ui.available_width(), 32.0], egui::Button::new(RichText::new("打开设置  ›").size(12.0).color(theme::color::TEXT_ACCENT)).frame(false));
            if r.clicked() { self.settings_open = true; self.close_panel(); }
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
        ui.horizontal(|ui| { if Self::icon_button(ui, "☰", "收起或展开侧栏").clicked() { self.toggle_nav(ui.ctx()); } ui.label(RichText::new(title).size(16.0).strong()); });
        ui.separator();
        ui.vertical_centered(|ui| {
            ui.add_space((ui.available_height()*0.27).max(55.0));
            ui.label(RichText::new(title).size(25.0).strong().color(theme::color::TEXT_PRIMARY));
            ui.add_space(10.0);
            ui.label(RichText::new(desc).size(13.0).color(theme::color::TEXT_SECONDARY));
            ui.add_space(22.0);
            if ui.add_sized([170.0, 38.0], egui::Button::new(RichText::new(action).color(theme::color::ON_ACCENT)).fill(theme::color::ACCENT)).clicked() {
                if self.workspace == Workspace::Dashboard || self.workspace == Workspace::Tasks { self.status = "已打开任务草稿入口；任务存储尚未配置".into(); }
                else if self.workspace == Workspace::Journal { self.workspace = Workspace::Chat; self.db.edit().draft = "今天的日记：".into(); }
                else if self.workspace == Workspace::Memory { self.status = "记忆草稿入口已准备；不会自动保存账户信息".into(); }
                else { self.new_chat(); }
            }
            ui.add_space(12.0);
            ui.label(RichText::new("当前数据仅保存在本机 · 未连接外部服务").size(11.0).color(theme::color::TEXT_DISABLED));
        });
    }


}
impl eframe::App for TodayApp {
 fn update(&mut self,ctx:&Context,_:&mut eframe::Frame){
 let size=ctx.screen_rect().size();if size.x>=600.&&size.y>=400.&&!ctx.input(|i|i.viewport().maximized.unwrap_or(false)||i.viewport().minimized.unwrap_or(false)) && self.db.size!=[size.x,size.y]{self.db.size=[size.x,size.y];self.store.dirty()}
 if !self.store.error.is_empty(){TopBottomPanel::top("storage_error").show(ctx,|ui|{ui.colored_label(c::ERROR,&self.store.error);});}
 self.paint(ctx);self.store.save(&self.db,false);if self.store.waiting(){ctx.request_repaint_after(Duration::from_millis(330));}
 }
 fn on_exit(&mut self,_:Option<&glow::Context>){self.store.save(&self.db,true)}
}
fn main()->eframe::Result<()>{
 let args:Vec<_>=std::env::args().collect();if args.iter().any(|a|a.starts_with("--screenshot")){if let Err(e)=offscreen::capture(&args){eprintln!("{e}");std::process::exit(2)}return Ok(())}
 let (store,db)=Storage::open();
 let options=eframe::NativeOptions{viewport:ViewportBuilder::default().with_title("Today 私人版").with_inner_size(db.size).with_min_inner_size([600.,400.]),..Default::default()};
 eframe::run_native("Today 私人版",options,Box::new(move|cc|{theme::apply(&cc.egui_ctx);Ok(Box::new(TodayApp{db,store,..Default::default()}))}))
}

