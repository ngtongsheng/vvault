use eframe::egui::accesskit::Role;
use eframe::egui::{Color32, Rect, Response, Ui, Vec2, Widget};

use super::interaction::{allocate, click_area, rounded_focus_ring, solid_painter};
use super::theme::{self, Tone};
use super::{Icon, sizes};

/// Keeps the focus ring within the button's own space.
const RING_INSET: f32 = 4.0;

/// A button that is only an [`Icon`].
#[must_use = "add it with `ui.add`"]
pub struct IconButton<'a> {
    icon: Icon,
    label: &'a str,
    tone: Tone,
    tint: Option<Color32>,
}

impl<'a> IconButton<'a> {
    /// `label` is what screen readers say.
    pub fn new(icon: Icon, label: &'a str) -> Self {
        Self {
            icon,
            label,
            tone: Tone::Normal,
            tint: None,
        }
    }

    /// The colour under the pointer.
    pub fn tone(mut self, tone: Tone) -> Self {
        self.tone = tone;
        self
    }

    /// One colour for the icon in every state and for the focus ring, to stand out on a coloured surface.
    pub fn tint(mut self, color: Color32) -> Self {
        self.tint = Some(color);
        self
    }
}

impl Widget for IconButton<'_> {
    fn ui(self, ui: &mut Ui) -> Response {
        let rect = allocate(ui, sizes::ICON_BUTTON);
        let id = ui.scope_id().with(self.label);
        let response = click_area(ui, rect, id, Role::Button, self.label);

        // A round ground around the icon, with room for the focus ring.
        let diameter = rect.size().min_elem() - 2.0 * RING_INSET;
        let face = Rect::from_center_size(rect.center(), Vec2::splat(diameter));
        let painter = match self.tint {
            // A tinted icon has no disabled colour of its own, so it keeps egui's fade.
            Some(_) => ui.painter().clone(),
            None => solid_painter(ui),
        };
        if self.tint.is_none() && response.hovered() {
            let ground = theme::ground(ui);
            let fill = if response.is_pointer_button_down_on() {
                ground.pressed
            } else {
                ground.hover
            };
            painter.rect_filled(face, sizes::RADIUS_PILL, fill);
        }
        let color = self.tint.unwrap_or(if !ui.is_enabled() {
            theme::INK_DISABLED
        } else if response.hovered() {
            self.tone.color()
        } else {
            theme::INK
        });
        self.icon.paint(&painter, rect.center(), color);
        let ring = self.tint.unwrap_or(theme::INK);
        rounded_focus_ring(&painter, face, sizes::RADIUS_PILL, &response, ring);
        response
    }
}
