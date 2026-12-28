//! The logo: a box with a dot in it, drawn as strokes on a dark tile.

use eframe::egui::{Color32, Painter, Pos2, Rect, Stroke, pos2};
use vvault::ui::theme;

/// The side of the tile that the numbers below are for.
const TILE: f32 = 1024.0;
const TILE_RADIUS: f32 = 224.0;
const NEAR: f32 = 280.0;
const MIDDLE: f32 = 512.0;
const FAR: f32 = 744.0;
const STROKE: f32 = 176.0;

/// Fills the square `rect`.
pub fn paint(painter: &Painter, rect: Rect) {
    let scale = rect.width() / TILE;
    let at = |x: f32, y: f32| rect.min + pos2(x, y).to_vec2() * scale;
    let dot = |center: Pos2, color: Color32| {
        painter.circle_filled(center, STROKE / 2.0 * scale, color);
    };
    painter.rect_filled(rect, TILE_RADIUS * scale, theme::INK);
    let sides = [
        (at(NEAR, NEAR), at(FAR, NEAR), theme::YELLOW),
        (at(FAR, NEAR), at(FAR, FAR), theme::GREEN),
        (at(FAR, FAR), at(NEAR, FAR), theme::BLUE),
        (at(NEAR, FAR), at(NEAR, NEAR), theme::CORAL),
    ];
    for (from, to, color) in sides {
        painter.line_segment([from, to], Stroke::new(STROKE * scale, color));
        dot(from, color);
        dot(to, color);
    }
    dot(at(MIDDLE, MIDDLE), theme::SURFACE);
}
