extends Control
## Smoke from the chimneys of running works, drifting off with the wind. Drawn above the map and under the night,
## so the dark falls on it too. Never takes the mouse.
## Only works on screen smoke, at most MAX_EMITTERS of them (those nearest the middle of the view), and the layer
## redraws about 20 times a second, so a large base costs little. Off in the menu (Display settings: smoke).

const Chimneys = preload("res://ui/chimneys.gd")
const Crisis = preload("res://sim/crisis.gd")

const MAX_EMITTERS := 36
const PUFFS := 5
const FPS := 20.0
const LOOK_EVERY := 0.5

var state
var map_view
var enabled: bool = true
var emitters: Array = []        # [Vector2 chimney top as a fraction of the tile + tile, strength, seed]
var _t: float = 0.0
var _since_draw: float = 0.0
var _since_look: float = 999.0


func setup(p_state, p_map_view) -> void:
    state = p_state
    map_view = p_map_view
    set_anchors_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_state(p_state) -> void:
    state = p_state
    emitters = []
    _since_look = 999.0


## The chimneys that smoke now: running works with a "smoke" spot in buildings.json, on screen (view is a Rect2i of
## tiles, empty for the whole map), the nearest to the middle of the view first, at most `limit`.
## Returns [{"x", "y", "fx", "fy", "power", "seed"}].
static func chimneys(game_state, view: Rect2i, limit: int = MAX_EMITTERS) -> Array:
    var defs: Dictionary = game_state.data["buildings"]
    var out: Array = []
    var centre := Vector2(float(view.position.x) + float(view.size.x) * 0.5, float(view.position.y) + float(view.size.y) * 0.5)
    for b in game_state.buildings:
        var def: Dictionary = defs[b["type"]]
        if not def.has("smoke") or bool(b.get("stopped", false)) or str(b.get("status", "")) != "running":
            continue
        var x: int = int(b["x"])
        var y: int = int(b["y"])
        if view.size.x > 0 and view.size.y > 0 and not view.grow(1).has_point(Vector2i(x, y)):
            continue
        var sm: Array = def["smoke"]
        out.append({"x": x, "y": y, "fx": float(sm[0]), "fy": float(sm[1]), "power": 1.3 if str(def.get("sound", "")) == "furnace" else 1.0, "seed": int(b["uid"]), "d": Vector2(float(x), float(y)).distance_to(centre)})
    # Burning ruins smoke too: thick and dark, thinning as the fire dies down.
    for r in game_state.ruins:
        var age: float = Crisis.ruin_age(game_state, r)
        if age >= 1.0:
            continue
        var rx: int = int(r["x"])
        var ry: int = int(r["y"])
        if view.size.x > 0 and view.size.y > 0 and not view.grow(1).has_point(Vector2i(rx, ry)):
            continue
        out.append({"x": rx, "y": ry, "fx": 0.5, "fy": 0.4, "power": 1.6 - 0.6 * age, "seed": rx * 31 + ry * 17, "fire": 1.0 - age, "d": Vector2(float(rx), float(ry)).distance_to(centre)})
    out.sort_custom(func(a, b): return a["d"] < b["d"])
    if out.size() > limit:
        out.resize(limit)
    return out


## One puff of smoke: where it is (in tiles from its chimney, x right and y up), how big and how faint, for a point in
## its life from 0 (leaving the chimney) to 1 (gone). Wind blows to the right and a little up.
static func puff(life: float, seed: int, k: int) -> Dictionary:
    var sway: float = sin(float(seed % 97) + life * 5.0 + float(k)) * 0.12
    return {
        "dx": life * 1.5 + sway * life,
        "dy": life * 1.15,
        "radius": 0.09 + 0.24 * life,
        "alpha": 0.8 * pow(1.0 - life, 1.4) * minf(1.0, life * 8.0),
    }


func _process(delta: float) -> void:
    if state == null or map_view == null or not enabled or not is_visible_in_tree():
        return
    _t += delta
    _since_look += delta
    _since_draw += delta
    if _since_look >= LOOK_EVERY:
        _since_look = 0.0
        emitters = chimneys(state, map_view.visible_range())
    if _since_draw >= 1.0 / FPS:
        _since_draw = 0.0
        queue_redraw()


func _draw() -> void:
    if state == null or map_view == null or not enabled or emitters.is_empty():
        return
    var to_me: Transform2D = get_global_transform().affine_inverse() * map_view.get_global_transform()
    var tile: float = float(map_view.tile)
    var view := Rect2(Vector2.ZERO, map_view.size)
    for e in emitters:
        var r: Rect2 = map_view._tile_rect(int(e["x"]), int(e["y"]))
        var top: Vector2 = r.position + Vector2(float(e["fx"]), float(e["fy"])) * tile
        for k in PUFFS:
            var life: float = fposmod(_t * 0.22 + float(k) / float(PUFFS) + float(int(e["seed"]) % 13) * 0.07, 1.0)
            var p: Dictionary = puff(life, int(e["seed"]), k)
            var at: Vector2 = top + Vector2(float(p["dx"]), -float(p["dy"])) * tile
            if not view.has_point(at):
                continue
            var shade: float = 0.26 + 0.3 * life
            var alpha: float = float(p["alpha"])
            if e.has("fire"):
                shade = 0.07 + 0.12 * life   # black smoke from a fire
                alpha *= 0.55 + 0.45 * float(e["fire"])
            draw_circle(to_me * at, float(p["radius"]) * tile * float(e["power"]) * 0.9, Color(shade, shade * 0.97, shade * 0.93, alpha))
