//! What the typed fields share: the caption above and the box around egui's `TextEdit`.

use eframe::egui::text_edit::TextEditState;
use eframe::egui::{
    Align2, Context, Frame, Id, Rect, Response, Stroke, StrokeKind, TextEdit, Ui, UiBuilder, vec2,
};

use super::interaction::{allocate, solid_painter};
use super::{sizes, theme};

/// Drops what egui remembers about a typed field: cursor and undo history. `id` is the one given to the field.
pub fn forget_input(ctx: &Context, id: Id) {
    ctx.data_mut(|data| data.remove::<TextEditState>(id));
}

pub(super) fn show(ui: &mut Ui, label: &str, id: Option<Id>, edit: TextEdit<'_>) -> Response {
    let id = id.unwrap_or_else(|| ui.scope_id().with(label));
    let width = ui.available_width();
    let caption = theme::LABEL.layout(ui.painter(), label, theme::INK, width);
    let box_top = caption.size().y + sizes::LABEL_GAP;
    let area = allocate(ui, vec2(width, box_top + sizes::FIELD_HEIGHT));
    ui.painter().galley(area.min, caption, theme::INK);
    let rect = Rect::from_min_max(area.min + vec2(0.0, box_top), area.max);

    let enabled = ui.is_enabled();
    let ground = theme::ground(ui);
    let (fill, text) = if enabled {
        (theme::SURFACE, theme::INK)
    } else {
        (theme::PAGE, theme::INK_DISABLED)
    };
    let painter = solid_painter(ui);
    painter.rect_filled(rect, sizes::RADIUS_CONTROL, fill);

    // egui's `TextEdit` still takes keys while its `Ui` is disabled if it has the focus.
    let edit = edit
        .interactive(enabled)
        .id(id)
        .frame(Frame::NONE)
        .font(theme::INPUT.font())
        .text_color(text)
        .align(Align2::LEFT_CENTER)
        .desired_width(f32::INFINITY);
    // Disabled text has a colour of its own, so egui's fade is taken off.
    let mut solid = ui.new_child(UiBuilder::new());
    solid.set_opacity(1.0);
    let inside = rect.shrink2(vec2(sizes::FIELD_PADDING, sizes::STRONG_LINE));
    let response = solid.place(inside, edit);
    let border = if !enabled {
        theme::PAGE
    } else if response.has_focus() {
        theme::INK
    } else if ui.rect_contains_pointer(rect) {
        theme::TRACK_OFF
    } else {
        ground.edge
    };
    painter.rect_stroke(
        rect,
        sizes::RADIUS_CONTROL,
        Stroke::new(sizes::STRONG_LINE, border),
        StrokeKind::Inside,
    );
    response.accessible_name(label)
}
