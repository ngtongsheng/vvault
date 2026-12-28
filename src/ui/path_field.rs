use std::path::Path;

use eframe::egui::accesskit::Role;
use eframe::egui::{Response, Ui, Widget, pos2, vec2};

use super::interaction::{allocate, click_area, rounded_focus_ring, solid_painter};
use super::{Icon, sizes, theme};

/// Between the folder icon and the path.
const ICON_GAP: f32 = 12.0;

/// A location behind a folder icon, in a box like an input. It only reports the click: the caller opens the picker.
#[must_use = "add it with `ui.add`"]
pub struct PathField<'a> {
    label: &'a str,
    path: &'a Path,
}

impl<'a> PathField<'a> {
    /// `label` says what a click does; screen readers get it.
    pub fn new(label: &'a str, path: &'a Path) -> Self {
        Self { label, path }
    }
}

impl Widget for PathField<'_> {
    fn ui(self, ui: &mut Ui) -> Response {
        let rect = allocate(ui, vec2(ui.available_width(), sizes::FIELD_HEIGHT));
        let id = ui.scope_id().with(self.label);
        let response = click_area(ui, rect, id, Role::Button, self.label);

        let ground = theme::ground(ui);
        let (fill, text) = if !ui.is_enabled() {
            (theme::PAGE, theme::INK_DISABLED)
        } else if response.is_pointer_button_down_on() {
            (ground.pressed, theme::INK)
        } else if response.hovered() {
            (ground.hover, theme::INK)
        } else {
            (ground.rest, theme::INK)
        };
        let painter = solid_painter(ui);
        painter.rect_filled(rect, sizes::RADIUS_CONTROL, fill);
        let icon = rect.left() + sizes::FIELD_PADDING + Icon::SIZE / 2.0;
        Icon::Folder.paint(&painter, pos2(icon, rect.center().y), text);
        let left = icon + Icon::SIZE / 2.0 + ICON_GAP;
        let path = self.path.display().to_string();
        let width = rect.right() - sizes::FIELD_PADDING - left;
        let galley = theme::BUTTON.layout_line(&painter, &path, text, width);
        let top = rect.center().y - galley.size().y / 2.0;
        painter.galley(pos2(left, top), galley, text);
        rounded_focus_ring(&painter, rect, sizes::RADIUS_CONTROL, &response, theme::INK);
        response
    }
}
