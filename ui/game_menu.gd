extends Control
## The game menu: save, load, new game, quit. Opens over the game and pauses it.
## Anything that throws away progress asks first, right where you clicked.

const Style = preload("res://ui/style.gd")
const SaveManager = preload("res://game/save_manager.gd")
const DisplaySettings = preload("res://game/settings.gd")

signal resume_requested()
signal save_requested(slot: String)
signal load_requested(slot: String)
signal new_game_requested()
signal quit_requested()
signal display_changed(window_key: String, ui_scale: float)
signal night_changed(strength: float)
signal volume_changed(bus: String, value: float)
signal smoke_changed(on: bool)
signal sweep_changed(on: bool)
signal lamp_changed(on: bool)
signal perf_changed(on: bool)
signal mute_unfocused_changed(on: bool)

var save_dir: String = SaveManager.DEFAULT_DIR
var has_progress: bool = false
var rows_box: VBoxContainer
var window_pick: OptionButton
var scale_pick: OptionButton
var night_pick: OptionButton
var volume_sliders: Dictionary = {}   # bus -> HSlider
var mute_check: CheckBox
var smoke_check: CheckBox
var sweep_check: CheckBox
var lamp_check: CheckBox
var perf_check: CheckBox
var _quiet: bool = false              # true while showing the settings, so no change is announced
var bottom_box: HBoxContainer
var message_label: Label
var confirming: Dictionary = {}  # {"kind": "save" | "load" | "new", "slot": String}


func setup() -> void:
    visible = false
    set_anchors_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_STOP
    var dim := ColorRect.new()
    dim.color = Color(0.10, 0.08, 0.05, 0.55)
    dim.set_anchors_preset(Control.PRESET_FULL_RECT)
    dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(dim)
    var center := CenterContainer.new()
    center.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(center)
    var panel := PanelContainer.new()
    panel.custom_minimum_size = Vector2(560, 0)
    panel.add_theme_stylebox_override("panel", Style.box(Style.PAPER, Style.INK, 2, 4, 16))
    center.add_child(panel)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 8)
    panel.add_child(box)

    var title := Label.new()
    title.text = "Game menu"
    title.add_theme_font_size_override("font_size", 24)
    title.add_theme_font_override("font", Style.serif())
    box.add_child(title)
    var hint := Label.new()
    hint.text = "The game is paused while this is open."
    hint.add_theme_color_override("font_color", Style.INK_SOFT)
    hint.add_theme_font_size_override("font_size", 12)
    box.add_child(hint)
    box.add_child(HSeparator.new())

    rows_box = VBoxContainer.new()
    rows_box.add_theme_constant_override("separation", 6)
    box.add_child(rows_box)

    box.add_child(HSeparator.new())
    var display_row := HBoxContainer.new()
    display_row.add_theme_constant_override("separation", 8)
    box.add_child(display_row)
    var display_label := Label.new()
    display_label.text = "Display"
    display_label.custom_minimum_size = Vector2(72, 0)
    display_label.add_theme_font_size_override("font_size", 15)
    display_row.add_child(display_label)
    window_pick = OptionButton.new()
    window_pick.tooltip_text = "Window size. A window too big for the screen is shrunk to fit."
    for key in DisplaySettings.WINDOW_ORDER:
        window_pick.add_item(DisplaySettings.label(key))
    window_pick.item_selected.connect(_on_display_pick)
    display_row.add_child(window_pick)
    scale_pick = OptionButton.new()
    scale_pick.tooltip_text = "Size of text and panels. A bigger window gives a bigger map either way."
    for sc in DisplaySettings.SCALES:
        scale_pick.add_item("Text %d%%" % int(round(float(sc) * 100.0)))
    scale_pick.item_selected.connect(_on_display_pick)
    display_row.add_child(scale_pick)
    night_pick = OptionButton.new()
    night_pick.tooltip_text = "How dark the screen gets when night falls with the invasion. Lighter keeps the mood and rests the eyes."
    for nt in DisplaySettings.NIGHTS:
        night_pick.add_item("Night %d%%" % int(round(float(nt) * 100.0)))
    night_pick.item_selected.connect(func(i: int) -> void: night_changed.emit(float(DisplaySettings.NIGHTS[i])))
    display_row.add_child(night_pick)

    smoke_check = CheckBox.new()
    smoke_check.text = "Chimney smoke (animated)"
    smoke_check.tooltip_text = "Smoke drifting from running works. Turn it off if the game feels slow on a very large base."
    smoke_check.add_theme_font_size_override("font_size", 13)
    smoke_check.toggled.connect(func(on: bool) -> void:
        if not _quiet:
            smoke_changed.emit(on))
    box.add_child(smoke_check)

    sweep_check = CheckBox.new()
    sweep_check.text = "Searchlights sweep (animated)"
    sweep_check.tooltip_text = "A pale beam turns slowly inside each lit searchlight's ground at night. The lit ground itself is the same either way."
    sweep_check.add_theme_font_size_override("font_size", 13)
    sweep_check.toggled.connect(func(on: bool) -> void:
        if not _quiet:
            sweep_changed.emit(on))
    box.add_child(sweep_check)

    lamp_check = CheckBox.new()
    lamp_check.text = "Desk lamp (animated)"
    lamp_check.tooltip_text = "A desk lamp whose beam swings slowly across the panels. The map is not affected."
    lamp_check.add_theme_font_size_override("font_size", 13)
    lamp_check.toggled.connect(func(on: bool) -> void:
        if not _quiet:
            lamp_changed.emit(on))
    box.add_child(lamp_check)

    perf_check = CheckBox.new()
    perf_check.text = "Show fps and lag spikes"
    perf_check.tooltip_text = "A small readout in the top left corner: frames a second, the longest recent frame, and how many lag spikes there were in the last 10 seconds."
    perf_check.add_theme_font_size_override("font_size", 13)
    perf_check.toggled.connect(func(on: bool) -> void:
        if not _quiet:
            perf_changed.emit(on))
    box.add_child(perf_check)

    var sound_row := HBoxContainer.new()
    sound_row.add_theme_constant_override("separation", 8)
    box.add_child(sound_row)
    var sound_label := Label.new()
    sound_label.text = "Sound"
    sound_label.custom_minimum_size = Vector2(72, 0)
    sound_label.add_theme_font_size_override("font_size", 15)
    sound_row.add_child(sound_label)
    var grid := GridContainer.new()
    grid.columns = 4
    grid.add_theme_constant_override("h_separation", 8)
    sound_row.add_child(grid)
    var tips := {
        "master": "Everything.",
        "ambience": "Wind, works, railways, the crisis drone, searchlights, creatures.",
        "effects": "Guns firing, buildings lost, creatures landing.",
        "interface": "Building, demolishing, upgrading, trading, telegrams.",
    }
    for bus in DisplaySettings.SOUND_BUSES:
        var l := Label.new()
        l.text = str(bus).capitalize()
        l.add_theme_font_size_override("font_size", 13)
        grid.add_child(l)
        var sl := HSlider.new()
        sl.min_value = 0.0
        sl.max_value = 1.0
        sl.step = 0.05
        sl.custom_minimum_size = Vector2(120, 0)
        sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        sl.tooltip_text = tips[bus]
        sl.value_changed.connect(func(v: float) -> void:
            if not _quiet:
                volume_changed.emit(str(bus), v))
        grid.add_child(sl)
        volume_sliders[bus] = sl
    mute_check = CheckBox.new()
    mute_check.text = "Mute when the game is in the background"
    mute_check.add_theme_font_size_override("font_size", 13)
    mute_check.toggled.connect(func(on: bool) -> void:
        if not _quiet:
            mute_unfocused_changed.emit(on))
    box.add_child(mute_check)

    message_label = Label.new()
    message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    message_label.add_theme_font_size_override("font_size", 13)
    box.add_child(message_label)
    box.add_child(HSeparator.new())
    bottom_box = HBoxContainer.new()
    bottom_box.add_theme_constant_override("separation", 8)
    box.add_child(bottom_box)


## Shows the current display settings without announcing a change.
func set_display(window_key: String, ui_scale: float, night: float = 1.0) -> void:
    var ni: int = 0
    for i in DisplaySettings.NIGHTS.size():
        if is_equal_approx(float(DisplaySettings.NIGHTS[i]), night):
            ni = i
    night_pick.select(ni)
    window_pick.select(maxi(0, DisplaySettings.WINDOW_ORDER.find(window_key)))
    var idx: int = 0
    for i in DisplaySettings.SCALES.size():
        if is_equal_approx(float(DisplaySettings.SCALES[i]), ui_scale):
            idx = i
    scale_pick.select(idx)


## Shows the current sound settings without announcing a change.
func set_sound(volumes: Dictionary, mute_unfocused: bool, smoke: bool = true, sweep: bool = true, lamp: bool = true, perf: bool = false) -> void:
    _quiet = true
    smoke_check.button_pressed = smoke
    sweep_check.button_pressed = sweep
    lamp_check.button_pressed = lamp
    perf_check.button_pressed = perf
    for bus in volume_sliders:
        volume_sliders[bus].value = float(volumes.get(bus, 1.0))
    mute_check.button_pressed = mute_unfocused
    _quiet = false


func _on_display_pick(_index: int) -> void:
    display_changed.emit(str(DisplaySettings.WINDOW_ORDER[window_pick.selected]), float(DisplaySettings.SCALES[scale_pick.selected]))


func open(p_has_progress: bool) -> void:
    has_progress = p_has_progress
    confirming = {}
    message_label.text = ""
    visible = true
    rebuild()


func close() -> void:
    visible = false
    confirming = {}


func show_message(text: String, good: bool = true) -> void:
    message_label.text = text
    message_label.add_theme_color_override("font_color", Style.GOOD_TEXT if good else Style.BAD_TEXT)
    rebuild()


func _button(text: String, handler: Callable, width: int = 0) -> Button:
    var b := Button.new()
    b.text = text
    if width > 0:
        b.custom_minimum_size = Vector2(width, 0)
    b.pressed.connect(handler)
    return b


func rebuild() -> void:
    for c in rows_box.get_children():
        rows_box.remove_child(c)
        c.queue_free()
    for c in bottom_box.get_children():
        bottom_box.remove_child(c)
        c.queue_free()

    for slot in SaveManager.all_slots():
        rows_box.add_child(_slot_row(slot))

    if confirming.get("kind", "") == "new":
        var q := Label.new()
        q.text = "Throw away this game and start a new one?"
        q.add_theme_color_override("font_color", Style.WARN_TEXT)
        bottom_box.add_child(q)
        bottom_box.add_child(_button("Yes, start over", func() -> void: on_confirm(true)))
        bottom_box.add_child(_button("No", func() -> void: on_confirm(false), 60))
    else:
        bottom_box.add_child(_button("Resume", func() -> void: resume_requested.emit(), 100))
        bottom_box.add_child(_button("New game", on_new_pressed, 100))
        var spacer := Control.new()
        spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        bottom_box.add_child(spacer)
        bottom_box.add_child(_button("Quit", func() -> void: quit_requested.emit(), 80))


func _slot_row(slot: String) -> Control:
    var info: Dictionary = SaveManager.describe(slot, save_dir)
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 8)

    var name_l := Label.new()
    name_l.text = SaveManager.label(slot)
    name_l.custom_minimum_size = Vector2(72, 0)
    name_l.add_theme_font_size_override("font_size", 15)
    row.add_child(name_l)

    var detail := Label.new()
    detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    detail.add_theme_font_size_override("font_size", 13)
    if info["valid"]:
        detail.text = "Day %d, %s, %d buildings\n%s" % [int(info["day"]), Style.money0(int(info["money_cents"])), int(info["buildings"]), SaveManager.time_text(int(info["saved_at"]))]
    elif info["exists"]:
        detail.text = "Cannot be read: %s" % SaveManager.reason_text(str(info.get("reason", "")))
        detail.add_theme_color_override("font_color", Style.BAD_TEXT)
    else:
        detail.text = "Empty"
        detail.add_theme_color_override("font_color", Style.INK_SOFT)
    row.add_child(detail)

    var asking: bool = confirming.get("slot", "") == slot
    if asking:
        var kind: String = str(confirming["kind"])
        detail.text = "Replace this save with the current game?" if kind == "save" else "Throw away the current game and load this one?"
        detail.add_theme_color_override("font_color", Style.WARN_TEXT)
        row.add_child(_button("Yes", func() -> void: on_confirm(true), 56))
        row.add_child(_button("No", func() -> void: on_confirm(false), 56))
        return row

    if slot != SaveManager.AUTOSAVE:
        row.add_child(_button("Save", func() -> void: on_save_pressed(slot), 64))
    var load_button: Button = _button("Load", func() -> void: on_load_pressed(slot), 64)
    load_button.disabled = not info["valid"]
    row.add_child(load_button)
    return row


func on_save_pressed(slot: String) -> void:
    message_label.text = ""
    if SaveManager.describe(slot, save_dir)["exists"]:
        confirming = {"kind": "save", "slot": slot}
        rebuild()
    else:
        save_requested.emit(slot)


func on_load_pressed(slot: String) -> void:
    message_label.text = ""
    if has_progress:
        confirming = {"kind": "load", "slot": slot}
        rebuild()
    else:
        load_requested.emit(slot)


func on_new_pressed() -> void:
    message_label.text = ""
    if has_progress:
        confirming = {"kind": "new", "slot": ""}
        rebuild()
    else:
        new_game_requested.emit()


func on_confirm(yes: bool) -> void:
    var pending: Dictionary = confirming
    confirming = {}
    if not yes:
        rebuild()
        return
    match str(pending.get("kind", "")):
        "save":
            save_requested.emit(str(pending["slot"]))
        "load":
            load_requested.emit(str(pending["slot"]))
        "new":
            new_game_requested.emit()
