#![windows_subsystem = "windows"]
mod attachments;
mod data;
mod desk;
mod dialogue;
mod icons;
mod navigation;
mod offscreen;
mod settings;
mod theme;
use data::{Data, Storage};
use egui::{self, Frame, *};
use icons::Glyph;
use std::sync::mpsc::{self, Receiver, TryRecvError};
use std::time::{Duration, Instant};
use theme::{color as c, text_secondary as muted};
use tray_icon::{
    menu::{Menu, MenuEvent, MenuItem},
    Icon, MouseButton, TrayIcon, TrayIconBuilder, TrayIconEvent,
};
const TIERS: [&str; 3] = ["平衡", "快速", "深入"];
#[derive(Clone, Copy, PartialEq, Eq, Hash, Default)]
enum Workspace {
    #[default]
    Chat,
    Dashboard,
    Tasks,
    Journal,
    Memory,
}
#[derive(Clone, Copy, Debug)]
enum TrayAction {
    Show,
    Quit,
}
impl Workspace {
    fn label(self) -> &'static str {
        match self {
            Self::Chat => "对话",
            Self::Dashboard => "今日概览",
            Self::Tasks => "任务与提醒",
            Self::Journal => "日记",
            Self::Memory => "记忆",
        }
    }
}
#[derive(Default)]
struct TodayApp {
    brand: Option<TextureHandle>,
    prefs: settings::Preferences,
    editors: [desk::Editor; 3],
    selected: Option<(u64, usize)>,
    db: Data,
    store: Storage,
    workspace: Workspace,
    compact_sidebar_open: bool,
    narrow_panel: bool,
    settings_open: bool,
    search_open: bool,
    search: String,
    search_cursor: usize,
    composing: bool,
    ime_busy: bool,
    focus_search: bool,
    focus_rename: bool,
    focus_draft: bool,
    rename: Option<(usize, String)>,
    delete: Option<usize>,
    delete_message: Option<(u64, usize)>,
    jump: Option<usize>,
    latest: Option<u64>,
    status: String,
    notice: Option<Instant>,
    tray: Option<TrayIcon>,
    tray_rx: Option<Receiver<TrayAction>>,
    tray_quitting: bool,
}
// egui's consume_key also matches extra Shift/Alt. Leave modified keys to TextEdit.
fn shortcut(ctx: &Context, pattern: Modifiers, key: Key) -> bool {
    ctx.input_mut(|input| {
        let mut pressed = false;
        input.events.retain(|event| {
            if let Event::Key {
                key: k,
                pressed: true,
                repeat,
                modifiers,
                ..
            } = event
            {
                if *k == key && modifiers.matches_exact(pattern) {
                    pressed |= !repeat || matches!(key, Key::ArrowUp | Key::ArrowDown);
                    return false;
                }
            }
            true
        });
        pressed
    })
}
fn child(ui: &mut Ui, r: Rect, key: &str) -> Ui {
    let mut inner = ui.child_ui_with_id_source(r, Layout::top_down(Align::Min), key, None);
    inner.set_clip_rect(r.intersect(ui.clip_rect()));
    inner
}
fn primary(ui: &mut Ui, label: &str, enabled: bool) -> bool {
    ui.add_enabled(
        enabled,
        Button::new(RichText::new(label).color(c::ON_ACCENT))
            .min_size(vec2(84., 36.))
            .fill(c::ACCENT),
    )
    .clicked()
}
fn centered(ui: &mut Ui, max: f32) -> Ui {
    let mut r = ui.available_rect_before_wrap();
    let pad = ((r.width() - max) * 0.5).max(0.);
    r = r.shrink2(vec2(pad, 0.));
    child(ui, r, "column")
}
impl TodayApp {
    fn tell(&mut self, text: impl Into<String>) {
        self.status = text.into();
        self.notice = Some(Instant::now());
    }
    fn go(&mut self, w: Workspace) {
        self.jump = None;
        self.latest = None;
        self.delete_message = None;
        self.notice = None;
        self.workspace = w;
        self.compact_sidebar_open = false;
        self.narrow_panel = false;
        self.close_search();
        self.rename = None;
        self.delete = None;
    }
    fn new_chat(&mut self) {
        self.db.create();
        self.selected = None;
        self.go(Workspace::Chat);
        self.focus_draft = true;
        self.store.dirty();
    }
    fn toggle_nav(&mut self, ctx: &Context) {
        if ctx.screen_rect().width() < 760. {
            self.compact_sidebar_open = !self.compact_sidebar_open;
        } else {
            self.db.hide_nav = !self.db.hide_nav;
            self.narrow_panel = false;
            self.store.dirty()
        }
        if !self.compact_sidebar_open && (ctx.screen_rect().width() < 760. || self.db.hide_nav) {
            self.close_search();
            self.rename = None;
            self.delete = None;
        }
    }
    fn close_panel(&mut self) {
        if self.narrow_panel {
            self.narrow_panel = false
        } else {
            self.db.hide_panel = true;
            self.store.dirty()
        }
    }
    fn header(&mut self, ui: &mut Ui) {
        ui.horizontal(|ui| {
            if Glyph::Menu.button(ui, "展开或收起导航 · Ctrl+B").clicked() {
                self.toggle_nav(ui.ctx());
            }
            let title = if self.workspace == Workspace::Chat {
                self.db.current().name()
            } else {
                self.workspace.label()
            };
            ui.allocate_ui(vec2(ui.available_width() - 128., 34.), |ui| {
                ui.add(Label::new(RichText::new(title).strong().size(15.)).truncate())
                    .on_hover_text(title);
            });
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                let panel_open = ui.ctx().screen_rect().width() >= 1080. && !self.db.hide_panel;
                let tip = if panel_open {
                    "收起工作面板"
                } else {
                    "打开工作面板"
                };
                if Glyph::Panel.control(ui, tip, panel_open).clicked() {
                    if ui.ctx().screen_rect().width() >= 1080. {
                        self.db.hide_panel = !self.db.hide_panel;
                        self.store.dirty()
                    } else {
                        self.narrow_panel = true;
                    }
                }
                if Glyph::New.button(ui, "新建对话 · Ctrl+N").clicked() {
                    self.new_chat()
                }
                if Glyph::Settings.button(ui, "设置 · Ctrl+,").clicked() {
                    self.settings_open = true;
                }
            });
        });
    }
    fn paint(&mut self, ctx: &Context) {
        let w = ctx.screen_rect().width();
        let compact = w < 760.;
        let wide = w >= 1080.;
        if !compact {
            self.compact_sidebar_open = false
        }
        if wide {
            self.narrow_panel = false
        }
        self.ime_busy = self.composing;
        ctx.input(|input| {
            for event in &input.events {
                match event {
                    Event::Ime(ImeEvent::Preedit(s)) => {
                        self.composing = !s.is_empty();
                        self.ime_busy |= self.composing;
                    }
                    Event::Ime(ImeEvent::Commit(_)) => {
                        self.ime_busy = true;
                        self.composing = false;
                    }
                    Event::Ime(ImeEvent::Disabled) | Event::WindowFocused(false) => {
                        self.composing = false
                    }
                    _ => {}
                }
            }
        });
        if !self.ime_busy && shortcut(ctx, Modifiers::NONE, Key::Escape) {
            if ctx.memory(|m| m.any_popup_open()) {
                ctx.memory_mut(|m| m.close_popup());
            } else if self.settings_open {
                self.settings_open = false;
            } else if self.narrow_panel && !self.compact_sidebar_open {
                self.narrow_panel = false;
            } else if self.rename.is_some() || self.delete.is_some() {
                self.rename = None;
                self.delete = None;
            } else if self.delete_message.take().is_some() {
                ctx.request_repaint();
            } else if self.search_open {
                self.close_search();
            } else if self.compact_sidebar_open {
                self.compact_sidebar_open = false;
            } else if wide && self.db.onboarded && !self.db.hide_panel {
                self.close_panel();
            }
        }
        if self.db.onboarded && !self.settings_open && shortcut(ctx, Modifiers::CTRL, Key::Comma) {
            self.settings_open = true;
        }
        if !self.db.onboarded || self.settings_open {
            CentralPanel::default()
                .frame(Frame::none().fill(c::BACKGROUND_SURFACE).inner_margin(20.))
                .show(ctx, |ui| self.preferences(ui));
            return;
        }
        if shortcut(ctx, Modifiers::CTRL, Key::N) {
            self.new_chat()
        }
        if shortcut(ctx, Modifiers::CTRL, Key::B) {
            self.toggle_nav(ctx);
        }
        if shortcut(ctx, Modifiers::CTRL, Key::K) {
            self.open_search(compact)
        }
        if self.compact_sidebar_open || self.narrow_panel {
            CentralPanel::default()
                .frame(
                    Frame::none()
                        .inner_margin(16.)
                        .fill(if self.compact_sidebar_open {
                            c::BACKGROUND_BODY
                        } else {
                            c::BACKGROUND_SURFACE
                        }),
                )
                .show(ctx, |ui| {
                    let ui = &mut centered(
                        ui,
                        if self.compact_sidebar_open {
                            600.
                        } else {
                            816.
                        },
                    );
                    if self.compact_sidebar_open {
                        self.sidebar(ui)
                    } else {
                        self.artifact(ui);
                    }
                });
            return;
        }
        if !compact && !self.db.hide_nav {
            SidePanel::left("nav")
                .exact_width(theme::size::SIDEBAR)
                .resizable(false)
                .show_separator_line(false)
                .frame(Frame::none().inner_margin(14.).fill(c::BACKGROUND_BODY))
                .show(ctx, |ui| self.sidebar(ui));
        }
        if wide && !self.db.hide_panel {
            SidePanel::right("panel")
                .exact_width(theme::size::ARTIFACT)
                .resizable(false)
                .show_separator_line(false)
                .frame(Frame::none().inner_margin(18.).fill(c::BACKGROUND_SURFACE))
                .show(ctx, |ui| {
                    let r = ui.max_rect().expand(18.);
                    ui.painter().vline(r.left(), r.y_range(), theme::stroke());
                    self.artifact(ui);
                });
        }
        CentralPanel::default()
            .frame(
                Frame::none()
                    .inner_margin(Margin::symmetric(16., 10.))
                    .fill(c::BACKGROUND_SURFACE),
            )
            .show(ctx, |ui| {
                self.header(ui);
                let ui = &mut centered(ui, theme::size::CONTENT_MAX);
                if self.workspace == Workspace::Chat {
                    self.chat(ui);
                } else {
                    self.workspace_page(ui);
                }
            });
    }
}
impl eframe::App for TodayApp {
    fn update(&mut self, ctx: &Context, _: &mut eframe::Frame) {
        if let Some(rx) = &self.tray_rx {
            loop {
                match rx.try_recv() {
                    Ok(TrayAction::Show) => {
                        ctx.send_viewport_cmd(ViewportCommand::Visible(true));
                        ctx.send_viewport_cmd(ViewportCommand::Minimized(false));
                        ctx.send_viewport_cmd(ViewportCommand::Focus);
                    }
                    Ok(TrayAction::Quit) => {
                        self.tray_quitting = true;
                        ctx.send_viewport_cmd(ViewportCommand::Close)
                    }
                    Err(TryRecvError::Empty) => break,
                    Err(TryRecvError::Disconnected) => break,
                }
            }
        }
        if ctx.input(|i| i.viewport().close_requested())
            && self.tray.is_some()
            && !self.tray_quitting
        {
            ctx.send_viewport_cmd(ViewportCommand::CancelClose);
            ctx.send_viewport_cmd(ViewportCommand::Visible(false));
        }
        let size = ctx.screen_rect().size();
        if size.x >= 600.
            && size.y >= 400.
            && !ctx.input(|i| {
                i.viewport().maximized.unwrap_or(false) || i.viewport().minimized.unwrap_or(false)
            })
            && self.db.size != [size.x, size.y]
        {
            self.db.size = [size.x, size.y];
            self.store.dirty()
        }
        if !self.store.error.is_empty() {
            TopBottomPanel::top("storage_error").show(ctx, |ui| {
                ui.colored_label(c::ERROR, &self.store.error);
            });
        }
        self.reminders(ctx);
        self.paint(ctx);
        let waiting = self.store.waiting();
        let failed = !self.store.error.is_empty();
        self.store.save(&self.db, false);
        if waiting != self.store.waiting() || failed != !self.store.error.is_empty() {
            ctx.request_repaint();
        }
        if self.store.waiting() {
            ctx.request_repaint_after(Duration::from_millis(330));
        }
    }
    fn on_exit(&mut self, _: Option<&glow::Context>) {
        self.store.save(&self.db, true)
    }
}
fn app_icon() -> IconData {
    eframe::icon_data::from_png_bytes(include_bytes!("today.png"))
        .expect("invalid bundled TodayCN icon")
}

impl TodayApp {
    fn show_brand(&mut self, ui: &mut Ui) {
        let texture = self.brand.get_or_insert_with(|| {
            let icon = app_icon();
            let size = [icon.width as usize, icon.height as usize];
            ui.ctx().load_texture(
                "today-brand",
                ColorImage::from_rgba_unmultiplied(size, &icon.rgba),
                TextureOptions::LINEAR,
            )
        });
        ui.add(
            Image::new((texture.id(), Vec2::splat(30.)))
                .rounding(theme::rounding(theme::radius::ELEMENT)),
        );
    }
}

fn main() -> eframe::Result<()> {
    let args: Vec<_> = std::env::args().collect();
    if args.iter().any(|a| a.starts_with("--screenshot")) {
        if let Err(e) = offscreen::capture(&args) {
            eprintln!("{e}");
            std::process::exit(2)
        }
        return Ok(());
    }
    let (store, db) = Storage::open();
    let options = eframe::NativeOptions {
        viewport: ViewportBuilder::default()
            .with_title("Today 私人版")
            .with_icon(app_icon())
            .with_inner_size(db.size)
            .with_min_inner_size([600., 400.]),
        ..Default::default()
    };
    eframe::run_native(
        "Today 私人版",
        options,
        Box::new(move |cc| {
            theme::apply(&cc.egui_ctx);
            let (tx, rx) = mpsc::channel();
            let tray = create_tray().map_err(|e| {
                eprintln!("系统托盘初始化失败：{e}");
                Box::<dyn std::error::Error + Send + Sync>::from(e.to_string())
            })?;
            let menu_tx = tx.clone();
            let ctx = cc.egui_ctx.clone();
            MenuEvent::set_event_handler(Some(move |event: tray_icon::menu::MenuEvent| {
                let action = match event.id.0.as_str() {
                    "today.show" => Some(TrayAction::Show),
                    "today.quit" => Some(TrayAction::Quit),
                    _ => None,
                };
                if let Some(a) = action {
                    let _ = menu_tx.send(a);
                    ctx.request_repaint();
                }
            }));
            let ctx = cc.egui_ctx.clone();
            let tray_tx = tx.clone();
            TrayIconEvent::set_event_handler(Some(move |event: TrayIconEvent| {
                if let TrayIconEvent::DoubleClick {
                    button: MouseButton::Left,
                    ..
                } = event
                {
                    let _ = tray_tx.send(TrayAction::Show);
                    ctx.request_repaint();
                }
            }));
            Ok(Box::new(TodayApp {
                db,
                store,
                tray: Some(tray),
                tray_rx: Some(rx),
                ..Default::default()
            }))
        }),
    )
}

fn create_tray() -> Result<TrayIcon, Box<dyn std::error::Error>> {
    let menu = Menu::new();
    let show = MenuItem::with_id("today.show", "显示 Today 私人版", true, None);
    let quit = MenuItem::with_id("today.quit", "退出", true, None);
    menu.append(&show)?;
    menu.append(&quit)?;
    let icon = Icon::from_resource(101, Some((32, 32)))?;
    let tray = TrayIconBuilder::new()
        .with_menu(Box::new(menu))
        .with_icon(icon)
        .with_tooltip("Today 私人版")
        .build()?;
    Ok(tray)
}
