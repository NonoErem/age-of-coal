extends Control
## The interface lit by a desk lamp: a wide beam of warm light slants down from above the screen and swings slowly from one side to the
## other and back, passing over every panel; outside the beam the interface is dimmed. The map is left out (a hole in both layers), so
## it is not lit or dimmed at all. Two full-screen shader layers: one dims what is out of the beam (multiply), one adds the warm light.
## All the work is on the graphics card; the script only turns the beam. A setting (menu: Desk lamp) turns it off. Never takes the mouse.

const SHADE := 0.20        # how much the interface out of the beam is dimmed (0.2 = to 80%)
const WARMTH := 0.24       # how bright the warm light is, at the lamp
const ORIGIN := Vector2(0.5, -0.35)    # where the lamp is, as a share of the screen: above the middle
const SWING := 0.62        # radians the beam swings to each side of straight down (about 35 degrees)
const PERIOD := 28.0       # seconds for the beam to go across and back
const HALF_ANGLE := 0.42   # half the width of the beam (about 24 degrees)
const REACH := 1.5         # how far the light carries, in screen heights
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
uniform float heading;  // which way the beam points, from straight down
uniform float half_angle;
uniform float reach;
uniform vec4 hole;      // the map: x, y, width, height. The lamp does nothing there.
uniform float amount;
uniform vec3 warm;
void fragment() {
    vec2 p = UV * area;
    vec2 d = p - lamp;
    float off = abs(atan(d.x, d.y) - heading);
    float cone = smoothstep(half_angle, half_angle * 0.25, off);
    float lit = cone * (0.45 + 0.55 * exp(-length(d) / reach));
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
    mat.set_shader_parameter("half_angle", HALF_ANGLE)
    r.material = mat
    add_child(r)
    return r


## Which way the beam points at time t (seconds), in radians from straight down: it swings smoothly from side to side.
static func beam_heading(t: float) -> float:
    return SWING * sin(t * TAU / PERIOD)


func _process(delta: float) -> void:
    visible = enabled
    if not enabled or map_view == null or not is_visible_in_tree():
        return
    _t += delta
    var area: Vector2 = size
    var hole := Rect2(map_view.global_position - global_position, map_view.size)
    for layer in [_shade, _glow]:
        var m: ShaderMaterial = layer.material
        m.set_shader_parameter("area", area)
        m.set_shader_parameter("lamp", area * ORIGIN)
        m.set_shader_parameter("heading", beam_heading(_t))
        m.set_shader_parameter("reach", REACH * area.y)
        m.set_shader_parameter("hole", Vector4(hole.position.x, hole.position.y, hole.size.x, hole.size.y))
