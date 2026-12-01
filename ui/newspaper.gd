extends Control
## A newspaper front page across the screen, for the moments the story turns (the warning, the first landing, the fall of Paris).
## The game pauses while it is shown. The text comes from "press" in crisis.json; `advice` is what it means for the player's works.

const Style = preload("res://ui/style.gd")
const Picture = preload("res://ui/newspaper_picture.gd")

signal closed()

const PAGE := Color("e3d9bd")
const PAGE_EDGE := Color("b8aa86")
const INK := Color("1f1b17")
const INK_FADED := Color("463f33")

var headline_label: Label
var paper_label: Label
var date_label: Label
var edition_label: Label
var deck_label: Label
var picture
var caption_label: Label
var article_boxes: Array = []        # [{"title": Label, "text": Label}]
var brief_title: Label
var brief_text: Label
var ad_label: Label
var advice_title: Label
var advice_label: Label
var page: PanelContainer
var current: String = ""


func setup() -> void:
    set_anchors_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_STOP
    visible = false
    var shade := ColorRect.new()
    shade.color = Color(0, 0, 0, 0.62)
    shade.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(shade)
    page = PanelContainer.new()
    var sb := Style.box(PAGE, PAGE_EDGE, 3, 1, 22)
    sb.shadow_color = Color(0, 0, 0, 0.55)
    sb.shadow_size = 18
    sb.shadow_offset = Vector2(0, 6)
    page.add_theme_stylebox_override("panel", sb)
    page.custom_minimum_size = Vector2(900, 0)
    add_child(page)
    var col := VBoxContainer.new()
    col.add_theme_constant_override("separation", 5)
    page.add_child(col)

    # The line above the name: edition on the left, date on the right.
    var top := HBoxContainer.new()
    edition_label = _label(12, INK_FADED)
    edition_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    top.add_child(edition_label)
    date_label = _label(12, INK_FADED)
    date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    top.add_child(date_label)
    col.add_child(top)
    col.add_child(_rule(3))
    paper_label = _label(40, INK, true)
    paper_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    col.add_child(paper_label)
    col.add_child(_rule(1))
    col.add_child(_rule(3))

    headline_label = _label(40, INK, true)
    headline_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    headline_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    col.add_child(headline_label)
    deck_label = _label(15, INK_FADED, true)
    deck_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    deck_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    col.add_child(deck_label)
    col.add_child(_rule(1))

    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 14)
    col.add_child(row)
    var left := VBoxContainer.new()
    left.add_theme_constant_override("separation", 4)
    left.custom_minimum_size = Vector2(290, 0)
    row.add_child(left)
    picture = Picture.new()
    left.add_child(picture)
    caption_label = _label(11, INK_FADED)
    caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    left.add_child(caption_label)
    var brief := PanelContainer.new()
    brief.add_theme_stylebox_override("panel", Style.box(Color(0, 0, 0, 0), INK, 2, 0, 7))
    left.add_child(brief)
    var bcol := VBoxContainer.new()
    bcol.add_theme_constant_override("separation", 2)
    brief.add_child(bcol)
    brief_title = _label(12, INK, true)
    bcol.add_child(brief_title)
    brief_text = _label(12, INK)
    brief_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    bcol.add_child(brief_text)

    for i in 2:
        if i == 0:
            row.add_child(VSeparator.new())
        var c := VBoxContainer.new()
        c.add_theme_constant_override("separation", 4)
        c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(c)
        var t := _label(16, INK, true)
        t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        c.add_child(t)
        var b := _label(14, INK)
        b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        b.custom_minimum_size = Vector2(250, 0)
        c.add_child(b)
        article_boxes.append({"title": t, "text": b})
        if i == 1:
            var filler := Control.new()
            filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
            c.add_child(filler)
            var ad_panel := PanelContainer.new()
            ad_panel.add_theme_stylebox_override("panel", Style.box(Color(0, 0, 0, 0), INK, 1, 0, 8))
            c.add_child(ad_panel)
            ad_label = _label(12, INK, true)
            ad_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
            ad_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
            ad_panel.add_child(ad_label)
        if i == 0:
            row.add_child(VSeparator.new())

    # What it means for the player, set apart like a notice pinned to the page.
    col.add_child(_rule(1))
    var note := PanelContainer.new()
    note.add_theme_stylebox_override("panel", Style.box(Color("2a2724"), Style.BRASS_DARK, 2, 2, 9))
    col.add_child(note)
    var ncol := VBoxContainer.new()
    ncol.add_theme_constant_override("separation", 3)
    note.add_child(ncol)
    advice_title = _label(12, Style.BRASS_LIGHT, true)
    advice_title.text = "FROM YOUR OFFICE"
    ncol.add_child(advice_title)
    advice_label = _label(13, Color("e6dcc0"))
    advice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    advice_label.custom_minimum_size = Vector2(840, 0)
    ncol.add_child(advice_label)
    var ok := Button.new()
    ok.text = "Put the paper down"
    ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    ok.custom_minimum_size = Vector2(180, 0)
    ok.pressed.connect(close)
    col.add_child(ok)

    # Folds: a faint line down the middle and across.
    var folds := Control.new()
    folds.mouse_filter = Control.MOUSE_FILTER_IGNORE
    folds.set_anchors_preset(Control.PRESET_FULL_RECT)
    folds.draw.connect(func() -> void:
        folds.draw_line(Vector2(folds.size.x * 0.5, 0), Vector2(folds.size.x * 0.5, folds.size.y), Color(0, 0, 0, 0.07), 2.0)
        folds.draw_line(Vector2(0, folds.size.y * 0.5), Vector2(folds.size.x, folds.size.y * 0.5), Color(0, 0, 0, 0.07), 2.0))
    page.add_child(folds)


func _label(size: int, color: Color, serif: bool = false) -> Label:
    var l := Label.new()
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    if serif:
        l.add_theme_font_override("font", Style.serif())
    else:
        l.add_theme_font_override("font", Style.serif_plain())
    return l


func _rule(thick: int) -> ColorRect:
    var r := ColorRect.new()
    r.color = INK
    r.custom_minimum_size = Vector2(0, thick)
    return r


## `press` is data["crisis"]["press"]; `id` one of its pages (warning, landing, collapse).
## Returns false when the page does not exist, so the caller can fall back to a plain telegram.
func show_page(press: Dictionary, id: String, date_text: String, advice: String) -> bool:
    var pages: Dictionary = press.get("pages", {})
    if not pages.has(id):
        return false
    var p: Dictionary = pages[id]
    current = id
    paper_label.text = str(press.get("paper", "The Courier")).to_upper()
    edition_label.text = "%s  ·  %s" % [str(p.get("edition", "")), str(press.get("motto", ""))]
    date_label.text = date_text
    headline_label.text = str(p.get("headline", ""))
    deck_label.text = str(p.get("deck", ""))
    picture.set_kind(str(p.get("picture", "sky")))
    caption_label.text = str(p.get("caption", ""))
    var arts: Array = p.get("articles", [])
    for i in article_boxes.size():
        var has: bool = i < arts.size()
        article_boxes[i]["title"].text = str(arts[i].get("title", "")) if has else ""
        article_boxes[i]["text"].text = str(arts[i].get("text", "")) if has else ""
    var brief: Dictionary = p.get("brief", {})
    brief_title.text = str(brief.get("title", ""))
    brief_text.text = str(brief.get("text", ""))
    ad_label.text = str(p.get("ad", ""))
    ad_label.get_parent().visible = ad_label.text != ""
    advice_label.text = advice
    visible = true
    _fit()
    return true


## The page keeps its proportions and shrinks to fit a small window. Its height is only known once the text has been laid out,
## so it stays hidden for a frame, then fades in.
func _fit() -> void:
    page.scale = Vector2.ONE
    modulate.a = 0.0
    if not is_inside_tree():
        _place()
        modulate.a = 1.0
        return
    await get_tree().process_frame
    await get_tree().process_frame
    _place()
    var tw := create_tween()
    tw.tween_property(self, "modulate:a", 1.0, 0.25)


func _place() -> void:
    var room: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
    var want: Vector2 = page.get_combined_minimum_size()
    var s: float = minf(1.0, minf((room.x - 24.0) / maxf(want.x, 1.0), (room.y - 24.0) / maxf(want.y, 1.0)))
    page.size = want
    page.position = ((room - want) * 0.5).round()
    page.pivot_offset = want * 0.5
    page.scale = Vector2(s, s)


func close() -> void:
    visible = false
    closed.emit()
