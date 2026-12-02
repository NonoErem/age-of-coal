extends Control
## Lights in the night: drawn above the night layer, so your works stay visible while the land around them goes dark.
## Running buildings glow warm with lit windows; idle, damaged or unmanned ones stay dark, which says something too.
## Lit searchlights throw a pale circle over the ground they cover. Never takes the mouse.

const Crisis = preload("res://sim/crisis.gd")
const ArtLibrary = preload("res://game/art_library.gd")

const LIT := ["running", "firing", "ready", "lit", "housing", "built"]

var state
var map_view
const HALO := 0.16            # strength of each of the three discs of a lit building's halo (they stack to about 0.4 in the middle; was 0.42 each)
const FURNACE_GLOW := 0.11    # strength of each disc of the furnace glow
const DISC_STEPS := [1.0, 0.72, 0.48]
const CREATURE_GLOW := 0.075  # strength of each disc of the cold glow under a creature
const SWEEP_SPEED := 0.45     # radians a second: a searchlight's beam goes round in about 14 seconds
const SWEEP_HALF_ANGLE := 0.3 # the beam is about 34 degrees wide
var sweep: bool = true         # the beams sweep (a setting); the lit ground is there either way
var _animate: bool = false     # true while furnaces glow on screen: the glow flickers, so the layer redraws a few times a second
var _since: float = 0.0


func setup(p_state, p_map_view) -> void:
    state = p_state
    map_view = p_map_view
    set_anchors_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    var mat := CanvasItemMaterial.new()
    mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
    material = mat
    map_view.draw.connect(queue_redraw)


func refresh() -> void:
    queue_redraw()


func _process(delta: float) -> void:
    if not _animate or not is_visible_in_tree():
        return
    _since += delta
    if _since >= 0.12:
        _since = 0.0
        queue_redraw()


## Is this building showing its lights tonight?
static func is_lit(state_ref, b: Dictionary) -> bool:
    if bool(b.get("stopped", false)) or not LIT.has(str(b.get("status", ""))):
        return false
    var kind: String = str(state_ref.data["buildings"][b["type"]]["kind"])
    if Crisis.is_damaged(state_ref, b) and not Crisis.holds_post(kind):
        return false
    var crew: int = int(state_ref.data["buildings"][b["type"]].get("crew", 0))
    if crew > 0 and int(b.get("crew_yours", 0)) + int(b.get("crew_hired", crew)) <= 0:
        return false
    return true


func _draw() -> void:
    if state == null or map_view == null or not map_view.is_visible_in_tree():
        return
    var dark: float = Crisis.darkness(state)
    _animate = false
    if dark <= 0.0:
        return
    var to_me: Transform2D = get_global_transform().affine_inverse() * map_view.get_global_transform()
    var view := Rect2(Vector2.ZERO, map_view.size)
    var mini: Rect2 = map_view.minimap_rect()
    var tile: float = float(map_view.tile)
    var beams: Array = []
    for b in state.buildings:
        if not is_lit(state, b):
            continue
        var r: Rect2 = map_view._tile_rect(int(b["x"]), int(b["y"]))
        var def: Dictionary = state.data["buildings"][b["type"]]
        # A searchlight lights the ground round it even when it is off screen (zoomed in): its beam is drawn if it reaches the view.
        if str(def["kind"]) == "light" and str(b["status"]) == "lit":
            beams.append([int(b["x"]), int(b["y"]), int(def["range"])])
        if not view.encloses(r) or mini.intersects(r):
            continue
        var c: Vector2 = to_me * r.get_center()
        # Furnaces and ovens glow orange through the night, flickering.
        if str(def.get("sound", "")) == "furnace" and str(b["status"]) == "running":
            _animate = true
            var flick: float = 0.85 + 0.15 * sin(float(Time.get_ticks_msec()) * 0.011 + float(int(b["uid"]) * 7)) * sin(float(Time.get_ticks_msec()) * 0.0037 + float(b["uid"]))
            _discs(c + Vector2(0, -tile * 0.1), tile * 1.05, Color(0.55, 0.22, 0.04, FURNACE_GLOW * dark * flick))
        # A soft warm halo round the building, then its windows.
        _discs(c, tile * 0.62, Color(0.42, 0.28, 0.10, HALO * dark))
        var w: float = maxf(2.0, tile * 0.08)
        for off in [Vector2(-0.18, 0.12), Vector2(0.14, 0.12), Vector2(-0.02, -0.06)]:
            draw_rect(Rect2(c + off * tile - Vector2(w, w) * 0.5, Vector2(w, w)), Color(1.0, 0.78, 0.35, 0.85 * dark))

    var lit: Dictionary = _draw_beams(beams, to_me, view, dark)
    _draw_creatures(lit, to_me, view, dark)
    if sweep and not beams.is_empty():
        _animate = true
        _draw_sweeps(beams, to_me, view, dark)


## Warm light as stacked discs: the edge stays visible, and the centre is brighter than the rim.
func _discs(at: Vector2, radius: float, color: Color) -> void:
    for k in DISC_STEPS:
        draw_circle(at, radius * k, color)


## The ground the searchlights cover gets one pale shade, however many beams overlap on it. Returns the tiles lit.
func _draw_beams(beams: Array, to_me: Transform2D, view: Rect2, dark: float) -> Dictionary:
    var tiles: Dictionary = map_view.covered_tiles(beams)
    var col := Color(0.20, 0.20, 0.14, 0.55 * dark)
    for t in tiles:
        if tiles.has(Vector2i(t.x - 1, t.y)):
            continue
        var n: int = 1
        while tiles.has(Vector2i(t.x + n, t.y)):
            n += 1
        var tl: Rect2 = map_view._tile_rect(t.x, t.y)
        var run := Rect2(tl.position, Vector2(n * float(map_view.tile), float(map_view.tile))).intersection(view)
        if run.size.x > 0.0 and run.size.y > 0.0:
            draw_rect(Rect2(to_me * run.position, run.size), col)
    return tiles


## Creatures glow faintly cold green on the ground under them, and one caught in a searchlight's ground is lit up: its picture is
## brightened and ringed in pale light.
func _draw_creatures(lit: Dictionary, to_me: Transform2D, view: Rect2, dark: float) -> void:
    if state.aliens.is_empty():
        return
    var tile: float = float(map_view.tile)
    var t: float = float(Time.get_ticks_msec()) * 0.001
    for a in state.aliens:
        var r: Rect2 = map_view._tile_rect(int(a["x"]), int(a["y"]))
        if not view.grow(tile).intersects(r):
            continue
        _animate = true
        var c: Vector2 = to_me * r.get_center()
        var pulse: float = 0.85 + 0.15 * sin(t * 2.2 + float(int(a["id"]) * 5))
        for k in DISC_STEPS:
            draw_circle(c, tile * 1.15 * k, Color(0.18, 0.55, 0.3, CREATURE_GLOW * dark * pulse))
        if lit.has(Vector2i(int(a["x"]), int(a["y"]))):
            var tex: Texture2D = ArtLibrary.alien(str(a["type"]))
            if tex != null:
                draw_texture_rect(tex, Rect2(to_me * r.grow(-1).position, r.grow(-1).size), false, Color(1.0, 1.0, 0.9, 0.6 * dark))
            draw_circle(c, tile * 0.5, Color(1.0, 0.98, 0.8, 0.10 * dark))
            draw_arc(c, tile * 0.52, 0.0, TAU, 28, Color(1.0, 0.97, 0.78, 0.55 * dark), maxf(1.5, tile * 0.04))


## Where a searchlight's beam points at time t (seconds): each tower has its own start, so they do not turn in step.
static func sweep_angle(t: float, x: int, y: int) -> float:
    return fposmod(t * SWEEP_SPEED + float((x * 7 + y * 13) % 17) * 0.37, TAU)


## The beam of the searchlight at (x, y) as a fan of points round its centre c, pointing along `angle`, `length` long.
static func sweep_fan(c: Vector2, angle: float, length: float, steps: int = 8) -> PackedVector2Array:
    var pts := PackedVector2Array([c])
    for i in steps + 1:
        var a: float = angle - SWEEP_HALF_ANGLE + 2.0 * SWEEP_HALF_ANGLE * float(i) / float(steps)
        pts.append(c + Vector2(cos(a), sin(a)) * length)
    return pts


## A pale beam turning inside the ground each lit searchlight covers: bright at the tower, fading to nothing at the edge. It
## never reaches beyond the square the light covers (its length is the distance to the nearest side).
func _draw_sweeps(beams: Array, to_me: Transform2D, view: Rect2, dark: float) -> void:
    var tile: float = float(map_view.tile)
    var t: float = float(Time.get_ticks_msec()) * 0.001
    for q in beams:
        var r: Rect2 = map_view._tile_rect(int(q[0]), int(q[1]))
        var c: Vector2 = to_me * r.get_center()
        var length: float = (float(q[2]) + 0.5) * tile
        if not view.grow(length).has_point(c):
            continue
        var fan: PackedVector2Array = sweep_fan(c, sweep_angle(t, int(q[0]), int(q[1])), length)
        var cols := PackedColorArray()
        for i in fan.size():
            cols.append(Color(1.0, 0.96, 0.75, 0.30 * dark) if i == 0 else Color(1.0, 0.96, 0.75, 0.0))
        draw_polygon(fan, cols)
        draw_circle(c + Vector2(0, -tile * 0.25), maxf(2.0, tile * 0.05), Color(1.0, 0.98, 0.8, 0.9 * dark))
