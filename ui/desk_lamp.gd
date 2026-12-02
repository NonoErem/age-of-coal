extends Control
## The interface lit by a lamp on the desk: a warm pool of light on the panels that sways a little, with the far corners a touch darker,
## as if the whole screen were papers under an office lamp. The map is left out (a hole in both layers), so it is not lit or dimmed at all.
## Two full-screen shader layers: one dims towards the edges (multiply), one adds the warm light. All work is on the graphics card;
## the script only moves the lamp a little each frame. A setting (menu: Desk lamp) turns it off. Never takes the mouse.

const SHADE := 0.14        # how much the farthest corners are dimmed (0.14 = to 86%)
const WARMTH := 0.11       # how bright the warm light is, at the lamp
const LAMP_AT := Vector2(0.80, 0.18)   # where the lamp is, as a share of the screen: up on the right
const RADIUS := 1.05       # how far the light reaches, in screen heights
const SWAY := Vector2(0.018, 0.012)    # how far it drifts, in screen widths and heights
const WARM := Color(1.0, 0.82, 0.52)

var map_view
var enabled: bool = true
var _shade: ColorRect
var _glow: ColorRect
var _t: float = 0.0


func setup(p_map_view) -> void:
    map_view = p_map_view
    set_anchors_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _shade = _layer("blend_mul")
    _glow = _layer("blend_add")
    visible = enabled


static func shader_code(blend: String) -> String:
    var shade: bool = blend == "blend_mul"
    return """shader_type canvas_item;
render_mode %s;
uniform vec2 area;      // size of the screen, in the same units as the rest
uniform vec2 lamp;      // where the lamp is
uniform float radius;
uniform vec4 hole;      // the map: x, y, width, height. The lamp does nothing there.
uniform float amount;
uniform vec3 warm;
void fragment() {
    vec2 p = UV * area;
    vec2 q = (p - lamp) / vec2(radius * 1.15, radius);
    float lit = exp(-dot(q, q) * 2.2);
    bool inside = p.x > hole.x && p.y > hole.y && p.x < hole.x + hole.z && p.y < hole.y + hole.w;
    %s
}
""" % [blend, ("COLOR = inside ? vec4(1.0) : vec4(vec3(1.0 - amount * (1.0 - lit)), 1.0);" if shade else "COLOR = inside ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(warm * lit * amount, 1.0);")]


func _layer(blend: String) -> ColorRect:
    var r := ColorRect.new()
    r.color = Color.WHITE
    r.set_anchors_preset(Control.PRESET_FULL_RECT)
    r.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var sh := Shader.new()
    sh.code = shader_code(blend)
    var mat := ShaderMaterial.new()
    mat.shader = sh
    mat.set_shader_parameter("amount", SHADE if blend == "blend_mul" else WARMTH)
    mat.set_shader_parameter("warm", Vector3(WARM.r, WARM.g, WARM.b))
    r.material = mat
    add_child(r)
    return r


## Where the lamp is at time t (seconds), in pixels, for a screen of this size: the base spot and a slow drift, never far from it.
static func lamp_position(area: Vector2, t: float) -> Vector2:
    var drift := Vector2(sin(t * 0.31) + 0.45 * sin(t * 0.83 + 1.7), sin(t * 0.23 + 0.9) + 0.4 * sin(t * 0.61)) / 1.45
    return area * LAMP_AT + Vector2(drift.x * SWAY.x * area.x, drift.y * SWAY.y * area.y)


func _process(delta: float) -> void:
    visible = enabled
    if not enabled or map_view == null or not is_visible_in_tree():
        return
    _t += delta
    var area: Vector2 = size
    var hole := Rect2(map_view.global_position - global_position, map_view.size)
    # A faint breathing of the lamp's brightness, so it is not dead still.
    var breath: float = 1.0 + 0.025 * sin(_t * 1.7) + 0.015 * sin(_t * 4.1)
    for layer in [_shade, _glow]:
        var m: ShaderMaterial = layer.material
        m.set_shader_parameter("area", area)
        m.set_shader_parameter("lamp", lamp_position(area, _t))
        m.set_shader_parameter("radius", RADIUS * area.y)
        m.set_shader_parameter("hole", Vector4(hole.position.x, hole.position.y, hole.size.x, hole.size.y))
    _glow.material.set_shader_parameter("amount", WARMTH * breath)
