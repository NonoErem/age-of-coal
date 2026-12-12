extends RefCounted
## Look and feel, following Mara's direction: warm paper, ink outlines, soot-grey buildings.
## Also the small formatting helpers every screen shares.

const DESK := Color("8f8469")
const IRON := Color("2a2724")          # the frame round the game: iron and dark wood
const IRON_LIGHT := Color("423c35")
const BRASS := Color("b9923f")         # rims and labels
const BRASS_DARK := Color("86692c")
const BRASS_LIGHT := Color("e3c97f")
const PAPER := Color("cdc3aa")
const PAPER_LIGHT := Color("ddd4bc")
const PAPER_DARK := Color("bcb197")
const PAPER_DEEP := Color("a89d80")
const INK := Color("211e1a")
const INK_SOFT := Color("3a342c")
const SOOT := Color("3c3c3f")
const FACTORY := Color("5b4636")
const GOOD := Color("3d7a4b")
const WARN := Color("bf7f14")
const BAD := Color("a43a2c")
# Text colours: the same hues, darkened until they read on paper (4.5:1 or better on PAPER, tested). GOOD, WARN and BAD stay
# for dots, bars and anything that is not text.
const GOOD_TEXT := Color("1f5029")
const WARN_TEXT := Color("744000")
const BAD_TEXT := Color("7d2015")
const BRASS_TEXT := Color("5e4710")
const SELECT := Color("2c4e7d")


# ---------- formatting ----------

static func num(n: int) -> String:
    var neg: bool = n < 0
    var s: String = str(absi(n))
    var out: String = ""
    while s.length() > 3:
        out = "," + s.substr(s.length() - 3) + out
        s = s.substr(0, s.length() - 3)
    return ("-" if neg else "") + s + out


static func money(cents: int) -> String:
    var neg: bool = cents < 0
    var c: int = absi(cents)
    return "%s$%s.%02d" % ["-" if neg else "", num(floori(c / 100.0)), c % 100]


## No cents, for big totals.
static func money0(cents: int) -> String:
    var neg: bool = cents < 0
    return "%s$%s" % ["-" if neg else "", num(floori(absi(cents) / 100.0))]


static func items_text(items: Dictionary, resources: Dictionary) -> String:
    if items.is_empty():
        return "nothing"
    var parts: Array = []
    for id in items:
        parts.append("%d %s" % [int(items[id]), str(resources[id]["name"]).to_lower()])
    return ", ".join(parts)


## ["iron_ore", "limestone"] -> "iron ore, limestone"
static func names_text(ids: Array, resources: Dictionary) -> String:
    var parts: Array = []
    for id in ids:
        parts.append(str(resources[id]["name"]).to_lower())
    return ", ".join(parts)


static func hex(c: Color) -> String:
    return c.to_html(false)


## A small picture. Falls back to a coloured square if the art is missing.
static func icon_rect(tex: Texture2D, px: int, fallback: Color = Color("6e655a")) -> Control:
    if tex == null:
        var c := ColorRect.new()
        c.color = fallback
        c.custom_minimum_size = Vector2(px * 0.6, px * 0.6)
        c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        c.mouse_filter = Control.MOUSE_FILTER_IGNORE
        return c
    var r := TextureRect.new()
    r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    r.custom_minimum_size = Vector2(px, px)
    r.texture = tex
    r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    r.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return r


# ---------- styling ----------

## A number box whose typed text counts before Enter: typed(b) gives what is typed (clamped to the box's range),
## or the box's value when nothing is being typed. Call watch_typing once on the box.
static func watch_typing(b: SpinBox) -> void:
    b.get_line_edit().text_changed.connect(func(t: String) -> void: b.set_meta("typed", t))
    b.value_changed.connect(func(_v: float) -> void:
        if b.has_meta("typed"):
            b.remove_meta("typed"))


static func typed(b: SpinBox) -> int:
    var t: String = str(b.get_meta("typed", "")).strip_edges().replace(",", "")
    if not t.is_valid_int():
        return int(b.value)
    return clampi(int(t), int(b.min_value), int(b.max_value))


static func box(bg: Color, border: Color = INK, border_w: int = 1, radius: int = 3, pad: int = 6) -> StyleBoxFlat:
    var sb := StyleBoxFlat.new()
    sb.bg_color = bg
    sb.border_color = border
    sb.set_border_width_all(border_w)
    sb.set_corner_radius_all(radius)
    sb.set_content_margin_all(pad)
    return sb


## A period serif for titles. Falls back to whatever serif the computer has.
static func serif() -> SystemFont:
    var f := SystemFont.new()
    f.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "Times New Roman", "DejaVu Serif", "Liberation Serif", "serif"])
    f.font_weight = 700
    return f


## The same serif at normal weight, for printed columns.
static func serif_plain() -> SystemFont:
    var f := SystemFont.new()
    f.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "Times New Roman", "DejaVu Serif", "Liberation Serif", "serif"])
    f.font_weight = 400
    return f


static func mono() -> SystemFont:
    var f := SystemFont.new()
    f.font_names = PackedStringArray(["Consolas", "Menlo", "DejaVu Sans Mono", "monospace"])
    return f


static func make_theme() -> Theme:
    var t := Theme.new()
    t.default_font_size = 14

    t.set_color("font_color", "Label", INK)
    t.set_stylebox("normal", "Label", StyleBoxEmpty.new())

    for type_name in ["Button", "OptionButton"]:
        t.set_stylebox("normal", type_name, box(PAPER_DARK, INK, 1, 3, 6))
        t.set_stylebox("hover", type_name, box(PAPER_LIGHT, INK, 1, 3, 6))
        t.set_stylebox("pressed", type_name, box(PAPER_DEEP, SELECT, 2, 3, 6))
        t.set_stylebox("hover_pressed", type_name, box(PAPER_DEEP, SELECT, 2, 3, 6))
        t.set_stylebox("disabled", type_name, box(PAPER_DARK, PAPER_DEEP, 1, 3, 6))
        t.set_stylebox("focus", type_name, StyleBoxEmpty.new())
        for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
            t.set_color(c, type_name, INK)
        t.set_color("font_disabled_color", type_name, INK_SOFT)

    t.set_stylebox("panel", "PanelContainer", box(PAPER, BRASS_DARK, 2, 3, 8))

    var tab_sel: StyleBoxFlat = box(PAPER, BRASS_DARK, 2, 3, 6)
    tab_sel.content_margin_left = 6
    tab_sel.content_margin_right = 6
    tab_sel.corner_radius_bottom_left = 0
    tab_sel.corner_radius_bottom_right = 0
    var tab_un: StyleBoxFlat = box(IRON_LIGHT, BRASS_DARK, 1, 3, 6)
    tab_un.content_margin_left = 6
    tab_un.content_margin_right = 6
    tab_un.corner_radius_bottom_left = 0
    tab_un.corner_radius_bottom_right = 0
    var tab_hover: StyleBoxFlat = tab_un.duplicate()
    tab_hover.bg_color = IRON
    tab_hover.border_color = BRASS
    t.set_stylebox("tab_selected", "TabContainer", tab_sel)
    t.set_stylebox("tab_unselected", "TabContainer", tab_un)
    t.set_stylebox("tab_hovered", "TabContainer", tab_hover)
    t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
    t.set_stylebox("panel", "TabContainer", box(PAPER, BRASS_DARK, 2, 3, 8))
    t.set_color("font_selected_color", "TabContainer", INK)
    t.set_color("font_unselected_color", "TabContainer", BRASS_LIGHT)
    t.set_color("font_hovered_color", "TabContainer", Color("f3e3b0"))

    var field: StyleBoxFlat = box(PAPER_LIGHT, INK, 1, 2, 4)
    var field_focus: StyleBoxFlat = box(PAPER_LIGHT, SELECT, 2, 2, 4)
    t.set_stylebox("normal", "LineEdit", field)
    t.set_stylebox("focus", "LineEdit", field_focus)
    t.set_stylebox("read_only", "LineEdit", field)
    t.set_color("font_color", "LineEdit", INK)
    t.set_color("caret_color", "LineEdit", INK)
    t.set_color("selection_color", "LineEdit", Color(SELECT, 0.35))

    t.set_stylebox("background", "ProgressBar", box(PAPER_DEEP, INK, 1, 2, 0))
    t.set_stylebox("fill", "ProgressBar", box(GOOD, GOOD, 0, 2, 0))
    t.set_color("font_color", "ProgressBar", INK)

    t.set_stylebox("panel", "PopupMenu", box(PAPER, INK, 1, 2, 4))
    t.set_stylebox("hover", "PopupMenu", box(PAPER_DEEP, PAPER_DEEP, 0, 2, 2))
    t.set_color("font_color", "PopupMenu", INK)
    t.set_color("font_hover_color", "PopupMenu", INK)

    t.set_stylebox("panel", "TooltipPanel", box(PAPER_LIGHT, INK, 1, 2, 6))
    t.set_color("font_color", "TooltipLabel", INK)

    t.set_color("default_color", "RichTextLabel", INK)
    t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())

    t.set_stylebox("scroll", "VScrollBar", box(PAPER_DARK, PAPER_DARK, 0, 2, 0))
    t.set_stylebox("grabber", "VScrollBar", box(PAPER_DEEP, INK_SOFT, 1, 2, 0))
    t.set_stylebox("grabber_highlight", "VScrollBar", box(INK_SOFT, INK, 1, 2, 0))
    t.set_stylebox("grabber_pressed", "VScrollBar", box(INK_SOFT, INK, 1, 2, 0))

    var line := StyleBoxLine.new()
    line.color = INK_SOFT
    line.thickness = 1
    t.set_stylebox("separator", "HSeparator", line)
    return t
