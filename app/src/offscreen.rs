use crate::{theme, TodayApp};
use glow::HasContext;
use glutin::{
    config::ConfigTemplateBuilder,
    context::ContextAttributesBuilder,
    display::GetGlDisplay,
    prelude::*,
    surface::{SurfaceAttributesBuilder, WindowSurface},
};
use rwh_05::HasRawWindowHandle;
use std::{env, ffi::CString, fs::File, num::NonZeroU32, path::Path, sync::Arc};
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

pub fn write_png(path: &Path, w: u32, h: u32, rgba: &[u8]) -> Result<()> {
    let mut encoder = png::Encoder::new(std::io::BufWriter::new(File::create(path)?), w, h);
    encoder.set_color(png::ColorType::Rgba);
    encoder.set_depth(png::BitDepth::Eight);
    let mut stream = encoder.write_header()?;
    stream.write_image_data(rgba)?;
    stream.finish()?;
    Ok(())
}
pub fn capture(args: &[String]) -> Result<()> {
    let arg = |key: &str| {
        args.windows(2)
            .find(|p| p[0] == key)
            .map(|p| p[1].as_str())
            .or_else(|| args.iter().find_map(|v| v.strip_prefix(&format!("{key}="))))
    };
    let path = Path::new(
        arg("--screenshot")
            .filter(|p| !p.starts_with('-'))
            .ok_or("缺少 PNG 输出路径")?,
    );
    if path.extension().and_then(|v| v.to_str()) != Some("png") || path.is_symlink() {
        return Err("输出必须是 PNG".into());
    }
    let root = env::var_os("TODAY_WORKDIR")
        .filter(|v| !v.is_empty())
        .ok_or("请指定隔离工作目录")?;
    let root = Path::new(&root).canonicalize()?;
    if !path
        .parent()
        .ok_or("缺少输出目录")?
        .canonicalize()?
        .starts_with(&root)
    {
        return Err("截图仅写入隔离目录".into());
    }
    let (x, y) = arg("--size")
        .unwrap_or("1195x799")
        .split_once('x')
        .ok_or("尺寸应为 宽x高")?;
    let (w, h) = (x.parse::<u32>()?, y.parse::<u32>()?);
    if !(600..=4096).contains(&w) || !(400..=4096).contains(&h) {
        return Err("截图尺寸超出范围".into());
    }
    let page = env::var("TODAY_SCREENSHOT_PAGE").unwrap_or_default();
    let mut app = TodayApp::default();
    app.db.onboarded = page != "welcome";
    app.settings_open = matches!(page.as_str(), "settings" | "api" | "privacy");
    app.prefs.tab = match page.as_str() {
        "api" => 1,
        "privacy" => 2,
        _ => 0,
    };
    app.narrow_panel = w < 1080 && page == "artifact";
    app.db.hide_nav = page == "collapsed";
    app.compact_sidebar_open = page == "compact-sidebar";
    use crate::Workspace::*;
    app.workspace = match page.as_str() {
        "tasks" => Tasks,
        "journal" => Journal,
        "memory" => Memory,
        "dashboard" => Dashboard,
        _ => Chat,
    };
    // Explicit preview input stays in memory. Never open the desktop store.
    if matches!(
        page.as_str(),
        "history"
            | "history-delete"
            | "history-search"
            | "history-start"
            | "history-return"
            | "history-middle"
    ) {
        let text = env::var("TODAY_SCREENSHOT_TEXT").map_err(|_| "缺少离屏预览文本")?;
        if text.len() > 65536 {
            return Err("预览文本过长".into());
        }
        for line in text
            .lines()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .take(100)
        {
            app.db.edit().draft = line.to_owned();
            app.db.send();
        }
        let chat = app.db.current();
        let last = chat.messages.len().checked_sub(1).ok_or("预览文本为空")?;
        match page.as_str() {
            "history-delete" => app.delete_message = Some((chat.id, last)),
            "history-start" | "history-return" | "history-middle" => {
                let index = if page == "history-middle" {
                    last / 2
                } else {
                    0
                };
                app.selected = Some((chat.id, index));
                app.jump = Some(index);
            }
            "history-search" => {
                app.open_search(w < 760);
                app.search = env::var("TODAY_SCREENSHOT_QUERY").unwrap_or_default();
            }
            _ => {}
        }
    } else if page == "search" {
        app.open_search(w < 760);
    }
    let ctx = egui::Context::default();
    theme::apply(&ctx);
    let events = winit::event_loop::EventLoop::new()?;
    let stub = winit::window::WindowBuilder::new()
        .with_visible(false)
        .with_active(false)
        .with_inner_size(winit::dpi::PhysicalSize::new(32, 32));
    let (window, cfg) = glutin_winit::DisplayBuilder::new()
        .with_window_builder(Some(stub))
        .build(&events, ConfigTemplateBuilder::new(), |mut options| {
            options.next().expect("没有可用的 WGL 配置")
        })?;
    let window = window.ok_or("无法创建隐藏上下文")?;
    let raw = window.raw_window_handle();
    let size = NonZeroU32::new(32).unwrap();
    let display = cfg.display();
    // Keep the unshown HWND alive until the GL resources are dropped. Never swap buffers.
    unsafe {
        let surface = display.create_window_surface(
            &cfg,
            &SurfaceAttributesBuilder::<WindowSurface>::new().build(raw, size, size),
        )?;
        let _binding = display
            .create_context(&cfg, &ContextAttributesBuilder::new().build(Some(raw)))?
            .make_current(&surface)?;
        let gl = Arc::new(glow::Context::from_loader_function(|name| {
            display.get_proc_address(&CString::new(name).unwrap())
        }));
        let target = gl.create_framebuffer()?;
        let color = gl.create_renderbuffer()?;
        gl.bind_renderbuffer(glow::RENDERBUFFER, Some(color));
        gl.renderbuffer_storage(glow::RENDERBUFFER, glow::RGBA8, w as i32, h as i32);
        gl.bind_framebuffer(glow::FRAMEBUFFER, Some(target));
        gl.framebuffer_renderbuffer(
            glow::FRAMEBUFFER,
            glow::COLOR_ATTACHMENT0,
            glow::RENDERBUFFER,
            Some(color),
        );
        if gl.check_framebuffer_status(glow::FRAMEBUFFER) != glow::FRAMEBUFFER_COMPLETE {
            return Err("离屏缓冲未就绪".into());
        }
        let mut painter = egui_glow::Painter::new(gl.clone(), "", None)?;
        let mut pixels = vec![0; (w * h * 4) as usize];
        for n in 0..6 {
            if n == 3 && page == "history-return" {
                app.selected = None;
                app.latest = Some(app.db.current().id);
            }
            let input = egui::RawInput {
                screen_rect: Some(egui::Rect::from_min_size(
                    egui::Pos2::ZERO,
                    egui::vec2(w as f32, h as f32),
                )),
                time: Some(n as f64 * 0.15),
                ..Default::default()
            };
            let out = ctx.run(input, |ctx| app.paint(ctx));
            let meshes = ctx.tessellate(out.shapes, 1.0);
            gl.bind_framebuffer(glow::FRAMEBUFFER, Some(target));
            painter.clear(
                [w, h],
                theme::color::BACKGROUND_SURFACE.to_normalized_gamma_f32(),
            );
            painter.paint_and_update_textures([w, h], 1.0, &meshes, &out.textures_delta);
        }
        gl.read_pixels(
            0,
            0,
            w as i32,
            h as i32,
            glow::RGBA,
            glow::UNSIGNED_BYTE,
            glow::PixelPackData::Slice(&mut pixels),
        );
        let err = gl.get_error();
        painter.destroy();
        gl.delete_renderbuffer(color);
        gl.delete_framebuffer(target);
        if err != glow::NO_ERROR {
            return Err(format!("GL 错误 {err}").into());
        }
        let stride = w as usize * 4;
        let (head, tail) = pixels.split_at_mut(h as usize / 2 * stride);
        for (a, b) in head
            .chunks_exact_mut(stride)
            .zip(tail.rchunks_exact_mut(stride))
        {
            a.swap_with_slice(b)
        }
        write_png(path, w, h, &pixels)
    }
}
