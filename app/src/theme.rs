use egui::{FontId, Rounding, Stroke, Style, TextStyle, Visuals};

/// Astryx Neutral 的本地 Rust token 表。
/// 所有 UI 颜色、层级、尺寸与状态都从这里取值，组件实现不直接写颜色。
#[allow(dead_code)]
pub mod color {
    use egui::Color32;

    pub const ACCENT: Color32 = Color32::from_rgb(0, 100, 224);
    pub const ACCENT_MUTED: Color32 = Color32::from_rgba_premultiplied(0, 26, 50, 51);
    pub const ON_ACCENT: Color32 = Color32::WHITE;
    pub const BACKGROUND_BODY: Color32 = Color32::from_rgb(241, 244, 247);
    pub const BACKGROUND_SURFACE: Color32 = Color32::WHITE;
    pub const BACKGROUND_CARD: Color32 = Color32::WHITE;
    pub const BACKGROUND_POPOVER: Color32 = Color32::WHITE;
    pub const BACKGROUND_MUTED: Color32 = Color32::from_rgba_premultiplied(0, 3, 4, 12);
    pub const BACKGROUND_INVERTED: Color32 = Color32::from_rgb(10, 19, 23);
    pub const TEXT_PRIMARY: Color32 = Color32::from_rgb(10, 19, 23);
    pub const TEXT_SECONDARY: Color32 = Color32::from_rgb(78, 96, 111);
    pub const TEXT_DISABLED: Color32 = Color32::from_rgb(164, 176, 188);
    pub const TEXT_ACCENT: Color32 = Color32::from_rgb(0, 100, 224);
    pub const ICON_PRIMARY: Color32 = Color32::from_rgb(10, 19, 23);
    pub const ICON_SECONDARY: Color32 = Color32::from_rgb(78, 96, 111);
    pub const ICON_DISABLED: Color32 = Color32::from_rgb(164, 176, 188);
    pub const BORDER: Color32 = Color32::from_rgba_premultiplied(0, 5, 9, 25);
    pub const BORDER_EMPHASIZED: Color32 = Color32::from_rgb(204, 211, 219);
    pub const SKELETON: Color32 = Color32::from_rgb(204, 211, 219);
    pub const TRACK: Color32 = Color32::from_rgb(204, 211, 219);
    pub const SHADOW: Color32 = Color32::from_rgba_premultiplied(0, 5, 9, 25);
    pub const OVERLAY_HOVER: Color32 = Color32::from_rgba_premultiplied(0, 3, 4, 12);
    pub const OVERLAY_PRESSED: Color32 = Color32::from_rgba_premultiplied(0, 5, 9, 25);
    pub const INFO: Color32 = Color32::from_rgb(0, 100, 224);
    pub const INFO_MUTED: Color32 = Color32::from_rgba_premultiplied(0, 26, 50, 51);
    pub const SUCCESS: Color32 = Color32::from_rgb(13, 134, 38);
    pub const SUCCESS_MUTED: Color32 = Color32::from_rgba_premultiplied(2, 31, 6, 51);
    pub const WARNING: Color32 = Color32::from_rgb(233, 175, 8);
    pub const WARNING_MUTED: Color32 = Color32::from_rgba_premultiplied(45, 33, 0, 51);
    pub const ERROR: Color32 = Color32::from_rgb(227, 25, 59);
    pub const ERROR_MUTED: Color32 = Color32::from_rgba_premultiplied(45, 5, 12, 51);
}

#[allow(dead_code)]
pub mod space {
    pub const XXS: f32 = 4.0;
    pub const XS: f32 = 8.0;
    pub const SM: f32 = 12.0;
    pub const MD: f32 = 16.0;
    pub const LG: f32 = 24.0;
    pub const XL: f32 = 32.0;
    pub const XXL: f32 = 48.0;
}

#[allow(dead_code)]
pub mod radius {
    pub const NONE: u8 = 0;
    pub const INNER: u8 = 4;
    pub const ELEMENT: u8 = 8;
    pub const CONTAINER: u8 = 12;
    pub const PAGE: u8 = 28;
    pub const FULL: u8 = 255;
}

#[allow(dead_code)]
pub mod size {
    pub const SMALL: f32 = 28.0;
    pub const MEDIUM: f32 = 32.0;
    pub const LARGE: f32 = 36.0;
    pub const SIDEBAR: f32 = 248.0;
    pub const SIDEBAR_COLLAPSED: f32 = 64.0;
    pub const ARTIFACT: f32 = 304.0;
    pub const CONTENT_MAX: f32 = 760.0;
}

#[allow(dead_code)]
pub mod type_scale {
    pub const DISPLAY: f32 = 36.0;
    pub const H1: f32 = 24.0;
    pub const H2: f32 = 20.0;
    pub const H3: f32 = 18.0;
    pub const BODY: f32 = 14.0;
    pub const LABEL: f32 = 13.0;
    pub const SUPPORTING: f32 = 12.0;
    pub const CODE: f32 = 13.0;
}

pub fn apply(ctx: &egui::Context) {
    let mut style: Style = (*ctx.style()).clone();
    style.visuals = Visuals::light();
    style.visuals.window_fill = color::BACKGROUND_SURFACE;
    style.visuals.panel_fill = color::BACKGROUND_SURFACE;
    style.visuals.faint_bg_color = color::BACKGROUND_MUTED;
    style.visuals.extreme_bg_color = color::BACKGROUND_BODY;
    style.visuals.window_stroke = Stroke::new(1.0_f32, color::BORDER);
    style.visuals.widgets.noninteractive.bg_fill = color::BACKGROUND_SURFACE;
    style.visuals.widgets.noninteractive.fg_stroke = Stroke::new(1.0_f32, color::TEXT_SECONDARY);
    style.visuals.widgets.inactive.bg_fill = color::BACKGROUND_SURFACE;
    style.visuals.widgets.inactive.fg_stroke = Stroke::new(1.0_f32, color::TEXT_SECONDARY);
    style.visuals.widgets.hovered.bg_fill = color::OVERLAY_HOVER;
    style.visuals.widgets.hovered.fg_stroke = Stroke::new(1.0_f32, color::TEXT_PRIMARY);
    style.visuals.widgets.active.bg_fill = color::OVERLAY_PRESSED;
    style.visuals.widgets.active.fg_stroke = Stroke::new(1.0_f32, color::TEXT_PRIMARY);
    style.visuals.widgets.open.bg_fill = color::BACKGROUND_MUTED;
    style.visuals.widgets.open.fg_stroke = Stroke::new(1.0_f32, color::TEXT_PRIMARY);
    style.visuals.selection.bg_fill = color::ACCENT_MUTED;
    style.visuals.selection.stroke = Stroke::new(1.0_f32, color::ACCENT);
    style.visuals.hyperlink_color = color::TEXT_ACCENT;
    style.visuals.override_text_color = Some(color::TEXT_PRIMARY);
    style.spacing.item_spacing = egui::vec2(space::XS, space::XS);
    style.spacing.button_padding = egui::vec2(space::SM, 0.0);
    style.spacing.interact_size = egui::vec2(size::MEDIUM, size::MEDIUM);
    style
        .text_styles
        .insert(TextStyle::Heading, FontId::proportional(type_scale::H1));
    style
        .text_styles
        .insert(TextStyle::Body, FontId::proportional(type_scale::BODY));
    style
        .text_styles
        .insert(TextStyle::Button, FontId::proportional(type_scale::LABEL));
    style.text_styles.insert(
        TextStyle::Small,
        FontId::proportional(type_scale::SUPPORTING),
    );
    style
        .text_styles
        .insert(TextStyle::Monospace, FontId::monospace(type_scale::CODE));
    for v in [
        &mut style.visuals.widgets.inactive,
        &mut style.visuals.widgets.hovered,
        &mut style.visuals.widgets.active,
        &mut style.visuals.widgets.open,
    ] {
        v.rounding = rounding(radius::ELEMENT);
        v.bg_stroke = Stroke::NONE;
        v.expansion = 0.;
    }
    style.visuals.widgets.inactive.weak_bg_fill = color::BACKGROUND_MUTED;
    style.visuals.widgets.hovered.weak_bg_fill = color::OVERLAY_PRESSED;
    style.visuals.widgets.active.weak_bg_fill = color::ACCENT_MUTED;
    style.visuals.widgets.open.weak_bg_fill = color::BACKGROUND_MUTED;
    style.visuals.window_shadow = shadow();
    style.visuals.popup_shadow = shadow();
    style.visuals.window_rounding = rounding(radius::CONTAINER);
    style.visuals.button_frame = true;
    style.spacing.button_padding = egui::vec2(9., 4.);
    style.animation_time = 0.18;
    ctx.set_style(style);
    let mut fonts = egui::FontDefinitions::default();
    for file in [r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\simsun.ttc"] {
        if let Ok(data) = std::fs::read(file) {
            fonts
                .font_data
                .insert("zh".into(), egui::FontData::from_owned(data));
            for family in fonts.families.values_mut() {
                family.push("zh".into());
            }
            break;
        }
    }
    ctx.set_fonts(fonts);
}

pub fn stroke() -> Stroke {
    Stroke::new(1.0_f32, color::BORDER)
}

pub fn action(ui: &mut egui::Ui, icon: crate::Glyph, label: &str, width: f32) -> egui::Response {
    use egui::*;
    let (rect, r) = ui.allocate_exact_size(vec2(width, size::LARGE), Sense::click());
    r.widget_info(|| WidgetInfo::labeled(WidgetType::Button, ui.is_enabled(), label));
    let p = ui.painter();
    let hot = r.hovered() || r.has_focus();
    let t = ui.ctx().animate_bool_with_time_and_easing(
        r.id.with("hot"),
        hot,
        ui.style().animation_time,
        |v| 1. - (1. - v).powi(3),
    );
    let corners = rounding(radius::ELEMENT);
    p.rect_filled(rect, corners, color::BACKGROUND_SURFACE);
    p.rect_filled(
        rect,
        corners,
        if r.is_pointer_button_down_on() {
            color::OVERLAY_PRESSED
        } else {
            color::OVERLAY_HOVER.gamma_multiply(t)
        },
    );
    p.rect_stroke(
        rect.shrink(0.5),
        corners,
        if r.has_focus() {
            Stroke::new(1.0_f32, color::ACCENT)
        } else {
            stroke()
        },
    );
    let text = p.layout_no_wrap(
        label.to_owned(),
        FontId::proportional(type_scale::LABEL),
        color::TEXT_PRIMARY,
    );
    let x = rect.center().x - (text.size().x + 24.) * 0.5;
    icon.paint(
        p,
        pos2(x + 8., rect.center().y),
        if hot {
            color::ACCENT
        } else {
            color::ICON_SECONDARY
        },
    );
    p.galley(
        pos2(x + 24., rect.center().y - text.size().y * 0.5),
        text,
        color::TEXT_PRIMARY,
    );
    r.on_hover_cursor(CursorIcon::PointingHand)
        .on_hover_text(label)
}
pub fn emphasized_stroke() -> Stroke {
    Stroke::new(1.0_f32, color::BORDER_EMPHASIZED)
}
pub fn rounding(value: u8) -> Rounding {
    Rounding::same(value as f32)
}

#[allow(dead_code)]
pub fn text_primary(text: impl Into<String>) -> egui::RichText {
    egui::RichText::new(text)
        .size(type_scale::BODY)
        .color(color::TEXT_PRIMARY)
}
#[allow(dead_code)]
pub fn text_secondary(text: impl Into<String>) -> egui::RichText {
    egui::RichText::new(text)
        .size(type_scale::SUPPORTING)
        .color(color::TEXT_SECONDARY)
}
#[allow(dead_code)]
pub fn label(text: impl Into<String>) -> egui::RichText {
    egui::RichText::new(text)
        .size(type_scale::LABEL)
        .color(color::TEXT_PRIMARY)
}

pub fn shadow() -> egui::epaint::Shadow {
    egui::epaint::Shadow {
        offset: egui::vec2(0., 3.),
        blur: 14.,
        spread: 0.,
        color: color::SHADOW,
    }
}

/// Only native check/radio marks need a resting outline; ghost buttons stay borderless.
pub fn choice_style(ui: &mut egui::Ui) {
    let widgets = &mut ui.visuals_mut().widgets;
    widgets.inactive.rounding = rounding(radius::INNER);
    widgets.inactive.bg_stroke = Stroke::new(1.0_f32, color::TEXT_SECONDARY);
    widgets.inactive.fg_stroke = Stroke::new(1.8_f32, color::ACCENT);
    for v in [&mut widgets.hovered, &mut widgets.active, &mut widgets.open] {
        v.rounding = rounding(radius::INNER);
        v.bg_stroke = Stroke::new(1.5_f32, color::ACCENT);
        v.fg_stroke = Stroke::new(1.8_f32, color::ACCENT);
        v.bg_fill = color::ACCENT_MUTED;
    }
}
