//! Painter geometry is in logical points, independent of the installed symbol fonts.
use crate::{c, theme};
use egui::*;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Glyph {
    Menu,
    Panel,
    New,
    Settings,
    Close,
    Collapse,
    Back,
    Attach,
    Image,
    Latest,
    Send,
    Copy,
    Retry,
    Quote,
    Delete,
    Like,
    Dislike,
    Search,
    Chat,
    Dashboard,
    Tasks,
    Journal,
    Memory,
    More,
}

impl Glyph {
    pub fn button(self, ui: &mut Ui, tip: &str) -> Response {
        self.control(ui, tip, false)
    }

    pub fn control(self, ui: &mut Ui, tip: &str, selected: bool) -> Response {
        let send = self == Self::Send;
        let side = if send { theme::size::LARGE } else { 34. };
        let (rect, response) = ui.allocate_exact_size(Vec2::splat(side), Sense::click());
        response.widget_info(|| WidgetInfo::labeled(WidgetType::Button, ui.is_enabled(), tip));
        if ui.is_rect_visible(rect) {
            let p = ui.painter();
            let radius = theme::rounding(theme::radius::ELEMENT);
            let pressed = response.is_pointer_button_down_on();
            let hot = response.hovered() || response.has_focus();
            let t = ui.ctx().animate_bool_with_time_and_easing(
                response.id.with("highlight"),
                hot,
                ui.style().animation_time,
                |x| 1. - (1. - x).powi(3),
            );
            if send || selected {
                let fill = if !ui.is_enabled() {
                    c::ICON_DISABLED
                } else if send {
                    c::ACCENT
                } else {
                    c::ACCENT_MUTED
                };
                p.rect_filled(rect, radius, fill);
            }
            if pressed {
                p.rect_filled(rect, radius, c::OVERLAY_PRESSED);
            } else if t > 0. {
                p.rect_filled(rect, radius, c::OVERLAY_HOVER.gamma_multiply(t));
            }
            if response.has_focus() {
                p.rect_stroke(rect.expand(1.), radius, Stroke::new(1.0_f32, c::ACCENT));
            }
            let color = if send {
                c::ON_ACCENT
            } else if !ui.is_enabled() {
                c::ICON_DISABLED
            } else if selected {
                c::ACCENT
            } else if hot && self == Self::Delete {
                c::ERROR
            } else if hot {
                c::ICON_PRIMARY
            } else {
                c::ICON_SECONDARY
            };
            self.paint(p, rect.center(), color);
        }
        response
            .on_hover_cursor(CursorIcon::PointingHand)
            .on_hover_text(tip)
    }

    pub fn paint(self, p: &Painter, center: Pos2, color: Color32) {
        let at = |x: f32, y: f32| center + vec2(x, y);
        let stroke = Stroke::new(
            if self == Self::Send {
                2.0_f32
            } else {
                1.55_f32
            },
            color,
        );
        let line = |points: &[(f32, f32)]| {
            p.add(Shape::line(
                points.iter().map(|&(x, y)| at(x, y)).collect(),
                stroke,
            ));
        };
        let outline = |x, y, w, h| {
            p.rect_stroke(
                Rect::from_min_size(at(x, y), vec2(w, h)),
                theme::rounding(theme::radius::INNER),
                stroke,
            );
        };
        match self {
            Self::Image => {
                outline(-8., -7., 16., 14.);
                p.circle_filled(at(-3., -2.5), 1.45, color);
                line(&[(-7., 4.), (-2., 0.), (0., 2.), (4., -2.), (8., 2.)]);
            }
            Self::Latest => {
                line(&[(0., -8.), (0., 3.)]);
                line(&[(-5., -2.), (0., 3.), (5., -2.)]);
                line(&[(-6., 7.), (6., 7.)]);
            }
            Self::Menu => {
                for y in [-5., 0., 5.] {
                    line(&[(-7., y), (7., y)]);
                }
            }
            Self::Search => {
                p.circle_stroke(at(-1.5, -1.5), 5.8, stroke);
                line(&[(2.7, 2.7), (7.5, 7.5)]);
            }
            Self::Chat => line(&[
                (-7.5, -4.),
                (-5.5, -6.),
                (5.5, -6.),
                (7.5, -4.),
                (7.5, 3.),
                (5.5, 5.),
                (-1., 5.),
                (-5., 8.),
                (-5., 5.),
                (-6., 5.),
                (-7.5, 3.5),
                (-7.5, -4.),
            ]),
            Self::Dashboard => {
                for x in [-7., 1.5] {
                    for y in [-7., 1.5] {
                        outline(x, y, 5.5, 5.5);
                    }
                }
            }
            Self::Tasks => {
                outline(-7., -7., 14., 14.);
                line(&[(-4., 0.), (-1., 3.), (4., -3.)]);
            }
            Self::Journal => {
                outline(-6., -7.5, 12., 15.);
                line(&[(-3., -7.), (-3., 7.)]);
                line(&[(-0.5, -3.), (3.5, -3.)]);
            }
            Self::Memory => line(&[
                (-5.5, 7.5),
                (-5.5, -6.),
                (-4., -7.5),
                (4., -7.5),
                (5.5, -6.),
                (5.5, 7.5),
                (0., 3.5),
                (-5.5, 7.5),
            ]),
            Self::More => {
                for x in [-5.5, 0., 5.5] {
                    p.circle_filled(at(x, 0.), 1.45, color);
                }
            }
            Self::Panel => {
                outline(-8., -6.5, 16., 13.);
                line(&[(2., -6.5), (2., 6.5)]);
            }
            Self::New => {
                line(&[(-7., 0.), (7., 0.)]);
                line(&[(0., -7.), (0., 7.)]);
            }
            Self::Settings => {
                let ring = (0..32)
                    .map(|i| {
                        let angle = std::f32::consts::TAU * (i as f32 + 0.5) / 32.;
                        let r = if matches!(i % 4, 0 | 3) { 8. } else { 6.1 };
                        center + Vec2::angled(angle) * r
                    })
                    .collect();
                p.add(Shape::closed_line(ring, stroke));
                p.circle_stroke(center, 2.65, stroke);
            }
            Self::Close => {
                line(&[(-5., -5.), (5., 5.)]);
                line(&[(-5., 5.), (5., -5.)]);
            }
            Self::Collapse => line(&[(3., -5.5), (-2.5, 0.), (3., 5.5)]),
            Self::Back => {
                line(&[(7., 0.), (-7., 0.)]);
                line(&[(-1., -6.), (-7., 0.), (-1., 6.)]);
            }
            Self::Attach => line(&[
                (6.8, -1.),
                (-0.6, 6.4),
                (-3., 7.5),
                (-5.4, 7.),
                (-7., 5.4),
                (-7.5, 3.),
                (-6.5, 0.6),
                (1.4, -7.3),
                (3.4, -8.),
                (5.3, -7.4),
                (6.5, -5.7),
                (6.4, -3.8),
                (5.6, -2.6),
                (-1.5, 4.5),
                (-3., 4.8),
                (-4.3, 3.6),
                (-4., 2.1),
                (2.7, -4.6),
            ]),
            Self::Send => {
                line(&[(0., 8.), (0., -7.)]);
                line(&[(-6.5, -0.5), (0., -7.), (6.5, -0.5)]);
            }
            Self::Copy => {
                outline(-3., -3., 10., 11.);
                line(&[
                    (-5.5, 3.),
                    (-6., 3.),
                    (-7., 2.),
                    (-7., -6.),
                    (-6., -7.),
                    (2., -7.),
                    (3., -6.),
                    (3., -5.5),
                ]);
            }
            Self::Retry => {
                let arc = (0..=28)
                    .map(|i| center + Vec2::angled(0.1 + i as f32 * 0.2) * 7.)
                    .collect();
                p.add(Shape::line(arc, stroke));
                line(&[(6.2, -7.5), (6.2, -3.6), (2.3, -3.6)]);
            }
            Self::Quote => {
                line(&[(-1., -7.), (-7., -1.), (-1., 5.)]);
                line(&[(-7., -1.), (1., -1.), (4., 0.), (6., 2.), (7., 6.)]);
            }
            Self::Delete => {
                line(&[(-7., -5.), (7., -5.)]);
                line(&[(-2.5, -5.), (-2.5, -7.5), (2.5, -7.5), (2.5, -5.)]);
                line(&[(-5.5, -5.), (-4.5, 7.), (4.5, 7.), (5.5, -5.)]);
                for x in [-1.7, 1.7] {
                    line(&[(x, -2.), (x, 4.)]);
                }
            }
            Self::Like | Self::Dislike => {
                let d = if self == Self::Like { 1. } else { -1. };
                line(&[
                    (-4., -1. * d),
                    (-1., -5. * d),
                    (0., -8. * d),
                    (2., -8. * d),
                    (3., -6. * d),
                    (2., -2. * d),
                    (6., -2. * d),
                    (7.5, -0.5 * d),
                    (6., 6. * d),
                    (4.5, 7. * d),
                    (-4., 7. * d),
                    (-4., -1. * d),
                    (-7.5, -1. * d),
                    (-7.5, 7. * d),
                    (-4., 7. * d),
                ]);
            }
        }
    }
}
