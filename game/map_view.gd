extends Control
## The map: ground, deposits, buildings, selection, and build mode. Drawn like a survey sheet:
## paper ground with hatching and coordinates along the edges (a faint grid only while placing).
## With a tool chosen, every legal tile is tinted green and the hovered tile shows the building ghosted in,
## green if it fits and red if not. The tile size follows the window size.

const Style = preload("res://ui/style.gd")
const MapLayer = preload("res://game/map_layer.gd")
const ArtLibrary = preload("res://game/art_library.gd")
const Survey = preload("res://sim/survey.gd")
const Crisis = preload("res://sim/crisis.gd")
const Production = preload("res://sim/production.gd")
const Rails = preload("res://sim/rails.gd")
const Terrain = preload("res://game/terrain.gd")
const GROUND_LINE := 58.0 / 64.0                # where the ground is in a building picture (see art/buildings)
const FOUNDATION_WIDTH := 0.94                 # of a tile
const FOUNDATION_TOP := Color("b3ab97")
const FOUNDATION_FRONT := Color("8d856f")
const BODY_SCALE := {"extractor": 1.0, "default": 1.4}

signal tile_clicked(x: int, y: int)
signal cancel_requested()

const LABEL := 16  # room for the coordinates along the top and left edges
const MIN_TILE := 12
const MAX_TILE := 64
const COMFORT_TILE := 26  # the automatic zoom never goes below this: past it you pan instead
const MINIMAP_WIDTH := 160
const DRAG_START := 6.0   # how far the mouse must move with the right button down before it counts as a drag

var state
var selected: Vector2i = Vector2i(-1, -1)
var hover: Vector2i = Vector2i(-1, -1)
var hover_layer: Control   # the hover alone: moving the mouse redraws only this
var top_layer: Control     # coordinate margins and minimap, above the hover
var tool_id: String = ""
var survey_level: int = 0                 # 0 = not surveying
var show_cover: bool = false              # draw the reach of every defense
var tile: int = 32
var origin: Vector2 = Vector2.ZERO
var manual_tile: int = 0                  # 0 = automatic zoom
var pan: Vector2 = Vector2.ZERO           # where the map's top-left corner sits inside the view area
var centered_once: bool = false
var _pan_button: int = 0                  # which mouse button is panning, 0 for none
var _pan_start: Vector2 = Vector2.ZERO
var _panning: bool = false
var _mini_drag: bool = false
var _zoom_row: HBoxContainer
var cover_button: Button
var problems_button: Button
var fold_button: Button
var land: Dictionary = {}                 # the landscape (game/terrain.gd), made on the first draw
var land_tex: Texture2D
var soot_tex: Texture2D
var _soot_sig: Array = []
var show_problems: bool = false           # ring every building with something wrong, dim the rest
signal fold_toggled(on: bool)


func setup(p_state) -> void:
    state = p_state
    custom_minimum_size = Vector2(360, 240)
    size_flags_horizontal = Control.SIZE_EXPAND_FILL
    size_flags_vertical = Control.SIZE_EXPAND_FILL
    texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    hover_layer = MapLayer.new()
    hover_layer.setup(self, "_draw_hover_layer")
    add_child(hover_layer)
    top_layer = MapLayer.new()
    top_layer.setup(self, "_draw_top_layer")
    add_child(top_layer)
    clip_contents = true
    _add_zoom_buttons()
    queue_redraw()


func _add_zoom_buttons() -> void:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 3)
    var cover := Button.new()
    cover.text = "Cover"
    cover.toggle_mode = true
    cover.focus_mode = Control.FOCUS_NONE
    cover.tooltip_text = "Show the ground your defenses can reach (C)"
    cover.custom_minimum_size = Vector2(52, 26)
    cover.add_theme_font_size_override("font_size", 13)
    cover.toggled.connect(func(on: bool) -> void:
        show_cover = on
        queue_redraw())
    row.add_child(cover)
    cover_button = cover
    var prob := Button.new()
    prob.text = "Problems"
    prob.toggle_mode = true
    prob.focus_mode = Control.FOCUS_NONE
    prob.tooltip_text = "Ring every building that is stopped, paused, short of workers, damaged, unprotected or out of ammunition, and dim the rest (X)"
    prob.custom_minimum_size = Vector2(74, 26)
    prob.add_theme_font_size_override("font_size", 13)
    prob.toggled.connect(func(on: bool) -> void:
        show_problems = on
        queue_redraw())
    row.add_child(prob)
    problems_button = prob
    var fold := Button.new()
    fold.text = "Fold"
    fold.toggle_mode = true
    fold.focus_mode = Control.FOCUS_NONE
    fold.tooltip_text = "Fold away the side panel and the log for a bigger map, or bring them back (F)"
    fold.custom_minimum_size = Vector2(46, 26)
    fold.add_theme_font_size_override("font_size", 13)
    fold.toggled.connect(func(on: bool) -> void: fold_toggled.emit(on))
    row.add_child(fold)
    fold_button = fold
    for spec in [["+", "Zoom in (mouse wheel, or the + key)"], ["-", "Zoom out (mouse wheel, or the - key)"], ["Fit", "Back to the automatic zoom (0)"]]:
        var b := Button.new()
        b.text = str(spec[0])
        b.tooltip_text = str(spec[1])
        b.focus_mode = Control.FOCUS_NONE
        b.custom_minimum_size = Vector2(38 if str(spec[0]) == "Fit" else 30, 26)
        b.add_theme_font_size_override("font_size", 13)
        match str(spec[0]):
            "+":
                b.pressed.connect(func() -> void: zoom_by(1.25, size / 2.0))
            "-":
                b.pressed.connect(func() -> void: zoom_by(0.8, size / 2.0))
            _:
                b.pressed.connect(fit_view)
        row.add_child(b)
    add_child(row)
    _zoom_row = row
    _place_zoom_buttons()


## Top-right corner, just under the coordinate margin.
func _place_zoom_buttons() -> void:
    if _zoom_row == null:
        return
    _zoom_row.size = _zoom_row.get_combined_minimum_size()
    _zoom_row.position = Vector2(size.x - _zoom_row.size.x - 8.0, LABEL + 6.0)


func _notification(what: int) -> void:
    if what == NOTIFICATION_RESIZED:
        _place_zoom_buttons()
        queue_redraw()
    elif what == NOTIFICATION_MOUSE_EXIT:
        hover = Vector2i(-1, -1)
        hover_layer.queue_redraw()


func map_size_tiles() -> Vector2i:
    var m: Dictionary = state.data["map"]
    return Vector2i(int(m["width"]), int(m["height"]))


func view_size() -> Vector2:
    return size - Vector2(LABEL, LABEL)


## Works out the tile size and where the map sits. Also keeps the map from being dragged out of view.
func _layout() -> void:
    var cells: Vector2i = map_size_tiles()
    var view: Vector2 = view_size()
    if manual_tile > 0:
        tile = clampi(manual_tile, MIN_TILE, MAX_TILE)
    else:
        var fit: int = floori(minf(view.x / cells.x, view.y / cells.y))
        tile = clampi(maxi(fit, COMFORT_TILE), MIN_TILE, MAX_TILE)
    if not centered_once and view.x > 60.0 and view.y > 60.0:
        centered_once = true
        _center_pan_on(_start_tile())
    var map_px := Vector2(cells.x * tile, cells.y * tile)
    var base := Vector2.ZERO
    for axis in 2:
        if map_px[axis] <= view[axis]:
            base[axis] = floorf((view[axis] - map_px[axis]) / 2.0)
        else:
            pan[axis] = clampf(pan[axis], view[axis] - map_px[axis], 0.0)
            base[axis] = floorf(pan[axis])
    origin = Vector2(LABEL, LABEL) + base


func _start_tile() -> Vector2:
    var sv: Array = state.data["map"].get("start_view", [0, 0])
    return Vector2(float(sv[0]) + 0.5, float(sv[1]) + 0.5)


func _center_pan_on(tile_pos: Vector2) -> void:
    pan = view_size() / 2.0 - tile_pos * float(tile)


## Zoom in (factor above 1) or out, keeping the point under the anchor (in control coordinates) where it is.
func zoom_by(factor: float, anchor: Vector2) -> void:
    _layout()
    var old_tile: int = tile
    var new_tile: int = clampi(roundi(old_tile * factor), MIN_TILE, MAX_TILE)
    if new_tile == old_tile:
        new_tile = clampi(old_tile + (1 if factor > 1.0 else -1), MIN_TILE, MAX_TILE)
    var under: Vector2 = (anchor - origin) / float(old_tile)  # which map position is under the anchor, in tiles
    manual_tile = new_tile
    tile = new_tile
    pan = (anchor - Vector2(LABEL, LABEL)) - under * float(new_tile)
    _layout()
    queue_redraw()


func fit_view() -> void:
    manual_tile = 0
    centered_once = false
    _layout()
    queue_redraw()


func pan_by(delta: Vector2) -> void:
    _layout()
    pan = (origin - Vector2(LABEL, LABEL)) + delta
    _layout()
    queue_redraw()


## Put the middle of the view on this tile.
func center_on(x: float, y: float) -> void:
    _layout()
    _center_pan_on(Vector2(x + 0.5, y + 0.5))
    _layout()
    queue_redraw()


## Scrolls the map if this tile is not on screen.
func ensure_visible(x: int, y: int) -> void:
    _layout()
    var r: Rect2 = _tile_rect(x, y)
    var view := Rect2(Vector2(LABEL, LABEL) + Vector2(tile, tile) * 0.5, view_size() - Vector2(tile, tile))
    if not view.encloses(r):
        center_on(x, y)


## The tiles that are at least partly on screen.
func visible_range() -> Rect2i:
    var cells: Vector2i = map_size_tiles()
    var x0: int = clampi(floori((float(LABEL) - origin.x) / tile), 0, cells.x - 1)
    var y0: int = clampi(floori((float(LABEL) - origin.y) / tile), 0, cells.y - 1)
    var x1: int = clampi(ceili((size.x - origin.x) / tile), 0, cells.x - 1)
    var y1: int = clampi(ceili((size.y - origin.y) / tile), 0, cells.y - 1)
    return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


func map_fits() -> bool:
    var cells: Vector2i = map_size_tiles()
    var view: Vector2 = view_size()
    return cells.x * tile <= view.x and cells.y * tile <= view.y


## Where the overview map is drawn (empty when the whole map is on screen).
func minimap_rect() -> Rect2:
    _layout()
    if map_fits():
        return Rect2()
    var cells: Vector2i = map_size_tiles()
    var k: int = clampi(floori(float(MINIMAP_WIDTH) / cells.x), 2, 6)
    var sz := Vector2(cells.x * k, cells.y * k)
    return Rect2(size - sz - Vector2(10, 10), sz)


func tile_at(pos: Vector2) -> Vector2i:
    _layout()
    var cells: Vector2i = map_size_tiles()
    var x: int = floori((pos.x - origin.x) / tile)
    var y: int = floori((pos.y - origin.y) / tile)
    if x < 0 or y < 0 or x >= cells.x or y >= cells.y or pos.x < LABEL or pos.y < LABEL:
        return Vector2i(-1, -1)
    return Vector2i(x, y)


func _tile_rect(x: int, y: int) -> Rect2:
    _layout()
    return Rect2(origin + Vector2(x * tile, y * tile), Vector2(tile, tile))


func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion:
        if _mini_drag:
            _jump_from_minimap(event.position)
            return
        if _pan_button != 0:
            if not _panning and event.position.distance_to(_pan_start) > (0.0 if _pan_button == MOUSE_BUTTON_MIDDLE else DRAG_START):
                _panning = true
            if _panning:
                pan_by(event.relative)
                return
        var t: Vector2i = tile_at(event.position)
        if t != hover:
            hover = t
            hover_layer.queue_redraw()
            # Dragging with the track tool lays a line of track.
            if tool_id != "" and ["track", "wall"].has(str(state.data["buildings"][tool_id]["kind"])) and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and t.x >= 0 and not minimap_rect().has_point(event.position):
                tile_clicked.emit(t.x, t.y)
    elif event is InputEventMouseButton:
        _on_mouse_button(event)


func _on_mouse_button(event: InputEventMouseButton) -> void:
    match event.button_index:
        MOUSE_BUTTON_WHEEL_UP:
            if event.pressed:
                zoom_by(1.15, event.position)
                accept_event()
        MOUSE_BUTTON_WHEEL_DOWN:
            if event.pressed:
                zoom_by(1.0 / 1.15, event.position)
                accept_event()
        MOUSE_BUTTON_LEFT:
            if event.pressed:
                if minimap_rect().has_point(event.position):
                    _mini_drag = true
                    _jump_from_minimap(event.position)
                    return
                var t: Vector2i = tile_at(event.position)
                if t.x >= 0:
                    tile_clicked.emit(t.x, t.y)
            else:
                _mini_drag = false
        MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
            if event.pressed:
                _pan_button = event.button_index
                _pan_start = event.position
                _panning = false
            elif _pan_button == event.button_index:
                # A right click that did not turn into a drag cancels building, as before.
                if event.button_index == MOUSE_BUTTON_RIGHT and not _panning:
                    cancel_requested.emit()
                _pan_button = 0
                _panning = false


func _jump_from_minimap(pos: Vector2) -> void:
    var r: Rect2 = minimap_rect()
    if r.size == Vector2.ZERO:
        return
    var k: float = r.size.x / float(map_size_tiles().x)
    var local: Vector2 = (pos - r.position) / k
    var cells: Vector2i = map_size_tiles()
    center_on(clampf(floorf(local.x), 0.0, cells.x - 1.0), clampf(floorf(local.y), 0.0, cells.y - 1.0))


func _get_tooltip(at_position: Vector2) -> String:
    var t: Vector2i = tile_at(at_position)
    if t.x < 0:
        return ""
    var lines: Array = []
    var dep_id: String = state.deposit_id_at(t.x, t.y)
    if dep_id != "":
        var info: Dictionary = state.data["map"]["deposits"][dep_id]
        lines.append("%s deposit, richness x%.1f" % [str(state.data["resources"][info["resource"]]["name"]), float(info["richness"])])
        lines.append("%s of %s left" % [Style.num(int(state.deposits[dep_id]["remaining"])), Style.num(int(info["amount"]))])
        if int(info.get("depth", 0)) > 0:
            lines.append("Deep deposit, found by a level %d survey" % int(info["depth"]))
    var b: Dictionary = state.building_at(t.x, t.y)
    if not b.is_empty():
        lines.append(str(state.data["buildings"][b["type"]]["name"]))
        if Crisis.is_damaged(state, b):
            lines.append("Damaged: %d of %d health" % [int(b["health"]), Crisis.max_health(state, b)])
    for a in state.aliens:
        if int(a["x"]) == t.x and int(a["y"]) == t.y:
            lines.append("%s: %d of %d health, hits for %d a day" % [str(Crisis.alien_def(state, str(a["type"])).get("name", a["type"])), int(a["hp"]), int(a["max_hp"]), int(a["attack"])])
    if lines.is_empty():
        return ""
    return "\n".join(lines)


func _draw() -> void:
    if state == null:
        return
    _layout()
    var cells: Vector2i = map_size_tiles()
    var font: Font = get_theme_default_font()
    var map_rect := Rect2(origin, Vector2(cells.x * tile, cells.y * tile))
    var vis: Rect2i = visible_range()

    _ensure_land()
    draw_texture_rect(land_tex, map_rect, false)
    _draw_ground(vis)
    _draw_margin(vis)
    _draw_soot(map_rect)
    # No grid in play, for a clearer map; a faint one only while placing a building or a survey, to aim by.
    if tool_id != "" or survey_level > 0:
        for x in range(vis.position.x, vis.end.x + 1):
            draw_line(origin + Vector2(x * tile, 0), origin + Vector2(x * tile, cells.y * tile), Color(Style.PAPER_DEEP, 0.4), 1.0)
        for y in range(vis.position.y, vis.end.y + 1):
            draw_line(origin + Vector2(0, y * tile), origin + Vector2(cells.x * tile, y * tile), Color(Style.PAPER_DEEP, 0.4), 1.0)

    # Surveyed ground is tinted only while a survey tool is chosen.
    if survey_level > 0:
        _draw_surveyed(vis)

    # Legal tiles for the chosen building.
    if tool_id != "":
        var strong: bool = state.data["buildings"][tool_id]["kind"] == "extractor"
        for y in range(vis.position.y, vis.end.y):
            for x in range(vis.position.x, vis.end.x):
                if state.check_placement(tool_id, x, y) == "":
                    var tr: Rect2 = _tile_rect(x, y).grow(-1)
                    draw_rect(tr, Color(Style.GOOD, 0.38 if strong else 0.12))
                    if strong:
                        draw_rect(tr, Color(Style.GOOD, 0.9), false, 2.0)

    var screen := Rect2(Vector2.ZERO, size).grow(float(tile))
    for id in state.revealed_deposit_ids():
        var d: Dictionary = state.data["map"]["deposits"][id]
        if screen.has_point(_tile_rect(int(d["x"]), int(d["y"])).get_center()):
            _draw_deposit(id, d)
    _draw_ruins(vis)
    _draw_cover()
    _draw_gates(vis, font)
    var joined: Dictionary = Rails.connected_map(state)
    var track_at: Dictionary = {}
    var walls: Dictionary = Crisis.wall_tiles(state)
    for b in state.buildings:
        if Rails.is_track(state, b):
            track_at[state.tile_key(int(b["x"]), int(b["y"]))] = b
    var bodies: Array = []
    var shown: Array = []
    for b in state.buildings:
        if screen.has_point(_tile_rect(int(b["x"]), int(b["y"])).get_center()):
            shown.append(b)
            if Rails.is_track(state, b):
                _draw_track(b, track_at, joined)
            elif walls.has(state.tile_key(int(b["x"]), int(b["y"]))):
                _draw_wall(b, walls)
            else:
                bodies.append(b)
    # Buildings are drawn from the back of the picture to the front, so a taller building overlaps the one behind it;
    # their marks (status dot, level, crew, damage) come afterwards, so nothing hides them.
    bodies.sort_custom(func(a, c): return int(a["y"]) < int(c["y"]) or (int(a["y"]) == int(c["y"]) and int(a["x"]) < int(c["x"])))
    for b in bodies:
        _draw_building(b, font)
    for b in bodies:
        _draw_marks(b)
    for b in shown:
        _draw_focus(b)
    for a in state.aliens:
        if screen.has_point(_tile_rect(int(a["x"]), int(a["y"])).get_center()):
            _draw_alien(a)

    # How much is left in each deposit that has been used: a ring that shrinks.
    for id in state.revealed_deposit_ids():
        var d2: Dictionary = state.data["map"]["deposits"][id]
        var frac: float = float(state.deposits[id]["remaining"]) / float(d2["amount"])
        if frac < 0.999 and frac > 0.0:
            var c: Vector2 = _tile_rect(int(d2["x"]), int(d2["y"])).get_center()
            if screen.has_point(c):
                draw_arc(c, tile * 0.47, -PI / 2.0, -PI / 2.0 + TAU * frac, 28, Style.INK_SOFT, 2.5, true)

    draw_rect(map_rect, Style.INK, false, 2.0)

    if selected.x >= 0:
        draw_rect(_tile_rect(selected.x, selected.y), Style.SELECT, false, 3.0)
    # The hover, the margins and the minimap are drawn by the layers above (see map_layer.gd); they follow the map.
    hover_layer.queue_redraw()
    top_layer.queue_redraw()


## The coordinate margins (on top, so a scrolled map never shows through them) and the minimap. Drawn on `ci`, the top layer.
func _draw_top_layer(ci: CanvasItem) -> void:
    var font: Font = get_theme_default_font()
    var vis: Rect2i = visible_range()

    # The margins with the coordinates sit on top, so a scrolled map never shows through them.
    ci.draw_rect(Rect2(0, 0, size.x, LABEL), Style.PAPER_LIGHT)
    ci.draw_rect(Rect2(0, 0, LABEL, size.y), Style.PAPER_LIGHT)
    var step: int = 1 if tile >= 20 else 2
    for x in range(vis.position.x, vis.end.x):
        if x % step == 0:
            ci.draw_string(font, Vector2(origin.x + x * tile, LABEL - 4), str(x), HORIZONTAL_ALIGNMENT_CENTER, tile, 10, Style.INK_SOFT)
    for y in range(vis.position.y, vis.end.y):
        if y % step == 0:
            ci.draw_string(font, Vector2(0, origin.y + y * tile + tile * 0.66), str(y), HORIZONTAL_ALIGNMENT_RIGHT, LABEL - 3, 10, Style.INK_SOFT)

    _draw_minimap(ci)


## A small overview of the whole map, shown when the map does not fit on screen. Click or drag on it to move.
func _draw_minimap(ci: CanvasItem) -> void:
    var r: Rect2 = minimap_rect()
    if r.size == Vector2.ZERO:
        return
    var cells: Vector2i = map_size_tiles()
    var k: float = r.size.x / float(cells.x)
    ci.draw_rect(r.grow(3), Color(Style.PAPER, 0.94))
    ci.draw_rect(r.grow(3), Style.INK, false, 1.5)
    _ensure_land()
    ci.draw_texture_rect(land_tex, r, false)
    var river_pts := PackedVector2Array()
    for p in land["river"]:
        river_pts.append(r.position + p * k)
    ci.draw_polyline(river_pts, Color("5f8796"), 2.0, true)
    for road in land["roads"]:
        var road_pts := PackedVector2Array()
        for p in road:
            road_pts.append(r.position + p * k)
        ci.draw_polyline(road_pts, Color("8a7350"), 1.0, true)
    for id in state.revealed_deposit_ids():
        var d: Dictionary = state.data["map"]["deposits"][id]
        var col: Color = Color.html(str(state.data["resources"][d["resource"]]["color"]))
        if int(state.deposits[id]["remaining"]) <= 0:
            col.a = 0.3
        ci.draw_rect(Rect2(r.position + Vector2(float(d["x"]), float(d["y"])) * k, Vector2(k, k)).grow(0.5), col)
    for b in state.buildings:
        ci.draw_rect(Rect2(r.position + Vector2(float(b["x"]), float(b["y"])) * k, Vector2(k, k)).grow(1.0), Style.INK)
    for a in state.aliens:
        ci.draw_rect(Rect2(r.position + Vector2(float(a["x"]), float(a["y"])) * k, Vector2(k, k)).grow(1.0), Style.BAD)
    var view_tiles_origin: Vector2 = (Vector2(LABEL, LABEL) - origin) / float(tile)
    var view_tiles: Vector2 = view_size() / float(tile)
    var vr := Rect2(r.position + view_tiles_origin * k, view_tiles * k)
    ci.draw_rect(vr.intersection(r), Style.SELECT, false, 1.5)


## The land is made on first use (a quarter of a second) and kept.
func _ensure_land() -> void:
    if land.is_empty():
        land = Terrain.of(state.data["map"])
        land_tex = Terrain.base_texture(land)


## Soot round the mines and works: a soft dark stain, redrawn only when buildings come or go.
func _draw_soot(map_rect: Rect2) -> void:
    var sig: Array = [state.next_uid, state.buildings.size(), state._load_count]
    if soot_tex == null or sig != _soot_sig:
        _soot_sig = sig
        soot_tex = Terrain.soot_texture(Terrain.soot(state, int(land["w"]), int(land["h"])), int(land["w"]), int(land["h"]))
    draw_texture_rect(soot_tex, map_rect, false)


func _tile_free(x: int, y: int) -> bool:
    return state.deposit_id_at(x, y) == "" and state.building_at(x, y).is_empty()


## The river, the roads and the little things that make a tile a field, a wood, a hill or a meadow.
func _draw_ground(vis: Rect2i) -> void:
    var tl: float = float(tile)
    _draw_river()
    for road in land["roads"]:
        var pts := PackedVector2Array()
        for p in road:
            pts.append(origin + p * tl)
        draw_polyline(pts, Color("8a7350"), maxf(3.0, tl * 0.2) + 2.0, true)
        draw_polyline(pts, Color("b09670"), maxf(3.0, tl * 0.2), true)
    for br in land["bridges"]:
        _draw_bridge(br)
    var detail: bool = tile >= 18
    for y in range(vis.position.y, vis.end.y):
        for x in range(vis.position.x, vis.end.x):
            if not _tile_free(x, y):
                continue
            var r: Rect2 = _tile_rect(x, y)
            var k: int = Terrain.kind_at(land, x, y)
            var h: int = Terrain.hash2(x, y, 4)
            match k:
                Terrain.FIELD:
                    _draw_field(x, y, r, h, detail)
                Terrain.WOOD:
                    _draw_trees(r, h, detail)
                Terrain.HILL:
                    _draw_hill(r, h, detail)
                _:
                    if h % 100 < 30 and detail:
                        var o: Vector2 = r.position + Vector2(float((h >> 8) % 100) / 100.0, float((h >> 16) % 100) / 100.0) * tl * 0.7 + Vector2(tl * 0.15, tl * 0.2)
                        var col := Color("6f8a52", 0.7)
                        draw_line(o, o + Vector2(-tl * 0.07, -tl * 0.16), col, 1.0)
                        draw_line(o, o + Vector2(0, -tl * 0.2), col, 1.0)
                        draw_line(o, o + Vector2(tl * 0.07, -tl * 0.15), col, 1.0)


## What a destroyed building leaves: a scorched patch of ground with charred timbers and a little rubble. It stays until something is built there.
func _draw_ruins(vis: Rect2i) -> void:
    if state.ruins.is_empty():
        return
    var blob: Texture2D = blob_texture()
    for r in state.ruins:
        var x: int = int(r["x"])
        var y: int = int(r["y"])
        if not vis.grow(1).has_point(Vector2i(x, y)):
            continue
        var rect: Rect2 = _tile_rect(x, y)
        var c: Vector2 = rect.get_center() + Vector2(0.0, tile * 0.1)
        draw_texture_rect(blob, Rect2(c - Vector2(tile * 0.66, tile * 0.46), Vector2(tile * 1.32, tile * 0.92)), false, Color(0.05, 0.04, 0.03, 0.66))
        var charred := Color(0.09, 0.07, 0.06, 0.95)
        for i in 5:
            var a: float = Terrain.unit(x, y, 40 + i) * PI
            var off := Vector2(Terrain.unit(x, y, 50 + i) - 0.5, Terrain.unit(x, y, 60 + i) - 0.5) * tile * 0.5
            var half: Vector2 = Vector2(cos(a), sin(a) * 0.5) * tile * (0.12 + 0.12 * Terrain.unit(x, y, 70 + i))
            draw_line(c + off - half, c + off + half, charred, maxf(1.5, tile * 0.05))
        for i in 6:
            var p: Vector2 = c + Vector2(Terrain.unit(x, y, 80 + i) - 0.5, (Terrain.unit(x, y, 90 + i) - 0.5) * 0.6) * tile * 0.8
            draw_rect(Rect2(p, Vector2.ONE * maxf(1.5, tile * 0.04)), Color(0.28, 0.25, 0.21, 0.9))


## The open country round the works: a dusty tint, a fence along the edge of the ground you can build on, and the line of each
## gate carried on out to the edge of the map.
func _draw_margin(vis: Rect2i) -> void:
    var m: int = state.margin()
    if m <= 0:
        return
    var tl: float = float(tile)
    var mw: int = int(state.data["map"]["width"])
    var mh: int = int(state.data["map"]["height"])
    var dust := Color(0.55, 0.43, 0.25, 0.30)
    for y in range(vis.position.y, vis.end.y):
        for x in range(vis.position.x, vis.end.x):
            if not state.in_play(x, y):
                draw_rect(_tile_rect(x, y), dust)
    var fence := Color(Style.INK, 0.55)
    var tl_p: Vector2 = origin + Vector2(m, m) * tl
    var br_p: Vector2 = origin + Vector2(mw - m, mh - m) * tl
    var corners: Array = [tl_p, Vector2(br_p.x, tl_p.y), br_p, Vector2(tl_p.x, br_p.y), tl_p]
    for i in 4:
        var a: Vector2 = corners[i]
        var b: Vector2 = corners[i + 1]
        draw_dashed_line(a, b, fence, maxf(1.5, tl * 0.05), maxf(4.0, tl * 0.18))
    # The line outside each gate, out to the map edge.
    var rail := Color(Style.INK, 0.7)
    for g in Rails.gates(state):
        var gx: int = int(g["x"])
        var gy: int = int(g["y"])
        var c: Vector2 = origin + Vector2(float(gx) + 0.5, float(gy) + 0.5) * tl
        var out_dir := Vector2.ZERO
        if gx == m:
            out_dir = Vector2(-1, 0)
        elif gy == m:
            out_dir = Vector2(0, -1)
        elif gx == mw - 1 - m:
            out_dir = Vector2(1, 0)
        else:
            out_dir = Vector2(0, 1)
        var end: Vector2 = c + out_dir * tl * (float(m) + 0.5)
        var side := Vector2(-out_dir.y, out_dir.x) * tl * 0.12
        draw_line(c + side, end + side, rail, maxf(1.5, tl * 0.05))
        draw_line(c - side, end - side, rail, maxf(1.5, tl * 0.05))
        var n: int = int(float(m) * 2.0) + 1
        for i in n:
            var p: Vector2 = c + out_dir * tl * (0.25 + float(i) * (float(m) + 0.25) / float(n))
            draw_line(p - side * 1.6, p + side * 1.6, rail, maxf(1.5, tl * 0.045))


## A timber bridge: shadow on the water, planked deck with rails, and stone footings on the banks.
func _draw_bridge(line: PackedVector2Array) -> void:
    if line.size() < 2:
        return
    var tl: float = float(tile)
    var pts := PackedVector2Array()
    for p in line:
        pts.append(origin + p * tl)
    var half: float = tl * 0.2
    var under := PackedVector2Array()
    for p in pts:
        under.append(p + Vector2(2.0, 4.0))
    draw_polyline(under, Color(0.12, 0.2, 0.26, 0.4), half * 2.0 + 3.0, true)
    draw_polyline(pts, Color(Style.INK, 0.95), half * 2.0 + 4.0, true)
    draw_polyline(pts, Color("b99d6a"), half * 2.0, true)
    # planks across, and the rails along both sides
    var left := PackedVector2Array()
    var right := PackedVector2Array()
    var carry: float = 0.0
    for i in pts.size():
        var a: Vector2 = pts[maxi(i - 1, 0)]
        var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
        var dir: Vector2 = (b - a).normalized()
        var nrm := Vector2(-dir.y, dir.x)
        left.append(pts[i] + nrm * half)
        right.append(pts[i] - nrm * half)
        if i > 0:
            carry += pts[i].distance_to(pts[i - 1])
            if carry >= maxf(4.0, tl * 0.14):
                carry = 0.0
                draw_line(pts[i] + nrm * half, pts[i] - nrm * half, Color("8a7350"), 1.0)
    draw_polyline(left, Color("4a3a28"), maxf(1.5, tl * 0.06), true)
    draw_polyline(right, Color("4a3a28"), maxf(1.5, tl * 0.06), true)
    # stone footings at both ends
    for end in [0, pts.size() - 1]:
        var e: Vector2 = pts[end]
        var inner: Vector2 = pts[1] if end == 0 else pts[pts.size() - 2]
        var d: Vector2 = (e - inner).normalized()
        var n2 := Vector2(-d.y, d.x)
        var c: Vector2 = e - d * tl * 0.04
        var poly := PackedVector2Array([c + n2 * half * 1.25, c + n2 * half * 1.25 + d * tl * 0.1, c - n2 * half * 1.25 + d * tl * 0.1, c - n2 * half * 1.25])
        draw_colored_polygon(poly, Color("9a948a"))
        draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), Color(Style.INK, 0.8), 1.2)


func _draw_river() -> void:
    var line: PackedVector2Array = land["river"]
    if line.size() < 2:
        return
    var pts := PackedVector2Array()
    for p in line:
        pts.append(origin + p * float(tile))
    draw_polyline(pts, Color("5f8796"), tile * 0.78 + 3.0, true)
    draw_polyline(pts, Color("86adbb"), tile * 0.78, true)
    # a lighter thread of current down the middle
    draw_polyline(pts, Color("b5d0d8", 0.6), maxf(1.5, tile * 0.1), true)


func _draw_field(x: int, y: int, r: Rect2, h: int, detail: bool) -> void:
    var parcel: int = Terrain.hash2(x / 4, y / 3, 6)
    var horizontal: bool = parcel % 2 == 0
    var col := Color("a58f4f", 0.55)
    if detail:
        for i in 4:
            var f: float = (float(i) + 0.5) / 4.0
            if horizontal:
                draw_line(r.position + Vector2(2, r.size.y * f), r.position + Vector2(r.size.x - 2, r.size.y * f), col, 1.0)
            else:
                draw_line(r.position + Vector2(r.size.x * f, 2), r.position + Vector2(r.size.x * f, r.size.y - 2), col, 1.0)
    # hedges along the edge of a field
    var hedge := Color("6b8553", 0.4)
    var w: float = maxf(1.0, tile * 0.035)
    if Terrain.kind_at(land, x - 1, y) != Terrain.FIELD and x > 0:
        draw_line(r.position, r.position + Vector2(0, r.size.y), hedge, w)
    if Terrain.kind_at(land, x + 1, y) != Terrain.FIELD and x < int(land["w"]) - 1:
        draw_line(r.position + Vector2(r.size.x, 0), r.end, hedge, w)
    if Terrain.kind_at(land, x, y - 1) != Terrain.FIELD and y > 0:
        draw_line(r.position, r.position + Vector2(r.size.x, 0), hedge, w)
    if Terrain.kind_at(land, x, y + 1) != Terrain.FIELD and y < int(land["h"]) - 1:
        draw_line(r.position + Vector2(0, r.size.y), r.end, hedge, w)


func _draw_trees(r: Rect2, h: int, detail: bool) -> void:
    var n: int = 1 + h % 3
    for i in n:
        var hh: int = Terrain.hash2(h, i, 8)
        var c: Vector2 = r.position + Vector2(0.2 + 0.6 * float(hh % 100) / 100.0, 0.25 + 0.55 * float((hh >> 8) % 100) / 100.0) * float(tile)
        var rad: float = tile * (0.15 + 0.09 * float((hh >> 16) % 100) / 100.0)
        draw_circle(c + Vector2(rad * 0.2, rad * 0.25), rad, Color(Style.INK, 0.18))
        draw_circle(c, rad, Color("4f7048"))
        if detail:
            draw_circle(c + Vector2(-rad * 0.3, -rad * 0.3), rad * 0.5, Color("6f9259"))
            draw_arc(c, rad, 0.0, TAU, 14, Color(Style.INK, 0.5), 1.0, true)


func _draw_hill(r: Rect2, h: int, detail: bool) -> void:
    if not detail:
        return
    if h % 5 == 0:
        return   # not every hill tile is marked: the contours come in patches
    var c: Vector2 = r.get_center() + Vector2(float(h % 9) - 4.0, float((h >> 4) % 9) - 4.0) * tile * 0.05
    var col := Color("8d7b58", 0.6)
    var big: float = tile * (0.24 + 0.16 * float((h >> 9) % 10) / 10.0)
    var a0: float = PI * (1.05 + 0.1 * float((h >> 13) % 4) / 4.0)
    draw_arc(c + Vector2(0, tile * 0.12), big, a0, a0 + PI * 0.8, 12, col, 1.2, true)
    if h % 2 == 0:
        draw_arc(c + Vector2(0, tile * 0.12), big * 0.55, a0 + 0.1, a0 + PI * 0.7, 10, col, 1.2, true)
    if h % 3 == 0:
        draw_circle(c + Vector2(tile * 0.22, tile * 0.22), tile * 0.05, Color("8d7b58", 0.8))


## Ground that has been surveyed is tinted blue: a little for a shallow survey, more for a deep one.
func _draw_surveyed(vis: Rect2i) -> void:
    if state.survey_tiles.is_empty():
        return
    for y in range(vis.position.y, vis.end.y):
        for x in range(vis.position.x, vis.end.x):
            var lv: int = int(state.survey_tiles.get(state.tile_key(x, y), 0))
            if lv > 0:
                draw_rect(_tile_rect(x, y), Color(Style.SELECT, 0.07 if lv == 1 else 0.14))


func _draw_deposit(id: String, d: Dictionary) -> void:
    # A mine standing on the deposit hides it: the mine picture and the remaining-ore ring say it all.
    if not state.building_at(int(d["x"]), int(d["y"])).is_empty():
        return
    var r: Rect2 = _tile_rect(int(d["x"]), int(d["y"]))
    var depleted: bool = int(state.deposits[id]["remaining"]) <= 0
    var tex: Texture2D = ArtLibrary.deposit(str(d["resource"]))
    if tex != null:
        # Richer deposits are drawn bigger.
        var k: float = lerpf(0.88, 1.0, clampf((float(d["richness"]) - 0.6) / 0.9, 0.0, 1.0))
        var side: float = tile * k
        var box := Rect2(r.get_center() - Vector2(side, side) / 2.0, Vector2(side, side))
        draw_texture_rect(tex, box, false, Color(1, 1, 1, 0.3) if depleted else Color.WHITE)
    else:
        var col: Color = Color.html(str(state.data["resources"][d["resource"]]["color"]))
        if depleted:
            col.a = 0.25
        var c: Vector2 = r.get_center()
        draw_circle(c, tile * (0.16 + 0.11 * float(d["richness"])), col)
        draw_arc(c, tile * (0.16 + 0.11 * float(d["richness"])), 0.0, TAU, 24, Style.INK, 1.5, true)
    # Deep deposits carry a small tag with the survey level that found them.
    if int(d.get("depth", 0)) > 0 and tile >= 18:
        var font: Font = get_theme_default_font()
        var tag := Rect2(r.position + Vector2(r.size.x * 0.52, r.size.y * 0.68), Vector2(r.size.x * 0.46, r.size.y * 0.3))
        draw_rect(tag, Style.INK)
        draw_string(font, tag.position + Vector2(0, tag.size.y * 0.78), "D%d" % int(d["depth"]), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, maxi(8, int(tile * 0.24)), Style.PAPER_LIGHT)


## A railhead: a gate in the map edge. Green when a line through it is open.
func _draw_gates(vis: Rect2i, font: Font) -> void:
    var status: Dictionary = {}
    for st in Rails.all_status(state):
        status[str(st["gate"]["id"])] = st
    for g in Rails.gates(state):
        var gx: int = int(g["x"])
        var gy: int = int(g["y"])
        if not vis.has_point(Vector2i(gx, gy)):
            continue
        var r: Rect2 = _tile_rect(gx, gy).grow(-2)
        var open: bool = bool(status[str(g["id"])]["open"])
        draw_rect(r, Style.PAPER_DARK)
        draw_rect(r, Style.GOOD if open else Style.INK_SOFT, false, 3.0)
        # Two rails and a bar across: the barrier of the gate.
        var c: Vector2 = r.get_center()
        draw_line(c + Vector2(-r.size.x * 0.3, -r.size.y * 0.15), c + Vector2(r.size.x * 0.3, -r.size.y * 0.15), Style.INK, 2.0)
        draw_line(c + Vector2(-r.size.x * 0.3, r.size.y * 0.15), c + Vector2(r.size.x * 0.3, r.size.y * 0.15), Style.INK, 2.0)
        for i in range(-2, 3):
            var sx: float = c.x + i * r.size.x * 0.13
            draw_line(Vector2(sx, c.y - r.size.y * 0.3), Vector2(sx, c.y + r.size.y * 0.3), Style.INK_SOFT, 1.5)
        if tile >= 20:
            draw_string(font, Vector2(r.position.x, r.position.y + r.size.y + 11), "+%d" % int(g["bonus"]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 10, Style.GOOD if open else Style.INK_SOFT)


## One tile of track, drawn to meet its neighbours so a line reads as a line. Cut off or damaged track is greyed.
func _draw_track(b: Dictionary, track_at: Dictionary, joined: Dictionary) -> void:
    var x: int = int(b["x"])
    var y: int = int(b["y"])
    var r: Rect2 = _tile_rect(x, y)
    var key: String = state.tile_key(x, y)
    var damaged: bool = Crisis.is_damaged(state, b)
    var live: bool = joined.has(key)
    var col: Color = Style.INK if live else (Style.BAD if damaged else Style.INK_SOFT)
    var bed: Color = Color(Style.PAPER_DARK, 0.9)
    var c: Vector2 = r.get_center()
    var dirs: Array = []
    for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
        var nk: String = state.tile_key(x + d.x, y + d.y)
        if track_at.has(nk) or not Rails.gate_at(state, x + d.x, y + d.y).is_empty():
            dirs.append(d)
    if dirs.is_empty():
        dirs.append(Vector2i(1, 0))
    var half: float = tile * 0.5
    var gap: float = tile * 0.16
    draw_circle(c, tile * 0.3, bed)
    for d in dirs:
        var dv := Vector2(d.x, d.y)
        var perp := Vector2(-dv.y, dv.x)
        draw_line(c, c + dv * half, bed, tile * 0.5)
        # Sleepers across the track, two rails along it.
        for i in range(1, 4):
            var p: Vector2 = c + dv * (half * i / 3.0 - half * 0.15)
            draw_line(p - perp * tile * 0.3, p + perp * tile * 0.3, Style.INK_SOFT, maxf(1.5, tile * 0.07))
        draw_line(c + perp * gap, c + perp * gap + dv * half, col, maxf(1.5, tile * 0.07))
        draw_line(c - perp * gap, c - perp * gap + dv * half, col, maxf(1.5, tile * 0.07))
    draw_circle(c, tile * 0.2, bed)
    draw_arc(c, tile * 0.2, 0.0, TAU, 16, col, maxf(1.5, tile * 0.06))
    if damaged:
        var frac: float = clampf(float(b["health"]) / float(Crisis.max_health(state, b)), 0.0, 1.0)
        _health_bar(Rect2(r.position + Vector2(2, r.size.y - 7), Vector2(r.size.x - 4, 5)), frac)


## Highlight by type (placing a building: the ones of that kind stand out, the rest are dimmed)
## and the Problems view (buildings with something wrong ringed in red, the rest dimmed).
func _draw_focus(b: Dictionary) -> void:
    var r: Rect2 = _tile_rect(int(b["x"]), int(b["y"]))
    if show_problems:
        var why: String = Production.problem(state, b)
        if why == "":
            draw_rect(r, Color(Style.PAPER_LIGHT, 0.7))
        else:
            draw_arc(r.get_center(), tile * 0.62, 0.0, TAU, 28, Style.BAD, maxf(2.5, tile * 0.09), true)
        return
    if tool_id != "" and not ["track", "wall"].has(str(state.data["buildings"][tool_id]["kind"])):
        if str(b["type"]) == tool_id:
            draw_rect(r.grow(-1), Style.SELECT, false, maxf(2.0, tile * 0.08))
        else:
            draw_rect(r, Color(Style.PAPER_LIGHT, 0.6))


## A stretch of wall: a thick stone band reaching out to each wall next to it (diagonals too), so a line reads as one wall.
func _draw_wall(b: Dictionary, walls: Dictionary) -> void:
    var x: int = int(b["x"])
    var y: int = int(b["y"])
    var r: Rect2 = _tile_rect(x, y)
    var c: Vector2 = r.get_center()
    var stone := Color("8a8174")
    var edge: Color = Style.INK
    var thick: float = tile * 0.42
    var arms: Array = []
    for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
        if walls.has(state.tile_key(x + d.x, y + d.y)):
            arms.append(Vector2(d.x, d.y))
    for dv in arms:
        draw_line(c, c + dv * tile * 0.5, edge, thick + 3.0)
    for dv in arms:
        draw_line(c, c + dv * tile * 0.5, stone, thick)
    var sq := Rect2(c - Vector2(thick, thick) * 0.62, Vector2(thick, thick) * 1.24)
    draw_rect(sq, stone)
    draw_rect(sq, edge, false, 1.5)
    # Mortar lines.
    draw_line(sq.position + Vector2(0, sq.size.y * 0.5), sq.position + Vector2(sq.size.x, sq.size.y * 0.5), Color(edge, 0.5), 1.0)
    draw_line(sq.position + Vector2(sq.size.x * 0.5, 0), sq.position + Vector2(sq.size.x * 0.5, sq.size.y * 0.5), Color(edge, 0.5), 1.0)
    if Crisis.is_damaged(state, b):
        var frac: float = clampf(float(b["health"]) / float(Crisis.max_health(state, b)), 0.0, 1.0)
        _health_bar(Rect2(r.position + Vector2(2, r.size.y - 7), Vector2(r.size.x - 4, 5)), frac)


## The picture of a building: a soft shadow and trampled earth at its foot, then the building itself, a little larger than
## its tile (it stands on the tile's ground line and rises above it). The tile it occupies does not change.
func _draw_building(b: Dictionary, font: Font) -> void:
    var def: Dictionary = state.data["buildings"][b["type"]]
    var r: Rect2 = _tile_rect(int(b["x"]), int(b["y"])).grow(-1)
    var tex: Texture2D = ArtLibrary.building(str(b["type"]))
    if tex != null:
        var sc: float = float(BODY_SCALE.get(str(def["kind"]), BODY_SCALE["default"]))
        var inner: Rect2 = r.grow(-1)
        var ground_y: float = inner.position.y + inner.size.y * GROUND_LINE
        var w: float = inner.size.x * sc
        var h: float = inner.size.y * sc
        var body := Rect2(Vector2(inner.get_center().x - w * 0.5, ground_y - h * GROUND_LINE), Vector2(w, h))
        _draw_footing(b, Vector2(inner.get_center().x, ground_y), w, def)
        draw_texture_rect(tex, body, false)
    else:
        draw_rect(r.grow(-2), Style.SOOT if def["kind"] == "extractor" else Style.FACTORY)
        draw_rect(r.grow(-2), Style.INK, false, 2.0)
        draw_string(font, Vector2(r.position.x, r.position.y + r.size.y * 0.7), str(def.get("symbol", "?")), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, maxi(10, int(tile * 0.36)), Style.PAPER)


## A foundation for the building (a stone slab with a front edge, so it sits on the ground and does not float like an icon)
## and a shadow cast to the lower right. Mines stand on their deposit and only get a faint shadow.
func _draw_footing(b: Dictionary, at: Vector2, w: float, def: Dictionary) -> void:
    var mine: bool = str(def["kind"]) == "extractor"
    var blob: Texture2D = blob_texture()
    if not mine:
        var half: float = tile * FOUNDATION_WIDTH * 0.5
        var depth: float = tile * 0.2
        var edge: float = maxf(2.0, tile * 0.07)
        var top := Rect2(at + Vector2(-half, -depth * 0.8), Vector2(half * 2.0, depth))
        draw_rect(Rect2(top.position + Vector2(0, depth), Vector2(top.size.x, edge)), FOUNDATION_FRONT)
        draw_rect(top, FOUNDATION_TOP)
        draw_rect(Rect2(top.position, Vector2(top.size.x, depth + edge)), Color(Style.INK, 0.5), false, 1.0)
    draw_texture_rect(blob, Rect2(at + Vector2(-w * 0.4 + w * 0.09, -w * 0.045), Vector2(w * 0.8, w * 0.13)), false, Color(0.08, 0.06, 0.04, 0.2 if mine else 0.36))


static var _blob_tex: GradientTexture2D

## A round patch, solid in the middle with a soft edge (colour and strength are set when it is drawn).
static func blob_texture() -> GradientTexture2D:
    if _blob_tex == null:
        var g := Gradient.new()
        g.offsets = PackedFloat32Array([0.0, 0.55, 0.8, 1.0])
        g.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.0)])
        var t := GradientTexture2D.new()
        t.gradient = g
        t.fill = GradientTexture2D.FILL_RADIAL
        t.fill_from = Vector2(0.5, 0.5)
        t.fill_to = Vector2(1.0, 0.5)
        t.width = 64
        t.height = 64
        _blob_tex = t
    return _blob_tex


## The little marks on a building: status dot, upgrade level, missing crew, damage.
func _draw_marks(b: Dictionary) -> void:
    var r: Rect2 = _tile_rect(int(b["x"]), int(b["y"])).grow(-1)
    var dot: Vector2 = r.position + Vector2(r.size.x - 3, 3)
    draw_circle(dot, 5.0, Style.INK)
    draw_circle(dot, 3.5, _status_color(str(b["status"])))
    # Short of workers: a little figure in the top left corner.
    # Upgrade level: one thin bar per level above the first, stacked in the bottom left corner (above any damage bar), clear of the deposit ring on the right.
    var lvl: int = state.level_of(b)
    for i in range(1, lvl):
        var bw: float = maxf(6.0, tile * 0.28)
        var pr := Rect2(r.position + Vector2(2.0, r.size.y - 10.0 - 4.0 * float(i - 1)), Vector2(bw, 3))
        draw_rect(pr, Style.GOOD)
        draw_rect(pr, Style.INK, false, 1.0)
    var crew: int = int(state.def_of(b).get("crew", 0))
    if crew > 0 and int(b.get("crew_yours", 0)) + int(b.get("crew_hired", crew)) < crew and not bool(b.get("stopped", false)):
        var f: Vector2 = r.position + Vector2(5, 4)
        draw_rect(Rect2(f - Vector2(4, 2), Vector2(8, 13)), Style.WARN)
        draw_rect(Rect2(f - Vector2(4, 2), Vector2(8, 13)), Style.INK, false, 1.0)
        draw_circle(f + Vector2(0, 1.5), 1.8, Style.INK)
        draw_line(f + Vector2(0, 3.5), f + Vector2(0, 7.5), Style.INK, 1.5)
        draw_line(f + Vector2(-2, 10), f + Vector2(0, 7.5), Style.INK, 1.2)
        draw_line(f + Vector2(2, 10), f + Vector2(0, 7.5), Style.INK, 1.2)
    # The damage bar only appears once the building has been hit.
    if Crisis.is_damaged(state, b):
        var frac: float = clampf(float(b["health"]) / float(Crisis.max_health(state, b)), 0.0, 1.0)
        _health_bar(Rect2(r.position + Vector2(2, r.size.y - 7), Vector2(r.size.x - 4, 5)), frac)


func _health_bar(br: Rect2, frac: float) -> void:
    draw_rect(br.grow(1), Style.INK)
    draw_rect(br, Style.PAPER_DEEP)
    var col: Color = Style.GOOD if frac > 0.66 else (Style.WARN if frac > 0.33 else Style.BAD)
    draw_rect(Rect2(br.position, Vector2(br.size.x * frac, br.size.y)), col)


func _draw_alien(a: Dictionary) -> void:
    var r: Rect2 = _tile_rect(int(a["x"]), int(a["y"]))
    var tex: Texture2D = ArtLibrary.alien(str(a["type"]))
    if tex != null:
        draw_texture_rect(tex, r.grow(-1), false)
    else:
        draw_circle(r.get_center(), tile * 0.35, Style.BAD)
    _health_bar(Rect2(r.position + Vector2(2, 1), Vector2(r.size.x - 4, 4)), clampf(float(a["hp"]) / float(a["max_hp"]), 0.0, 1.0))


## Tiles reached by a set of squares [x, y, range]: each tile counts once, however many squares cover it.
func covered_tiles(squares: Array) -> Dictionary:
    var cells: Vector2i = map_size_tiles()
    var out := {}
    for q in squares:
        for y in range(maxi(0, int(q[1]) - int(q[2])), mini(cells.y - 1, int(q[1]) + int(q[2])) + 1):
            for x in range(maxi(0, int(q[0]) - int(q[2])), mini(cells.x - 1, int(q[0]) + int(q[2])) + 1):
                out[Vector2i(x, y)] = true
    return out


## Fills covered tiles once each (runs along a row are merged into one rectangle).
func _fill_tiles(tiles: Dictionary, fill: Color) -> void:
    for t in tiles:
        if tiles.has(Vector2i(t.x - 1, t.y)):
            continue
        var n: int = 1
        while tiles.has(Vector2i(t.x + n, t.y)):
            n += 1
        var tl: Rect2 = _tile_rect(t.x, t.y)
        draw_rect(Rect2(tl.position, Vector2(n * tile, tile)), fill)


## Reach of the defenses: every one when "Cover" is on, the selected one, and the one being placed.
## Overlapping reaches are not added up: a covered tile has one shade, whatever the number of defenses on it.
func _draw_cover() -> void:
    var defs: Dictionary = state.data["buildings"]
    var sel: Dictionary = state.building_at(selected.x, selected.y) if selected.x >= 0 else {}
    var lights: Array = []
    var guns: Array = []
    var shown: Array = []
    for b in state.buildings:
        var def: Dictionary = defs[b["type"]]
        var kind: String = str(def["kind"])
        if kind != "defense" and kind != "light":
            continue
        if show_cover or (not sel.is_empty() and int(sel["uid"]) == int(b["uid"])):
            var q := [int(b["x"]), int(b["y"]), int(def["range"])]
            shown.append([q, kind])
            (lights if kind == "light" else guns).append(q)
    _fill_tiles(covered_tiles(lights), Color(Style.WARN, 0.06))
    _fill_tiles(covered_tiles(guns), Color(Style.SELECT, 0.08))
    for e in shown:
        var q: Array = e[0]
        var warm: bool = e[1] == "light"
        _range_box(q[0], q[1], q[2], Color(0, 0, 0, 0), Color(Style.WARN, 0.6) if warm else Color(Style.SELECT, 0.6))


func _range_box(x: int, y: int, rr: int, fill: Color, line: Color, ci: CanvasItem = null) -> void:
    if ci == null:
        ci = self
    var cells: Vector2i = map_size_tiles()
    var x0: int = maxi(0, x - rr)
    var y0: int = maxi(0, y - rr)
    var x1: int = mini(cells.x - 1, x + rr)
    var y1: int = mini(cells.y - 1, y + rr)
    var tl: Rect2 = _tile_rect(x0, y0)
    var box := Rect2(tl.position, Vector2((x1 - x0 + 1) * tile, (y1 - y0 + 1) * tile))
    if fill.a > 0.0:
        ci.draw_rect(box, fill)
    ci.draw_rect(box, line, false, 2.0)


## The hover, on its own layer `ci`: the tile outline, the ghost of the building to place with its reach, or the area of a survey.
func _draw_hover_layer(ci: CanvasItem) -> void:
    if hover.x < 0:
        return
    var defs: Dictionary = state.data["buildings"]
    if tool_id != "" and survey_level <= 0 and (str(defs[tool_id]["kind"]) == "defense" or str(defs[tool_id]["kind"]) == "light"):
        _range_box(hover.x, hover.y, int(defs[tool_id]["range"]), Color(Style.GOOD, 0.12), Style.GOOD, ci)
    _draw_hover(ci, get_theme_default_font())


func _draw_hover(ci: CanvasItem, font: Font) -> void:
    var hr: Rect2 = _tile_rect(hover.x, hover.y)
    if survey_level > 0:
        var a: Rect2i = Survey.area(state, hover.x, hover.y)
        var top_left: Rect2 = _tile_rect(a.position.x, a.position.y)
        var area_rect := Rect2(top_left.position, Vector2(a.size.x * tile, a.size.y * tile))
        var useful: bool = Survey.check(state, hover.x, hover.y, survey_level) == ""
        var tint: Color = Style.SELECT if useful else Style.BAD
        ci.draw_rect(area_rect, Color(tint, 0.14))
        ci.draw_rect(area_rect, tint, false, 3.0)
        ci.draw_rect(hr, tint, false, 2.0)
        return
    if tool_id == "":
        ci.draw_rect(hr, Style.INK_SOFT, false, 1.5)
        return
    var ok: bool = state.check_placement(tool_id, hover.x, hover.y) == ""
    var tint: Color = Style.GOOD if ok else Style.BAD
    ci.draw_rect(hr, Color(tint, 0.22))
    var tex: Texture2D = ArtLibrary.building(tool_id)
    if tex != null:
        ci.draw_texture_rect(tex, hr.grow(-2), false, Color(1, 1, 1, 0.78))
    else:
        ci.draw_string(font, Vector2(hr.position.x, hr.position.y + hr.size.y * 0.66), str(state.data["buildings"][tool_id].get("symbol", "?")), HORIZONTAL_ALIGNMENT_CENTER, hr.size.x, maxi(11, int(tile * 0.4)), Style.INK)
    ci.draw_rect(hr, tint, false, 3.0)


static func _status_color(status: String) -> Color:
    match status:
        "running":
            return Style.GOOD
        "paused_missing_input", "paused_storage_full":
            return Style.WARN
        "stopped":
            return Style.SELECT
        "depleted":
            return Style.INK_SOFT
        "damaged":
            return Style.BAD
        "firing":
            return Style.GOOD
        "no_ammo", "no_supplies", "unsafe", "no_crew":
            return Style.WARN
        "lit", "housing":
            return Style.GOOD
    return Style.PAPER_DEEP
