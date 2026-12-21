//! 方案 A（ADR-0017，R06 签字）：`--screenshot` 离屏渲染，零可见窗口。
//!
//! 机制：winit 仅创建 32×32 隐藏窗口充当 WGL 上下文载体（WGL 必须有 HWND 才能
//! 创建 GL context），**绝不进入事件循环**（不调用 `EventLoop::run`）；渲染管线为
//! glutin 裸 context + glow 手动驱动：egui 帧 → tessellate → `egui_glow::Painter`
//! 绘制到自建 FBO `[screenshot_w, screenshot_h]` → `glReadPixels` 读回 → PNG 落盘。
//!
//! 与 eframe 正常交互路径共用 `App::paint_ui(ctx)`（ADR C2），保证两条路径 UI 不漂移。
//! 截图完成后显式释放全部 GL 资源再 `exit(code)`（ADR C4）。

use std::ffi::CString;
use std::num::NonZeroU32;
use std::sync::Arc;

use eframe::egui;
use egui_glow::Painter;
use glow::HasContext as _;
use glutin::config::ConfigTemplateBuilder;
use glutin::context::ContextAttributesBuilder;
use glutin::display::GetGlDisplay;
use glutin::prelude::*;
use glutin::surface::{SurfaceAttributesBuilder, WindowSurface};
use rwh_05::HasRawWindowHandle as _;
use winit::dpi::LogicalSize;
use winit::event_loop::EventLoopBuilder;
use winit::window::{Window, WindowBuilder};

use crate::{make_app, save_png};

/// 隐藏窗口边长：仅作 WGL 上下文载体，与最终截图分辨率无关
/// （R06 微调：1×1 在部分驱动会被 WGL 拒绝，32×32 兼容所有驱动）。
const HIDDEN_WIN: f64 = 32.0;
/// 渲染帧数：首帧完成布局与首轮纹理上传，次帧起结果稳定；3 帧覆盖字体/图片纹理就绪。
const RENDER_FRAMES: usize = 3;
/// 与 App::clear_color 一致（#f5f5f5），保证帧缓冲底色与 eframe 路径相同。
const BG_COLOR: [f32; 4] = [0.9608, 0.9608, 0.9608, 1.0];

/// 离屏渲染入口。成功返回 0（已 `std::process::exit(0)`），失败返回非 0 退出码。
///
/// `size` 为 [screenshot_w, screenshot_h]（逻辑点 = 物理像素，ppp 固定 1.0，
/// 与既有验证基线 1195×799 的像素扫描方法保持一致）。
pub fn render_screenshot(path: &str, launch: &str, size: [f32; 2], open_tier_menu: bool) -> i32 {
    let code = render_impl(path, launch, size, open_tier_menu);
    // 无论成败，释放已在 render_impl 内完成；这里统一按退出码结束进程，
    // 避免后续 eframe 初始化逻辑（单实例守卫 SetForegroundWindow 等）被执行。
    code
}

fn render_impl(path: &str, launch: &str, size: [f32; 2], open_tier_menu: bool) -> i32 {
    let sw = size[0].max(1.0) as u32;
    let sh = size[1].max(1.0) as u32;

    // ── 1. 事件循环对象：只创建不运行（ADR C1：EventLoop::run 不出现在截图路径）──
    let event_loop = match EventLoopBuilder::<()>::new().build() {
        Ok(el) => el,
        Err(e) => return fail(format!("failed to create event loop: {e}")),
    };

    // ── 2. 32×32 隐藏窗口 + GL 配置（照 eframe glow_integration 的创建链）──
    let window_builder = WindowBuilder::new()
        .with_visible(false)
        .with_inner_size(LogicalSize::new(HIDDEN_WIN, HIDDEN_WIN))
        .with_title("Today");
    let display_builder = glutin_winit::DisplayBuilder::new()
        .with_preference(glutin_winit::ApiPreference::FallbackEgl)
        .with_window_builder(Some(window_builder));
    let template = ConfigTemplateBuilder::new();
    let (window, gl_config) = match display_builder.build(&event_loop, template, |mut configs| {
        configs
            .next()
            .expect("no matching GL config for offscreen context")
    }) {
        Ok(v) => v,
        Err(e) => return fail(format!("failed to build GL display: {e}")),
    };

    // ── 3. GL context + surface + make current（WGL 需要窗口句柄）──
    let raw_handle = window
        .as_ref()
        .map(|w: &Window| w.raw_window_handle());
    let context_attributes = ContextAttributesBuilder::new().build(raw_handle);
    let not_current = match unsafe {
        gl_config
            .display()
            .create_context(&gl_config, &context_attributes)
    } {
        Ok(ctx) => ctx,
        Err(e) => return fail(format!("failed to create GL context: {e}")),
    };
    let (w32, h32) = (
        NonZeroU32::new(32).expect("32 is non-zero"),
        NonZeroU32::new(32).expect("32 is non-zero"),
    );
    let surface_attributes = SurfaceAttributesBuilder::<WindowSurface>::new()
        .build(raw_handle.expect("offscreen window handle"), w32, h32);
    let gl_surface = match unsafe {
        gl_config
            .display()
            .create_window_surface(&gl_config, &surface_attributes)
    } {
        Ok(s) => s,
        Err(e) => return fail(format!("failed to create GL surface: {e}")),
    };
    let current = match not_current.make_current(&gl_surface) {
        Ok(c) => c,
        Err(e) => return fail(format!("failed to make context current: {e}")),
    };

    // ── 4. glow context + egui_glow painter ──
    // glow 0.13 的 from_loader_function 返回 Context（非 Result），loader 直接解析 proc address。
    // glutin 0.31 的 get_proc_address 定义在 GlDisplay trait 上（display 对象，非 context）。
    let gl = Arc::new(unsafe { glow::Context::from_loader_function(|symbol| {
        let c = CString::new(symbol).expect("proc address is a valid CString");
        gl_config.display().get_proc_address(&c)
    }) });
    let mut painter = match Painter::new(gl.clone(), "", None) {
        Ok(p) => p,
        Err(e) => return fail(format!("failed to init egui_glow painter: {e}")),
    };

    // ── 5. FBO [screenshot_w, screenshot_h] + RGBA8 色彩附件 ──
    let (fbo, color_tex) = match create_fbo(&gl, sw, sh) {
        Ok(pair) => pair,
        Err(e) => {
            painter.destroy();
            return fail(e);
        }
    };

    // ── 6. egui 上下文 + App（共享 paint_ui） ──
    let egui_ctx = egui::Context::default();
    // 截图仍绘制附件入口，但禁用文件选择。页面预置仅改变内存中的显示状态。
    let mut app = make_app(&egui_ctx, Some(path.to_string()), launch.to_string());
    let page = std::env::var("TODAY_SCREENSHOT_PAGE").unwrap_or_default();
    // 明确指定应用内页面时等同于点击“稍后设置”。默认截图仍展示首次配置。
    if app.onboarding && matches!(page.as_str(), "landing" | "dashboard" | "artifact" | "search" | "collapsed" | "settings" | "settings-detail"
        | "settings-tiers" | "settings-appearance" | "settings-data") {
        app.prefs = crate::store::Settings::default();
        app.reset_probe();
        app.onboarding = false;
    }
    match page.as_str() {
        "dashboard" => app.dashboard = true,
        "artifact" => app.artifact_open = true,
        "search" => app.show_search = true,
        "collapsed" => app.sidebar_collapsed = true,
        "settings" => app.begin_settings(),
        "settings-detail" | "settings-tiers" | "settings-appearance" | "settings-data" => {
            app.begin_settings();
            app.settings_tab = match page.as_str() {
                "settings-tiers" => 1,
                "settings-appearance" => 2,
                "settings-data" => 3,
                _ => 0,
            };
            app.settings_detail = true;
        }
        _ => {}
    }

    // 仅供离屏验收：预置档位菜单开关，避免注入鼠标事件触发发送链路。
    if open_tier_menu {
        app.tier_menu_open = true;
    }
    // 只在离屏路径复用真实回复入口，不触发发送，也不持久化引用草稿。
    if std::env::var("TODAY_SCREENSHOT_REPLY").as_deref() == Ok("last") {
        if let Some(index) = app.data.messages.len().checked_sub(1) {
            app.quote_message(index);
        }
    }

    // ── 7. 手动驱动 N 帧：布局收敛 + 纹理就绪后绘到 FBO ──
    let ppp = 1.0_f32; // 逻辑点 = 物理像素，FBO 尺寸即截图尺寸
    for frame in 0..RENDER_FRAMES {
        // 菜单和设置浮窗用模拟时间走完淡入，前两帧保留布局预热。
        let mut time = frame as f64 / 60.0;
        if (open_tier_menu || app.show_settings) && frame + 1 == RENDER_FRAMES {
            time += f64::from(egui_ctx.style().animation_time);
        }
        // egui 0.28：pixels_per_point 不再在 RawInput 顶层，而是通过根 viewport 的
        // ViewportInfo.native_pixels_per_point 传递（zoom=1 → ppp=1.0）。
        let mut raw_input = egui::RawInput {
            screen_rect: Some(egui::Rect::from_min_size(
                egui::Pos2::ZERO,
                egui::vec2(sw as f32, sh as f32),
            )),
            time: Some(time),
            ..Default::default()
        };
        raw_input.viewports.insert(
            egui::ViewportId::ROOT,
            egui::ViewportInfo {
                native_pixels_per_point: Some(ppp),
                ..Default::default()
            },
        );
        let full = egui_ctx.run(raw_input, |ctx| app.paint_ui(ctx));
        for (id, delta) in &full.textures_delta.set {
            painter.set_texture(*id, delta);
        }
        let clipped = egui_ctx.tessellate(full.shapes.clone(), ppp);
        unsafe {
            gl.bind_framebuffer(glow::FRAMEBUFFER, Some(fbo));
        }
        painter.clear([sw, sh], BG_COLOR);
        painter.paint_primitives([sw, sh], ppp, &clipped);
        for id in &full.textures_delta.free {
            painter.free_texture(*id);
        }
    }

    // ── 8. 读回像素（GL 原点左下 → PNG 自上而下，逐行翻转）──
    let mut raw = vec![0u8; (sw * sh * 4) as usize];
    unsafe {
        gl.bind_framebuffer(glow::FRAMEBUFFER, Some(fbo));
        gl.read_pixels(
            0,
            0,
            sw as i32,
            sh as i32,
            glow::RGBA,
            glow::UNSIGNED_BYTE,
            glow::PixelPackData::Slice(&mut raw),
        );
    }
    let mut flipped = vec![0u8; raw.len()];
    let row_bytes = (sw * 4) as usize;
    for y in 0..sh as usize {
        let src = &raw[y * row_bytes..(y + 1) * row_bytes];
        let dst = (sh as usize - 1 - y) * row_bytes;
        flipped[dst..dst + row_bytes].copy_from_slice(src);
    }
    let img = egui::ColorImage::from_rgba_unmultiplied([sw as usize, sh as usize], &flipped);
    let saved = save_png(path, &img);

    // ── 9. 显式释放全部 GL 资源（ADR C4）──
    unsafe {
        gl.delete_texture(color_tex);
        gl.delete_framebuffer(fbo);
    }
    painter.destroy();
    drop(current);
    drop(gl_surface);
    drop(window);
    drop(event_loop);

    if saved {
        eprintln!("[offscreen] saved {path} ({sw}x{sh})");
        0
    } else {
        eprintln!("[offscreen] failed to write {path}");
        2
    }
}

/// 创建离屏 FBO [w, h]，返回 (framebuffer, color texture)。
fn create_fbo(
    gl: &glow::Context,
    w: u32,
    h: u32,
) -> Result<(glow::Framebuffer, glow::Texture), String> {
    unsafe {
        let fbo = gl.create_framebuffer().map_err(|e| e.to_string())?;
        let tex = gl.create_texture().map_err(|e| e.to_string())?;
        gl.bind_texture(glow::TEXTURE_2D, Some(tex));
        gl.tex_image_2d(
            glow::TEXTURE_2D,
            0,
            glow::RGBA8 as i32,
            w as i32,
            h as i32,
            0,
            glow::RGBA,
            glow::UNSIGNED_BYTE,
            None,
        );
        gl.tex_parameter_i32(glow::TEXTURE_2D, glow::TEXTURE_MIN_FILTER, glow::NEAREST as i32);
        gl.tex_parameter_i32(glow::TEXTURE_2D, glow::TEXTURE_MAG_FILTER, glow::NEAREST as i32);
        gl.bind_framebuffer(glow::FRAMEBUFFER, Some(fbo));
        gl.framebuffer_texture_2d(
            glow::FRAMEBUFFER,
            glow::COLOR_ATTACHMENT0,
            glow::TEXTURE_2D,
            Some(tex),
            0,
        );
        let status = gl.check_framebuffer_status(glow::FRAMEBUFFER);
        if status != glow::FRAMEBUFFER_COMPLETE {
            gl.delete_framebuffer(fbo);
            gl.delete_texture(tex);
            return Err(format!("offscreen FBO incomplete: 0x{status:x}"));
        }
        Ok((fbo, tex))
    }
}

fn fail(msg: String) -> i32 {
    eprintln!("[offscreen] {msg}");
    1
}