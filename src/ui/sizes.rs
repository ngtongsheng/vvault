//! Measures shared by components and screens, in points, named for their role.

use eframe::egui::{Vec2, vec2};

/// Belongs together.
pub const SPACE_8: f32 = 8.0;
/// Separates, and pads a card or a block.
pub const SPACE_16: f32 = 16.0;
/// Starts a section, or keeps off the edge.
pub const SPACE_24: f32 = 24.0;

/// Corners of a bar or badge.
pub const RADIUS_BAR: f32 = 4.0;
/// Corners of a control, and of a block on a card.
pub const RADIUS_CONTROL: f32 = 12.0;
/// Corners of a group, menu or notice.
pub const RADIUS_GROUP: f32 = 16.0;
pub const RADIUS_CARD: f32 = 20.0;
/// Fully round ends, as on every small control.
pub const RADIUS_PILL: f32 = 999.0;

/// Outlines of controls and lines between rows.
pub const LINE: f32 = 1.0;
/// The outline of a hovered or focused control.
pub const STRONG_LINE: f32 = 2.0;

/// From the edge of a screen or dialog to its content.
pub const EDGE_MARGIN: f32 = SPACE_16;
/// Between controls that stand side by side.
pub const CONTROL_GAP: f32 = SPACE_8;
/// Above and below the main buttons at the bottom of a screen or dialog.
pub const ACTION_MARGIN: f32 = SPACE_16;
/// From the title bar to the page title of a screen.
pub const PAGE_TOP: f32 = SPACE_8;
/// Between a label and its field.
pub const LABEL_GAP: f32 = SPACE_8;
/// Between one field and the next.
pub const FIELD_GAP: f32 = SPACE_16;
/// Between the parts of one field.
pub const PART_GAP: f32 = SPACE_8;
/// Between a field's outline and its text.
pub const FIELD_PADDING: f32 = SPACE_16;

pub const TITLE_BAR_HEIGHT: f32 = 48.0;
/// The main buttons of a screen or dialog.
pub const ACTION_HEIGHT: f32 = 44.0;
/// A button that is not one of the main ones.
pub const SMALL_HEIGHT: f32 = 34.0;
pub const FIELD_HEIGHT: f32 = 44.0;
pub const INFO_ROW_HEIGHT: f32 = 40.0;
pub const SWITCH_HEIGHT: f32 = 44.0;
pub const OPTION_HEIGHT: f32 = 44.0;
/// Between the cells of an option grid.
pub const OPTION_GAP: f32 = SPACE_8;
pub const MENU_ITEM_HEIGHT: f32 = 40.0;
/// Between the rows of a menu.
pub const MENU_GAP: f32 = 4.0;
/// From the edge of a menu to its rows.
pub const MENU_PADDING: f32 = SPACE_8;
pub const MENU_WIDTH: f32 = 160.0;
pub const ICON_BUTTON: Vec2 = vec2(34.0, 36.0);
