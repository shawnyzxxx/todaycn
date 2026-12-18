//! 温润蓝 设计系统 Token 表 — TodayCN 私人重建 v2
//!
//! 四层架构（基底 → 表面 → 内容 → 强调），子层从父层推导，改基底色气泡自动适配。
//! 每条 token 带语义角色，main.rs 不再出现裸色值。
//!
//! 集成方式：main.rs 顶部 `mod theme; use theme as T;`
//! 所有色值引用使用 `T::BG_PRIMARY` 等形式。
//!
//! 部分 token 为设计系统预留（深色模式、渐变背景等），暂未在 UI 中使用。
#![allow(dead_code)]

use eframe::egui::Color32;

// ═══════════════════════════════════════════════════════════════
// 第一层 · 基底（Background）—— 温润蓝渐变
// ═══════════════════════════════════════════════════════════════
/// 主内容区背景 — 微暖灰白带极淡蓝底
pub const BG_PRIMARY: Color32 = Color32::from_rgb(0xF2, 0xF3, 0xF5);
/// 左侧栏底色 — 比主背景暗 2%，视觉分层
pub const BG_RAIL: Color32 = Color32::from_rgb(0xED, 0xEE, 0xF0);
/// 渐变顶部色 — Dawn-like 淡蓝 #DCE8F4
pub const GRAD_TOP: Color32 = Color32::from_rgb(0xDC, 0xE8, 0xF4);
/// 渐变中部色 — 中性灰蓝过渡 #EAECF0
pub const GRAD_MID: Color32 = Color32::from_rgb(0xEA, 0xEC, 0xF0);
/// 渐变底部色 — 微暖灰底 #F3F1EF
pub const GRAD_BOT: Color32 = Color32::from_rgb(0xF3, 0xF1, 0xEF);

// ═══════════════════════════════════════════════════════════════
// 第二层 · 表面（Surface / Card）
// ═══════════════════════════════════════════════════════════════
/// 卡片、AI 气泡底色 — 纯白浮于背景上
pub const CARD: Color32 = Color32::from_rgb(0xFF, 0xFF, 0xFF);
/// 输入框底色 — 与卡片同级
pub const INPUT: Color32 = Color32::from_rgb(0xFF, 0xFF, 0xFF);

// ═══════════════════════════════════════════════════════════════
// 第三层 · 内容（Text / Bubble / Border）
// ═══════════════════════════════════════════════════════════════
/// 正文 — 近黑但有暖底，非纯 #000
pub const TEXT_PRIMARY: Color32 = Color32::from_rgb(0x1A, 0x1C, 0x1E);
/// 次要文字 — 灰蓝调，不冷不刺
pub const TEXT_SECONDARY: Color32 = Color32::from_rgb(0x6B, 0x72, 0x80);
/// 占位符 / 最淡辅助文字
pub const TEXT_TERTIARY: Color32 = Color32::from_rgb(0x9C, 0xA3, 0xAF);
/// 用户气泡 — BG_PRIMARY 混入 8% 黑色 → #DEDFE1
pub const BUBBLE_USER: Color32 = Color32::from_rgb(0xDE, 0xDF, 0xE1);
/// 分隔线 / 卡片描边
pub const BORDER: Color32 = Color32::from_rgb(0xE5, 0xE7, 0xEB);

// ═══════════════════════════════════════════════════════════════
// 第四层 · 强调（Accent / Interaction）
// ═══════════════════════════════════════════════════════════════
/// 主强调色 — 温润蓝，比 systemBlue 暖、比灰蓝亮 #5B8DEF
pub const ACCENT: Color32 = Color32::from_rgb(0x5B, 0x8D, 0xEF);
/// Hover 态 — ACCENT 暗 8%
pub const ACCENT_HOVER: Color32 = Color32::from_rgb(0x4E, 0x7F, 0xE0);
/// 选中背景 / Chip 底色 — ACCENT 透明度 10%
pub const ACCENT_LIGHT: Color32 = Color32::from_rgb(0xEE, 0xF2, 0xFB);

// ═══════════════════════════════════════════════════════════════
// 圆角系统
// ═══════════════════════════════════════════════════════════════
pub const RADIUS_SM: f32 = 8.0;
pub const RADIUS_MD: f32 = 12.0;
pub const RADIUS_LG: f32 = 18.0;

// ═══════════════════════════════════════════════════════════════
// 布局 Token
// ═══════════════════════════════════════════════════════════════
/// 内容区最小宽度
pub const CONTENT_MIN: f32 = 520.0;
/// 栏间/卡片间距
pub const CONTENT_GAP: f32 = 16.0;
/// 输入区高度
pub const COMPOSER_H: f32 = 80.0;
/// 顶栏高度
pub const HEADER_H: f32 = 44.0;
/// 发送按钮大小（圆形直径）
pub const SEND_BTN: f32 = 36.0;

// ═══════════════════════════════════════════════════════════════
// 阴影层级
// ═══════════════════════════════════════════════════════════════
/// 卡片轻柔阴影
pub const SHADOW_CARD: Color32 = Color32::from_rgba_premultiplied(0, 0, 0, 15);
/// 弹窗投影
pub const SHADOW_MODAL: Color32 = Color32::from_rgba_premultiplied(0, 0, 0, 30);

// ═══════════════════════════════════════════════════════════════
// 辅助函数
// ═══════════════════════════════════════════════════════════════

/// 根据窗口高度 y 计算 Dawn-like 渐变色（从上到下：淡蓝 → 灰蓝 → 微暖）
/// t ∈ [0, 1]：0=顶部，1=底部
pub fn dawn_gradient(t: f32) -> Color32 {
    let v = t.clamp(0.0, 1.0) * 2.0;
    if v < 1.0 { mix(GRAD_TOP, GRAD_MID, v) } else { mix(GRAD_MID, GRAD_BOT, v - 1.0) }
}

pub fn mix(a: Color32, b: Color32, t: f32) -> Color32 {
    let t = t.clamp(0.0, 1.0);
    let [r,g,b,a] = std::array::from_fn(|i| lerp_u8(a[i], b[i], t));
    Color32::from_rgba_premultiplied(r,g,b,a)
}

pub const RAIL_WASH: Color32 = Color32::from_rgba_premultiplied(91, 91, 91, 91);
pub const SURFACE: Color32 = Color32::from_rgba_premultiplied(208, 208, 208, 208);
pub const RIM: Color32 = Color32::from_rgba_premultiplied(232, 232, 232, 232);
pub const INK: Color32 = Color32::from_rgb(42, 60, 85);
pub const SOFT_SHADOW: [(f32,f32,u8); 5] = [(11.,5.,3),(7.,4.,4),(4.,3.,5),(2.,2.,6),(0.,1.,9)];
const SKY: Color32 = Color32::from_rgb(167, 205, 251);
const ICE: Color32 = Color32::from_rgb(183, 231, 237);
const SUN: Color32 = Color32::from_rgb(255, 226, 206);

pub fn backdrop(rect: egui::Rect) -> egui::Mesh {
    const NX: u32 = 32;
    const NY: u32 = 22;
    let mut mesh = egui::Mesh::default();
    mesh.reserve_vertices(((NX+1)*(NY+1)) as usize);
    mesh.reserve_triangles((NX*NY*2) as usize);
    for j in 0..=NY {
        let y = j as f32 / NY as f32;
        for i in 0..=NX {
            let x = i as f32 / NX as f32;
            let glow = |cx:f32,cy:f32| (-5.0*((x-cx).powi(2)+(y-cy).powi(2))).exp();
            let c = mix(dawn_gradient(y), SKY, 0.68*glow(0.16,0.14));
            let c = mix(c, ICE, 0.51*glow(1.0,0.26));
            let c = mix(c, SUN, 0.57*glow(0.84,1.03));
            let c = mix(c, CARD, 0.62*glow(0.59,0.45));
            mesh.colored_vertex(rect.min + rect.size()*egui::vec2(x,y), c);
            if i<NX && j<NY {
                let a = j*(NX+1)+i;
                let b = a+NX+1;
                mesh.add_triangle(a,b,a+1);
                mesh.add_triangle(a+1,b,b+1);
            }
        }
    }
    mesh
}

pub fn visuals() -> egui::Visuals {
    let mut v = egui::Visuals::light();
    v.override_text_color = Some(TEXT_PRIMARY);
    v.window_fill = CARD;
    v.panel_fill = BG_PRIMARY;
    v.extreme_bg_color = SURFACE;
    v.selection.bg_fill = ACCENT.linear_multiply(0.25);
    v.selection.stroke = egui::Stroke::new(1.0_f32, INK);
    let w = &mut v.widgets;
    w.noninteractive.fg_stroke.color = INK;
    w.noninteractive.bg_stroke.color = BORDER;
    for (widget,fill) in [(&mut w.inactive,SURFACE),(&mut w.hovered,CARD),(&mut w.active,ACCENT_LIGHT),(&mut w.open,ACCENT_LIGHT)] {
        widget.rounding = egui::Rounding::same(RADIUS_SM);
        widget.fg_stroke.color = INK;
        widget.bg_fill = fill;
        widget.weak_bg_fill = fill;
        widget.bg_stroke.color = BORDER;
    }
    w.active.bg_stroke = egui::Stroke::new(1.0_f32, ACCENT);
    v
}

pub fn lerp_u8(a: u8, b: u8, t: f32) -> u8 {
    (a as f32 + (b as f32 - a as f32) * t).round() as u8
}