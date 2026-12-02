extends Control
## Fires in the ruins of destroyed buildings: flickering flames, a few sparks and a warm glow, for the days a ruin burns
## (`ruins.burn_days` in crisis.json), dying down as it burns out. The black smoke is the smoke layer's (ui/chimneys.gd).
## Lights, so this sits above the night layer and adds to what is under it. Never takes the mouse.
## Redraws about 30 times a second, only while a fire is on screen.

const Crisis = preload("res://sim/crisis.gd")
const MapClip = preload("res://ui/map_clip.gd")

const MAX_FIRES := 40
const FPS := 30.0
const TONGUES := 4
const SPARKS := 3

var state
var map_view
var _since: float = 0.0
var _drawn_fire: bool = false


func setup(p_state, p_map_view) -> void:
    state = p_state
    map_view = p_map_view
    set_anchors_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    var mat := CanvasItemMaterial.new()
    mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
    material = mat


## The ruins still burning on screen (view: a Rect2i of tiles, empty for the whole map), the nearest to the middle first, at most `limit`.
## Returns [{"x", "y", "fade": 1 just burnt down .. 0 burnt out, "seed"}].
static func burning(game_state, view: Rect2i, limit: int = MAX_FIRES) -> Array:
    var out: Array = []
    var centre := Vector2(float(view.position.x) + float(view.size.x) * 0.5, float(view.position.y) + float(view.size.y) * 0.5)
    for r in game_state.ruins:
        var age: float = Crisis.ruin_age(game_state, r)
        if age >= 1.0:
            continue
        var x: int = int(r["x"])
        var y: int = int(r["y"])
        if view.size.x > 0 and view.size.y > 0 and not view.grow(1).has_point(Vector2i(x, y)):
            continue
        out.append({"x": x, "y": y, "fade": 1.0 - age, "seed": x * 31 + y * 17, "d": Vector2(float(x), float(y)).distance_to(centre)})
    out.sort_custom(func(a, b): return a["d"] < b["d"])
    if out.size() > limit:
        out.resize(limit)
    return out


## One tongue of flame at time t (seconds): sideways lean (tiles), height and width (tiles), for a fire of strength `fade` (0..1).
static func tongue(seed: int, k: int, t: float, fade: float) -> Dictionary:
    var ph: float = float(seed % 53) * 0.37 + float(k) * 2.1
    var flick: float = 0.75 + 0.25 * sin(t * (7.0 + float(k) * 1.7) + ph) * sin(t * 3.1 + ph * 1.3)
    var f: float = 0.35 + 0.65 * fade
    return {
        "dx": (float(k) - float(TONGUES - 1) * 0.5) * 0.17 + 0.05 * sin(t * 2.3 + ph),
        "h": (0.22 + 0.16 * float((k + seed) % 3)) * f * flick,
        "w": 0.09 * (0.7 + 0.3 * f),
        "lean": 0.07 * sin(t * 4.0 + ph),
    }


func _process(delta: float) -> void:
    if state == null or map_view == null or not is_visible_in_tree():
        return
    _since += delta
    if _since < 1.0 / FPS:
        return
    _since = 0.0
    if not state.ruins.is_empty() or _drawn_fire:
        queue_redraw()


func _draw() -> void:
    _drawn_fire = false
    if state == null or map_view == null or not map_view.is_visible_in_tree() or state.ruins.is_empty():
        return
    MapClip.clip(self, map_view)
    var to_me: Transform2D = get_global_transform().affine_inverse() * map_view.get_global_transform()
    var tile: float = float(map_view.tile)
    var dark: float = Crisis.darkness(state)
    var t: float = float(Time.get_ticks_msec()) * 0.001
    var view := Rect2(Vector2.ZERO, map_view.size)
    for f in burning(state, map_view.visible_range()):
        var r: Rect2 = map_view._tile_rect(int(f["x"]), int(f["y"]))
        if not view.grow(tile).intersects(r):
            continue
        _drawn_fire = true
        var fade: float = float(f["fade"])
        var base: Vector2 = to_me * (r.position + Vector2(0.5, 0.72) * tile)
        var seed: int = int(f["seed"])
        # Glow: stronger in the dark, a little all the time.
        var pulse: float = 0.9 + 0.1 * sin(t * 6.0 + float(seed))
        for k in [1.0, 0.7, 0.45]:
            draw_circle(base + Vector2(0, -tile * 0.2), tile * (0.8 + 0.5 * fade) * k, Color(0.9, 0.38, 0.06, (0.035 + 0.075 * dark) * fade * pulse))
        for k in TONGUES:
            var tg: Dictionary = tongue(seed, k, t, fade)
            var foot: Vector2 = base + Vector2(float(tg["dx"]) * tile, 0.0)
            var h: float = float(tg["h"]) * tile
            var w: float = float(tg["w"]) * tile
            var tip: Vector2 = foot + Vector2(float(tg["lean"]) * tile, -h)
            draw_colored_polygon(PackedVector2Array([foot + Vector2(-w, 0), tip, foot + Vector2(w, 0)]), Color(1.0, 0.42, 0.07, 0.62))
            draw_colored_polygon(PackedVector2Array([foot + Vector2(-w * 0.5, 0), foot + Vector2(float(tg["lean"]) * tile * 0.6, -h * 0.62), foot + Vector2(w * 0.5, 0)]), Color(1.0, 0.82, 0.3, 0.55))
        for s in SPARKS:
            var life: float = fposmod(t * 0.6 + float(s) / float(SPARKS) + float(seed % 7) * 0.13, 1.0)
            var p: Vector2 = base + Vector2(sin(life * 6.0 + float(s + seed)) * tile * 0.16, -tile * (0.2 + 0.7 * life))
            draw_circle(p, maxf(1.0, tile * 0.025), Color(1.0, 0.7, 0.25, 0.9 * (1.0 - life) * fade))
