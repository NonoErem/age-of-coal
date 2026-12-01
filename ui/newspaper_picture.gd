extends Control
## The picture on a front page: a printed-ink drawing, made of shapes, one per page.
## kind: "sky" (the objects fall), "crater" (the first landing), "city" (the fall of Paris).

const INK := Color("1f1b17")
const PAPER := Color("e6dcc0")
const MID := Color("7a705c")

var kind: String = "sky"


func _init() -> void:
    custom_minimum_size = Vector2(290, 190)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    clip_contents = true


func set_kind(k: String) -> void:
    kind = k
    queue_redraw()


static func hash01(i: int, salt: int = 0) -> float:
    var h: int = (i * 73856093) ^ (salt * 19349663) ^ 0x5bd1e995
    h = (h ^ (h >> 13)) * 1274126177
    return float((h ^ (h >> 16)) & 0xffff) / 65535.0


func _draw() -> void:
    var r := Rect2(Vector2.ZERO, size)
    match kind:
        "crater":
            _crater(r)
        "city":
            _city(r)
        _:
            _sky(r)
    # Print: fine lines across the picture, then a frame.
    var y: float = 0.0
    while y < size.y:
        draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.9, 0.85, 0.7, 0.07), 1.0)
        y += 3.0
    draw_rect(r, INK, false, 2.0)


func _hills(r: Rect2, base: float, amp: float, salt: int, color: Color) -> void:
    var pts := PackedVector2Array()
    var n: int = 24
    for i in n + 1:
        var x: float = r.size.x * float(i) / n
        var y: float = r.size.y * base - amp * (0.5 + 0.5 * sin(float(i) * 0.7 + salt) * hash01(i, salt) + 0.4 * hash01(i + 40, salt))
        pts.append(Vector2(x, y))
    pts.append(Vector2(r.size.x, r.size.y))
    pts.append(Vector2(0, r.size.y))
    draw_colored_polygon(pts, color)


func _sky(r: Rect2) -> void:
    draw_rect(r, Color("2b2823"))
    for i in 60:
        var p := Vector2(hash01(i, 1) * r.size.x, hash01(i, 2) * r.size.y * 0.8)
        draw_circle(p, 0.8 + hash01(i, 3), Color(PAPER, 0.35 + 0.5 * hash01(i, 4)))
    # Streaks falling to the lower left, each a fading line with a bright head.
    for i in 9:
        var head := Vector2(r.size.x * (0.1 + 0.85 * hash01(i, 5)) , r.size.y * (0.12 + 0.5 * hash01(i, 6)))
        var dir := Vector2(0.62, -0.45).normalized()
        var length: float = 50.0 + 70.0 * hash01(i, 7)
        for s in 12:
            var t: float = float(s) / 12.0
            draw_line(head + dir * length * t, head + dir * length * (t + 0.09), Color(PAPER, 0.95 * (1.0 - t)), 3.0 * (1.0 - t) + 0.8)
        draw_circle(head, 3.0, PAPER)
        draw_circle(head, 5.5, Color(PAPER, 0.25))
    _hills(r, 0.86, 26.0, 2, Color("14110e"))
    # An observatory dome on the hill.
    var dome := Vector2(r.size.x * 0.2, r.size.y * 0.77)
    draw_rect(Rect2(dome + Vector2(-13, 0), Vector2(26, 14)), Color("0c0a08"))
    draw_arc(dome, 13.0, PI, TAU, 14, Color("0c0a08"), 12.0)
    draw_line(dome + Vector2(0, -12), dome + Vector2(9, -23), Color(PAPER, 0.5), 2.0)


func _crater(r: Rect2) -> void:
    # Dawn sky in bands, getting darker toward the top.
    var bands: int = 10
    for i in bands:
        var t: float = float(i) / bands
        draw_rect(Rect2(0, r.size.y * t * 0.8, r.size.x, r.size.y * 0.8 / bands + 1), Color(0.86 - 0.5 * (1.0 - t), 0.8 - 0.5 * (1.0 - t), 0.66 - 0.4 * (1.0 - t)))
    _hills(r, 0.72, 20.0, 5, Color("6a604d"))
    var ground := Rect2(0, r.size.y * 0.72, r.size.x, r.size.y * 0.28)
    draw_rect(ground, Color("3b352c"))
    # The crater and the wreck: a long hull tilted into the ground.
    var c := Vector2(r.size.x * 0.52, r.size.y * 0.74)
    draw_colored_polygon(PackedVector2Array([c + Vector2(-90, 8), c + Vector2(-60, -10), c + Vector2(70, -8), c + Vector2(100, 10), c + Vector2(40, 26), c + Vector2(-50, 26)]), Color("201c17"))
    var hull := PackedVector2Array()
    for i in 17:
        var a: float = TAU * float(i) / 16.0
        hull.append(c + Vector2(-8, -30) + Vector2(cos(a) * 56.0, sin(a) * 20.0).rotated(-0.35))
    draw_colored_polygon(hull, Color("0f0d0a"))
    draw_arc(c + Vector2(-8, -30), 22.0, 3.6, 5.2, 8, Color(PAPER, 0.5), 2.0)
    # Smoke leaning in the wind.
    for i in 16:
        var t: float = float(i) / 15.0
        var p := c + Vector2(-10 + 70.0 * t * t + 6.0 * sin(t * 9.0), -36.0 - 110.0 * t)
        draw_circle(p, 9.0 + 16.0 * t, Color(0.15, 0.13, 0.11, 0.65 - 0.4 * t))
    # A cordon of soldiers: small dark figures with rifles.
    for i in 7:
        var base := Vector2(r.size.x * 0.06 + float(i) * r.size.x * 0.1 + 6.0 * hash01(i, 9), r.size.y * 0.91 - 6.0 * hash01(i, 10))
        draw_rect(Rect2(base + Vector2(-3, -16), Vector2(6, 16)), INK)
        draw_circle(base + Vector2(0, -19), 3.0, INK)
        draw_line(base + Vector2(2, -14), base + Vector2(10, -26), INK, 1.5)
    # Stakes and a rope.
    for i in 6:
        var x: float = r.size.x * 0.08 + float(i) * r.size.x * 0.17
        draw_line(Vector2(x, r.size.y * 0.8), Vector2(x, r.size.y * 0.7), INK, 2.0)


func _city(r: Rect2) -> void:
    # Smoky sky.
    for i in 12:
        var t: float = float(i) / 12.0
        draw_rect(Rect2(0, r.size.y * t, r.size.x, r.size.y / 12.0 + 1), Color(0.34 + 0.4 * t, 0.3 + 0.38 * t, 0.26 + 0.3 * t))
    for i in 14:
        var p := Vector2(hash01(i, 11) * r.size.x, r.size.y * (0.1 + 0.4 * hash01(i, 12)))
        draw_circle(p, 18.0 + 20.0 * hash01(i, 13), Color(0.12, 0.1, 0.09, 0.28))
    # The skyline: blocks of unequal height with lit and dark windows.
    var x: float = 0.0
    var i: int = 0
    while x < r.size.x:
        var w: float = 16.0 + 18.0 * hash01(i, 14)
        var h: float = 38.0 + 56.0 * hash01(i, 15)
        draw_rect(Rect2(x, r.size.y - h, w, h), Color("14110e"))
        if hash01(i, 16) > 0.55:
            draw_colored_polygon(PackedVector2Array([Vector2(x - 1, r.size.y - h), Vector2(x + w * 0.5, r.size.y - h - 12), Vector2(x + w + 1, r.size.y - h)]), Color("14110e"))
        for wy in range(int(h / 11.0) - 1):
            for wx in range(int(w / 7.0)):
                if hash01(i * 31 + wy * 7 + wx, 17) > 0.8:
                    draw_rect(Rect2(x + 3 + wx * 7, r.size.y - h + 5 + wy * 11, 3, 5), Color(0.9, 0.62, 0.25, 0.9))
        x += w + 1.0
        i += 1
    # The tower: a tapering lattice with two arches.
    var tx: float = r.size.x * 0.34
    var top := Vector2(tx, r.size.y * 0.1)
    var feet_y: float = r.size.y - 4.0
    draw_colored_polygon(PackedVector2Array([top + Vector2(-2, 0), top + Vector2(2, 0), Vector2(tx + 24, feet_y), Vector2(tx - 24, feet_y)]), Color("0d0b09"))
    draw_arc(Vector2(tx, feet_y), 15.0, PI, TAU, 12, Color("5c5444"), 5.0)
    for k in 7:
        var y: float = r.size.y * (0.22 + 0.1 * k)
        var half: float = 3.0 + 3.1 * float(k + 1)
        draw_line(Vector2(tx - half, y), Vector2(tx + half, y), Color("5c5444"), 1.5)
    draw_line(top, top + Vector2(0, -14), INK, 2.0)
    # The tower is bent: it leans, and a fire burns at its foot.
    for k in 7:
        draw_circle(Vector2(tx + 20.0 + 9.0 * k, feet_y - 3.0 - 5.0 * sin(float(k) * 2.0)), 6.0 + 2.0 * hash01(k, 18), Color(0.95, 0.5, 0.15, 0.85))
        draw_circle(Vector2(tx + 20.0 + 9.0 * k, feet_y - 9.0), 3.0, Color(1.0, 0.8, 0.4, 0.9))
    # A tall walker standing over the roofs: a small body on long thin legs.
    var wx2: float = r.size.x * 0.72
    var hip := Vector2(wx2, r.size.y * 0.3)
    draw_colored_polygon(PackedVector2Array([hip + Vector2(-18, 0), hip + Vector2(14, -8), hip + Vector2(22, 6), hip + Vector2(-10, 12)]), Color("0c0a08"))
    draw_circle(hip + Vector2(-16, 2), 7.0, Color("0c0a08"))
    for leg in [[-10.0, -22.0], [10.0, 6.0], [20.0, 30.0]]:
        var knee := hip + Vector2(float(leg[0]) * 1.4, 28.0)
        draw_line(hip + Vector2(float(leg[0]), 8.0), knee, Color("0c0a08"), 3.0)
        draw_line(knee, Vector2(wx2 + float(leg[1]), r.size.y - 30.0), Color("0c0a08"), 2.5)
    draw_circle(hip + Vector2(-20, 2), 1.8, Color(1.0, 0.7, 0.25))
