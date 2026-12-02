extends RefCounted
## The landscape under the map: meadows, ploughed fields, woods and hills, a river and country roads, and the soot
## that spreads round mines and works. Purely a picture: it changes nothing in the rules.
##
## Everything is made from the map's size and positions, with fixed seeds, so the land is the same on every start
## and every machine. Deposits, railheads and the start area are kept clear of woods, hills and the river.
## Pure functions and one cached result per map size: tests/terrain_test.gd checks them without drawing.

const MEADOW := 0
const FIELD := 1
const WOOD := 2
const HILL := 3

const CELL := 6                      # pixels per tile in the base picture (colours are blended between tiles)
const SEED := 1925
const RIVER_TRIES := 80
const ROAD_TRIES := 40
const START_CLEAR := 4               # no woods or hills this close to where the view starts
const BRIDGE_REACH := 0.62          # a road this close to the river's middle (in tiles) is on a bridge
const MAX_BRIDGE := 3.0              # a bridge longer than this (in tiles, with its approaches) means the road runs along the water
const SOOT_REACH := 2.3              # how far, in tiles, works darken the ground

const BASE := {
    MEADOW: Color("b8bf8f"),
    FIELD: Color("d0bb7c"),
    WOOD: Color("86a06a"),
    HILL: Color("b9ae92"),
}

static var _cache: Dictionary = {}


# ---------- hashing and noise ----------

static func hash2(x: int, y: int, s: int = 0) -> int:
    var h: int = (x * 73856093) ^ (y * 19349663) ^ (s * 83492791)
    h = (h ^ (h >> 13)) * 1274126177
    h = h ^ (h >> 16)
    return h & 0x7fffffff


static func unit(x: int, y: int, s: int = 0) -> float:
    return float(hash2(x, y, s) % 10000) / 10000.0


static func vnoise(x: float, y: float, s: int) -> float:
    var xi: int = floori(x)
    var yi: int = floori(y)
    var fx: float = x - float(xi)
    var fy: float = y - float(yi)
    fx = fx * fx * (3.0 - 2.0 * fx)
    fy = fy * fy * (3.0 - 2.0 * fy)
    var a: float = lerpf(unit(xi, yi, s), unit(xi + 1, yi, s), fx)
    var b: float = lerpf(unit(xi, yi + 1, s), unit(xi + 1, yi + 1, s), fx)
    return lerpf(a, b, fy)


static func fbm(x: float, y: float, s: int) -> float:
    return vnoise(x, y, s) * 0.65 + vnoise(x * 2.1, y * 2.1, s + 7) * 0.35


# ---------- the land ----------

## The entries of map.json's "deposits" or "railheads", whether the loader kept them as a list or keyed by id.
static func entries(v: Variant) -> Array:
    return v.values() if typeof(v) == TYPE_DICTIONARY else v


## The land of a map ({"width", "height", "deposits", "railheads", "start_view"}), made once per map.
static func of(map: Dictionary) -> Dictionary:
    var key: String = "%d,%d,%d,%d" % [int(map["width"]), int(map["height"]), entries(map["deposits"]).size(), entries(map["railheads"]).size()]
    if not _cache.has(key):
        _cache[key] = _make(map)
    return _cache[key]


static func kind_at(land: Dictionary, x: int, y: int) -> int:
    if x < 0 or y < 0 or x >= int(land["w"]) or y >= int(land["h"]):
        return MEADOW
    return int((land["kinds"] as PackedByteArray)[y * int(land["w"]) + x])


## Points that the river and roads keep away from, in tile coordinates (centres of tiles).
static func obstacles(map: Dictionary) -> Array:
    var out: Array = []
    for d in entries(map["deposits"]):
        out.append(Vector2(float(d["x"]) + 0.5, float(d["y"]) + 0.5))
    for r in entries(map["railheads"]):
        out.append(Vector2(float(r["x"]) + 0.5, float(r["y"]) + 0.5))
    var sv: Array = map["start_view"]
    out.append(Vector2(float(sv[0]) + 0.5, float(sv[1]) + 0.5))
    return out


## How close a line comes to the nearest obstacle (bigger is clearer).
static func clearance(line: PackedVector2Array, obs: Array, skip_ends: float = 0.0) -> float:
    var best: float = 1e9
    for p in line:
        for o in obs:
            var d: float = p.distance_to(o)
            if d < best and (skip_ends <= 0.0 or d > skip_ends):
                best = d
    return best


static func _make(map: Dictionary) -> Dictionary:
    var w: int = int(map["width"])
    var h: int = int(map["height"])
    var kinds := PackedByteArray()
    kinds.resize(w * h)
    for y in h:
        for x in w:
            var hgt: float = fbm(float(x) * 0.16, float(y) * 0.16, SEED + 1)
            var moist: float = fbm(float(x) * 0.12 + 30.0, float(y) * 0.12 + 11.0, SEED + 2)
            var k: int = MEADOW
            if hgt > 0.67:
                k = HILL
            elif moist > 0.58 and hgt < 0.6:
                k = WOOD
            elif unit(x / 4, y / 3, SEED + 3) < 0.5 and moist < 0.6 and hgt < 0.62:
                k = FIELD
            kinds[y * w + x] = k
    # Keep the useful places clear: next to every deposit and railhead, and around where you start.
    var keep: Array = []
    for d in entries(map["deposits"]):
        keep.append([int(d["x"]), int(d["y"]), 1, true])
    for r in entries(map["railheads"]):
        keep.append([int(r["x"]), int(r["y"]), 1, true])
    var sv: Array = map["start_view"]
    keep.append([int(sv[0]), int(sv[1]), START_CLEAR, false])
    for kp in keep:
        for y in range(maxi(0, kp[1] - kp[2]), mini(h - 1, kp[1] + kp[2]) + 1):
            for x in range(maxi(0, kp[0] - kp[2]), mini(w - 1, kp[0] + kp[2]) + 1):
                var cur: int = int(kinds[y * w + x])
                if bool(kp[3]) or cur == WOOD or cur == HILL:
                    kinds[y * w + x] = MEADOW
    var obs: Array = obstacles(map)
    var river: PackedVector2Array = _river(w, h, obs)
    var roads: Array = []
    var gates: Array = entries(map["railheads"])
    # Gates sit on the edge of the ground you can build on (map.margin tiles in); the roads come in from the map's edge through them.
    var m: float = float(map.get("margin", 0))
    var west: Vector2 = Vector2(m + 0.5, float(sv[1]) + 0.5)
    var east: Vector2 = Vector2(float(w) - m - 0.5, float(sv[1]) + 0.5)
    for g in gates:
        var gp := Vector2(float(g["x"]) + 0.5, float(g["y"]) + 0.5)
        if gp.x < m + 1.0:
            west = gp
        elif gp.x > float(w) - m - 1.5:
            east = gp
    var mid_y: float = (west.y + east.y) * 0.5
    roads.append(_road([Vector2(0.0, west.y), west, Vector2(float(w) * 0.5, mid_y), east, Vector2(float(w), east.y)], obs, 11, river))
    for g in gates:
        var gp2 := Vector2(float(g["x"]) + 0.5, float(g["y"]) + 0.5)
        if gp2.y < m + 1.0:
            roads.append(_road([Vector2(gp2.x, 0.0), gp2, Vector2(gp2.x, float(h) * 0.25), Vector2(gp2.x + 1.0, mid_y)], obs, 17, river))
    # Per tile colours, a little varied, for the base picture.
    var colors := PackedColorArray()
    colors.resize(w * h)
    for y in h:
        for x in w:
            var c: Color = BASE[int(kinds[y * w + x])]
            var v: float = (fbm(float(x) * 0.5, float(y) * 0.5, SEED + 9) - 0.5) * 0.14
            colors[y * w + x] = Color(c.r + v, c.g + v, c.b + v * 0.8)
    var bridges: Array = []
    for road in roads:
        bridges.append_array(_bridges(road, river))
    return {"w": w, "h": h, "kinds": kinds, "colors": colors, "river": river, "roads": roads, "bridges": bridges}


## Distance from a point to a line (a series of points), in tiles.
static func distance_to_line(p: Vector2, line: PackedVector2Array) -> float:
    var best: float = 1e9
    for i in line.size() - 1:
        var a: Vector2 = line[i]
        var ab: Vector2 = line[i + 1] - a
        var l2: float = ab.length_squared()
        var t: float = 0.0 if l2 <= 0.0 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
        best = minf(best, p.distance_to(a + ab * t))
    return best


## Where a road meets the river it needs a bridge: every stretch of road over or close to the water, plus a few
## points of firm ground on each side. Returns one point series for each bridge.
static func _bridges(road: PackedVector2Array, river: PackedVector2Array) -> Array:
    var out: Array = []
    var over := PackedByteArray()
    over.resize(road.size())
    for i in road.size():
        over[i] = 1 if distance_to_line(road[i], river) < BRIDGE_REACH else 0
    var i: int = 0
    while i < road.size():
        if over[i] == 0:
            i += 1
            continue
        var j: int = i
        while j + 1 < road.size() and over[j + 1] == 1:
            j += 1
        var from: int = maxi(0, i - 3)
        var to: int = mini(road.size() - 1, j + 3)
        out.append(road.slice(from, to + 1))
        i = j + 1
    return out


## A river from the top edge to the bottom edge: the best of several wandering tries, the one that keeps clear of deposits.
static func _river(w: int, h: int, obs: Array) -> PackedVector2Array:
    var best: PackedVector2Array = PackedVector2Array()
    var best_clear: float = -1.0
    for t in RIVER_TRIES:
        var pts: Array = []
        var x: float = float(w) * (0.30 + 0.45 * unit(t, 1, SEED + 20))
        var step: float = 3.0
        var rows: int = ceili(float(h) / step)
        for i in rows + 1:
            pts.append(Vector2(clampf(x, 1.0, float(w) - 1.0), minf(float(i) * step, float(h))))
            x += (unit(t, i, SEED + 21) - 0.5) * 6.0
        var line: PackedVector2Array = smooth(pts, 6)
        var c: float = clearance(line, obs)
        if c > best_clear:
            best_clear = c
            best = line
    return best


## A winding road through the given points: the best of several tries by clearance from deposits (ends excepted).
## `via`: the points the road goes through; the first two and the last two (map edge, then gate) are kept exactly.
static func _road(via: Array, obs: Array, salt: int, river: PackedVector2Array) -> PackedVector2Array:
    var fixed: Array = [1]
    if via.size() >= 5:
        fixed.append(via.size() - 2)
    var best: PackedVector2Array = PackedVector2Array()
    var best_clear: float = -1.0
    var best_short: bool = false
    for t in ROAD_TRIES:
        var pts: Array = []
        for i in via.size():
            var p: Vector2 = via[i]
            if i > 0 and i < via.size() - 1 and not fixed.has(i):
                p += Vector2((unit(t, i, SEED + salt) - 0.5) * 5.0, (unit(t, i, SEED + salt + 1) - 0.5) * 7.0)
            pts.append(p)
        # extra wiggle points between the given ones
        var dense: Array = []
        for i in pts.size() - 1:
            dense.append(pts[i])
            var mid: Vector2 = (pts[i] as Vector2).lerp(pts[i + 1], 0.5)
            if i == 0 or i == pts.size() - 2:
                dense.append(mid)  # straight in from the edge to the gate
                continue
            dense.append(mid + Vector2((unit(t, i, SEED + salt + 2) - 0.5) * 3.0, (unit(t, i, SEED + salt + 3) - 0.5) * 3.0))
        dense.append(pts[pts.size() - 1])
        var line: PackedVector2Array = resample(smooth(dense, 6), 0.3)
        # Prefer roads that cross the river on a short bridge (head on, not along the water).
        var short: bool = true
        for br in _bridges(line, river):
            short = short and bridge_length(br) <= MAX_BRIDGE
        var c: float = clearance(line, obs, 1.2)
        if (short and not best_short) or (short == best_short and c > best_clear):
            best_clear = c
            best = line
            best_short = short
    return best


## The same line with points no further apart than `step` tiles, so no stretch of it can skip over the river.
static func resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
    var out := PackedVector2Array()
    for i in line.size() - 1:
        var a: Vector2 = line[i]
        var b: Vector2 = line[i + 1]
        var n: int = maxi(1, int(ceil(a.distance_to(b) / step)))
        for k in n:
            out.append(a.lerp(b, float(k) / float(n)))
    if line.size() > 0:
        out.append(line[line.size() - 1])
    return out


## How long a bridge is, in tiles.
static func bridge_length(br: PackedVector2Array) -> float:
    var l: float = 0.0
    for i in range(1, br.size()):
        l += br[i].distance_to(br[i - 1])
    return l


## Catmull-Rom curve through the points, `per` samples between each pair.
static func smooth(pts: Array, per: int) -> PackedVector2Array:
    var out := PackedVector2Array()
    var n: int = pts.size()
    for i in n - 1:
        var p0: Vector2 = pts[maxi(i - 1, 0)]
        var p1: Vector2 = pts[i]
        var p2: Vector2 = pts[i + 1]
        var p3: Vector2 = pts[mini(i + 2, n - 1)]
        for k in per:
            var t: float = float(k) / float(per)
            out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
    out.append(pts[n - 1])
    return out


# ---------- pictures ----------

## The base picture of the land: one soft colour per tile, blended between tiles, with a fine grain like paper.
static func base_texture(land: Dictionary) -> ImageTexture:
    var w: int = int(land["w"])
    var h: int = int(land["h"])
    var colors: PackedColorArray = land["colors"]
    var img := Image.create(w * CELL, h * CELL, false, Image.FORMAT_RGB8)
    for py in h * CELL:
        var gy: float = (float(py) + 0.5) / float(CELL) - 0.5
        var y0: int = clampi(floori(gy), 0, h - 1)
        var y1: int = clampi(y0 + 1, 0, h - 1)
        var fy: float = clampf(gy - float(floori(gy)), 0.0, 1.0)
        for px in w * CELL:
            var gx: float = (float(px) + 0.5) / float(CELL) - 0.5
            var x0: int = clampi(floori(gx), 0, w - 1)
            var x1: int = clampi(x0 + 1, 0, w - 1)
            var fx: float = clampf(gx - float(floori(gx)), 0.0, 1.0)
            var top: Color = colors[y0 * w + x0].lerp(colors[y0 * w + x1], fx)
            var bot: Color = colors[y1 * w + x0].lerp(colors[y1 * w + x1], fx)
            var c: Color = top.lerp(bot, fy)
            var g: float = (unit(px, py, 5) - 0.5) * 0.035
            img.set_pixel(px, py, Color(c.r + g, c.g + g, c.b + g))
    return ImageTexture.create_from_image(img)


# ---------- soot ----------

## How dark the ground is round the works, 0..1 for each tile (index y * width + x). Mines count a little, factories more,
## furnaces most; the soot stays when a works is stopped: the land remembers.
static func soot(state, w: int, h: int) -> PackedFloat32Array:
    var out := PackedFloat32Array()
    out.resize(w * h)
    var defs: Dictionary = state.data["buildings"]
    for b in state.buildings:
        var def: Dictionary = defs[b["type"]]
        var kind: String = str(def["kind"])
        var weight: float = 0.0
        if kind == "extractor":
            weight = 0.7
        elif kind == "factory":
            weight = 1.4 if str(def.get("sound", "")) == "furnace" else 0.9
        if weight <= 0.0:
            continue
        var bx: int = int(b["x"])
        var by: int = int(b["y"])
        var reach: int = ceili(SOOT_REACH)
        for y in range(maxi(0, by - reach), mini(h - 1, by + reach) + 1):
            for x in range(maxi(0, bx - reach), mini(w - 1, bx + reach) + 1):
                var d: float = Vector2(float(x - bx), float(y - by)).length()
                if d < SOOT_REACH:
                    var f: float = 1.0 - d / SOOT_REACH
                    out[y * w + x] += weight * f * f * 0.6
    for i in out.size():
        out[i] = minf(1.0, out[i])
    return out


static func soot_texture(s: PackedFloat32Array, w: int, h: int) -> ImageTexture:
    var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
    for y in h:
        for x in w:
            img.set_pixel(x, y, Color(0.22, 0.18, 0.14, s[y * w + x] * 0.6))
    return ImageTexture.create_from_image(img)
