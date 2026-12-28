use eframe::egui::accesskit::Role;
use eframe::egui::{Rect, Response, Ui, Widget, vec2};

use super::interaction::{allocate, describe};
use super::theme::{self, Tone};

const STATUS_GAP: f32 = 4.0;

/// The headline of a screen, with an optional line about its state.
#[must_use = "add it with `ui.add`"]
pub struct PageTitle<'a> {
    title: &'a str,
    status: Option<(&'a str, Tone)>,
}

impl<'a> PageTitle<'a> {
    pub fn new(title: &'a str) -> Self {
        Self {
            title,
            status: None,
        }
    }

    /// The line below the title: soft ink, or danger for [`Tone::Danger`].
    pub fn status(mut self, text: &'a str, tone: Tone) -> Self {
        self.status = Some((text, tone));
        self
    }
}

impl Widget for PageTitle<'_> {
    fn ui(self, ui: &mut Ui) -> Response {
        let width = ui.available_width();
        let title = theme::HEADLINE.layout(ui.painter(), self.title, theme::INK, width);
        let title_height = title.size().y;
        let status = self.status.map(|(text, tone)| {
            let color = match tone {
                Tone::Normal => theme::INK_SOFT,
                Tone::Danger => theme::DANGER,
            };
            let galley = theme::STATUS.layout(ui.painter(), text, color, width);
            (text, color, galley)
        });
        let below = status
            .as_ref()
            .map_or(0.0, |(_, _, galley)| STATUS_GAP + galley.size().y);
        let rect = allocate(ui, vec2(width, title_height + below));

        ui.painter().galley(rect.min, title, theme::INK);
        let heading = Rect::from_min_size(rect.min, vec2(width, title_height));
        let response = describe(ui, heading, Role::Heading, self.title);
        if let Some((text, color, galley)) = status {
            let top_left = rect.min + vec2(0.0, title_height + STATUS_GAP);
            let line = Rect::from_min_size(top_left, galley.size());
            ui.painter().galley(top_left, galley, color);
            describe(ui, line, Role::Status, text);
        }
        response.with_new_rect(rect)
    }
}
