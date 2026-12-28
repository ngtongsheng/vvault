use eframe::egui::accesskit::Role;
use eframe::egui::{Response, Ui, Widget, vec2};

use super::interaction::{allocate, describe};
use super::{sizes, theme};

const PADDING_X: f32 = sizes::SPACE_16;
const PADDING_Y: f32 = sizes::SPACE_8;

/// A warning about harm: a danger notice.
#[must_use = "add it with `ui.add`"]
pub struct Alert<'a> {
    text: &'a str,
}

impl<'a> Alert<'a> {
    pub fn new(text: &'a str) -> Self {
        Self { text }
    }
}

impl Widget for Alert<'_> {
    fn ui(self, ui: &mut Ui) -> Response {
        danger_notice(ui, self.text, Role::Note)
    }
}

/// White text on a rounded danger ground, as wide as there is room.
pub(super) fn danger_notice(ui: &mut Ui, text: &str, role: Role) -> Response {
    let width = ui.available_width();
    let inset = vec2(PADDING_X, PADDING_Y);
    let galley = theme::NOTICE.layout(ui.painter(), text, theme::ON_DANGER, width - 2.0 * inset.x);
    let rect = allocate(ui, vec2(width, galley.size().y + 2.0 * inset.y));
    ui.painter()
        .rect_filled(rect, sizes::RADIUS_GROUP, theme::DANGER);
    ui.painter()
        .galley(rect.min + inset, galley, theme::ON_DANGER);
    describe(ui, rect, role, text)
}
