extends PanelContainer
## A running log of what happened. Newest at the bottom.
## Docked under the map and panels, its height is changed by dragging its title bar up or down.
## Detached (the button on its title bar), it floats over the screen: drag the title bar to move it, the corner grip to resize it,
## and Dock to put it back. Where it was and how big it was are kept in the settings.

const Style = preload("res://ui/style.gd")

signal layout_changed(layout: Dictionary)

const MIN_SIZE := Vector2(260, 90)
const DOCK_MIN := 50.0
const DOCK_MAX_SHARE := 0.6     # docked, it never takes more than this share of the screen's height

var text: RichTextLabel
var title_bar: HBoxContainer
var detach_button: Button
var grip: Control
var detached: bool = false
var dock_height: float = 78.0
var float_rect: Rect2 = Rect2(40, 120, 460, 220)

var _dock_parent: Control
var _dock_index: int = -1
var _float_layer: Control
var _drag: String = ""          # "", "move", "height" or "resize"
var _drag_from: Vector2
var _start_rect: Rect2
var _start_height: float


func setup() -> void:
    custom_minimum_size = Vector2(0, dock_height)
    var v := VBoxContainer.new()
    v.add_theme_constant_override("separation", 2)
    add_child(v)
    title_bar = HBoxContainer.new()
    title_bar.mouse_filter = Control.MOUSE_FILTER_STOP
    title_bar.mouse_default_cursor_shape = Control.CURSOR_VSIZE
    title_bar.tooltip_text = "Drag up or down to change the log's height"
    title_bar.gui_input.connect(_title_input)
    v.add_child(title_bar)
    var t := Label.new()
    t.text = "Log"
    t.add_theme_font_size_override("font_size", 11)
    t.add_theme_color_override("font_color", Style.INK_SOFT)
    t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    t.mouse_filter = Control.MOUSE_FILTER_PASS
    title_bar.add_child(t)
    detach_button = Button.new()
    detach_button.text = "Detach"
    detach_button.flat = true
    detach_button.add_theme_font_size_override("font_size", 11)
    detach_button.tooltip_text = "Float the log over the screen, where you can move and resize it"
    detach_button.pressed.connect(func() -> void: set_detached(not detached))
    title_bar.add_child(detach_button)
    text = RichTextLabel.new()
    text.bbcode_enabled = true
    text.scroll_following = true
    text.selection_enabled = false
    text.size_flags_vertical = Control.SIZE_EXPAND_FILL
    text.add_theme_font_size_override("normal_font_size", 13)
    v.add_child(text)
    grip = Control.new()
    grip.custom_minimum_size = Vector2(14, 14)
    grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
    grip.tooltip_text = "Drag to resize"
    grip.gui_input.connect(_grip_input)
    grip.draw.connect(_draw_grip)
    grip.visible = false
    add_child(grip)


## Where the log docks (its parent and place among the parent's children) and the layer it floats on when detached.
func place(dock_parent: Control, float_layer: Control) -> void:
    _dock_parent = dock_parent
    _float_layer = float_layer
    if get_parent() == null:
        _dock_parent.add_child(self)
    _dock_index = get_index()


func add(message: String, kind: String = "info", day: int = 0) -> void:
    var color: Color = Style.INK
    match kind:
        "good": color = Style.GOOD_TEXT
        "warn": color = Style.WARN_TEXT
        "bad": color = Style.BAD_TEXT
        "info": color = Style.INK_SOFT
    var prefix: String = ("[color=#%s]Day %d[/color]  " % [Style.hex(Style.INK_SOFT), day]) if day > 0 else ""
    text.append_text("%s[color=#%s]%s[/color]\n" % [prefix, Style.hex(color), message])


func layout() -> Dictionary:
    return {"detached": detached, "height": dock_height,
        "x": float_rect.position.x, "y": float_rect.position.y, "w": float_rect.size.x, "h": float_rect.size.y}


## Restores a layout saved by layout(); anything missing keeps its default.
func apply_layout(d: Dictionary) -> void:
    dock_height = clampf(float(d.get("height", dock_height)), DOCK_MIN, 2000.0)
    float_rect = Rect2(float(d.get("x", float_rect.position.x)), float(d.get("y", float_rect.position.y)),
        maxf(MIN_SIZE.x, float(d.get("w", float_rect.size.x))), maxf(MIN_SIZE.y, float(d.get("h", float_rect.size.y))))
    custom_minimum_size.y = dock_height
    set_detached(bool(d.get("detached", false)), false)


func set_detached(on: bool, announce: bool = true) -> void:
    if _dock_parent == null or _float_layer == null:
        return
    detached = on
    var was_visible: bool = visible
    if get_parent() != null:
        get_parent().remove_child(self)
    if on:
        _float_layer.add_child(self)
        set_anchors_preset(Control.PRESET_TOP_LEFT)
        custom_minimum_size = MIN_SIZE
        _apply_float_rect()
        detach_button.text = "Dock"
        detach_button.tooltip_text = "Put the log back under the map"
        title_bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
        title_bar.tooltip_text = "Drag to move the log; drag the corner to resize it"
    else:
        _dock_parent.add_child(self)
        _dock_parent.move_child(self, clampi(_dock_index, 0, _dock_parent.get_child_count() - 1))
        custom_minimum_size = Vector2(0, dock_height)
        size_flags_vertical = Control.SIZE_FILL
        detach_button.text = "Detach"
        detach_button.tooltip_text = "Float the log over the screen, where you can move and resize it"
        title_bar.mouse_default_cursor_shape = Control.CURSOR_VSIZE
        title_bar.tooltip_text = "Drag up or down to change the log's height"
    grip.visible = on
    visible = was_visible
    if announce:
        layout_changed.emit(layout())


## Keeps the floating log on screen and at least its minimum size.
func _apply_float_rect() -> void:
    var area: Vector2 = _float_layer.size if _float_layer.size != Vector2.ZERO else get_viewport_rect().size
    var s: Vector2 = Vector2(clampf(float_rect.size.x, MIN_SIZE.x, maxf(MIN_SIZE.x, area.x)), clampf(float_rect.size.y, MIN_SIZE.y, maxf(MIN_SIZE.y, area.y)))
    var p: Vector2 = Vector2(clampf(float_rect.position.x, 0.0, maxf(0.0, area.x - s.x)), clampf(float_rect.position.y, 0.0, maxf(0.0, area.y - s.y)))
    float_rect = Rect2(p, s)
    position = p
    size = s


func _title_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            _drag = "move" if detached else "height"
            _drag_from = event.global_position
            _start_rect = float_rect
            _start_height = dock_height
        elif _drag != "":
            _drag = ""
            layout_changed.emit(layout())
        accept_event()
    elif event is InputEventMouseMotion and _drag != "":
        var d: Vector2 = event.global_position - _drag_from
        if _drag == "move":
            float_rect.position = _start_rect.position + d
            _apply_float_rect()
        else:
            var top: float = get_viewport_rect().size.y * DOCK_MAX_SHARE
            dock_height = clampf(_start_height - d.y, DOCK_MIN, top)
            custom_minimum_size.y = dock_height
        accept_event()


func _grip_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            _drag = "resize"
            _drag_from = event.global_position
            _start_rect = float_rect
        elif _drag != "":
            _drag = ""
            layout_changed.emit(layout())
        accept_event()
    elif event is InputEventMouseMotion and _drag == "resize":
        float_rect.size = _start_rect.size + (event.global_position - _drag_from)
        _apply_float_rect()
        accept_event()


func _draw_grip() -> void:
    var s: Vector2 = grip.size
    for k in 3:
        var o: float = 4.0 + 4.0 * float(k)
        grip.draw_line(Vector2(s.x - o, s.y - 2), Vector2(s.x - 2, s.y - o), Style.INK_SOFT, 1.5)


func _notification(what: int) -> void:
    if what == NOTIFICATION_SORT_CHILDREN and grip != null:
        # The grip sits in the bottom-right corner, over the text.
        fit_child_in_rect(grip, Rect2(size - grip.custom_minimum_size, grip.custom_minimum_size))
