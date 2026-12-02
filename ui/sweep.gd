extends Control
## Searchlight beams turning in the night: a pale fan from each lit searchlight, going round slowly inside the square of ground the light
## covers. Its own layer so that it can redraw every frame (a beam updated a few times a second looks laggy), which is cheap because it
## only draws a few triangles; the heavier night lights redraw less often. Clipped to the map. Never takes the mouse. A setting turns it off.

const Crisis = preload("res://sim/crisis.gd")
const NightLights = preload("res://ui/night_lights.gd")
const MapClip = preload("res://ui/map_clip.gd")

const SPEED := 0.45        # radians a second: a beam goes round in about 14 seconds
const HALF_ANGLE := 0.3    # the beam is about 34 degrees wide
const LOOK_EVERY := 0.5    # how often the list of lit searchlights is looked at again

var state
var map_view
var enabled: bool = true
var beams: Array = []      # [x, y, range] of each lit searchlight
var _since_look: float = 999.0


func setup(p_state, p_map_view) -> void:
    state = p_state
    map_view = p_map_view
    set_anchors_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    var mat := CanvasItemMaterial.new()
    mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
    material = mat


func refresh() -> void:
    _since_look = 999.0


## Where a searchlight's beam points at time t (seconds): each tower has its own start, so they do not turn in step.
static func angle(t: float, x: int, y: int) -> float:
    return fposmod(t * SPEED + float((x * 7 + y * 13) % 17) * 0.37, TAU)


## The beam of the searchlight as a fan of points round its centre c, pointing along `heading`, `length` long.
static func fan(c: Vector2, heading: float, length: float, steps: int = 8) -> PackedVector2Array:
    var pts := PackedVector2Array([c])
    for i in steps + 1:
        var a: float = heading - HALF_ANGLE + 2.0 * HALF_ANGLE * float(i) / float(steps)
        pts.append(c + Vector2(cos(a), sin(a)) * length)
    return pts


func _process(delta: float) -> void:
    if state == null or map_view == null or not enabled or not is_visible_in_tree():
        return
    _since_look += delta
    if _since_look >= LOOK_EVERY:
        _since_look = 0.0
        beams = NightLights.searchlights(state) if Crisis.darkness(state) > 0.0 else []
    if not beams.is_empty():
        queue_redraw()


## A pale beam, bright at the tower and fading to nothing at the edge. It never reaches beyond the square the light covers
## (its length is the distance to the nearest side).
func _draw() -> void:
    if state == null or map_view == null or not enabled or beams.is_empty() or not map_view.is_visible_in_tree():
        return
    MapClip.clip(self, map_view)
    var dark: float = Crisis.darkness(state)
    var to_me: Transform2D = get_global_transform().affine_inverse() * map_view.get_global_transform()
    var tile: float = float(map_view.tile)
    var t: float = float(Time.get_ticks_msec()) * 0.001
    var view := Rect2(Vector2.ZERO, map_view.size)
    for q in beams:
        var r: Rect2 = map_view._tile_rect(int(q[0]), int(q[1]))
        var length: float = (float(q[2]) + 0.5) * tile
        if not view.grow(length).has_point(r.get_center()):
            continue
        var c: Vector2 = to_me * r.get_center()
        var points: PackedVector2Array = fan(c, angle(t, int(q[0]), int(q[1])), length)
        var cols := PackedColorArray()
        for i in points.size():
            cols.append(Color(1.0, 0.96, 0.75, 0.30 * dark) if i == 0 else Color(1.0, 0.96, 0.75, 0.0))
        draw_polygon(points, cols)
        draw_circle(c + Vector2(0, -tile * 0.25), maxf(2.0, tile * 0.05), Color(1.0, 0.98, 0.8, 0.9 * dark))
