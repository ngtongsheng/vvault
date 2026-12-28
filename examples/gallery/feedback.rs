//! Warnings, errors and captions.

use eframe::egui::Ui;
use vvault::ui::{Alert, Caption, ErrorText};

use crate::live_and_disabled;

pub fn show(ui: &mut Ui) {
    // Nothing here takes input, so "disabled" only shows the faded look.
    live_and_disabled(ui, |ui| {
        ui.add(Caption::new("Alert"));
        ui.add(Alert::new("This cannot be undone."));
        ui.add(Alert::new(
            "A longer warning wraps onto as many lines as it needs, and the red ground grows with it.",
        ));
        ui.add(Caption::new("Error text"));
        ui.add(ErrorText::new("The name is already taken."));
        ui.add(ErrorText::new(
            "A longer reason wraps too: the file could not be written because the disk it is on is full.",
        ));
    });
}
