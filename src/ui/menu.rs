use eframe::egui::accesskit::Role;
use eframe::egui::{Area, Context, Id, Key, Order, Pos2, Rect, Sense, Ui, UiKind, pos2, vec2};

use super::interaction::{click_area, rounded_focus_ring};
use super::sizes;
use super::theme::{self, Tone};

const TEXT_PADDING: f32 = 12.0;

struct Item<'a, T> {
    value: T,
    label: &'a str,
    tone: Tone,
}

/// A floating list of actions. It is open for as long as the caller shows it.
#[must_use = "call `show`"]
pub struct Menu<'a, T> {
    id: Id,
    items: Vec<Item<'a, T>>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MenuEvent<T> {
    Picked(T),
    /// Escape, or a click elsewhere.
    Dismissed,
}

impl<'a, T> Menu<'a, T> {
    pub fn new(id: Id) -> Self {
        Self {
            id,
            items: Vec::new(),
        }
    }

    /// Adds an item that reports `value` when picked.
    pub fn item(mut self, value: T, label: &'a str, tone: Tone) -> Self {
        self.items.push(Item { value, label, tone });
        self
    }

    /// Draws the menu on top of everything else, down and to the left of `right_top`.
    pub fn show(self, ctx: &Context, right_top: Pos2) -> Option<MenuEvent<T>> {
        let area = Area::new(self.id)
            .kind(UiKind::Menu)
            .order(Order::Foreground)
            .fixed_pos(right_top - vec2(sizes::MENU_WIDTH, 0.0))
            .show(ctx, |ui| show_items(ui, self.items));
        let dismissed =
            area.response.clicked_elsewhere() || ctx.input(|input| input.key_pressed(Key::Escape));
        area.inner
            .map(MenuEvent::Picked)
            .or(dismissed.then_some(MenuEvent::Dismissed))
    }
}

fn show_items<T>(ui: &mut Ui, items: Vec<Item<'_, T>>) -> Option<T> {
    let count = items.len() as f32;
    let height = count * (sizes::MENU_ITEM_HEIGHT + sizes::MENU_GAP) - sizes::MENU_GAP
        + 2.0 * sizes::MENU_PADDING;
    let (frame, _) = ui.allocate_exact_size(vec2(sizes::MENU_WIDTH, height), Sense::hover());
    let painter = ui.painter();
    painter.add(theme::float_shadow().as_shape(frame, sizes::RADIUS_GROUP));
    painter.rect_filled(frame, sizes::RADIUS_GROUP, theme::SURFACE);
    let inner = frame.shrink(sizes::MENU_PADDING);
    let mut picked = None;
    let mut top = inner.top();
    for item in items {
        let size = vec2(inner.width(), sizes::MENU_ITEM_HEIGHT);
        let rect = Rect::from_min_size(pos2(inner.left(), top), size);
        top = rect.bottom() + sizes::MENU_GAP;
        if show_item(ui, rect, item.label, item.tone) {
            picked = Some(item.value);
        }
    }
    picked
}

fn show_item(ui: &Ui, rect: Rect, label: &str, tone: Tone) -> bool {
    let response = click_area(ui, rect, ui.scope_id().with(label), Role::MenuItem, label);
    let painter = ui.painter();
    if response.hovered() {
        let fill = if response.is_pointer_button_down_on() {
            theme::TRACK
        } else {
            theme::NEUTRAL
        };
        painter.rect_filled(rect, sizes::RADIUS_CONTROL, fill);
    }
    let color = tone.color();
    let galley =
        theme::BUTTON.layout_line(painter, label, color, rect.width() - 2.0 * TEXT_PADDING);
    let text_top = rect.center().y - galley.size().y / 2.0;
    painter.galley(pos2(rect.left() + TEXT_PADDING, text_top), galley, color);
    rounded_focus_ring(painter, rect, sizes::RADIUS_CONTROL, &response, theme::INK);
    response.clicked()
}

#[cfg(test)]
mod tests {
    use eframe::egui::{Event, Modifiers, PointerButton, RawInput};

    use super::*;

    fn frame(ctx: &Context, events: Vec<Event>) -> Option<MenuEvent<u8>> {
        let input = RawInput {
            events,
            ..Default::default()
        };
        let mut event = None;
        ctx.run_ui(input, |ui| {
            event = Menu::new(Id::unique("menu"))
                .item(1, "First", Tone::Normal)
                .item(2, "Second", Tone::Danger)
                .show(ui.ctx(), pos2(300.0, 100.0));
        })
        .drop_without_applying_deltas();
        event
    }

    fn click(ctx: &Context, pos: Pos2) -> Option<MenuEvent<u8>> {
        let button = |pressed| Event::PointerButton {
            pos,
            button: PointerButton::Primary,
            pressed,
            modifiers: Modifiers::NONE,
        };
        frame(ctx, vec![Event::PointerMoved(pos)]);
        frame(ctx, vec![button(true)]).or(frame(ctx, vec![button(false)]))
    }

    #[test]
    fn reports_the_item_clicked_or_a_click_elsewhere() {
        let ctx = Context::default();
        theme::install(&ctx);
        for _ in 0..2 {
            assert_eq!(frame(&ctx, vec![]), None);
        }
        let first = pos2(200.0, 100.0 + sizes::MENU_PADDING + 10.0);
        let second = first + vec2(0.0, sizes::MENU_ITEM_HEIGHT + sizes::MENU_GAP);
        assert_eq!(click(&ctx, first), Some(MenuEvent::Picked(1)));
        assert_eq!(click(&ctx, second), Some(MenuEvent::Picked(2)));
        assert_eq!(click(&ctx, pos2(20.0, 20.0)), Some(MenuEvent::Dismissed));
    }
}
