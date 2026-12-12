extends RefCounted
## The whole game state: clock, wallet, inventory, market, map, buildings, seeded RNG.
## The UI sends commands (buy, sell, build, advance_day) and reads state. It never edits state directly.
## Money is in integer cents.

const Market = preload("res://sim/market.gd")
const Production = preload("res://sim/production.gd")
const Contracts = preload("res://sim/contracts.gd")
const MarketEvents = preload("res://sim/market_events.gd")
const StandingOrders = preload("res://sim/standing_orders.gd")
const Companies = preload("res://sim/companies.gd")
const Survey = preload("res://sim/survey.gd")
const Rules = preload("res://sim/rules.gd")
const Crisis = preload("res://sim/crisis.gd")
const People = preload("res://sim/people.gd")
const Rails = preload("res://sim/rails.gd")
const SAVE_VERSION := 13
const HISTORY_DAYS := 120

signal day_advanced(day: int)

var data: Dictionary
var rng := RandomNumberGenerator.new()
var seed_value: int = 0
var day: int = 1
var money_cents: int = 0
var inventory: Dictionary = {}
var market
var buildings: Array = []        # each: {uid, type, x, y, deposit_id, status, missing, carry}
var deposits: Dictionary = {}    # deposit id -> {"remaining": int}
var revealed: Dictionary = {}    # deposit id -> true, for every deposit the player can see (see survey.gd)
var survey_tiles: Dictionary = {}  # "x,y" -> deepest survey level done on that tile
var survey_stats: Dictionary = {"surveys": 0, "spent_cents": 0, "found": 0}
var tile_owner: Dictionary = {}  # "x,y" -> building uid
var next_uid: int = 1
var last_report: Dictionary = {}
## The stock ledger: every unit that comes in or goes out, by cause, so the Production tab can explain each change.
## `flows` gathers from the end of the last day (your own trades in between count towards the next day);
## at the end of a day it becomes `last_flows`, with the stock at its start and end. Not saved.
var flows: Dictionary = {}         # resource -> {cause: signed units}
var last_flows: Dictionary = {}
var last_flow_start: Dictionary = {}
var last_flow_end: Dictionary = {}
var _flow_start: Dictionary = {}
## Caches for speed (sim/crisis.gd): the safety of each tile, and what it was worked out from.
var safety_cache: Dictionary = {}
var safety_cache_sig: Array = []
var stop_version: int = 0   # goes up whenever a building is stopped or restarted
var contract_rng := RandomNumberGenerator.new()  # separate stream: contracts never disturb market prices
var board: Array = []              # offers waiting to be accepted
var active_contracts: Array = []
var contract_next_id: int = 1
var contract_stats: Dictionary = {"completed": 0, "failed": 0, "earned_cents": 0, "penalties_cents": 0}
var news: Array = []               # what happened to contracts today (not saved)
var event_rng := RandomNumberGenerator.new()  # separate stream for market events
var market_events: Dictionary = {"upcoming": [], "active": [], "past": [], "last_end": {}, "next_uid": 1}
var event_news: Array = []         # market events announced, started, ended today (not saved)
var standing_orders: Array = []    # automatic daily buying or selling the player has asked for
var order_next_id: int = 1
var rules: Array = []              # automation rules (see rules.gd)
var rule_next_id: int = 1
var rule_news: Array = []          # what the rules want the player to know today (not saved)
var order_news: Array = []         # what the standing orders want the player to know today (not saved)
var events: Array = []             # factories paused/resumed, mines depleted today (not saved)
var rivals: Dictionary = {}        # company id -> {cash, strength, status, owned, ...} (see companies.gd)
var rival_rng := RandomNumberGenerator.new()  # separate stream: rivals taking offers never disturb prices or offers
var rival_news: Array = []         # what the rival companies did today (not saved)
var rival_stats: Dictionary = {"dividends_cents": 0, "bought": 0, "wiped_out": 0, "offers_taken": 0}
var aliens: Array = []             # creatures on the map (see crisis.gd)
var alien_next_id: int = 1
var alien_rng := RandomNumberGenerator.new()  # separate stream: the invasion never disturbs prices or offers
var alien_news: Array = []         # what the crisis and the creatures did today (not saved)
var crisis_stats: Dictionary = {}
var ruins: Array = []              # where buildings were destroyed: [{"x", "y", "day", "type"}], a scorched patch and, for a while, fire (see crisis.gd)
var people: int = 0                # your people: refugees housed in shelters (see people.gd)
var tool_carry: float = 0.0        # fraction of a tool worn out, carried to the next day
var ration_carry: float = 0.0      # fraction of a ration owed, carried to the next day
var spoil_carry: Dictionary = {}   # resource id -> fraction of a unit spoiled, carried over
var people_stats: Dictionary = {"arrived": 0, "left": 0, "spoiled": 0}
var people_flags: Dictionary = {}  # so news is said once: hungry, full, first
var people_news: Array = []        # what happened to your people today (not saved)
var history: Dictionary = {}       # resource id -> end-of-day spot prices in cents, newest last
var _deposit_tiles: Dictionary = {}  # "x,y" -> deposit id


func _init(game_data: Dictionary, p_seed: int = 12345) -> void:
    data = game_data
    seed_value = p_seed
    rng.seed = p_seed
    contract_rng.seed = p_seed + 7919
    event_rng.seed = p_seed + 104729
    rival_rng.seed = p_seed + 1299709
    var balance: Dictionary = data["balance"]
    money_cents = int(balance["start_money_cents"])
    var start: Dictionary = balance.get("start_inventory", {})
    for id in start:
        inventory[id] = int(start[id])
    market = Market.new(data["resources"], balance)
    Companies.setup(self)
    var map_deposits: Dictionary = data["map"]["deposits"]
    for id in map_deposits:
        var d: Dictionary = map_deposits[id]
        deposits[id] = {"remaining": int(d["amount"])}
        _deposit_tiles[tile_key(int(d["x"]), int(d["y"]))] = id
    Survey.reset(self)
    Crisis.reset(self)
    People.reset(self)
    Crisis.apply_market(self)
    _reset_flows()
    Contracts.setup(self)
    _record_history()


func _record_history() -> void:
    for id in data["resources"]:
        var arr: Array = history.get(id, [])
        arr.append(market.spot_price(id))
        while arr.size() > HISTORY_DAYS:
            arr.pop_front()
        history[id] = arr


static func tile_key(x: int, y: int) -> String:
    return "%d,%d" % [x, y]


func stock(id: String) -> int:
    return int(inventory.get(id, 0))


# ---------- storage ----------

## Food and other granary goods are kept apart: only granaries hold them, and they never count against the yard.
func in_yard(id: String) -> bool:
    return str(data["resources"].get(id, {}).get("store", "")) != "granary"


## What granaries hold in all.
func food_capacity() -> int:
    var total: int = int(data["balance"].get("people", {}).get("base_food_storage", 0))
    for b in buildings:
        var def: Dictionary = def_of(b)
        if def["kind"] == "granary":
            total += int(def["food_capacity"])
    return total


func food_stored() -> int:
    var total: int = 0
    for id in inventory:
        if not in_yard(id):
            total += int(inventory[id])
    return total


## The storage a good goes into, in all.
func room_total(id: String) -> int:
    return capacity() if in_yard(id) else food_capacity()


## Room left for this good: yard and warehouses, or granaries for food.
func room_for(id: String) -> int:
    if in_yard(id):
        return free_space()
    return maxi(0, food_capacity() - food_stored())


## Units you can keep: the open yard plus every warehouse.
func capacity() -> int:
    var total: int = int(data["balance"]["base_storage"])
    for b in buildings:
        var def: Dictionary = data["buildings"][b["type"]]
        if def["kind"] == "storage":
            total += int(def["capacity"])
    return total


func stored_units() -> int:
    var total: int = 0
    for id in inventory:
        if in_yard(id):
            total += int(inventory[id])
    return total


func free_space() -> int:
    return maxi(0, capacity() - stored_units())


## Mines and quarries leave the last share of the store (balance.storage_reserve) to the factories,
## so a store full of ore never stops the munitions works or the furnaces from putting out what they make.
func storage_reserve() -> int:
    return int(ceil(float(capacity()) * float(data["balance"].get("storage_reserve", 0.0))))


## A mine may not fill more than balance.mine_share of the store with one good, so a pile of coal cannot crowd out
## everything else: the purchases, standing orders and factories that need the space too.
func mine_room_for(id: String) -> int:
    var share: float = float(data["balance"].get("mine_share", 1.0))
    return maxi(0, int(floor(float(capacity()) * share)) - stock(id))


func free_space_for_mines() -> int:
    return maxi(0, capacity() - storage_reserve() - stored_units())


# ---------- market commands ----------

func buy(id: String, qty: int) -> Dictionary:
    if not data["resources"].has(id):
        return {"ok": false, "reason": "unknown_resource"}
    if qty <= 0:
        return {"ok": false, "reason": "invalid_quantity"}
    if qty > room_for(id):
        return {"ok": false, "reason": "storage_full" if in_yard(id) else "granary_full", "free": room_for(id)}
    if market.trade_room(id) >= 0 and qty > market.trade_room(id):
        return {"ok": false, "reason": "market_limit", "room": market.trade_room(id)}
    var quote: int = market.quote_buy(id, qty)
    if quote > money_cents:
        return {"ok": false, "reason": "insufficient_funds", "cost": quote}
    var cost: int = market.execute_buy(id, qty)
    money_cents -= cost
    inventory[id] = stock(id) + qty
    note(id, "bought", qty)
    return {"ok": true, "cost": cost}


func sell(id: String, qty: int) -> Dictionary:
    if not data["resources"].has(id):
        return {"ok": false, "reason": "unknown_resource"}
    if qty <= 0:
        return {"ok": false, "reason": "invalid_quantity"}
    if stock(id) < qty:
        return {"ok": false, "reason": "insufficient_stock"}
    if market.trade_room(id) >= 0 and qty > market.trade_room(id):
        return {"ok": false, "reason": "market_limit", "room": market.trade_room(id)}
    var revenue: int = market.execute_sell(id, qty)
    money_cents += revenue
    inventory[id] = stock(id) - qty
    note(id, "sold", -qty)
    return {"ok": true, "revenue": revenue}


# ---------- the stock ledger ----------

## Record units coming in (qty > 0) or going out (qty < 0) of stock, and why. Call it next to every change of inventory.
func note(id: String, cause: String, qty: int) -> void:
    if qty == 0:
        return
    if not flows.has(id):
        flows[id] = {}
    flows[id][cause] = int(flows[id].get(cause, 0)) + qty


## Take a good out of stock (no further than zero) and record why. Returns what was taken.
func take(id: String, qty: int, cause: String) -> int:
    var n: int = mini(maxi(0, qty), stock(id))
    if n > 0:
        inventory[id] = stock(id) - n
        note(id, cause, -n)
    return n


func _close_flows() -> void:
    last_flows = flows
    last_flow_start = _flow_start
    last_flow_end = inventory.duplicate()
    _flow_start = inventory.duplicate()
    flows = {}


func _reset_flows() -> void:
    flows = {}
    last_flows = {}
    last_flow_start = {}
    last_flow_end = {}
    _flow_start = inventory.duplicate()


# ---------- map and buildings ----------

## The deposit on this tile, as far as the player knows. Hidden ones do not exist until surveyed.
func deposit_id_at(x: int, y: int) -> String:
    var id: String = str(_deposit_tiles.get(tile_key(x, y), ""))
    return id if revealed.has(id) else ""


func is_revealed(id: String) -> bool:
    return revealed.has(id)


## The deposits the player can see, in the order of the map file.
func revealed_deposit_ids() -> Array:
    var out: Array = []
    for id in data["map"]["deposits"]:
        if revealed.has(id):
            out.append(id)
    return out


func survey(x: int, y: int, level: int) -> Dictionary:
    return Survey.run(self, x, y, level)


func building_at(x: int, y: int) -> Dictionary:
    var uid: Variant = tile_owner.get(tile_key(x, y))
    if uid == null:
        return {}
    return building_by_uid(int(uid))


## uid -> building, rebuilt whenever a building is added or removed (or a game is loaded).
## Looking buildings up by scanning the whole list made the map slow on a large base: it asks for every tile it draws.
var _uid_index: Dictionary = {}
var _uid_sig: Array = []
var _load_count: int = 0


func _index() -> Dictionary:
    var sig: Array = [next_uid, buildings.size(), _load_count]
    if sig != _uid_sig:
        _uid_index = {}
        for b in buildings:
            _uid_index[int(b["uid"])] = b
        _uid_sig = sig
    return _uid_index


func count_owned(building_id: String) -> int:
    var n: int = 0
    for b in buildings:
        if b["type"] == building_id:
            n += 1
    return n


## Price of the next building of this type, plus the land cost when built on a deposit.
## With a tile (x, y), the invasion's labour discount for that spot is taken off the building itself (not the land).
## The money price of a new building, paid when you build with money: it rises with every one of the kind you own
## (track does not), the invasion's cheaper labour lowers it, and a mine also pays for its land.
func build_cost(building_id: String, deposit_id: String = "", x: int = -1, y: int = -1) -> int:
    var def: Dictionary = data["buildings"][building_id]
    var base: float = float(def["build_cost"]) * _growth(building_id)
    if x >= 0 and y >= 0:
        base *= 1.0 - Crisis.build_discount(self, x, y)
    return int(round(base)) + land_cost(deposit_id)


func land_cost(deposit_id: String) -> int:
    if deposit_id == "":
        return 0
    return int(data["map"]["deposits"][deposit_id]["land_cost"])


## Every building of a kind you already own makes the next one dearer in money (track does not). Goods never change.
func _growth(building_id: String) -> float:
    if bool(data["buildings"][building_id].get("no_growth", false)):
        return 1.0
    return 1.0 + float(data["balance"]["cost_growth_per_owned"]) * float(count_owned(building_id))


## Can buildings be paid for with goods? (Not when the game is relaxed for tests.)
func uses_materials() -> bool:
    return bool(data["balance"].get("build_materials", false))


## The goods price of a building, paid when you build with goods instead of money: always the same.
func build_materials(building_id: String) -> Dictionary:
    var out: Dictionary = {}
    var mats: Dictionary = data["buildings"][building_id].get("materials", {})
    for res in mats:
        out[res] = int(mats[res])
    return out


## What you are short of to build this with goods: resource id -> units missing (empty if you have it all).
func missing_materials(building_id: String) -> Dictionary:
    return missing_of(build_materials(building_id))


func missing_of(need: Dictionary) -> Dictionary:
    var out: Dictionary = {}
    for res in need:
        if stock(res) < int(need[res]):
            out[res] = int(need[res]) - stock(res)
    return out


## The units a day that railways add to the shipping limit (see rails.gd).
func shipping_bonus() -> int:
    return Rails.shipping_bonus(self)


## The open country around the works: this many tiles all round the map, with no deposits, where nothing can be built
## and where the creatures come in.
func margin() -> int:
    return int(data["map"].get("margin", 0))


## Can this tile be built on (is it inside the margin)?
func in_play(x: int, y: int) -> bool:
    var m: int = margin()
    return x >= m and y >= m and x < int(data["map"]["width"]) - m and y < int(data["map"]["height"]) - m


## Why a building cannot go here, or "" if it can. Costs are not checked.
func check_placement(building_id: String, x: int, y: int) -> String:
    var defs: Dictionary = data["buildings"]
    if not defs.has(building_id):
        return "unknown_building"
    var def: Dictionary = defs[building_id]
    var map: Dictionary = data["map"]
    if x < 0 or y < 0 or x >= int(map["width"]) or y >= int(map["height"]):
        return "out_of_bounds"
    if not in_play(x, y):
        return "border"
    if tile_owner.has(tile_key(x, y)):
        return "tile_occupied"
    if not Rails.gate_at(self, x, y).is_empty():
        return "railhead_tile"
    if not Crisis.alien_at(self, x, y).is_empty():
        return "alien_here"
    var dep_id: String = deposit_id_at(x, y)
    if def["kind"] == "extractor":
        if dep_id == "":
            return "no_deposit"
        if map["deposits"][dep_id]["resource"] != def["deposit"]:
            return "wrong_deposit"
    elif dep_id != "":
        return "deposit_tile_reserved"
    return ""


## Mines and quarries go on a deposit of their resource. Factories go on free ground.
## Running out of inputs never removes a factory: it is only paused. (Only the invasion can destroy a building.)
## pay = "money": the money price (land included). pay = "goods": the goods price, and nothing else but a mine's land.
func build(building_id: String, x: int, y: int, pay: String = "money") -> Dictionary:
    var why: String = check_placement(building_id, x, y)
    if why != "":
        return {"ok": false, "reason": why}
    var dep_id: String = deposit_id_at(x, y)
    var cost: int
    var used: Dictionary = {}
    if pay == "goods":
        if not uses_materials():
            return {"ok": false, "reason": "no_goods_price"}
        used = build_materials(building_id)
        cost = land_cost(dep_id)
        var short: Dictionary = missing_of(used)
        if not short.is_empty():
            return {"ok": false, "reason": "missing_materials", "missing": short, "cost": cost}
    else:
        cost = build_cost(building_id, dep_id, x, y)
    # Only a price in money needs money: goods alone go through even when you are in debt.
    if cost > 0 and cost > money_cents:
        return {"ok": false, "reason": "insufficient_funds", "cost": cost}
    money_cents -= cost
    for res in used:
        take(res, int(used[res]), "building")
    var b: Dictionary = {
        "uid": next_uid, "type": building_id, "x": x, "y": y,
        "deposit_id": dep_id, "status": Production.STATUS_BUILT, "missing": [], "carry": {}, "batches": 0,
        "stopped": false, "paid": cost, "mats": used, "level": 1,
    }
    b["health"] = Crisis.max_health(self, b)
    if Crisis.holds_post(def_kind(building_id)):
        b["status"] = Crisis.STATUS_READY
    next_uid += 1
    buildings.append(b)
    tile_owner[tile_key(x, y)] = int(b["uid"])
    Crisis.clear_ruin(self, x, y)   # building on the ruins clears them
    People.staff(self)
    Crisis.apply_market(self)   # a new stretch of track can open a line and raise the shipping limit
    return {"ok": true, "cost": cost, "uid": int(b["uid"]), "materials": used, "pay": pay}


# ---------- upgrades ----------
# A building type may list "upgrades" in buildings.json: level 2, 3... each with its own name, output multiplier,
# crew and upkeep, and its own money price and goods price. b["level"] is 1 when built.

var _level_defs: Dictionary = {}   # "type:level" -> the definition as it stands at that level


func level_of(b: Dictionary) -> int:
    return int(b.get("level", 1))


func max_level(building_id: String) -> int:
    return 1 + data["buildings"][building_id].get("upgrades", []).size()


## The level after this one, or {} when it is at the top.
func next_level(b: Dictionary) -> Dictionary:
    var ups: Array = data["buildings"][b["type"]].get("upgrades", [])
    var i: int = level_of(b) - 1
    return ups[i] if i < ups.size() else {}


## The building's definition at its current level: outputs, crew and upkeep as upgraded. Read-only.
func def_of(b: Dictionary) -> Dictionary:
    var level: int = level_of(b)
    var base: Dictionary = data["buildings"][b["type"]]
    if level <= 1:
        return base
    var key: String = "%s:%d" % [b["type"], level]
    if not _level_defs.has(key):
        var up: Dictionary = base["upgrades"][level - 2]
        var d: Dictionary = base.duplicate(true)
        var outs: Dictionary = {}
        for res in base["outputs"]:
            outs[res] = float(base["outputs"][res]) * float(up.get("output_mult", 1.0))
        d["outputs"] = outs
        d["crew"] = int(up.get("crew", base.get("crew", 0)))
        d["upkeep_per_day"] = int(up.get("upkeep_per_day", base["upkeep_per_day"]))
        # Anything else the level sets (a granary's food_capacity and spoil_per_day, say) replaces the base value.
        for k in up:
            if not ["name", "output_mult", "build_cost", "materials", "crew", "upkeep_per_day"].has(k):
                d[k] = up[k]
        d["level_name"] = str(up["name"])
        _level_defs[key] = d
    return _level_defs[key]


## Money price of the next level (cheaper labour during the invasion lowers it, as for building). -1 at the top.
func upgrade_cost(b: Dictionary) -> int:
    var up: Dictionary = next_level(b)
    if up.is_empty():
        return -1
    return int(round(float(up["build_cost"]) * (1.0 - Crisis.build_discount(self, int(b["x"]), int(b["y"])))))


## Goods price of the next level: always the same.
func upgrade_materials(b: Dictionary) -> Dictionary:
    var out: Dictionary = {}
    var mats: Dictionary = next_level(b).get("materials", {})
    for res in mats:
        out[res] = int(mats[res])
    return out


## Raise a building one level, paying with money or with goods.
func upgrade(uid: int, pay: String = "money") -> Dictionary:
    var b: Dictionary = building_by_uid(uid)
    if b.is_empty():
        return {"ok": false, "reason": "unknown_building"}
    var up: Dictionary = next_level(b)
    if up.is_empty():
        return {"ok": false, "reason": "top_level"}
    if Crisis.is_damaged(self, b):
        return {"ok": false, "reason": "damaged"}
    if str(b["status"]) == Production.STATUS_DEPLETED:
        return {"ok": false, "reason": "depleted"}
    var cost: int = 0
    var used: Dictionary = {}
    if pay == "goods":
        if not uses_materials():
            return {"ok": false, "reason": "no_goods_price"}
        used = upgrade_materials(b)
        var short: Dictionary = missing_of(used)
        if not short.is_empty():
            return {"ok": false, "reason": "missing_materials", "missing": short}
    else:
        cost = upgrade_cost(b)
        if cost > money_cents:
            return {"ok": false, "reason": "insufficient_funds", "cost": cost}
    money_cents -= cost
    for res in used:
        take(res, int(used[res]), "building")
    b["paid"] = int(b.get("paid", 0)) + cost
    var mats: Dictionary = b.get("mats", {})
    for res in used:
        mats[res] = int(mats.get(res, 0)) + int(used[res])
    b["mats"] = mats
    b["level"] = level_of(b) + 1
    People.staff(self)
    return {"ok": true, "cost": cost, "materials": used, "pay": pay, "level": int(b["level"]), "name": str(up["name"])}


func def_kind(building_id: String) -> String:
    return str(data["buildings"][building_id]["kind"])


func repair_cost(uid: int) -> int:
    var b: Dictionary = building_by_uid(uid)
    return 0 if b.is_empty() else Crisis.repair_cost(self, b)


func repair(uid: int, pay: String = "money") -> Dictionary:
    var r: Dictionary = Crisis.repair(self, uid, pay)
    People.staff(self)
    Crisis.apply_market(self)
    return r


func building_by_uid(uid: int) -> Dictionary:
    return _index().get(uid, {})


## What you would get back for demolishing this building.
func demolish_refund(uid: int) -> int:
    var b: Dictionary = building_by_uid(uid)
    if b.is_empty():
        return 0
    return int(round(float(b.get("paid", 0)) * float(data["balance"]["demolish_refund"])))


## Pull a building down. Gives back part of what was paid (land included).
## A warehouse cannot go while the stock would no longer fit without it.
func demolish(uid: int) -> Dictionary:
    var b: Dictionary = building_by_uid(uid)
    if b.is_empty():
        return {"ok": false, "reason": "unknown_building"}
    var def: Dictionary = data["buildings"][b["type"]]
    if def["kind"] == "storage" and stored_units() > capacity() - int(def["capacity"]):
        return {"ok": false, "reason": "storage_in_use"}
    var refund: int = demolish_refund(uid)
    money_cents += refund
    var back: Dictionary = {}
    var paid_mats: Dictionary = b.get("mats", {})
    for res in paid_mats:
        var n: int = int(floor(float(paid_mats[res]) * float(data["balance"]["demolish_refund"])))
        if n > 0:
            inventory[res] = stock(res) + n
            note(res, "refund", n)
            back[res] = n
    buildings.erase(b)
    tile_owner.erase(tile_key(int(b["x"]), int(b["y"])))
    People.staff(self)
    Crisis.apply_market(self)
    return {"ok": true, "refund": refund, "materials": back, "type": b["type"], "x": b["x"], "y": b["y"]}


## Stop or restart a mine or factory by hand. A stopped building makes and uses nothing
## and keeps only a skeleton crew (idle upkeep). Storage cannot be stopped.
func set_building_stopped(uid: int, stopped: bool) -> Dictionary:
    var b: Dictionary = building_by_uid(uid)
    if b.is_empty():
        return {"ok": false, "reason": "unknown_building"}
    stop_version += 1
    if ["storage", "granary", "track", "wall"].has(str(data["buildings"][b["type"]]["kind"])):
        return {"ok": false, "reason": "cannot_stop"}
    b["stopped"] = stopped
    if stopped:
        b["status"] = Production.STATUS_STOPPED
    elif Crisis.is_damaged(self, b) and not Crisis.holds_post(def_kind(b["type"])):
        b["status"] = Crisis.STATUS_DAMAGED
    else:
        b["status"] = Crisis.STATUS_READY if Crisis.holds_post(def_kind(b["type"])) else Production.STATUS_BUILT
    b["missing"] = []
    b["batches"] = 0
    People.staff(self)
    return {"ok": true, "stopped": stopped}


# ---------- contract commands ----------

func accept_contract(offer_id: int) -> Dictionary:
    return Contracts.accept(self, offer_id)


func deliver_contract(contract_id: int, qty: int) -> Dictionary:
    return Contracts.deliver(self, contract_id, qty)


# ---------- standing orders ----------

func start_standing_order(resource: String, side: String, qty: int, days: int, limit_cents: int = 0) -> Dictionary:
    return StandingOrders.create(self, resource, side, qty, days, limit_cents)


func cancel_standing_order(id: int) -> Dictionary:
    return StandingOrders.cancel(self, id)


# ---------- automation rules ----------

func add_rule(resource: String, kind: String, level: int, limit_cents: int = 0, per_day: int = 0, min_cash_cents: int = 0) -> Dictionary:
    return Rules.create(self, resource, kind, level, limit_cents, per_day, min_cash_cents)


func set_rule_level(id: int, level: int) -> Dictionary:
    return Rules.set_level(self, id, level)


func delete_rule(id: int) -> Dictionary:
    return Rules.delete(self, id)


func pause_rule(id: int, paused: bool) -> Dictionary:
    return Rules.set_paused(self, id, paused)


# ---------- rival companies ----------

func buy_company(id: String) -> Dictionary:
    return Companies.buy(self, id)


func sell_company(id: String) -> Dictionary:
    return Companies.sell(self, id)


# ---------- clock ----------

func advance_day() -> void:
    # Order of a day: production -> upkeep -> rival companies -> market (prices recover, presence updates) -> new day -> standing orders and rules (at dawn, against the new day's shipping allowance) -> crisis (defenses fire, creatures move and attack, new ones land) -> market events -> price history -> contracts -> rivals take offers.
    # Still to come: events before the market; transport and a bankruptcy check.
    events = []
    people_news = []
    People.staff(self)
    last_report = Production.run_day(self)
    money_cents -= int(last_report["upkeep_cents"])
    Companies.run_day(self)
    market.advance_day(rng, _net_surplus(last_report))
    day += 1
    Crisis.apply_market(self)
    # Automation trades at dawn, against the new day's shipping allowance, which you share with it all day:
    # what it ships is gone from the allowance you see, so hand trading cannot add a second full limit on top.
    StandingOrders.run_day(self)
    Rules.run_day(self)
    Crisis.run_day(self)        # overnight: searchlights burn, defenses fire, creatures move and attack, new ones land
    People.run_day(self)        # food spoils, your people eat, the hungry and homeless leave, newcomers arrive
    People.staff(self)          # tomorrow's crews, so the interface shows them
    Crisis.apply_market(self)   # the night may have cut track, so the shipping limit is worked out again
    Crisis.calendar_news(self)
    MarketEvents.daily_update(self)
    _record_history()
    Contracts.daily_update(self)
    Companies.take_offers(self)
    _close_flows()
    day_advanced.emit(day)


## What the company made beyond its own factories' needs. This is what it brings to the market.
func _net_surplus(report: Dictionary) -> Dictionary:
    var out: Dictionary = {}
    var made: Dictionary = report.get("produced", {})
    var used: Dictionary = report.get("consumed", {})
    for id in made:
        var net: int = int(made[id]) - int(used.get(id, 0))
        if net > 0:
            out[id] = net
    return out


# ---------- saving ----------

func to_dict() -> Dictionary:
    return {
        "version": SAVE_VERSION,
        "seed": seed_value,
        "rng_state": str(rng.state),  # string: a 64-bit value would lose precision as a JSON number
        "day": day,
        "money_cents": money_cents,
        "inventory": inventory.duplicate(),
        "market": market.to_dict(),
        "buildings": buildings.duplicate(true),
        "deposits": deposits.duplicate(true),
        "next_uid": next_uid,
        "history": history.duplicate(true),
        "market_events": market_events.duplicate(true),
        "orders": {"list": standing_orders.duplicate(true), "next_id": order_next_id},
        "event_rng_state": str(event_rng.state),
        "rivals": Companies.to_dict(self),
        "survey": Survey.to_dict(self),
        "rules": Rules.to_dict(self),
        "crisis": Crisis.to_dict(self),
        "people": People.to_dict(self),
        "contracts": {
            "board": board.duplicate(true), "active": active_contracts.duplicate(true),
            "stats": contract_stats.duplicate(), "next_id": contract_next_id,
            "rng_state": str(contract_rng.state),
        },
    }


func load_dict(d: Dictionary) -> bool:
    if int(d.get("version", 0)) != SAVE_VERSION:
        return false
    for key in ["seed", "rng_state", "day", "money_cents", "inventory", "market", "buildings", "deposits", "next_uid", "contracts", "market_events", "event_rng_state", "orders", "rivals", "survey", "rules", "crisis", "people"]:
        if not d.has(key):
            return false
    seed_value = int(d["seed"])
    rng.seed = seed_value
    rng.state = String(d["rng_state"]).to_int()
    day = int(d["day"])
    money_cents = int(d["money_cents"])
    inventory = {}
    for id in d["inventory"]:
        inventory[id] = int(d["inventory"][id])
    market.load_dict(d["market"])
    deposits = {}
    for id in d["deposits"]:
        deposits[id] = {"remaining": int(d["deposits"][id]["remaining"])}
    # A save made on a smaller map: deposits that were not there yet start full.
    for id in data["map"]["deposits"]:
        if not deposits.has(id):
            deposits[id] = {"remaining": int(data["map"]["deposits"][id]["amount"])}
    buildings = []
    _load_count += 1
    tile_owner = {}
    for src in d["buildings"]:
        var b: Dictionary = {
            "uid": int(src["uid"]), "type": str(src["type"]),
            "x": int(src["x"]), "y": int(src["y"]),
            "deposit_id": str(src["deposit_id"]), "status": str(src["status"]),
            "missing": src["missing"].duplicate(), "carry": {}, "batches": int(src.get("batches", 0)),
            "stopped": bool(src.get("stopped", false)), "paid": int(src.get("paid", 0)),
            "ammo_warned": bool(src.get("ammo_warned", false)), "level": int(src.get("level", 1)), "mats": {},
        }
        for res in src.get("mats", {}):
            b["mats"][res] = int(src["mats"][res])
        if not data["buildings"].has(b["type"]):
            return false
        if b["level"] < 1 or b["level"] > max_level(b["type"]):
            return false
        b["health"] = int(src.get("health", Crisis.max_health(self, b)))
        for res in src["carry"]:
            b["carry"][res] = float(src["carry"][res])
        buildings.append(b)
        tile_owner[tile_key(b["x"], b["y"])] = b["uid"]
    next_uid = int(d["next_uid"])
    # A save must fit the data files it is loaded into.
    for b in buildings:
        if not data["buildings"].has(b["type"]):
            return false
        if b["deposit_id"] != "" and not data["map"]["deposits"].has(b["deposit_id"]):
            return false

    for id in inventory:
        if not data["resources"].has(id):
            return false
    last_report = {}
    _reset_flows()
    news = []
    events = []
    history = {}
    for id in d.get("history", {}):
        var arr: Array = []
        for v in d["history"][id]:
            arr.append(float(v))
        history[id] = arr
    event_rng.seed = seed_value + 104729
    event_rng.state = String(d["event_rng_state"]).to_int()
    event_news = []
    market_events = {"upcoming": [], "active": [], "past": [], "last_end": {}, "next_uid": int(d["market_events"]["next_uid"])}
    for key in ["upcoming", "active", "past"]:
        for src in d["market_events"][key]:
            var e: Dictionary = {
                "uid": int(src["uid"]), "type": str(src["type"]), "announced_day": int(src["announced_day"]),
                "start_day": int(src["start_day"]), "end_day": int(src["end_day"]), "effects": {},
            }
            for res in src["effects"]:
                e["effects"][res] = float(src["effects"][res])
            if not data["events"]["events"].has(e["type"]):
                return false
            market_events[key].append(e)
    for t in d["market_events"]["last_end"]:
        market_events["last_end"][t] = int(d["market_events"]["last_end"][t])
    standing_orders = []
    order_news = []
    order_next_id = int(d["orders"]["next_id"])
    for src in d["orders"]["list"]:
        if not data["resources"].has(str(src["resource"])):
            return false
        var o: Dictionary = src.duplicate()
        for k in ["id", "qty", "days_total", "days_left", "limit_cents", "units_done", "cents", "skipped", "started_day"]:
            o[k] = int(src[k])
        standing_orders.append(o)
    if not Companies.load_dict(self, d["rivals"]):
        return false
    if not Survey.load_dict(self, d["survey"]):
        return false
    for b in buildings:
        if b["deposit_id"] != "":
            revealed[b["deposit_id"]] = true  # a mine always stands on a deposit you know
    if not Rules.load_dict(self, d["rules"]):
        return false
    if not Crisis.load_dict(self, d["crisis"]):
        return false
    Crisis.apply_market(self)
    People.load_dict(self, d["people"])
    People.staff(self)
    var c: Dictionary = d["contracts"]
    contract_rng.seed = seed_value + 7919
    contract_rng.state = String(c["rng_state"]).to_int()
    contract_next_id = int(c["next_id"])
    board = []
    for o in c["board"]:
        board.append(_int_fields(o, ["id", "quantity", "unit_price", "deadline_days", "offered_day", "expires_day"]))
    active_contracts = []
    for a in c["active"]:
        active_contracts.append(_int_fields(a, ["id", "quantity", "unit_price", "delivered", "accepted_day", "due_day"]))
    contract_stats = {}
    for k in c["stats"]:
        contract_stats[k] = int(c["stats"][k])
    return true


func _int_fields(src: Dictionary, keys: Array) -> Dictionary:
    var out: Dictionary = src.duplicate()
    for k in keys:
        out[k] = int(src[k])
    return out
