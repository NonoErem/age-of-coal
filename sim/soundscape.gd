extends RefCounted
## What the land sounds like: a pure function of the game state and of the part of the map on screen.
## The audio player (game/audio.gd) only follows these numbers, so the mix can be tested without hearing it.
##
## Loops, each 0..1:
##   wind       always there; louder over empty land, a little rougher once the siege starts
##   mines      running mines and quarries
##   furnace    running coke ovens, furnaces, steelworks, smelters ("sound": "furnace" in buildings.json)
##   mill       the other running works: rolling mill, workshop, machine shop, munitions
##   rail       open railway lines
##   drone      the tension of the crisis: rises with the phase and with creatures about
##   hum        lit searchlights, at night
##   creatures  creatures on the map
## A stopped, idle or damaged building makes no sound: quiet means something.
## Buildings on screen count fully, the rest of the map a little, so zooming onto the mines sounds like the mines.

const Crisis = preload("res://sim/crisis.gd")
const Rails = preload("res://sim/rails.gd")

const LOOPS := ["wind", "mines", "furnace", "mill", "rail", "drone", "hum", "creatures"]
const OFF_SCREEN := 0.3        # weight of a building off screen
const OFF_SCREEN_CREATURE := 0.25
const DRONE_BY_PHASE := {"peace": 0.0, "warning": 0.2, "invasion": 0.4, "siege": 0.55, "collapse": 0.7}
const RUNNING := ["running"]


## 0 for nothing, rising quickly then levelling off: three running works are already a busy sound.
static func level(n: float, k: float = 3.0) -> float:
    return 0.0 if n <= 0.0 else 1.0 - exp(-n / k)


## Which loop a building feeds when it runs ("" for none).
static func voice_of(def: Dictionary) -> String:
    var kind: String = str(def.get("kind", ""))
    if kind == "extractor":
        return "mines"
    if kind == "factory":
        return str(def.get("sound", "mill"))
    return ""


## Which one-shot a defense fires with.
static func gun_of(def: Dictionary) -> String:
    return str(def.get("sound", "mg_burst")) if str(def.get("kind", "")) == "defense" else ""


static func _weight(view: Rect2i, x: int, y: int, off: float) -> float:
    if view.size.x <= 0 or view.size.y <= 0:
        return 1.0   # no view given: the whole map counts
    return 1.0 if view.has_point(Vector2i(x, y)) else off


## The volume of each loop, 0..1. view is the range of tiles on screen (an empty Rect2i means the whole map).
static func mix(state, view: Rect2i = Rect2i()) -> Dictionary:
    var defs: Dictionary = state.data["buildings"]
    var busy := {"mines": 0.0, "furnace": 0.0, "mill": 0.0}
    var lights: float = 0.0
    var has_track: bool = false
    for b in state.buildings:
        var def: Dictionary = defs[b["type"]]
        var kind: String = str(def["kind"])
        if kind == "track":
            has_track = true
            continue
        if bool(b.get("stopped", false)):
            continue
        var st: String = str(b.get("status", ""))
        var v: String = voice_of(def)
        if v != "" and RUNNING.has(st) and busy.has(v):
            busy[v] += _weight(view, int(b["x"]), int(b["y"]), OFF_SCREEN)
        elif kind == "light" and st == "lit":
            lights += _weight(view, int(b["x"]), int(b["y"]), OFF_SCREEN)
    var out := {}
    for v in busy:
        out[v] = 0.8 * level(busy[v])
    # Railways: open lines, louder when their track is on screen.
    var rail: float = 0.0
    if has_track:
        var open_lines: int = 0
        for s in Rails.all_status(state):
            if bool(s["open"]):
                open_lines += 1
        if open_lines > 0:
            var seen: int = 0
            for k in Rails.connected_map(state):
                var xy: PackedStringArray = str(k).split(",")
                if xy.size() == 2 and _weight(view, int(xy[0]), int(xy[1]), 0.0) >= 1.0:
                    seen += 1
            rail = 0.6 * level(open_lines * 1.5 + seen / 6.0)
    out["rail"] = rail
    var industry: float = maxf(out["mines"], maxf(out["furnace"], out["mill"]))
    # The crisis.
    var phase_id: String = str(Crisis.phase(state).get("id", "peace")) if Crisis.enabled(state) else "peace"
    var creatures: float = 0.0
    for a in state.aliens:
        creatures += _weight(view, int(a["x"]), int(a["y"]), OFF_SCREEN_CREATURE)
    var dark: float = Crisis.darkness(state) if Crisis.enabled(state) else 0.0
    out["drone"] = clampf(float(DRONE_BY_PHASE.get(phase_id, 0.0)) + 0.15 * level(float(state.aliens.size()), 4.0), 0.0, 0.85)
    out["creatures"] = 0.8 * level(creatures, 2.0)
    out["hum"] = 0.5 * level(lights, 2.0) * dark
    out["wind"] = clampf(0.55 - 0.3 * industry + (0.1 if phase_id == "siege" or phase_id == "collapse" else 0.0), 0.15, 0.7)
    return out


## The one-shot sounds of the day that has just passed: guns that fired, buildings lost, creatures landing.
## Returns name -> how many times (the player caps and spreads them).
static func day_sounds(state) -> Dictionary:
    var out := {}
    var defs: Dictionary = state.data["buildings"]
    for b in state.buildings:
        var def: Dictionary = defs[b["type"]]
        if str(b.get("status", "")) == Crisis.STATUS_FIRING and not bool(b.get("stopped", false)):
            var g: String = gun_of(def)
            if g != "":
                out[g] = int(out.get(g, 0)) + 1
    for n in state.alien_news:
        match str(n.get("kind", "")):
            "destroyed":
                out["crash"] = int(out.get("crash", 0)) + 1
            "sighting":
                out["screech"] = int(out.get("screech", 0)) + 1
    return out
