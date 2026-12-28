use eframe::egui::{Id, Response, TextEdit, Ui, Widget};

use super::field;

/// A one-line text input under its label.
#[must_use = "add it with `ui.add`"]
pub struct TextField<'a> {
    label: &'a str,
    text: &'a mut String,
    id: Option<Id>,
}

impl<'a> TextField<'a> {
    pub fn new(label: &'a str, text: &'a mut String) -> Self {
        Self {
            label,
            text,
            id: None,
        }
    }

    /// A known id, for [`forget_input`](super::forget_input).
    pub fn id(mut self, id: Id) -> Self {
        self.id = Some(id);
        self
    }
}

impl Widget for TextField<'_> {
    fn ui(self, ui: &mut Ui) -> Response {
        let edit = TextEdit::singleline(self.text);
        field::show(ui, self.label, self.id, edit)
    }
}
