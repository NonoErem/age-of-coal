extends Control
## A small 24-hour dial beside the Play button: the hand goes round once per game day.
## Noon at the top, midnight at the bottom, the night hours shaded. A day starts at 6:00, when the day's orders go out.

const Style = preload("res://ui/style.gd")

const DAWN_HOUR := 6.0
var frac: float = 0.0      # 0 to 1: how far through the current day
var running: bool = false


func _init() -> void:
    custom_minimum_size = Vector2(34, 34)
    mouse_filter = Control.MOUSE_FILTER_STOP


## frac: share of the day gone (the timer towards the next day).
func set_time(p_frac: float, p_running: bool) -> void:
    var f: float = clampf(p_frac, 0.0, 1.0)
    if absf(f - frac) < 0.002 and p_running == running:
        return
    frac = f
    running = p_running
    tooltip_text = "%s on the current day%s.\nA day runs from 6:00 to 6:00; the standing orders and rules act at dawn." % [hour_text(), "" if running else " (paused)"]
    queue_redraw()


func hour() -> float:
    return fmod(DAWN_HOUR + frac * 24.0, 24.0)


func hour_text() -> String:
    var h: float = hour()
    return "%02d:%02d" % [int(h), int(fmod(h * 60.0, 60.0))]


## Angle on the dial for an hour: noon at the top, midnight at the bottom, clockwise.
static func angle_of(h: float) -> float:
    return (h / 24.0) * TAU + PI / 2.0


func _draw() -> void:
    var c: Vector2 = size / 2.0
    var r: float = minf(size.x, size.y) / 2.0 - 2.0
    draw_circle(c, r, Style.PAPER_LIGHT)
    # Night: 20:00 to 6:00, shaded.
    draw_arc(c, r * 0.55, angle_of(20.0), angle_of(30.0), 20, Color(Style.INK, 0.35), r * 0.9)
    draw_arc(c, r, 0.0, TAU, 32, Style.INK, 1.5, true)
    for i in 8:
        var a: float = angle_of(float(i) * 3.0)
        var len: float = 3.0 if i % 2 == 1 else 4.5
        draw_line(c + Vector2.from_angle(a) * (r - len), c + Vector2.from_angle(a) * r, Style.INK, 1.2)
    var ha: float = angle_of(hour())
    draw_line(c, c + Vector2.from_angle(ha) * (r - 3.0), Style.BAD_TEXT if not running else Style.INK, 2.0, true)
    draw_circle(c, 2.0, Style.INK)
