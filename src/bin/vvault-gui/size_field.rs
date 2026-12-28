//! "Size": a whole number and, on its own row below, the switch for its unit.

use eframe::egui::Ui;
use vvault::ui::{NumberField, Segmented, sizes};

use crate::create_form::{CreateForm, SizeUnit};
use crate::dialog;

pub fn show(ui: &mut Ui, form: &mut CreateForm) {
    ui.add(NumberField::new("Size", &mut form.size).id(dialog::input_id("size")));
    ui.add_space(sizes::PART_GAP);
    let units = Segmented::new("Size unit", form.unit)
        .option(SizeUnit::Mb, "MB")
        .option(SizeUnit::Gb, "GB");
    if let Some(picked) = units.show(ui) {
        form.unit = picked;
        form.error = None;
    }
}
