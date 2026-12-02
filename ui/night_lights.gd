extends Control
## Lights in the night: drawn above the night layer, so your works stay visible while the land around them goes dark.
## Running buildings glow warm with lit windows; idle, damaged or unmanned ones stay dark, which says something too.
## Lit searchlights throw a pale circle over the ground they cover. Never takes the mouse.

const Crisis = preload("res://sim/crisis.gd")
const ArtLibrary = preload("res://game/art_library.gd")
const MapClip = preload("res://ui/map_clip.gd")

const LIT := ["running", "firing", "ready", "lit", "housing", "built"]

var state
var map_view
const HALO := 0.16            # strength of each of the three discs of a lit building's halo (they stack to about 0.4 in the middle; was 0.42 each)
const FURNACE_GLOW := 0.11    # strength of each disc of the furnace glow
const DISC_STEPS := [1.0, 0.72, 0.48]
const CREATURE_GLOW := 0.075  # strength of each disc of the cold glow under a creature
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
    if _since >= 0.066:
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
    MapClip.clip(self, map_view)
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


## A creature caught in a searchlight's ground glows faintly cold green and is drawn brighter; in the dark it shows nothing extra.
func _draw_creatures(lit: Dictionary, to_me: Transform2D, view: Rect2, dark: float) -> void:
    if state.aliens.is_empty():
        return
    var tile: float = float(map_view.tile)
    var t: float = float(Time.get_ticks_msec()) * 0.001
    for a in state.aliens:
        var r: Rect2 = map_view._tile_rect(int(a["x"]), int(a["y"]))
        if not view.grow(tile).intersects(r):
            continue
        if not lit.has(Vector2i(int(a["x"]), int(a["y"]))):
            continue   # a creature in the dark gives itself away by nothing: that is what searchlights are for
        _animate = true
        var c: Vector2 = to_me * r.get_center()
        var pulse: float = 0.85 + 0.15 * sin(t * 2.2 + float(int(a["id"]) * 5))
        for k in DISC_STEPS:
            draw_circle(c, tile * 1.15 * k, Color(0.18, 0.55, 0.3, CREATURE_GLOW * dark * pulse))
        var tex: Texture2D = ArtLibrary.alien(str(a["type"]))
        if tex != null:
            draw_texture_rect(tex, Rect2(to_me * r.grow(-1).position, r.grow(-1).size), false, Color(1.0, 1.0, 0.9, 0.6 * dark))

## The lit searchlights, as [x, y, range].
static func searchlights(state_ref) -> Array:
    var out: Array = []
    for b in state_ref.buildings:
        var def: Dictionary = state_ref.data["buildings"][b["type"]]
        if str(def["kind"]) == "light" and str(b["status"]) == "lit" and is_lit(state_ref, b):
            out.append([int(b["x"]), int(b["y"]), int(def["range"])])
    return out
