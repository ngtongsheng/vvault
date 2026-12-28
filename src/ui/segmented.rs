use eframe::egui::{Color32, Rect, Ui, pos2, vec2};

use super::button::paint_face;
use super::interaction::{rounded_focus_ring, solid_painter};
use super::{choice, sizes, theme};

/// Around the segments and between them.
const GAP: f32 = 4.0;
/// Corners of a segment.
const SEGMENT_RADIUS: f32 = 8.0;

/// A switch: two or more options side by side, one of them selected.
#[must_use = "call `show`"]
pub struct Segmented<'a, T> {
    label: &'a str,
    selected: T,
    options: Vec<(T, &'a str)>,
}

impl<'a, T: Copy + PartialEq> Segmented<'a, T> {
    /// `label` is what screen readers call the switch; no text is drawn for it.
    pub fn new(label: &'a str, selected: T) -> Self {
        Self {
            label,
            selected,
            options: Vec::new(),
        }
    }

    /// Adds an option that reports `value` when picked.
    pub fn option(mut self, value: T, label: &'a str) -> Self {
        self.options.push((value, label));
        self
    }

    /// Returns the option the user picked in this frame.
    pub fn show(self, ui: &mut Ui) -> Option<T> {
        let size = vec2(ui.available_width(), sizes::SWITCH_HEIGHT);
        choice::group(ui, self.label, size, |ui, area, id| {
            let ground = theme::ground(ui);
            let enabled = ui.is_enabled();
            let painter = solid_painter(ui);
            let track = if enabled { ground.rest } else { theme::PAGE };
            painter.rect_filled(area, sizes::RADIUS_CONTROL, track);

            let inner = area.shrink(GAP);
            let count = self.options.len() as f32;
            let width = (inner.width() - (count - 1.0) * GAP) / count;
            let mut picked = None;
            for (index, &(value, label)) in self.options.iter().enumerate() {
                let left = inner.left() + index as f32 * (width + GAP);
                let rect =
                    Rect::from_min_max(pos2(left, inner.top()), pos2(left + width, inner.bottom()));
                let selected = value == self.selected;
                let response = choice::cell(ui, rect, id.with(label), label, selected);
                if response.clicked() {
                    picked = Some(value);
                }
                let (fill, text) = match (enabled, selected) {
                    (true, true) => (ground.chosen, theme::INK),
                    (true, false) if response.hovered() => (ground.hover, theme::INK_SOFT),
                    (true, false) => (Color32::TRANSPARENT, theme::INK_SOFT),
                    (false, true) => (theme::TRACK, theme::INK_DISABLED),
                    (false, false) => (Color32::TRANSPARENT, theme::INK_DISABLED),
                };
                paint_face(&painter, rect, SEGMENT_RADIUS, fill, label, text);
                rounded_focus_ring(&painter, rect, SEGMENT_RADIUS, &response, theme::INK);
            }
            picked
        })
    }
}
