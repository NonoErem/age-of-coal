extends RefCounted
## Railways: real track, laid tile by tile, from a gate at the edge of the map to your warehouses.
##
## Shipping is limited from the first day, and a railway is the only way to raise the limit.
## A gate (a railhead in map.json) is a fixed point on the map edge. Track on the tiles next to it, joined edge to edge,
## makes a line. A line that passes beside (within one tile of) one of your warehouses is *open*: it adds the gate's bonus
## to the number of units of each good you may ship a day, and every further warehouse on the same line adds a little more.
## Track is a building (kind "track"): it costs rails, has little health, and the creatures cut it like anything else.
## A damaged or destroyed tile breaks the line until it is repaired or laid again.

const Crisis = preload("res://sim/crisis.gd")


static func cfg(state) -> Dictionary:
    return state.data["balance"].get("shipping", {})


static func gates(state) -> Array:
    return state.data["map"].get("railheads", [])


static func gate_at(state, x: int, y: int) -> Dictionary:
    for g in gates(state):
        if int(g["x"]) == x and int(g["y"]) == y:
            return g
    return {}


static func gate_at_id(state, id: String) -> Dictionary:
    for g in gates(state):
        if str(g["id"]) == id:
            return g
    return {}


static func is_track(state, b: Dictionary) -> bool:
    return str(state.data["buildings"][b["type"]]["kind"]) == "track"


## Track that works: standing, not damaged.
static func _intact(state) -> Dictionary:
    var tiles: Dictionary = {}
    for b in state.buildings:
        if is_track(state, b) and not Crisis.is_damaged(state, b):
            tiles[state.tile_key(int(b["x"]), int(b["y"]))] = b
    return tiles


const _DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## The intact track joined to this gate, as tile_key -> building.
static func line_tiles(state, gate: Dictionary, intact: Dictionary = {}) -> Dictionary:
    if intact.is_empty():
        intact = _intact(state)
    var seen: Dictionary = {}
    var queue: Array = []
    var gx: int = int(gate["x"])
    var gy: int = int(gate["y"])
    for d in _DIRS:
        var k: String = state.tile_key(gx + d.x, gy + d.y)
        if intact.has(k) and not seen.has(k):
            seen[k] = intact[k]
            queue.append(Vector2i(gx + d.x, gy + d.y))
    while not queue.is_empty():
        var p: Vector2i = queue.pop_back()
        for d in _DIRS:
            var k2: String = state.tile_key(p.x + d.x, p.y + d.y)
            if intact.has(k2) and not seen.has(k2):
                seen[k2] = intact[k2]
                queue.append(Vector2i(p.x + d.x, p.y + d.y))
    return seen


## Warehouses standing beside a line.
static func stations(state, tiles: Dictionary) -> Array:
    var out: Array = []
    for b in state.buildings:
        if str(state.data["buildings"][b["type"]]["kind"]) != "storage" or Crisis.is_damaged(state, b):
            continue
        var near: bool = false
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if tiles.has(state.tile_key(int(b["x"]) + dx, int(b["y"]) + dy)):
                    near = true
        if near:
            out.append(b)
    return out


## How one gate stands: {gate, tiles (count), stations (count), open, bonus}.
static func status_of(state, gate: Dictionary, intact: Dictionary = {}) -> Dictionary:
    var tiles: Dictionary = line_tiles(state, gate, intact)
    var st: Array = stations(state, tiles)
    var c: Dictionary = cfg(state)
    var bonus: int = 0
    if not st.is_empty():
        bonus = int(gate["bonus"]) + (mini(st.size(), int(c.get("max_stations", 1))) - 1) * int(c.get("station_bonus", 0))
    return {"gate": gate, "tiles": tiles.size(), "stations": st.size(), "open": not st.is_empty(), "bonus": bonus}


static func all_status(state) -> Array:
    var intact: Dictionary = _intact(state)
    var out: Array = []
    for g in gates(state):
        out.append(status_of(state, g, intact))
    return out


## Units of each good a day that open lines add to the shipping limit.
static func shipping_bonus(state) -> int:
    var total: int = 0
    for s in all_status(state):
        total += int(s["bonus"])
    return total


## Which gate (id) joins this track tile, or "" if it is cut off. For drawing.
static func connected_gate(state, x: int, y: int) -> String:
    var intact: Dictionary = _intact(state)
    var key: String = state.tile_key(x, y)
    if not intact.has(key):
        return ""
    for g in gates(state):
        if line_tiles(state, g, intact).has(key):
            return str(g["id"])
    return ""


## Every intact tile that is joined to some gate: tile_key -> gate id. For drawing in one pass.
static func connected_map(state) -> Dictionary:
    var intact: Dictionary = _intact(state)
    var out: Dictionary = {}
    for g in gates(state):
        var t: Dictionary = line_tiles(state, g, intact)
        for k in t:
            if not out.has(k):
                out[k] = str(g["id"])
    return out
