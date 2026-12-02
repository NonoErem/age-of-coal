extends PanelContainer
## A small readout of speed in a corner, switched on in the menu (Display: Show fps and lag spikes): frames a second, the longest
## frame of the last few seconds, and a count of lag spikes (a frame that took much longer than usual, which is what is felt as a stutter).
## It measures every frame but only rewrites its text twice a second. Never takes the mouse.

const WINDOW := 10.0       # seconds the spike count and the worst frame look back over
const SPIKE_MIN_MS := 40.0 # a frame is a spike if it took at least this long...
const SPIKE_RATIO := 2.5   # ...and at least this many times the usual frame time

var _label: Label
var _frames: Array = []    # [time of the frame (seconds), its length in ms]
var _spikes: Array = []    # [time, ms]
var _clock: float = 0.0
var _since_text: float = 1.0
var _avg_ms: float = 16.7


func setup() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_preset(Control.PRESET_TOP_LEFT)
    position = Vector2(8, 6)
    var box := StyleBoxFlat.new()
    box.bg_color = Color(0.05, 0.05, 0.05, 0.78)
    box.set_content_margin_all(5)
    box.set_corner_radius_all(3)
    add_theme_stylebox_override("panel", box)
    _label = Label.new()
    _label.add_theme_font_size_override("font_size", 12)
    _label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85))
    _label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_label)
    visible = false


## Records one frame of `ms` milliseconds at time `now` and returns true if it was a spike.
func record(now: float, ms: float) -> bool:
    _frames.append([now, ms])
    while not _frames.is_empty() and now - float(_frames[0][0]) > WINDOW:
        _frames.pop_front()
    while not _spikes.is_empty() and now - float(_spikes[0][0]) > WINDOW:
        _spikes.pop_front()
    var spike: bool = ms >= SPIKE_MIN_MS and ms >= _avg_ms * SPIKE_RATIO
    if spike:
        _spikes.append([now, ms])
    else:
        _avg_ms = lerpf(_avg_ms, ms, 0.05)    # spikes are left out of the usual, so one does not hide the next
    return spike


func worst_ms() -> float:
    var w: float = 0.0
    for f in _frames:
        w = maxf(w, float(f[1]))
    return w


func spike_count() -> int:
    return _spikes.size()


func text() -> String:
    var t: String = "%d fps   worst %d ms   spikes %d / %ds" % [int(Engine.get_frames_per_second()), int(round(worst_ms())), spike_count(), int(WINDOW)]
    if not _spikes.is_empty():
        var last: Array = _spikes[_spikes.size() - 1]
        t += "\nlast spike %d ms, %.0f s ago" % [int(round(float(last[1]))), _clock - float(last[0])]
    return t


func _process(delta: float) -> void:
    if not visible:
        return
    _clock += delta
    record(_clock, delta * 1000.0)
    _since_text += delta
    if _since_text >= 0.5:
        _since_text = 0.0
        _label.text = text()
