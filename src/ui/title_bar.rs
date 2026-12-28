use eframe::egui::{Painter, Rect, Sense, Ui, Vec2, pos2, vec2};

use super::{IconButton, sizes, theme};

/// From the edges of the screen to the buttons.
const EDGE: f32 = sizes::SPACE_8;
const MARK_SIZE: f32 = 24.0;
const MARK_GAP: f32 = sizes::SPACE_8;

struct Brand<'a> {
    name: &'a str,
    mark: fn(&Painter, Rect),
}

/// The bar at the top of a window without an OS frame, with the caller's buttons on the right, and on the left those
/// that a system keeps there, then the app's mark and name. It has no ground of its own.
#[must_use = "call `show`"]
pub struct TitleBar<'a, T> {
    brand: Option<Brand<'a>>,
    leading: Vec<(T, IconButton<'a>)>,
    buttons: Vec<(T, IconButton<'a>)>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TitleBarEvent<T> {
    Picked(T),
    /// The user began to drag the bar; the caller moves the window.
    DragStarted,
}

impl<T> Default for TitleBar<'_, T> {
    fn default() -> Self {
        Self {
            brand: None,
            leading: Vec::new(),
            buttons: Vec::new(),
        }
    }
}

impl<'a, T> TitleBar<'a, T> {
    pub fn new() -> Self {
        Self::default()
    }

    /// The app's name, after its logo, which `mark` paints in the square it is given.
    pub fn brand(mut self, name: &'a str, mark: fn(&Painter, Rect)) -> Self {
        self.brand = Some(Brand { name, mark });
        self
    }

    /// Adds a button, to the right of those before it, that reports `value` when clicked.
    pub fn button(mut self, value: T, button: IconButton<'a>) -> Self {
        self.buttons.push((value, button));
        self
    }

    /// Adds a button at the left end, to the right of those added there before it.
    pub fn leading(mut self, value: T, button: IconButton<'a>) -> Self {
        self.leading.push((value, button));
        self
    }

    /// Draws the bar across the top of `ui`.
    pub fn show(self, ui: &mut Ui) -> Option<TitleBarEvent<T>> {
        let screen = ui.max_rect();
        let bar = Rect::from_min_size(screen.min, vec2(screen.width(), sizes::TITLE_BAR_HEIGHT));
        // Not `Sense::drag()`: that also takes keyboard focus. Buttons added later lie on top.
        let drag = ui.interact(bar, ui.scope_id().with("title-bar"), Sense::DRAG);
        let mut event = drag.drag_started().then_some(TitleBarEvent::DragStarted);

        let count = self.buttons.len();
        if let Some(brand) = self.brand {
            let leading = self.leading.len() as f32 * sizes::ICON_BUTTON.x;
            let left = bar.left() + EDGE + leading + sizes::SPACE_8;
            let right_reserved = count as f32 * sizes::ICON_BUTTON.x + EDGE;
            show_brand(ui, bar, left, right_reserved, &brand);
        }

        let left = self.leading.into_iter().enumerate().map(|(index, placed)| {
            let x = bar.left() + EDGE + (index as f32 + 0.5) * sizes::ICON_BUTTON.x;
            (x, placed)
        });
        let right = self.buttons.into_iter().enumerate().map(|(index, placed)| {
            let from_right = (count - index) as f32 - 0.5;
            (
                bar.right() - EDGE - from_right * sizes::ICON_BUTTON.x,
                placed,
            )
        });
        for (x, (value, button)) in left.chain(right) {
            let rect = Rect::from_center_size(pos2(x, bar.center().y), sizes::ICON_BUTTON);
            if ui.place(rect, button).clicked() {
                event = Some(TitleBarEvent::Picked(value));
            }
        }
        event
    }
}

fn show_brand(ui: &Ui, bar: Rect, left: f32, right_reserved: f32, brand: &Brand<'_>) {
    let painter = ui.painter();
    let center = pos2(left + MARK_SIZE / 2.0, bar.center().y);
    let mark = Rect::from_center_size(center, Vec2::splat(MARK_SIZE));
    (brand.mark)(painter, mark);
    let room = bar.right() - right_reserved - mark.right() - MARK_GAP;
    let name = theme::BRAND.layout_line(painter, brand.name, theme::INK, room);
    let top = bar.center().y - name.size().y / 2.0;
    painter.galley(pos2(mark.right() + MARK_GAP, top), name, theme::INK);
}
