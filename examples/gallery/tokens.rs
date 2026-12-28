//! Colours, text styles and measures.

use eframe::egui::{Color32, Rect, StrokeKind, Ui, pos2, vec2};
use vvault::ui::{Caption, sizes, theme};

use crate::side_by_side;

const SWATCH_HEIGHT: f32 = 34.0;
const SWATCH_TEXT_HEIGHT: f32 = 16.0;
const SWATCHES_IN_A_ROW: usize = 5;
const MEASURE_HEIGHT: f32 = 20.0;
/// Where the bar of a measure starts, after its name.
const BAR_LEFT: f32 = 160.0;

pub fn show(ui: &mut Ui) {
    side_by_side(
        ui,
        |ui| {
            colors(ui);
            ui.add_space(sizes::FIELD_GAP);
            text_styles(ui);
        },
        measures,
    );
}

fn colors(ui: &mut Ui) {
    ui.add(Caption::new("Colours"));
    let colors = [
        ("Ink", theme::INK),
        ("Ink soft", theme::INK_SOFT),
        ("Disabled", theme::INK_DISABLED),
        ("Page", theme::PAGE),
        ("Surface", theme::SURFACE),
        ("Neutral", theme::NEUTRAL),
        ("Track", theme::TRACK),
        ("Track off", theme::TRACK_OFF),
        ("Yellow", theme::YELLOW),
        ("Green", theme::GREEN),
        ("Blue", theme::BLUE),
        ("Coral", theme::CORAL),
        ("Coral soft", theme::CORAL_SOFT),
        ("Coral deep", theme::CORAL_DEEP),
        ("Danger", theme::DANGER),
        ("Hover", theme::DANGER_HOVER),
        ("Pressed", theme::DANGER_PRESSED),
    ];
    for row in colors.chunks(SWATCHES_IN_A_ROW) {
        swatches(ui, row);
    }
}

fn swatches(ui: &mut Ui, row: &[(&str, Color32)]) {
    let height = SWATCH_HEIGHT + 2.0 * sizes::PART_GAP + 2.0 * SWATCH_TEXT_HEIGHT;
    let area = ui.allocate_space(vec2(ui.available_width(), height)).1;
    let gaps = (SWATCHES_IN_A_ROW - 1) as f32 * sizes::PART_GAP;
    let width = (area.width() - gaps) / SWATCHES_IN_A_ROW as f32;
    for (index, &(name, color)) in row.iter().enumerate() {
        let min = area.min + vec2(index as f32 * (width + sizes::PART_GAP), 0.0);
        let swatch = Rect::from_min_size(min, vec2(width, SWATCH_HEIGHT));
        ui.painter().rect(
            swatch,
            sizes::RADIUS_BAR,
            color,
            theme::ink_line(),
            StrokeKind::Inside,
        );
        let below = swatch.left_bottom() + vec2(0.0, sizes::PART_GAP);
        let hex = theme::TILE_LINE.paint(ui.painter(), below, name, theme::INK, width);
        let value = hex_of(color);
        theme::TILE_LINE.paint(
            ui.painter(),
            pos2(min.x, hex),
            &value,
            theme::INK_SOFT,
            width,
        );
    }
}

fn hex_of(color: Color32) -> String {
    format!("#{:02X}{:02X}{:02X}", color.r(), color.g(), color.b())
}

fn text_styles(ui: &mut Ui) {
    ui.add(Caption::new("Text styles"));
    let styles = [
        ("Headline", theme::HEADLINE),
        ("Dialog title", theme::DIALOG_TITLE),
        ("Subtitle", theme::SUBTITLE),
        ("Tile title", theme::TILE_TITLE),
        ("Lead", theme::LEAD),
        ("Input", theme::INPUT),
        ("Status", theme::STATUS),
        ("Button", theme::BUTTON),
        ("Notice", theme::NOTICE),
        ("Brand", theme::BRAND),
        ("Row", theme::ROW),
        ("Tile line", theme::TILE_LINE),
        ("Label", theme::LABEL),
    ];
    for (name, style) in styles {
        let size = style.font().size;
        let text = format!("{name} {size}");
        let width = ui.available_width();
        let galley = style.layout_line(ui.painter(), &text, theme::INK, width);
        let rect = ui.allocate_space(vec2(width, galley.size().y)).1;
        ui.painter().galley(rect.min, galley, theme::INK);
    }
}

fn measures(ui: &mut Ui) {
    ui.add(Caption::new("Measures, in points"));
    let measures = [
        ("Space small", sizes::SPACE_8),
        ("Space medium", sizes::SPACE_16),
        ("Space large", sizes::SPACE_24),
        ("Bar radius", sizes::RADIUS_BAR),
        ("Control radius", sizes::RADIUS_CONTROL),
        ("Group radius", sizes::RADIUS_GROUP),
        ("Card radius", sizes::RADIUS_CARD),
        ("Line", sizes::LINE),
        ("Strong line", sizes::STRONG_LINE),
        ("Menu gap", sizes::MENU_GAP),
        ("Menu padding", sizes::MENU_PADDING),
        ("Option gap", sizes::OPTION_GAP),
        ("Label gap", sizes::LABEL_GAP),
        ("Part gap", sizes::PART_GAP),
        ("Field padding", sizes::FIELD_PADDING),
        ("Control gap", sizes::CONTROL_GAP),
        ("Action margin", sizes::ACTION_MARGIN),
        ("Field gap", sizes::FIELD_GAP),
        ("Page top", sizes::PAGE_TOP),
        ("Edge margin", sizes::EDGE_MARGIN),
        ("Option height", sizes::OPTION_HEIGHT),
        ("Switch height", sizes::SWITCH_HEIGHT),
        ("Field height", sizes::FIELD_HEIGHT),
        ("Title bar height", sizes::TITLE_BAR_HEIGHT),
        ("Info row height", sizes::INFO_ROW_HEIGHT),
        ("Action height", sizes::ACTION_HEIGHT),
        ("Menu item height", sizes::MENU_ITEM_HEIGHT),
        ("Menu width", sizes::MENU_WIDTH),
        ("Icon button width", sizes::ICON_BUTTON.x),
    ];
    for (name, value) in measures {
        let rect = ui
            .allocate_space(vec2(ui.available_width(), MEASURE_HEIGHT))
            .1;
        let text = format!("{name} {value}");
        theme::LABEL.paint(ui.painter(), rect.min, &text, theme::INK, BAR_LEFT);
        let bar = Rect::from_min_size(rect.min + vec2(BAR_LEFT, 0.0), vec2(value, 12.0));
        ui.painter().rect_filled(bar, 0.0, theme::INK);
    }
}
