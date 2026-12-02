extends RefCounted
## People: every building needs a crew to work, and runs in proportion to the crew it has.
##
## Two kinds of workers fill a crew:
## - your people: refugees housed in your shelters and fed with food. They earn no wage. Nobody lives with you before the landing.
## - hired workers: they come from the towns and are paid a wage. Before the landing you can hire as many as you want;
##   after it fewer come every year, and almost none to sites your defenses do not protect (see Crisis.hire_share).
## Crews are filled from your people first (defenses and searchlights first, then in the order things were built), then hired.
##
## Upkeep = maintenance (the share of the listed upkeep that is not wages, never cheaper)
##        + wages of the hired workers actually there (lowered by the invasion's wage drop on safe ground, Crisis.labour_discount).
## Before the landing every crew is fully hired, so upkeep is exactly the listed upkeep.
##
## Food lives only in granaries and spoils slowly. Your people eat a ration a day; hungry people leave, a share at a time.
## New refugees come to shelters that stand on defended ground, while there is room and food.

const Crisis = preload("res://sim/crisis.gd")

const PRIORITY_KINDS := ["defense", "light"]


static func cfg(state) -> Dictionary:
    return state.data["balance"].get("people", {})


static func crew_of(def: Dictionary) -> int:
    return int(def.get("crew", 0))


## Share of the empty places in a crew that hired workers fill at this tile (1 before the landing).
static func hire_share(state, x: int, y: int) -> float:
    return Crisis.hire_share(state, x, y)


## Fills every crew for today. Called at the start of a day, and whenever buildings change, so the interface is right.
static func staff(state) -> void:
    var free: int = state.people
    # Your people cannot work without a tool each; hired workers bring their own.
    var tools_left: int = maxi(0, int(floor((float(state.stock("tools")) - state.tool_carry) / tools_per_worker(state) + 0.0001))) if tools_needed(state) else (1 << 30)
    var defs: Dictionary = state.data["buildings"]
    var order: Array = []
    for b in state.buildings:
        if PRIORITY_KINDS.has(str(defs[b["type"]]["kind"])):
            order.append(b)
    for b in state.buildings:
        if not PRIORITY_KINDS.has(str(defs[b["type"]]["kind"])):
            order.append(b)
    # Worked out once for the whole loop (asking per building cost a large base a frame or two on every build).
    var rates: Array = Crisis.hire_rates(state)
    var landed: bool = Crisis.landed(state)
    var everyone: bool = not landed or Crisis.labour_cfg(state).is_empty()
    var smap: Dictionary = {} if everyone else Crisis.safety_map(state)
    var lo: float = float(rates[0])
    var hi: float = float(rates[1])
    for b in order:
        var def: Dictionary = state.def_of(b)
        var crew: int = crew_of(def)
        var yours: int = 0
        # Your people do not waste their days at a works you stopped or one waiting for repair.
        var working: bool = not bool(b.get("stopped", false)) and not (Crisis.is_damaged(state, b) and not Crisis.holds_post(str(def["kind"])))
        if working:
            yours = mini(mini(crew, free), tools_left)
            free -= yours
            tools_left -= yours
        var share: float = 1.0 if everyone else lo + (hi - lo) * float(smap.get(state.tile_key(int(b["x"]), int(b["y"])), 0.0))
        var hired: int = int(round(float(crew - yours) * share))
        b["crew_yours"] = yours
        b["crew_hired"] = hired
        if str(def["kind"]) == "shelter":
            if bool(b.get("stopped", false)):
                b["status"] = "stopped"
            elif not landed:
                b["status"] = "ready"
            else:
                b["status"] = "housing" if shelter_open(state, b) else "unsafe"


## Tools each of your people at work uses up in a day (balance.tools.per_worker_day; 0 in a relaxed test game).
static func tools_per_worker(state) -> float:
    return float(state.data["balance"].get("tools", {}).get("per_worker_day", 0.0))


## Does your own people's work take tools?
static func tools_needed(state) -> bool:
    return tools_per_worker(state) > 0.0


## Tools your people at work will use up today.
static func tools_today(state) -> int:
    if not tools_needed(state):
        return 0
    return int(ceil(float(at_work(state)) * tools_per_worker(state) - 0.0001))


static func at_work(state) -> int:
    var n: int = 0
    for b in state.buildings:
        n += int(b.get("crew_yours", 0))
    return n


## How your people stand today: {people, at_work, no_tools, no_job}.
## no_tools: there was a job for them but no tool; no_job: every place they could fill is taken (or there are none).
static func your_people(state) -> Dictionary:
    var open_jobs: int = 0
    for b in state.buildings:
        var def: Dictionary = state.def_of(b)
        if bool(b.get("stopped", false)) or (Crisis.is_damaged(state, b) and not Crisis.holds_post(str(def["kind"]))):
            continue
        open_jobs += crew_of(def)
    var work: int = at_work(state)
    var could: int = mini(state.people, open_jobs)
    var no_tools: int = maxi(0, could - work)
    return {"people": state.people, "at_work": work, "no_tools": no_tools, "no_job": maxi(0, state.people - work - no_tools)}


## Your people who stand idle for want of a tool.
static func toolless(state) -> int:
    return int(your_people(state)["no_tools"])


## Every one of your people at work wears out a share of a tool a day (balance.tools.per_worker_day; hired workers bring their own).
static func wear_tools(state) -> int:
    if not tools_needed(state):
        return 0
    state.tool_carry += float(at_work(state)) * tools_per_worker(state)
    var due: int = int(floor(state.tool_carry + 0.0001))
    var worn: int = mini(due, state.stock("tools"))
    # Only the part of a tool still in use carries to tomorrow. What could not be taken today (tools sold, built with,
    # or lost since the morning) is not owed: it used to pile up as a debt, taken all at once when tools came back,
    # and it held your people off work until then.
    state.tool_carry = clampf(state.tool_carry - float(due), 0.0, 0.9999)
    state.take("tools", worn, "your people")
    state.people_stats["worn"] = int(state.people_stats.get("worn", 0)) + worn
    return worn


## 0 to 1: how much of its crew a building has today.
static func crew_ratio(state, b: Dictionary) -> float:
    var crew: int = crew_of(state.def_of(b))
    if crew <= 0:
        return 1.0
    return clampf(float(int(b.get("crew_yours", 0)) + int(b.get("crew_hired", crew))) / float(crew), 0.0, 1.0)


## What a building's listed upkeep is multiplied by today: maintenance always, wages only for the hired workers there.
## `rates` and `smap` (Crisis.discount_rates and Crisis.safety_map) can be passed in by a loop over every building.
static func upkeep_mult(state, b: Dictionary, rates: Array = [], smap = null) -> float:
    var def: Dictionary = state.def_of(b)
    var w: float = float(cfg(state).get("wage_share", 0.8))
    var crew: int = crew_of(def)
    var hired_share: float = 1.0
    if crew > 0:
        hired_share = float(int(b.get("crew_hired", crew))) / float(crew)
    var wage_cut: float
    if rates.is_empty():
        wage_cut = Crisis.labour_discount(state, int(b["x"]), int(b["y"]))
    elif float(rates[2]) <= 0.0:
        wage_cut = 0.0
    else:
        wage_cut = minf(float(rates[2]), float(rates[0]) + float(rates[1]) * float(smap.get(state.tile_key(int(b["x"]), int(b["y"])), 0.0)))
    return (1.0 - w) + w * hired_share * (1.0 - wage_cut)


## Is this building at work today? (Not stopped by you, and not waiting for repair. Defenses keep working while damaged.)
static func working(state, b: Dictionary) -> bool:
    var def: Dictionary = state.data["buildings"][b["type"]]
    return not bool(b.get("stopped", false)) and not (Crisis.is_damaged(state, b) and not Crisis.holds_post(str(def["kind"])))


## Totals for the interface, counting only buildings at work today.
## places: workers they need. yours / hired: places filled by your people / by hired workers. empty: places nobody fills.
## people: your people (housed in shelters). at_work = yours. no_tools / no_job: your people idle, and why.
static func totals(state) -> Dictionary:
    var yours: int = 0
    var hired: int = 0
    var needed: int = 0
    for b in state.buildings:
        if not working(state, b):
            continue
        needed += crew_of(state.def_of(b))
        yours += int(b.get("crew_yours", 0))
        hired += int(b.get("crew_hired", 0))
    var yp: Dictionary = your_people(state)
    return {"people": state.people, "housing": housing(state), "yours": yours, "hired": hired, "needed": needed, "empty": maxi(0, needed - yours - hired),
        "idle": state.people - yours, "no_tools": int(yp["no_tools"]), "no_job": int(yp["no_job"]), "tools_today": tools_today(state)}


# ---------- housing and food ----------

## Places in shelters where refugees will stay: shelters you have not stopped, on ground a supplied defense protects.
## Places in shelters a supplied defense protects: where newcomers settle and where people stay.
static func housing(state) -> int:
    var total: int = 0
    for b in state.buildings:
        var def: Dictionary = state.data["buildings"][b["type"]]
        if str(def["kind"]) == "shelter" and shelter_open(state, b):
            total += int(def.get("housing", 0))
    return total


## Places under a roof, protected or not (shelters not stopped). People without one leave at once;
## people in an unprotected shelter leave a share at a time (balance.people.unsafe_leave_share).
static func roofs(state) -> int:
    var total: int = 0
    for b in state.buildings:
        var def: Dictionary = state.data["buildings"][b["type"]]
        if str(def["kind"]) == "shelter" and not bool(b.get("stopped", false)):
            total += int(def.get("housing", 0))
    return total


static func shelter_open(state, b: Dictionary) -> bool:
    return not bool(b.get("stopped", false)) and Crisis.safety(state, int(b["x"]), int(b["y"])) > 0.0


## Food a day for everybody you house.
static func daily_ration(state) -> float:
    return float(state.people) * float(cfg(state).get("ration", 0.1))


## Days your food lasts at today's ration (-1: nobody to feed).
static func food_days(state) -> int:
    var r: float = daily_ration(state)
    if r <= 0.0:
        return -1
    return int(floor(float(state.stock("food")) / r))


## Granary goods spoil a little every day (fractions carry over, so small stocks spoil too).
## Food spoils at the rate of the granary it is kept in. It goes to the best granaries first (the lowest spoilage),
## so a Sealed silo keeps its share with no loss at all. Any beyond the granaries spoils at balance.people.spoil_per_day.
static func spoil(state) -> int:
    var lost: int = 0
    for id in state.data["resources"]:
        if str(state.data["resources"][id].get("store", "")) != "granary" or state.stock(id) <= 0:
            continue
        var acc: float = float(state.spoil_carry.get(id, 0.0)) + spoil_rate_units(state, state.stock(id))
        var whole: int = mini(int(floor(acc + 1e-9)), state.stock(id))
        state.spoil_carry[id] = acc - float(whole)
        state.take(id, whole, "spoiled")
        lost += whole
    return lost


## Units of `stored` food expected to spoil in a day, granary by granary.
static func spoil_rate_units(state, stored: int) -> float:
    var stores: Array = []   # [rate, capacity]
    for b in state.buildings:
        var def: Dictionary = state.def_of(b)
        if str(def["kind"]) == "granary":
            stores.append([float(def.get("spoil_per_day", cfg(state).get("spoil_per_day", 0.0))), int(def.get("food_capacity", 0))])
    stores.sort_custom(func(a, b2): return float(a[0]) < float(b2[0]))
    var left: int = stored
    var units: float = 0.0
    for st in stores:
        var n: int = mini(left, int(st[1]))
        units += float(n) * float(st[0])
        left -= n
        if left <= 0:
            break
    if left > 0:
        units += float(left) * float(cfg(state).get("spoil_per_day", 0.0))
    return units


## The end of the day for your people: food spoils, they eat, the hungry and the homeless leave, newcomers arrive.
static func run_day(state) -> void:
    var c: Dictionary = cfg(state)
    wear_tools(state)
    var spoiled: int = spoil(state)
    state.people_stats["spoiled"] = int(state.people_stats.get("spoiled", 0)) + spoiled
    # Eating.
    if state.people > 0:
        state.ration_carry += daily_ration(state)
        var need: int = int(floor(state.ration_carry))
        var eaten: int = mini(need, state.stock("food"))
        state.take("food", eaten, "eaten")
        state.ration_carry -= float(eaten)
        if eaten < need:
            # Nobody lets debt pile up: what was not eaten is gone, and some people leave.
            state.ration_carry = 0.0
            var unfed: float = float(need - eaten) / float(c.get("ration", 0.1))
            var leave: int = mini(state.people, int(ceil(unfed * float(c.get("hunger_leave", 0.25)))))
            state.people -= leave
            state.people_stats["left"] = int(state.people_stats.get("left", 0)) + leave
            if not bool(state.people_flags.get("hungry", false)):
                state.people_news.append({"kind": "hungry", "left": leave})
            state.people_flags["hungry"] = true
        else:
            state.people_flags["hungry"] = false
    # Room. People whose shelter was destroyed (or stopped) have no roof and go at once.
    var room: int = housing(state)
    var roof: int = roofs(state)
    if state.people > roof:
        var gone: int = state.people - roof
        state.people = roof
        state.people_stats["left"] = int(state.people_stats.get("left", 0)) + gone
        state.people_news.append({"kind": "homeless", "left": gone})
    # People in shelters no supplied defense protects any more (the guns ran out of ammunition, or were lost)
    # leave a share a day, not all at once: there is time to bring munitions or build a defense.
    if state.people > room:
        var scared: int = state.people - room
        var leave2: int = mini(scared, int(ceil(float(scared) * float(c.get("unsafe_leave_share", 0.1)))))
        state.people -= leave2
        state.people_stats["left"] = int(state.people_stats.get("left", 0)) + leave2
        if not bool(state.people_flags.get("unsafe", false)):
            state.people_news.append({"kind": "unsafe", "left": leave2, "scared": scared})
        state.people_flags["unsafe"] = true
    elif bool(state.people_flags.get("unsafe", false)):
        state.people_flags["unsafe"] = false
        if state.people > 0:
            state.people_news.append({"kind": "safe_again", "count": state.people})
    _warn_ammo(state)
    # Newcomers: only once the creatures have landed, and only while there is food to share.
    if Crisis.landed(state) and room > state.people and state.stock("food") > 0:
        var free: int = room - state.people
        var come: int = mini(free, maxi(int(c.get("arrivals_min", 1)), int(ceil(float(free) * float(c.get("arrivals_share", 0.1))))))
        state.people += come
        state.people_stats["arrived"] = int(state.people_stats.get("arrived", 0)) + come
        if not bool(state.people_flags.get("first", false)):
            state.people_flags["first"] = true
            state.people_news.append({"kind": "first", "count": come})
        if state.people >= room and not bool(state.people_flags.get("full", false)):
            state.people_news.append({"kind": "full", "count": state.people})
        state.people_flags["full"] = state.people >= room
    elif state.people < room:
        state.people_flags["full"] = false


## Munitions running low while the guns fire: say how many days are left, once, before the shelters lose their protection.
static func _warn_ammo(state) -> void:
    var used: int = 0
    var ammo_goods: Array = []
    for id in state.data["buildings"]:
        for res in state.data["buildings"][id].get("ammo", {}):
            if not ammo_goods.has(res):
                ammo_goods.append(res)
    for res in ammo_goods:
        used -= int(state.flows.get(res, {}).get("ammunition", 0))
    if used <= 0:
        return
    var stock: int = 0
    for res in ammo_goods:
        stock += state.stock(res)
    var days: int = int(floor(float(stock) / float(used)))
    if days < int(cfg(state).get("ammo_warn_days", 5)):
        if not bool(state.people_flags.get("ammo_low", false)):
            state.people_flags["ammo_low"] = true
            state.people_news.append({"kind": "ammo_low", "days": days, "used": used, "stock": stock})
    elif days >= 2 * int(cfg(state).get("ammo_warn_days", 5)):
        state.people_flags["ammo_low"] = false


static func to_dict(state) -> Dictionary:
    return {"people": state.people, "tool_carry": state.tool_carry, "ration_carry": state.ration_carry, "spoil_carry": state.spoil_carry.duplicate(),
        "stats": state.people_stats.duplicate(), "flags": state.people_flags.duplicate()}


static func load_dict(state, d: Dictionary) -> void:
    state.people = maxi(0, int(d.get("people", 0)))
    state.ration_carry = float(d.get("ration_carry", 0.0))
    state.tool_carry = clampf(float(d.get("tool_carry", 0.0)), 0.0, 0.9999)   # older saves could hold a large unpaid debt
    state.spoil_carry = {}
    for id in d.get("spoil_carry", {}):
        state.spoil_carry[id] = float(d["spoil_carry"][id])
    state.people_stats = {}
    for k in d.get("stats", {}):
        state.people_stats[k] = int(d["stats"][k])
    state.people_flags = {}
    for k in d.get("flags", {}):
        state.people_flags[k] = bool(d["flags"][k])


static func reset(state) -> void:
    state.people = 0
    state.ration_carry = 0.0
    state.tool_carry = 0.0
    state.spoil_carry = {}
    state.people_stats = {"arrived": 0, "left": 0, "spoiled": 0, "worn": 0}
    state.people_flags = {}
