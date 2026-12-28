//! One vault in the grid: a coral card when on, a white one when off.

use eframe::egui::accesskit::Role;
use eframe::egui::{Align2, Color32, Id, Painter, Pos2, Rect, Response, Ui, vec2};
use vvault::ui::{Icon, IconButton, click_area, rounded_focus_ring, sizes, theme};

const MIN_HEIGHT: f32 = 96.0;
/// From the outside of the box to its text.
const PADDING: f32 = sizes::SPACE_16;
/// From the top right corner of the box to the `···` button.
const MENU_INSET: f32 = sizes::SPACE_8;
const LINE_GAP: f32 = 4.0;
/// Space kept free above the name for the `···` button.
const MENU_HEIGHT: f32 = 32.0;

pub struct Face<'a> {
    pub name: &'a str,
    /// The second line: state, drive and size.
    pub line: String,
    pub on: bool,
}

pub struct Responses {
    /// The click on the vault itself.
    pub vault: Response,
    /// The `···` button, when there is one.
    pub menu: Option<Response>,
}

pub fn height(painter: &Painter, face: &Face, width: f32) -> f32 {
    let inner = width - 2.0 * PADDING;
    let name = theme::TILE_TITLE.layout(painter, face.name, theme::INK, inner);
    let line = theme::TILE_LINE.layout(painter, &face.line, theme::INK, inner);
    let text = name.size().y + LINE_GAP + line.size().y;
    (MENU_HEIGHT + text + PADDING).max(MIN_HEIGHT)
}

fn fill(on: bool, response: &Response) -> Color32 {
    // A disabled box, such as a busy one, does not answer the pointer.
    let hovered = response.enabled() && response.hovered();
    let pressed = response.is_pointer_button_down_on();
    match (on, hovered, pressed) {
        (true, _, true) => theme::CORAL_DEEP,
        (true, true, false) => theme::CORAL_SOFT,
        (true, false, false) => theme::CORAL,
        (false, _, true) => theme::TRACK,
        (false, true, false) => theme::NEUTRAL,
        (false, false, false) => theme::SURFACE,
    }
}

/// Draws the box in `rect`. `menu` shows the `···` button, which a vault still being created has not.
pub fn show(ui: &mut Ui, rect: Rect, face: &Face, enabled: bool, menu: bool) -> Responses {
    let id = Id::unique(("vault", face.name));
    let action = if face.on { "Turn off" } else { "Turn on" };
    let label = format!("{action} {}, {}", face.name, face.line);
    // Only the click is disabled: a busy box keeps its colours.
    let response = ui.add_enabled(enabled, |ui: &mut Ui| {
        click_area(ui, rect, id, Role::Button, &label)
    });

    let painter = ui.painter();
    painter.rect_filled(rect, sizes::RADIUS_CARD, fill(face.on, &response));
    rounded_focus_ring(painter, rect, sizes::RADIUS_CARD, &response, theme::INK);

    let inner = rect.shrink(PADDING);
    let state = theme::TILE_LINE.layout(painter, &face.line, theme::INK, inner.width());
    let name = theme::TILE_TITLE.layout(painter, face.name, theme::INK, inner.width());
    let state_top = inner.bottom() - state.size().y;
    let name_top = state_top - LINE_GAP - name.size().y;
    painter.galley(Pos2::new(inner.left(), name_top), name, theme::INK);
    painter.galley(Pos2::new(inner.left(), state_top), state, theme::INK);

    let menu = (enabled && menu).then(|| {
        let corner = rect.right_top() + vec2(-MENU_INSET, MENU_INSET);
        let button = Align2::RIGHT_TOP.anchor_size(corner, sizes::ICON_BUTTON);
        let label = format!("Details of {}", face.name);
        ui.scope(|ui| {
            if face.on {
                theme::on_hue(ui);
            }
            ui.place(button, IconButton::new(Icon::More, &label))
        })
        .inner
    });
    Responses {
        vault: response,
        menu,
    }
}
