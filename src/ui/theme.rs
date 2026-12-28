//! Colours, fonts and text layout of the design system: Bricolage Grotesque in three weights. The values are
//! copied from its `tokens.css`, and the names follow its roles.

use std::sync::Arc;

use eframe::egui::epaint::text::{FontData, FontDefinitions, LayoutJob, TextFormat, TextWrapping};
use eframe::egui::{
    Color32, Context, FontFamily, FontId, Galley, Painter, Pos2, Shadow, Stroke, Theme, Ui,
};

use super::sizes;

pub const INK: Color32 = hex(0x16211E);
/// Secondary text.
pub const INK_SOFT: Color32 = hex(0x4A5854);
pub const INK_DISABLED: Color32 = hex(0x8B9691);
pub const INK_PRESSED: Color32 = hex(0x000000);
pub const ON_INK: Color32 = hex(0xFFFFFF);
pub const ON_HUE: Color32 = INK;
pub const ON_DANGER: Color32 = hex(0xFFFFFF);

pub const PAGE: Color32 = hex(0xF1F3F1);
pub const SURFACE: Color32 = hex(0xFFFFFF);
/// Quiet buttons and the chosen row.
pub const NEUTRAL: Color32 = hex(0xE6EBE8);
/// Bars, field edges, a quiet button under the pointer.
pub const TRACK: Color32 = hex(0xDFE5E1);
/// A quiet button being pressed.
pub const TRACK_OFF: Color32 = hex(0xC2CCC7);

pub const YELLOW: Color32 = hex(0xFFCB52);
pub const GREEN: Color32 = hex(0x93D3BD);
pub const BLUE: Color32 = hex(0xA9C6F5);
pub const CORAL: Color32 = hex(0xF3B0A2);
pub const CORAL_SOFT: Color32 = hex(0xF7C8BE);
pub const CORAL_DEEP: Color32 = hex(0xD69B8F);

/// Harm and errors only.
pub const DANGER: Color32 = hex(0xB3341A);
pub const DANGER_HOVER: Color32 = hex(0x9C2D16);
pub const DANGER_PRESSED: Color32 = hex(0x822512);

const fn hex(rgb: u32) -> Color32 {
    let [_, red, green, blue] = rgb.to_be_bytes();
    Color32::from_rgb(red, green, blue)
}

/// Whether something is ordinary or destroys something.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Tone {
    Normal,
    Danger,
}

impl Tone {
    pub fn color(self) -> Color32 {
        match self {
            Self::Normal => INK,
            Self::Danger => DANGER,
        }
    }
}

/// Says that `ui`, and what is drawn inside it, lies on a hue, where a control's own ground is white. The caller
/// paints the hue.
pub fn on_hue(ui: &mut Ui) {
    ui.visuals_mut().panel_fill = CORAL;
}

/// The colours of a control with none of its own: grey on white, white on a hue.
pub(super) struct Ground {
    pub rest: Color32,
    pub hover: Color32,
    pub pressed: Color32,
    /// The chosen segment of a switch.
    pub chosen: Color32,
    /// The border of a typed field.
    pub edge: Color32,
}

pub(super) fn ground(ui: &Ui) -> Ground {
    if ui.visuals().panel_fill == CORAL {
        Ground {
            rest: SURFACE,
            hover: PAGE,
            pressed: NEUTRAL,
            chosen: NEUTRAL,
            edge: SURFACE,
        }
    } else {
        Ground {
            rest: NEUTRAL,
            hover: TRACK,
            pressed: TRACK_OFF,
            chosen: SURFACE,
            edge: TRACK,
        }
    }
}

const MEDIUM: &str = "medium";
const BOLD: &str = "bold";
const EXTRABOLD: &str = "extrabold";

/// A font family, size and line height, in points.
#[derive(Clone, Copy)]
pub struct TextStyle {
    family: &'static str,
    size: f32,
    line_height: f32,
}

const fn style(family: &'static str, size: f32, line_height: f32) -> TextStyle {
    TextStyle {
        family,
        size,
        line_height,
    }
}

pub const HEADLINE: TextStyle = style(EXTRABOLD, 36.0, 43.0);
pub const STATUS: TextStyle = style(MEDIUM, 14.0, 20.0);
pub const TILE_TITLE: TextStyle = style(BOLD, 18.0, 22.0);
pub const TILE_LINE: TextStyle = style(MEDIUM, 12.0, 16.0);
pub const BUTTON: TextStyle = style(BOLD, 14.0, 20.0);
pub const DIALOG_TITLE: TextStyle = style(EXTRABOLD, 22.0, 26.0);
pub const LABEL: TextStyle = style(BOLD, 14.0, 20.0);
pub const INPUT: TextStyle = style(MEDIUM, 14.0, 20.0);
pub const NOTICE: TextStyle = style(BOLD, 14.0, 20.0);
/// The name of the app in its title bar.
pub const BRAND: TextStyle = style(EXTRABOLD, 14.0, 20.0);
pub const LEAD: TextStyle = style(MEDIUM, 18.0, 26.0);
pub const ROW: TextStyle = style(MEDIUM, 14.0, 20.0);
pub const SUBTITLE: TextStyle = style(BOLD, 18.0, 22.0);

impl TextStyle {
    pub fn font(self) -> FontId {
        FontId::new(self.size, FontFamily::Name(self.family.into()))
    }

    /// Lays `text` out, wrapped at `width`.
    pub fn layout(self, painter: &Painter, text: &str, color: Color32, width: f32) -> Arc<Galley> {
        let format = TextFormat {
            line_height: Some(self.line_height),
            ..TextFormat::simple(self.font(), color)
        };
        let mut job = LayoutJob::single_section(text.to_owned(), format);
        job.wrap.max_width = width;
        painter.layout_job(job)
    }

    /// Lays `text` out on one line, cut with an ellipsis at `width`.
    pub fn layout_line(
        self,
        painter: &Painter,
        text: &str,
        color: Color32,
        width: f32,
    ) -> Arc<Galley> {
        let format = TextFormat::simple(self.font(), color);
        let mut job = LayoutJob::single_section(text.to_owned(), format);
        job.wrap = TextWrapping::truncate_at_width(width);
        painter.layout_job(job)
    }

    /// Paints `text` from `top_left` and returns the y coordinate below it.
    pub fn paint(
        self,
        painter: &Painter,
        top_left: Pos2,
        text: &str,
        color: Color32,
        width: f32,
    ) -> f32 {
        let galley = self.layout(painter, text, color, width);
        let bottom = top_left.y + galley.size().y;
        painter.galley(top_left, galley, color);
        bottom
    }
}

/// Under what lies on top of a screen and will go away.
pub(super) fn float_shadow() -> Shadow {
    Shadow {
        offset: [0, 12],
        blur: 32,
        spread: 0,
        color: INK.gamma_multiply(0.2),
    }
}

pub fn ink_line() -> Stroke {
    Stroke::new(sizes::LINE, INK)
}

/// Sets fonts and colours. Call it once, before the first frame.
pub fn install(ctx: &Context) {
    ctx.set_fonts(fonts());
    ctx.set_theme(Theme::Light);
    ctx.global_style_mut(|style| {
        style.visuals.selection.bg_fill = TRACK_OFF;
        style.visuals.text_cursor.stroke = Stroke::new(sizes::LINE, INK);
    });
    // The window has a fixed size, so zoomed content would not fit.
    ctx.options_mut(|options| options.zoom_with_keyboard = false);
}

fn fonts() -> FontDefinitions {
    let mut fonts = FontDefinitions::empty();
    let faces: [(&str, &'static [u8], &[FontFamily]); 3] = [
        (
            "bricolage-medium",
            include_bytes!("../../assets/fonts/BricolageGrotesque-Medium.ttf"),
            &[
                FontFamily::Proportional,
                FontFamily::Monospace,
                FontFamily::Name(MEDIUM.into()),
            ],
        ),
        (
            "bricolage-bold",
            include_bytes!("../../assets/fonts/BricolageGrotesque-Bold.ttf"),
            &[FontFamily::Name(BOLD.into())],
        ),
        (
            "bricolage-extrabold",
            include_bytes!("../../assets/fonts/BricolageGrotesque-ExtraBold.ttf"),
            &[FontFamily::Name(EXTRABOLD.into())],
        ),
    ];
    for (name, bytes, families) in faces {
        fonts
            .font_data
            .insert(name.to_owned(), Arc::new(FontData::from_static(bytes)));
        for family in families {
            fonts.families.insert(family.clone(), vec![name.to_owned()]);
        }
    }
    fonts
}
