use eframe::egui::accesskit::Role;
use eframe::egui::{
    Event, Frame, Galley, Id, InputState, Key, Margin, Rect, Response, ScrollArea, Ui, UiBuilder,
    UiStackInfo, pos2, vec2,
};

use super::interaction::{allocate, describe};
use super::{Button, ErrorText, sizes, theme};

/// Above and below the body.
const BODY_PADDING: f32 = sizes::SPACE_16;
const TITLE_GAP: f32 = sizes::SPACE_16;
/// Beside the label of the button that is only as wide as its label.
const BUTTON_PADDING: f32 = sizes::SPACE_24;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DialogEvent {
    /// The main button, or Enter.
    Confirmed,
    /// The secondary button, or Escape.
    Dismissed,
}

/// One task over the whole window below the title bar, on coral: a title and a body that scrolls, and two buttons that
/// stay at the bottom. It is open for as long as the caller shows it; the caller paints the title bar's ground coral too.
#[must_use = "call `show`"]
pub struct Dialog<'a> {
    title: &'a str,
    secondary: &'a str,
    action: &'a str,
    danger: bool,
    step: Option<(usize, usize)>,
}

impl<'a> Dialog<'a> {
    /// `secondary` and `action` are the labels of the two buttons; `action` is the main one.
    pub fn new(title: &'a str, secondary: &'a str, action: &'a str) -> Self {
        Self {
            title,
            secondary,
            action,
            danger: false,
            step: None,
        }
    }

    /// The action destroys something: its button is red, and the secondary one is the wide one.
    pub fn danger(mut self) -> Self {
        self.danger = true;
        self
    }

    /// Where the user is in a short sequence of steps, beside the title. `current` counts from 1 to `total`.
    pub fn step(mut self, current: usize, total: usize) -> Self {
        self.step = Some((current, total));
        self
    }

    /// For the body: why the action was refused or failed, scrolled into view after the action is chosen, and the
    /// space after it. Nothing when there is no `error`.
    pub fn error(ui: &mut Ui, error: Option<&str>) {
        let Some(error) = error else {
            return;
        };
        let shown = ui.add(ErrorText::new(error));
        // It can be below what the dialog shows of a long body.
        if ui
            .data_mut(|data| data.remove_temp::<()>(reveal_id()))
            .is_some()
        {
            shown.scroll_to_me(None);
        }
        ui.add_space(sizes::FIELD_GAP);
    }

    /// Draws the dialog. `body` returns the field that typing goes to when nothing else has the focus.
    pub fn show(
        self,
        ui: &mut Ui,
        body: impl FnOnce(&mut Ui) -> Option<Response>,
    ) -> Option<DialogEvent> {
        let screen = ui.max_rect();
        let area = screen.with_min_y(screen.top() + sizes::TITLE_BAR_HEIGHT);
        let builder = UiBuilder::new()
            .id_salt(("dialog", self.title))
            .max_rect(area)
            // Where the body scrolls, egui fades it into this colour.
            .ui_stack_info(UiStackInfo::default().with_frame(Frame::NONE.fill(theme::CORAL)));
        let ui = &mut ui.new_child(builder);
        theme::on_hue(ui);
        ui.painter().rect_filled(area, 0.0, theme::CORAL);

        let footer = Rect::from_min_max(
            pos2(
                area.left() + sizes::EDGE_MARGIN,
                area.bottom() - sizes::ACTION_MARGIN - sizes::ACTION_HEIGHT,
            ),
            area.max - vec2(sizes::EDGE_MARGIN, sizes::ACTION_MARGIN),
        );
        let above = area.with_max_y(footer.top());
        let first = show_body(ui, above, self.title, self.step, body);
        let chosen = show_footer(ui, footer, self.secondary, self.action, self.danger);

        let escaped = ui.input(|input| newly_pressed(input, Key::Escape));
        // A focused button keeps the focus and takes Enter itself; a text field lets go of it.
        let entered = ui.input(|input| newly_pressed(input, Key::Enter))
            && ui.memory(|memory| memory.focused().is_none());
        let event = chosen
            .or(escaped.then_some(DialogEvent::Dismissed))
            .or(entered.then_some(DialogEvent::Confirmed));
        if event == Some(DialogEvent::Confirmed) {
            ui.data_mut(|data| data.insert_temp(reveal_id(), ()));
        }
        // Typing goes to the field when the dialog opens and after an Enter that was refused.
        if let Some(first) = first
            && ui.memory(|memory| memory.focused().is_none())
        {
            first.request_focus();
        }
        event
    }
}

/// Set when the action is chosen, until the reason for a refusal has been scrolled into view.
fn reveal_id() -> Id {
    Id::unique("dialog-reveal-error")
}

/// A new press of `wanted`, not the repeats of a held key: one press must not confirm the dialog that it has just
/// opened, nor go on from one step back to closing the dialog.
fn newly_pressed(input: &InputState, wanted: Key) -> bool {
    input.events.iter().any(|event| {
        matches!(
            event,
            Event::Key {
                key,
                pressed: true,
                repeat: false,
                ..
            } if *key == wanted
        )
    })
}

fn show_body(
    ui: &mut Ui,
    area: Rect,
    title: &str,
    step: Option<(usize, usize)>,
    body: impl FnOnce(&mut Ui) -> Option<Response>,
) -> Option<Response> {
    let mut body_ui = ui.new_child(UiBuilder::new().max_rect(area));
    ScrollArea::vertical()
        .id_salt(title)
        .auto_shrink(false)
        .show(&mut body_ui, |ui| {
            ui.spacing_mut().item_spacing = vec2(0.0, 0.0);
            ui.add_space(BODY_PADDING);
            let margin = Margin::symmetric(sizes::EDGE_MARGIN as i8, 0);
            let first = Frame::NONE
                .inner_margin(margin)
                .show(ui, |ui| {
                    show_title(ui, title, step);
                    ui.add_space(TITLE_GAP);
                    body(ui)
                })
                .inner;
            ui.add_space(BODY_PADDING);
            first
        })
        .inner
}

/// The title, and at the right end of its first line the step.
fn show_title(ui: &mut Ui, title: &str, step: Option<(usize, usize)>) {
    let width = ui.available_width();
    let step = step.map(|(current, total)| {
        let count = format!("{current} of {total}");
        let galley = theme::LABEL.layout_line(ui.painter(), &count, theme::INK, width);
        (galley, format!("Step {count}"))
    });
    let taken = step
        .as_ref()
        .map_or(0.0, |(count, _)| count.size().x + sizes::CONTROL_GAP);
    let heading = theme::DIALOG_TITLE.layout(ui.painter(), title, theme::INK, width - taken);
    let title_size = heading.size();
    let title_baseline = baseline(&heading);
    let rect = allocate(ui, vec2(width, title_size.y));
    ui.painter().galley(rect.min, heading, theme::INK);
    describe(
        ui,
        Rect::from_min_size(rect.min, title_size),
        Role::Heading,
        title,
    );

    if let Some((count, name)) = step {
        let min = pos2(
            rect.right() - count.size().x,
            rect.top() + title_baseline - baseline(&count),
        );
        let place = Rect::from_min_size(min, count.size());
        ui.painter().galley(min, count, theme::INK);
        describe(ui, place, Role::Label, &name);
    }
}

/// From the top of `galley` to the baseline of its first line.
fn baseline(galley: &Galley) -> f32 {
    let first = galley.rows.first();
    first
        .and_then(|line| Some(line.pos.y + line.glyphs.first()?.pos.y))
        .unwrap_or_default()
}

/// The harmless button is never the smaller target beside a dangerous one.
fn show_footer(
    ui: &mut Ui,
    row: Rect,
    secondary: &str,
    action: &str,
    danger: bool,
) -> Option<DialogEvent> {
    let split = if danger {
        row.right() - fitted_width(ui, action) - sizes::CONTROL_GAP
    } else {
        row.left() + fitted_width(ui, secondary)
    };
    let back = row.with_max_x(split);
    let go = row.with_min_x(split + sizes::CONTROL_GAP);
    if ui.place(back, Button::quiet(secondary)).clicked() {
        return Some(DialogEvent::Dismissed);
    }
    let action = if danger {
        Button::danger(action)
    } else {
        Button::black(action)
    };
    if ui.place(go, action).clicked() {
        return Some(DialogEvent::Confirmed);
    }
    None
}

fn fitted_width(ui: &Ui, label: &str) -> f32 {
    let text = theme::BUTTON.layout_line(ui.painter(), label, theme::INK, f32::INFINITY);
    text.size().x + 2.0 * BUTTON_PADDING
}

#[cfg(test)]
mod tests {
    use eframe::egui::{Context, Modifiers, RawInput};

    use super::*;
    use crate::ui::TextField;

    fn key(key: Key, pressed: bool) -> Event {
        Event::Key {
            key,
            physical_key: None,
            pressed,
            repeat: false,
            modifiers: Modifiers::NONE,
        }
    }

    /// Lets the dialog settle, presses and releases each key in turn, and returns every event it reported.
    fn events(keys: &[Key], mut body: impl FnMut(&mut Ui) -> Option<Response>) -> Vec<DialogEvent> {
        let ctx = Context::default();
        theme::install(&ctx);
        let mut seen = Vec::new();
        let presses = keys.iter().flat_map(|&k| [key(k, true), key(k, false)]);
        let frames = [None, None].into_iter().chain(presses.map(Some));
        for event in frames {
            let input = RawInput {
                events: event.into_iter().collect(),
                ..Default::default()
            };
            ctx.run_ui(input, |ui| {
                let dialog = Dialog::new("Title", "Cancel", "Go");
                seen.extend(dialog.show(ui, &mut body));
            })
            .drop_without_applying_deltas();
        }
        seen
    }

    #[test]
    fn enter_in_a_field_confirms_and_escape_dismisses() {
        let mut text = String::new();
        let field = |ui: &mut Ui| Some(ui.add(TextField::new("Name", &mut text)));
        let seen = events(&[Key::Enter, Key::Enter, Key::Escape], field);
        let expected = [
            DialogEvent::Confirmed,
            DialogEvent::Confirmed,
            DialogEvent::Dismissed,
        ];
        assert_eq!(seen, expected);
    }

    #[test]
    fn enter_on_a_focused_button_is_that_button() {
        let mut clicks = 0;
        let body = |ui: &mut Ui| {
            clicks += usize::from(ui.add(Button::quiet("Other")).clicked());
            None
        };
        assert_eq!(events(&[Key::Tab, Key::Enter], body), []);
        assert_eq!(clicks, 1);
        let cancel = events(&[Key::Tab, Key::Enter], |_| None);
        assert_eq!(cancel, [DialogEvent::Dismissed]);
    }

    #[test]
    fn screen_readers_get_the_step() {
        let ctx = Context::default();
        theme::install(&ctx);
        ctx.enable_accesskit();
        let mut output = ctx.run_ui(RawInput::default(), |ui| {
            let dialog = Dialog::new("Title", "Cancel", "Go").step(2, 3);
            assert_eq!(dialog.show(ui, |_| None), None);
        });
        let update = output.platform_output.accesskit_update.take();
        output.drop_without_applying_deltas();
        let nodes = update.expect("accesskit is on").nodes;
        assert!(
            nodes
                .iter()
                .any(|(_, node)| node.value() == Some("Step 2 of 3"))
        );
    }
}
