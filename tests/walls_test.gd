extends SceneTree
## Walls, the stock ledger behind the Production tab, and the count of workers and your people.
## godot --headless --path . -s tests/walls_test.gd

const DataLoader = preload("res://sim/data_loader.gd")
const GameState = preload("res://sim/game_state.gd")
const Crisis = preload("res://sim/crisis.gd")
const People = preload("res://sim/people.gd")
const Production = preload("res://sim/production.gd")

var checks: int = 0
var failures: int = 0


func check(cond: bool, label: String) -> void:
    checks += 1
    if cond:
        print("  ok    " + label)
    else:
        failures += 1
        print("  FAIL  " + label)


func real_data() -> Dictionary:
    var d: Dictionary = DataLoader.load_game_data()
    d["events"]["chance_per_day"] = 0.0
    d["crisis"]["aliens"]["spawn_base"] = 0.0
    d["crisis"]["aliens"]["spawn_growth_per_day"] = 0.0
    d["companies"]["take_contracts"] = false
    d["balance"]["base_storage"] = 100000
    return d


func game(day: int = 0) -> Object:
    var gs = GameState.new(real_data(), 5)
    gs.day = day
    gs.money_cents = 1000000000
    for k in ["rails", "steel", "tools", "machinery", "copper_ingot", "limestone"]:
        gs.inventory[k] = 500
    Crisis.apply_market(gs)
    return gs


func crawler(x: int, y: int, speed: int = 1) -> Dictionary:
    return {"id": 1, "type": "crawler", "x": x, "y": y, "hp": 40, "max_hp": 40, "attack": 6, "speed": speed, "age": 0, "wander_x": 0, "wander_y": 0}


## A ring of wall round (cx, cy), one tile out, leaving out the tiles in `gaps`.
func ring(gs, cx: int, cy: int, gaps: Array = []) -> Array:
    var out: Array = []
    for dy in range(-1, 2):
        for dx in range(-1, 2):
            if dx == 0 and dy == 0:
                continue
            if gaps.has(Vector2i(cx + dx, cy + dy)):
                continue
            var r: Dictionary = gs.build("wall", cx + dx, cy + dy)
            if r["ok"]:
                out.append(gs.building_by_uid(int(r["uid"])))
            else:
                print("    wall at %d,%d refused: %s" % [cx + dx, cy + dy, str(r)])
    return out


func _init() -> void:
    var gd: Dictionary = real_data()
    var landing: int = int(gd["crisis"]["landing_day"])

    print("The wall")
    var g = game()
    check(g.build_cost("wall") == 25000 and g.build_materials("wall") == {"limestone": 20, "steel": 1}, "$250, or 20 limestone and 1 steel")
    for i in 5:
        g.build("wall", 10 + i, 8)
    check(g.build_cost("wall") == 25000, "the money price does not rise with the number of walls")
    check(Production.current_upkeep(g) == 0, "walls cost nothing to keep")
    check(not g.set_building_stopped(int(g.buildings[0]["uid"]), true)["ok"], "a wall cannot be stopped")
    check(int(People.totals(g)["needed"]) == 0, "nor does it need workers")

    print("Creatures and walls")
    var w = game(landing)
    var f: Dictionary = g.building_by_uid(0)
    var fac: Dictionary = w.building_by_uid(int(w.build("coke_oven", 20, 12)["uid"]))
    var walls: Array = ring(w, 20, 12)
    check(walls.size() == 8, "a full ring of wall round a coke oven")
    w.aliens = [crawler(26, 12, 2)]
    for d in 4:
        Crisis._aliens_act(w)
    var a: Dictionary = w.aliens[0]
    check(int(a["x"]) == 22 and int(a["y"]) == 12, "the creature walks up to the ring (%d,%d)" % [int(a["x"]), int(a["y"])])
    check(int(fac["health"]) == Crisis.max_health(w, fac), "the oven inside is untouched")
    var east: Dictionary = w.building_at(21, 12)
    check(int(east["health"]) < Crisis.max_health(w, east), "it hits the wall in its way instead (%d health)" % int(east["health"]))
    var hp0: int = int(east["health"])
    var hits: Dictionary = Crisis._aliens_act(w)
    Crisis._walls_mend(w, hits)
    check(int(east["health"]) == hp0 - 6, "a wall under attack does not mend")
    w.aliens = []
    Crisis._walls_mend(w, {})
    check(int(east["health"]) == hp0 - 6 + 10, "left alone, it mends 10 a day, for nothing")
    var m0: int = w.money_cents
    var st0: int = w.stock("limestone")
    for d in 40:
        Crisis._walls_mend(w, {})
    check(int(east["health"]) == 300 and str(east["status"]) == "built" and w.money_cents == m0 and w.stock("limestone") == st0, "back to full health at no cost")
    east["health"] = 4
    w.aliens = [crawler(22, 12)]
    Crisis._aliens_act(w)
    check(w.building_at(21, 12).is_empty(), "a wall that loses all its health is destroyed, and does not come back")
    Crisis._aliens_act(w)
    Crisis._aliens_act(w)
    check(int(fac["health"]) < Crisis.max_health(w, fac), "then the creature gets through the breach to the oven")

    var gap = game(landing)
    var fac2: Dictionary = gap.building_by_uid(int(gap.build("coke_oven", 20, 12)["uid"]))
    ring(gap, 20, 12, [Vector2i(20, 13)])
    gap.aliens = [crawler(26, 12)]
    for d in 12:
        Crisis._aliens_act(gap)
    var walls_hit: int = 0
    for b in gap.buildings:
        if str(b["type"]) == "wall" and int(b["health"]) < 300:
            walls_hit += 1
    check(walls_hit == 0 and int(fac2["health"]) < Crisis.max_health(gap, fac2), "with a gap in the ring it walks round, through the gap, and leaves the walls alone")

    var diag = game(landing)
    diag.data["map"]["margin"] = 0   # this check needs the wall to run into the map corners (the open country would let it walk round)
    var fac3: Dictionary = diag.building_by_uid(int(diag.build("coke_oven", 4, 4)["uid"]))
    # A diagonal line of wall from (0,11) to (11,0), corner to corner: the oven is on one side, the creature on the other.
    for i in 12:
        var wr: Dictionary = diag.build("wall", i, 11 - i)
        if not wr["ok"]:
            print("    wall at %d,%d refused: %s" % [i, 11 - i, str(wr)])
    diag.aliens = [crawler(9, 9)]
    for d in 6:
        Crisis._aliens_act(diag)
    var slipped: bool = int(diag.aliens[0]["x"]) + int(diag.aliens[0]["y"]) < 11
    check(not slipped and int(fac3["health"]) == Crisis.max_health(diag, fac3), "no slipping between two walls that touch at a corner")
    var dent: int = 0
    for b in diag.buildings:
        if str(b["type"]) == "wall" and int(b["health"]) < 300:
            dent += 1
    check(dent == 1, "it breaks into the one wall nearest the oven instead")
    var roam = game(landing)
    roam.build("wall", 12, 15)
    roam.aliens = [crawler(12, 18)]
    roam.aliens[0]["wander_x"] = 12
    roam.aliens[0]["wander_y"] = 15
    for d in 5:
        Crisis._aliens_act(roam)
    check(int(roam.building_at(12, 15)["health"]) == 300, "a roaming creature with nothing to attack does not attack walls")

    print("The stock ledger")
    var led = game(landing - 40)
    led.inventory["coal"] = 200
    led.inventory["iron_ore"] = 200
    led.inventory["limestone"] = 200
    led.inventory["food"] = 0
    led.inventory["munitions"] = 200
    var coal_dep: Dictionary = gd["map"]["deposits"]["coal_2"]
    led.build("coal_mine", int(coal_dep["x"]), int(coal_dep["y"]))
    led.build("coke_oven", 14, 9)
    led.build("blast_furnace", 15, 9, "goods")
    led.build("searchlight", 16, 9)
    led.build("mg_nest", 17, 11)
    led.build("granary", 18, 9)
    led.build("shelter", 17, 10)
    led.add_rule("coal", "keep", 150)
    led.add_rule("food", "keep", 40)
    led._reset_flows()
    var ok_all: bool = true
    var seen: Dictionary = {}
    var bad: String = ""
    for d in 120:
        if d == 50:
            led.aliens = [crawler(20, 11), crawler(19, 13)]
        if d == 56:
            led.aliens = []
        if d % 7 == 3:
            led.buy("iron_ore", 5)
            led.sell("coke", 1)
        led.advance_day()
        for id in gd["resources"]:
            var before: int = int(led.last_flow_start.get(id, 0))
            var after: int = int(led.last_flow_end.get(id, 0))
            var sum: int = 0
            for cause in led.last_flows.get(id, {}):
                sum += int(led.last_flows[id][cause])
            for cause in led.last_flows.get(id, {}):
                if not seen.has(id):
                    seen[id] = {}
                seen[id][cause] = true
            if after - before != sum and ok_all:
                ok_all = false
                bad = "day %d, %s: stock moved %d, ledger says %d (%s)" % [led.day, id, after - before, sum, str(led.last_flows.get(id, {}))]
    check(ok_all, "over 120 days of mines, factories, automation, trades, searchlights, guns and people, every unit of stock is accounted for %s" % bad)
    check(seen["coal"].has("made") and seen["coal"].has("factories") and seen["coal"].has("searchlights") and seen["coal"].has("bought"), "coal: mined, burnt in the coke oven and the searchlight, bought by the rule, each under its own cause (%s)" % str(seen["coal"].keys()))
    check(seen.get("food", {}).has("eaten") and seen.get("food", {}).has("spoiled") and seen.get("food", {}).has("bought"), "food: bought, eaten and spoiled (%s)" % str(seen.get("food", {}).keys()))
    check(seen.get("munitions", {}).has("ammunition") and seen.get("iron_ore", {}).has("bought"), "munitions fired and ore bought by hand are counted too")
    var hand = game()
    hand.buy("coal", 10)
    hand.advance_day()
    check(int(hand.last_flows["coal"]["bought"]) == 10, "a trade made between two days counts for the next one")
    var back = GameState.new(real_data(), 1)
    back.load_dict(led.to_dict())
    check(back.last_flows.is_empty() and back.flows.is_empty(), "the ledger starts afresh after loading (it is not saved)")

    print("Workers and your people")
    var p = game(landing)
    p.inventory["food"] = 300
    p.inventory["munitions"] = 100
    p.build("shelter", 12, 10)
    p.build("field_battery", 13, 10)
    p.build("granary", 11, 10)
    var oven: Dictionary = p.building_by_uid(int(p.build("coke_oven", 14, 9)["uid"]))
    var stopped: Dictionary = p.building_by_uid(int(p.build("coke_oven", 15, 9)["uid"]))
    p.set_building_stopped(int(stopped["uid"]), true)
    p.people = 15
    p.inventory["tools"] = 0
    People.staff(p)
    p.tool_carry = 0.2
    p.inventory["tools"] = 1    # (1 - 0.2 part-used) / 0.1 = 8 of your people
    People.staff(p)
    var t: Dictionary = People.totals(p)
    check(int(t["needed"]) == 11, "places to fill count only buildings at work: battery 5, oven 5, granary 1 (%d)" % int(t["needed"]))
    check(int(t["yours"]) == 8 and int(t["no_tools"]) == 3 and int(t["no_job"]) == 4, "15 of your people: 8 at work (0.8 of a tool), 3 idle for want of tools, 4 with no place (%s)" % str(t))
    check(int(t["yours"]) + int(t["hired"]) + int(t["empty"]) == int(t["needed"]), "every place is filled by your people, hired, or empty")
    check(int(t["tools_today"]) == 1, "and one tool goes tomorrow")

    print("%d checks, %d failed" % [checks, failures])
    quit(1 if failures > 0 else 0)
