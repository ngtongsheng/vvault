use eframe::egui::accesskit::Role;
use eframe::egui::{Response, Ui, Widget};

use super::alert::danger_notice;

/// Why something was refused or failed: a danger notice that screen readers announce.
#[must_use = "add it with `ui.add`"]
pub struct ErrorText<'a> {
    text: &'a str,
}

impl<'a> ErrorText<'a> {
    pub fn new(text: &'a str) -> Self {
        Self { text }
    }
}

impl Widget for ErrorText<'_> {
    fn ui(self, ui: &mut Ui) -> Response {
        danger_notice(ui, self.text, Role::Alert)
    }
}
