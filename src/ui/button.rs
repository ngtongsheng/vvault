use eframe::egui::accesskit::Role;
use eframe::egui::{Align2, Color32, Painter, Rect, Response, Ui, Widget, vec2};

use super::interaction::{allocate, click_area, rounded_focus_ring, solid_painter};
use super::{sizes, theme};

#[derive(Clone, Copy)]
enum Kind {
    Black,
    Quiet,
    Danger,
}

/// A text button.
#[must_use = "add it with `ui.add`"]
pub struct Button<'a> {
    label: &'a str,
    kind: Kind,
    small: bool,
}

impl<'a> Button<'a> {
    /// The main action.
    pub fn black(label: &'a str) -> Self {
        Self::of(label, Kind::Black)
    }

    /// Everything else.
    pub fn quiet(label: &'a str) -> Self {
        Self::of(label, Kind::Quiet)
    }

    /// An action that destroys something.
    pub fn danger(label: &'a str) -> Self {
        Self::of(label, Kind::Danger)
    }

    /// Lower, with round ends.
    pub fn small(mut self) -> Self {
        self.small = true;
        self
    }

    fn of(label: &'a str, kind: Kind) -> Self {
        Self {
            label,
            kind,
            small: false,
        }
    }
}

impl Widget for Button<'_> {
    fn ui(self, ui: &mut Ui) -> Response {
        let (height, radius) = if self.small {
            (sizes::SMALL_HEIGHT, sizes::RADIUS_PILL)
        } else {
            (sizes::ACTION_HEIGHT, sizes::RADIUS_CONTROL)
        };
        let rect = allocate(ui, vec2(ui.available_width(), height));
        let id = ui.scope_id().with(self.label);
        let response = click_area(ui, rect, id, Role::Button, self.label);

        let (fill, text) = if ui.is_enabled() {
            self.colors(ui, &response)
        } else {
            (theme::PAGE, theme::INK_DISABLED)
        };
        let painter = solid_painter(ui);
        paint_face(&painter, rect, radius, fill, self.label, text);
        rounded_focus_ring(&painter, rect, radius, &response, theme::INK);
        response
    }
}

impl Button<'_> {
    /// The fill and the text colour of an enabled button.
    fn colors(&self, ui: &Ui, response: &Response) -> (Color32, Color32) {
        let ground = theme::ground(ui);
        let ([rest, hover, pressed], text) = match self.kind {
            Kind::Black => (
                [theme::INK, theme::INK_SOFT, theme::INK_PRESSED],
                theme::ON_INK,
            ),
            Kind::Quiet => ([ground.rest, ground.hover, ground.pressed], theme::INK),
            Kind::Danger => (
                [theme::DANGER, theme::DANGER_HOVER, theme::DANGER_PRESSED],
                theme::ON_DANGER,
            ),
        };
        let fill = if response.is_pointer_button_down_on() {
            pressed
        } else if response.hovered() {
            hover
        } else {
            rest
        };
        (fill, text)
    }
}

/// A rounded block with `label` centred on it: the face of a button and of a choice.
pub(super) fn paint_face(
    painter: &Painter,
    rect: Rect,
    radius: f32,
    fill: Color32,
    label: &str,
    text: Color32,
) {
    painter.rect_filled(rect, radius, fill);
    let width = rect.width() - 2.0 * sizes::PART_GAP;
    let galley = theme::BUTTON.layout_line(painter, label, text, width);
    let place = Align2::CENTER_CENTER.anchor_size(rect.center(), galley.size());
    painter.galley(place.min, galley, text);
}
