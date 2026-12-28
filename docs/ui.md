# Components of the vault window

`vvault::ui` holds flat, rounded egui components in the look of the design system. See all of them, in every state, with `cargo run --example gallery`.
Call `theme::install(ctx)` before the first frame. The interface they share is in the module docs, `src/ui/mod.rs`.

## Look
- **Light only.** White cards and grey quiet controls on an off-white page. No shadows but under a menu.
- **Ink** is text and the main button. **Coral** is something that is on, and the ground of a whole dialog.
- **Danger** red is for harm and errors only: delete, and notices. Nothing else is red.
- **Rounded**: cards and blocks have large corners, small controls are pills.
- **Type** is Bricolage Grotesque, embedded in the binary. Text is drawn as written, in sentence case.
- **On a hue**, a control with no colour of its own is white, not grey. A container that paints coral says so with
  `theme::on_hue(ui)`.

## Tokens
Colours and text styles are in `ui::theme`, measures in `ui::sizes`. Use them instead of numbers and colours of your
own. The values are copied by hand from the design system's `tokens.css`; change them there first.

| Group | Names |
|---|---|
| Text | `INK`, `INK_SOFT`, `INK_DISABLED`, `INK_PRESSED`, `ON_INK`, `ON_HUE`, `ON_DANGER` |
| Grounds | `PAGE`, `SURFACE`, `NEUTRAL`, `TRACK`, `TRACK_OFF` |
| Hues | `YELLOW`, `GREEN`, `BLUE`, `CORAL`, `CORAL_SOFT`, `CORAL_DEEP` |
| Danger | `DANGER`, `DANGER_HOVER`, `DANGER_PRESSED`; `Tone::Danger` picks it, `Tone::Normal` is ink |
| Space | `SPACE_8`, `SPACE_16`, `SPACE_24`, and the gaps and margins named after them |
| Corners | `RADIUS_BAR`, `RADIUS_CONTROL`, `RADIUS_GROUP`, `RADIUS_CARD`, `RADIUS_PILL` |

![Colours, text styles and measures](images/gallery-tokens.png)

## Actions
![Buttons, icon buttons, menu](images/gallery-actions.png)

| Component | What it is for, and when to use it |
|---|---|
| `Button` | A text action. `black`: the main one, in ink. `quiet`: everything else. `danger`: deletes. `small` for a lower pill. |
| `IconButton` | An action shown as an `Icon`, where the meaning is obvious. The label is for screen readers. |
| `Icon` | A small painted picture: minimize, close, more, folder. |
| `Menu` | A floating list of actions on one thing. Open for as long as you call `show`. |
| `click_area`, `rounded_focus_ring` | For a clickable control of your own: role, screen reader name and focus outline. |

```rust
if ui.add(Button::danger("Delete")).clicked() { delete(); }
ui.add_enabled(ready, Button::quiet("Cancel"));
if ui.add(IconButton::new(Icon::Close, "Close").tone(Tone::Danger)).clicked() { close(); }
ui.add(IconButton::new(Icon::More, "More").tint(theme::ON_DANGER));
Icon::Folder.paint(ui.painter(), center, theme::INK);
let side = Icon::SIZE;
let menu = Menu::new(Id::unique("menu")).item(1, "Open", Tone::Normal).item(2, "Delete", Tone::Danger);
let picked: Option<MenuEvent<u8>> = menu.show(ui.ctx(), right_top);
let response = click_area(ui, rect, ui.scope_id().with("tile"), Role::Button, "Open the tile");
rounded_focus_ring(ui.painter(), rect, sizes::RADIUS_CARD, &response, theme::INK);
```

## Inputs
![Typed fields and the path field, live and disabled](images/gallery-inputs.png)

| Component | What it is for, and when to use it |
|---|---|
| `TextField` | One line of text under its label. |
| `PasswordField`, `Password` | A secret. Only bullets reach egui; `take` hands over a buffer that is wiped on drop. |
| `NumberField` | Digits only, typed or pasted. You parse the text and apply limits. |
| `PathField` | Shows a location; a click asks you to open a picker. |
| `forget_input` | Drops a field's cursor and undo history, when its dialog closes. |

```rust
ui.add(TextField::new("Name", &mut name));
ui.add(TextField::new("Title", &mut title).id(Id::unique("title")));
ui.add(PasswordField::new("Password", &mut password).id(Id::unique("password")));
let secret = password.take();
ui.add(NumberField::new("Size", &mut digits));
let size: Option<u64> = digits.parse().ok();
if ui.add(PathField::new("Choose folder", &folder)).clicked() { pick_folder(); }
let shortened = ui.add(PathField::new("Choose file", Path::new("notes/today.txt")));
forget_input(ui.ctx(), Id::unique("title"));
forget_input(ui.ctx(), Id::unique("password"));
```

## Choices
![Switches and option grids, live and disabled](images/gallery-choices.png)

| Component | What it is for, and when to use it |
|---|---|
| `Segmented` | Two or three options side by side, one always selected. Short labels. |
| `OptionGrid` | Many very short options, such as letters or days, all visible. None may be selected. |

```rust
let view = Segmented::new("View", current).option(0, "List").option(1, "Grid");
if let Some(picked) = view.show(ui) { current = picked; }
let days = OptionGrid::new("Day", 7, day).option('m', "Mon").option('t', "Tue");
day = days.show(ui).or(day);
```

## Feedback
![Alerts, error texts and captions](images/gallery-feedback.png)

| Component | What it is for, and when to use it |
|---|---|
| `Alert` | A standing warning about what the action will do, as a danger notice. |
| `ErrorText` | Why something was just refused or failed, as a danger notice. |
| `Caption` | The heading of a control that draws none, such as a switch. |

```rust
ui.add(Alert::new("This cannot be undone."));
ui.add(Alert::new(warning));
ui.add(ErrorText::new("The name is already taken."));
if let Some(reason) = &error { ui.add(ErrorText::new(reason)); }
ui.add(Caption::new("View"));
ui.add_space(sizes::LABEL_GAP);
```

## Layout
![Title bar and dialog, page titles, danger dialog](images/gallery-layout.png)

| Component | What it is for, and when to use it |
|---|---|
| `TitleBar` | The top of a window without an OS frame, buttons on the right or, with `leading`, on the left. `brand` shows the app's logo and name. You act on a drag or a button. |
| `Dialog` | One task over the whole window, on coral: title, scrolling body, two buttons. `step` shows "1 of 3", `danger` is for an action that destroys. Enter and Escape included. |
| `PageTitle` | A screen's headline, with a status line. |

```rust
let bar = TitleBar::new().leading((), IconButton::new(Icon::Close, "Close"));
let bar = bar.button((), IconButton::new(Icon::Folder, "Open a file"));
if let Some(TitleBarEvent::Picked(())) = bar.show(ui) { close(); }
let dialog = Dialog::new("New item", "Cancel", "Create").step(1, 3);
let event = dialog.show(ui, |ui| { Dialog::error(ui, error.as_deref()); Some(ui.add(TextField::new("Name", &mut name))) });
ui.add(PageTitle::new("3 items").status("All saved", Tone::Normal));
```

## Adding a component
One file in `src/ui/`, exported from `mod.rs`: a builder that follows the module's interface, takes colours and
measures from the tokens, and knows nothing about vaults. Show it live and disabled, with long text, in
`examples/gallery/`, add it here, and test logic (not looks).
