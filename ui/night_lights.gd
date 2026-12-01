extends Control
## Lights in the night: drawn above the night layer, so your works stay visible while the land around them goes dark.
## Running buildings glow warm with lit windows; idle, damaged or unmanned ones stay dark, which says something too.
## Lit searchlights throw a pale circle over the ground they cover. Never takes the mouse.

const Crisis = preload("res://sim/crisis.gd")

const LIT := ["running", "firing", "ready", "lit", "housing", "built"]

var state
var map_view
const HALO := 0.30            # strength of the warm halo round a lit building (was three stacked discs at 0.42 each)
const FURNACE_GLOW := 0.38    # strength of the furnace glow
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
        if not view.encloses(r) or mini.intersects(r):
            continue
        var c: Vector2 = to_me * r.get_center()
        var def: Dictionary = state.data["buildings"][b["type"]]
        if str(def["kind"]) == "light" and str(b["status"]) == "lit":
            beams.append([int(b["x"]), int(b["y"]), int(def["range"])])
        # Furnaces and ovens glow orange through the night, flickering.
        if str(def.get("sound", "")) == "furnace" and str(b["status"]) == "running":
            _animate = true
            var flick: float = 0.85 + 0.15 * sin(float(Time.get_ticks_msec()) * 0.011 + float(int(b["uid"]) * 7)) * sin(float(Time.get_ticks_msec()) * 0.0037 + float(b["uid"]))
            _glow(c + Vector2(0, -tile * 0.1), tile * 1.15, Color(1.0, 0.45, 0.10, FURNACE_GLOW * dark * flick))
        # A soft warm halo round the building, then its windows.
        _glow(c, tile * 0.85, Color(1.0, 0.72, 0.35, HALO * dark))
        var w: float = maxf(2.0, tile * 0.08)
        for off in [Vector2(-0.18, 0.12), Vector2(0.14, 0.12), Vector2(-0.02, -0.06)]:
            draw_rect(Rect2(c + off * tile - Vector2(w, w) * 0.5, Vector2(w, w)), Color(1.0, 0.78, 0.35, 0.85 * dark))

    _draw_beams(beams, to_me, view, dark)


## A soft round glow: bright in the middle, fading smoothly to nothing at `radius`.
func _glow(at: Vector2, radius: float, color: Color) -> void:
    draw_texture_rect(glow_texture(), Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


static var _glow_tex: GradientTexture2D

## A white radial gradient with a smooth fall-off (the colour and strength are set when it is drawn).
static func glow_texture() -> GradientTexture2D:
    if _glow_tex == null:
        var g := Gradient.new()
        g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
        g.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.62), Color(1, 1, 1, 0.33), Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.0)])
        var t := GradientTexture2D.new()
        t.gradient = g
        t.fill = GradientTexture2D.FILL_RADIAL
        t.fill_from = Vector2(0.5, 0.5)
        t.fill_to = Vector2(1.0, 0.5)
        t.width = 128
        t.height = 128
        _glow_tex = t
    return _glow_tex


## The ground the searchlights cover gets one pale shade, however many beams overlap on it.
func _draw_beams(beams: Array, to_me: Transform2D, view: Rect2, dark: float) -> void:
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
