extends RefCounted
## Display and sound settings: window size, interface size, night darkness, sound volumes. Saved in user://settings.json and applied at start.
## The game draws in real pixels (no automatic stretching): a bigger window gives a bigger map and more room,
## and "UI size" scales the text and panels if you want them larger.

const PATH := "user://settings.json"
const WINDOWS := {
    "1280x720": Vector2i(1280, 720),
    "1600x900": Vector2i(1600, 900),
    "1920x1080": Vector2i(1920, 1080),
    "fullscreen": Vector2i.ZERO,
}
const WINDOW_ORDER := ["1280x720", "1600x900", "1920x1080", "fullscreen"]
const SCALES := [1.0, 1.25, 1.5]
const NIGHTS := [1.0, 0.75, 0.5, 0.25]   # how dark the invasion night may get on screen
const SOUND_BUSES := ["master", "ambience", "effects", "interface"]
const SOUND_DEFAULTS := {"master": 0.8, "ambience": 0.7, "effects": 0.8, "interface": 0.6}
const MIN_WINDOW := Vector2i(1000, 640)
const DECORATIONS := Vector2i(16, 48)  # room kept for the title bar and window borders

var window: String = "1280x720"
var ui_scale: float = 1.0
var night: float = 1.0
var smoke: bool = true                                  # animated chimney smoke
var sweep: bool = true                                  # searchlight beams sweep round at night
var perf: bool = false                                 # show fps and lag spikes
var log_layout: Dictionary = {}                          # where the log is: docked height, or detached and where
var lamp: bool = true                                   # the interface is lit by a desk lamp
var volumes: Dictionary = SOUND_DEFAULTS.duplicate()   # 0..1 for each bus, in steps of 0.05
var mute_unfocused: bool = true                         # silence when the game window is not in front


static func label(key: String) -> String:
    return "Fullscreen" if key == "fullscreen" else key.replace("x", " x ")


static func load_from(path: String = PATH) -> RefCounted:
    var s = (load("res://game/settings.gd") as GDScript).new()
    if not FileAccess.file_exists(path):
        return s
    var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
    if typeof(parsed) != TYPE_DICTIONARY:
        return s
    if WINDOWS.has(str(parsed.get("window", ""))):
        s.window = str(parsed["window"])
    var sc: float = float(parsed.get("ui_scale", 1.0))
    for allowed in SCALES:
        if is_equal_approx(sc, float(allowed)):
            s.ui_scale = float(allowed)
    var nt: float = float(parsed.get("night", 1.0))
    for allowed in NIGHTS:
        if is_equal_approx(nt, float(allowed)):
            s.night = float(allowed)
    var vol: Variant = parsed.get("volumes", {})
    if typeof(vol) == TYPE_DICTIONARY:
        for bus in SOUND_BUSES:
            if vol.has(bus):
                s.volumes[bus] = snap_volume(float(vol[bus]))
    s.mute_unfocused = bool(parsed.get("mute_unfocused", true))
    s.smoke = bool(parsed.get("smoke", true))
    s.sweep = bool(parsed.get("sweep", true))
    s.lamp = bool(parsed.get("lamp", true))
    s.perf = bool(parsed.get("perf", false))
    var ll: Variant = parsed.get("log_layout", {})
    s.log_layout = ll if ll is Dictionary else {}
    return s


## Volumes are kept between 0 and 1, in steps of 0.05.
static func snap_volume(v: float) -> float:
    return clampf(snappedf(v, 0.05), 0.0, 1.0)


## Returns OK or an Error code.
func save_to(path: String = PATH) -> int:
    var dir_err: int = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
    if dir_err != OK:
        return dir_err
    var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
    if f == null:
        return FileAccess.get_open_error()
    f.store_string(JSON.stringify({"window": window, "ui_scale": ui_scale, "night": night, "volumes": volumes, "mute_unfocused": mute_unfocused, "smoke": smoke, "sweep": sweep, "lamp": lamp, "perf": perf, "log_layout": log_layout}))
    f.close()
    return OK


## The size to use on a screen with this much usable room. Shrinks to fit, keeping the shape.
static func fit_to_screen(want: Vector2i, usable: Vector2i) -> Vector2i:
    var room: Vector2i = usable - DECORATIONS
    if want.x <= room.x and want.y <= room.y:
        return want
    var k: float = minf(float(room.x) / float(want.x), float(room.y) / float(want.y))
    return Vector2i(maxi(MIN_WINDOW.x, floori(want.x * k)), maxi(MIN_WINDOW.y, floori(want.y * k)))


## Applies the interface size always, and the window size when change_window is true.
## Returns {"size": Vector2i, "shrunk": bool}. Does nothing to the window when there is no display.
func apply(win: Window, change_window: bool = true) -> Dictionary:
    win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
    win.content_scale_factor = ui_scale
    var result: Dictionary = {"size": win.size, "shrunk": false}
    if not change_window or DisplayServer.get_name() == "headless":
        return result
    if window == "fullscreen":
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
        return result
    DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
    var usable: Rect2i = DisplayServer.screen_get_usable_rect(win.current_screen)
    var want: Vector2i = WINDOWS[window]
    var size: Vector2i = fit_to_screen(want, usable.size)
    win.size = size
    win.position = usable.position + Vector2i(maxi(0, (usable.size.x - size.x) / 2), maxi(0, (usable.size.y - size.y - DECORATIONS.y / 2) / 2))
    result["size"] = size
    result["shrunk"] = size != want
    return result
