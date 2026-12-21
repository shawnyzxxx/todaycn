//! TodayCN 设计系统 Token 表：将本机 Astryx neutral light 语义映射到 egui。
//!
//! 四层架构（基底 → 表面 → 内容 → 强调），集中维护颜色、尺寸、圆角与阴影语义。
//! 组件逐区改造时复用这些 token，避免界面继续散落不一致的样式值。
//!
//! 集成方式：main.rs 顶部 `mod theme; use theme as T;`
//! 所有色值引用使用 `T::BG_PRIMARY` 等形式。
//!
//! 部分 token 为设计系统预留（深色模式、渐变背景等），暂未在 UI 中使用。
#![allow(dead_code)]

use eframe::egui::Color32;

// ═══════════════════════════════════════════════════════════════
// 第一层 · 基底（Background）—— Astryx neutral light
// ═══════════════════════════════════════════════════════════════
/// 页面底色，对齐 Astryx --color-background-body。
pub const BG_PRIMARY: Color32 = Color32::from_rgb(0xF8, 0xF9, 0xFB);
/// 导航栏底色，对齐 Astryx muted surface 的语义。
pub const BG_RAIL: Color32 = Color32::from_rgb(0xEF, 0xF2, 0xF6);
/// 保留 TodayCN 温润蓝识别度的淡色渐变。
pub const GRAD_TOP: Color32 = Color32::from_rgb(0xE8, 0xF0, 0xF8);
pub const GRAD_MID: Color32 = Color32::from_rgb(0xF8, 0xF9, 0xFB);
pub const GRAD_BOT: Color32 = Color32::from_rgb(0xF4, 0xF2, 0xF0);

// ═══════════════════════════════════════════════════════════════
// 第二层 · 表面（Surface / Card）
// ═══════════════════════════════════════════════════════════════
/// 卡片与 AI 气泡，对齐 Astryx --color-background-card。
pub const CARD: Color32 = Color32::from_rgb(0xFF, 0xFF, 0xFF);
/// 输入控件表面，对齐 Astryx --color-background-surface。
pub const INPUT: Color32 = Color32::from_rgb(0xFF, 0xFF, 0xFF);
/// 弹出层表面，对齐 Astryx --color-background-popover。
pub const POPOVER: Color32 = Color32::from_rgb(0xFF, 0xFF, 0xFF);

// ═══════════════════════════════════════════════════════════════
// 第三层 · 内容（Text / Bubble / Border）
// ═══════════════════════════════════════════════════════════════
/// 正文，对齐 Astryx text-primary。
pub const TEXT_PRIMARY: Color32 = Color32::from_rgb(0x0A, 0x13, 0x17);
/// 次要内容，对齐 Astryx text-secondary。
pub const TEXT_SECONDARY: Color32 = Color32::from_rgb(0x4E, 0x60, 0x6F);
/// 占位符与禁用态，对齐 Astryx text-disabled。
pub const TEXT_TERTIARY: Color32 = Color32::from_rgb(0xA4, 0xB0, 0xBC);
/// 用户消息气泡使用 Astryx neutral 低不透明度叠色。
// ecolor 0.28：在 linear RGB 预乘 alpha 后转回 sRGB，避免叠加发光。
pub const BUBBLE_USER: Color32 = NEUTRAL;
/// 默认分隔线与描边，对齐 Astryx border。
pub const BORDER: Color32 = Color32::from_rgba_premultiplied(1, 2, 3, 28);
/// 强调边框，对齐 Astryx border-emphasized。
pub const BORDER_EMPHASIZED: Color32 = Color32::from_rgb(0xCC, 0xD3, 0xDB);
/// 中性悬停面，对齐 Astryx neutral rgba(5, 54, 89, 0.1)。
pub const NEUTRAL: Color32 = Color32::from_rgba_premultiplied(1, 12, 26, 26);

// ═══════════════════════════════════════════════════════════════
// 第四层 · 强调与状态（Accent / Interaction / Status）
// ═══════════════════════════════════════════════════════════════
/// 主强调色，对齐 Astryx accent。
pub const ACCENT: Color32 = Color32::from_rgb(0x00, 0x64, 0xE0);
pub const ACCENT_HOVER: Color32 = Color32::from_rgb(0x00, 0x52, 0xBD);
pub const ACCENT_LIGHT: Color32 = Color32::from_rgba_premultiplied(0, 10, 22, 25);
pub const TEXT_ACCENT: Color32 = Color32::from_rgb(0x00, 0x64, 0xE0);
pub const SUCCESS: Color32 = Color32::from_rgb(0x0D, 0x86, 0x26);
pub const WARNING: Color32 = Color32::from_rgb(0xE9, 0xAF, 0x08);
pub const ERROR: Color32 = Color32::from_rgb(0xE3, 0x19, 0x3B);
pub const SUCCESS_MUTED: Color32 = Color32::from_rgba_premultiplied(1, 43, 7, 26);
pub const WARNING_MUTED: Color32 = Color32::from_rgba_premultiplied(81, 59, 1, 26);
pub const ERROR_MUTED: Color32 = Color32::from_rgba_premultiplied(79, 3, 14, 26);

// ═══════════════════════════════════════════════════════════════
// 圆角系统：Astryx inner / element / container / page
// ═══════════════════════════════════════════════════════════════
pub const RADIUS_INNER: f32 = 4.0;
pub const RADIUS_SM: f32 = 8.0;
pub const RADIUS_MD: f32 = 12.0;
pub const RADIUS_LG: f32 = 28.0;
pub const RADIUS_FULL: f32 = 9999.0;

// ═══════════════════════════════════════════════════════════════
// 布局 Token：保留 TodayCN 几何，补齐 Astryx 控件尺寸
// ═══════════════════════════════════════════════════════════════
/// 内容区最小宽度
pub const CONTENT_MIN: f32 = 520.0;
/// 栏间/卡片间距，对齐 Astryx spacing-md。
pub const CONTENT_GAP: f32 = 16.0;
pub const TRANSITION_S: f32 = 0.18;

pub const ELEMENT_SM: f32 = 28.0;
pub const ELEMENT_MD: f32 = 32.0;
pub const ELEMENT_LG: f32 = 36.0;
/// 输入区高度（具体布局使用 layout.rs 的现有几何 token）
pub const COMPOSER_H: f32 = 80.0;
/// 顶栏高度
pub const HEADER_H: f32 = 44.0;
/// 发送按钮大小（圆形直径）
pub const SEND_BTN: f32 = ELEMENT_LG;

// ═══════════════════════════════════════════════════════════════
// 阴影层级：Astryx low / medium / high
// ═══════════════════════════════════════════════════════════════
pub const SHADOW_CARD: Color32 = Color32::from_rgba_premultiplied(1, 12, 26, 26);
pub const SHADOW_MODAL: Color32 = Color32::from_rgba_premultiplied(1, 21, 39, 51);
pub const SHADOW_LOW_OFFSET: egui::Vec2 = egui::Vec2::new(0.0, 1.0);
pub const SHADOW_LOW_BLUR: f32 = 8.0;
pub const SHADOW_MED_OFFSET: egui::Vec2 = egui::Vec2::new(0.0, 1.0);
pub const SHADOW_MED_BLUR: f32 = 12.0;
pub const SHADOW_HIGH_OFFSET: egui::Vec2 = egui::Vec2::new(0.0, 2.0);
pub const SHADOW_HIGH_BLUR: f32 = 24.0;

// ═══════════════════════════════════════════════════════════════
// 辅助函数
// ═══════════════════════════════════════════════════════════════

pub fn mix(a: Color32, b: Color32, t: f32) -> Color32 {
    let t = t.clamp(0.0, 1.0);
    let [r,g,b,a] = std::array::from_fn(|i| lerp_u8(a[i], b[i], t));
    Color32::from_rgba_premultiplied(r,g,b,a)
}

// 兼容现存 UI 绘制入口；语义统一转接到上方 token。
pub const RAIL_WASH: Color32 = BG_RAIL;
pub const SURFACE: Color32 = INPUT;
pub const RIM: Color32 = BORDER_EMPHASIZED;
pub const INK: Color32 = TEXT_PRIMARY;
pub const SOFT_SHADOW: [(f32, f32, u8); 3] = [(1.0, 8.0, 0x1A), (1.0, 12.0, 0x26), (2.0, 24.0, 0x33)];

pub fn visuals() -> egui::Visuals {
    let mut v = egui::Visuals::light();
    v.override_text_color = Some(TEXT_PRIMARY);
    v.window_fill = CARD;
    v.panel_fill = BG_PRIMARY;
    v.extreme_bg_color = SURFACE;
    v.selection.bg_fill = ACCENT.linear_multiply(0.25);
    v.selection.stroke = egui::Stroke::new(1.0_f32, ACCENT);
    let w = &mut v.widgets;
    w.noninteractive.fg_stroke.color = TEXT_PRIMARY;
    w.noninteractive.bg_stroke.color = BORDER;
    w.noninteractive.bg_fill = BG_PRIMARY;
    w.noninteractive.weak_bg_fill = BG_PRIMARY;
    for (widget, fill) in [
        (&mut w.inactive, INPUT),
        (&mut w.hovered, NEUTRAL),
        (&mut w.active, ACCENT_LIGHT),
        (&mut w.open, POPOVER),
    ] {
        widget.rounding = egui::Rounding::same(RADIUS_SM);
        widget.fg_stroke.color = TEXT_PRIMARY;
        widget.bg_fill = fill;
        widget.weak_bg_fill = fill;
        widget.bg_stroke.color = BORDER;
    }
    w.hovered.bg_stroke = egui::Stroke::new(1.0_f32, BORDER_EMPHASIZED);
    w.active.bg_stroke = egui::Stroke::new(1.0_f32, ACCENT);
    v
}

pub fn lerp_u8(a: u8, b: u8, t: f32) -> u8 {
    (a as f32 + (b as f32 - a as f32) * t).round() as u8
}