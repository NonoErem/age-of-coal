extends SceneTree
## Upgrading mines: levels, both prices, more output and workers, faster depletion, refunds, saves.
## godot --headless --path . -s tests/upgrades_test.gd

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
    d["crisis"]["enabled"] = false
    d["companies"]["take_contracts"] = false
    d["balance"]["base_storage"] = 100000
    return d


func game() -> Object:
    var gs = GameState.new(real_data(), 5)
    gs.money_cents = 1000000000
    for k in ["steel", "tools", "machinery"]:
        gs.inventory[k] = 100
    return gs


func mine_at(gs, dep: String) -> Dictionary:
    var info: Dictionary = gs.data["map"]["deposits"][dep]
    var r: Dictionary = gs.build("coal_mine", int(info["x"]), int(info["y"]))
    return gs.building_by_uid(int(r["uid"]))


func _init() -> void:
    var gd: Dictionary = real_data()
    print("Data")
    check(DataLoader.validate(gd).is_empty(), "the data is consistent %s" % str(DataLoader.validate(gd)))
    for id in ["coal_mine", "iron_mine", "copper_mine", "limestone_quarry"]:
        check(gd["buildings"][id]["upgrades"].size() == 2, "%s has two upgrades" % id)
    var bad: Dictionary = real_data()
    bad["buildings"]["coal_mine"]["upgrades"][0]["output_mult"] = 0.5
    check(not DataLoader.validate(bad).is_empty(), "an upgrade that lowers output is refused")

    print("Levels")
    var g = game()
    var m: Dictionary = mine_at(g, "coal_2")
    check(g.level_of(m) == 1 and g.max_level("coal_mine") == 3, "a new mine is level 1 of 3")
    check(str(g.next_level(m)["name"]) == "Deep shaft" and g.upgrade_cost(m) == 90000, "next: Deep shaft, $900")
    var m0: int = g.money_cents
    var r: Dictionary = g.upgrade(int(m["uid"]))
    check(r["ok"] and g.level_of(m) == 2 and m0 - g.money_cents == 90000, "upgraded with money")
    var d2: Dictionary = g.def_of(m)
    check(is_equal_approx(float(d2["outputs"]["coal"]), 16.0) and int(d2["crew"]) == 6 and int(d2["upkeep_per_day"]) == 3500, "Deep shaft: 16 coal a day, 6 workers, $35 a day")
    check(int(gd["buildings"]["coal_mine"]["outputs"]["coal"]) == 10, "the base data is untouched")
    People.staff(g)
    check(int(m["crew_hired"]) == 6, "it hires 6 before the landing")
    check(g.upgrade_materials(m) == {"machinery": 2, "steel": 4}, "the next level with goods: 2 machinery, 4 steel")
    var st0: int = g.stock("steel")
    m0 = g.money_cents
    r = g.upgrade(int(m["uid"]), "goods")
    check(r["ok"] and g.level_of(m) == 3 and g.stock("machinery") == 98 and g.stock("steel") == st0 - 4 and g.money_cents == m0, "Mechanised pit paid with goods, no money")
    check(not g.upgrade(int(m["uid"]))["ok"] and g.upgrade(int(m["uid"]))["reason"] == "top_level", "no level above the top")

    print("Output and depletion")
    var a = game()
    var b = game()
    var ma: Dictionary = mine_at(a, "coal_2")
    var mb: Dictionary = mine_at(b, "coal_2")
    b.upgrade(int(mb["uid"]))
    b.upgrade(int(mb["uid"]))
    var ca: int = a.stock("coal")
    var cb: int = b.stock("coal")
    for d in 20:
        a.advance_day()
        b.advance_day()
    var made_a: int = a.stock("coal") - ca
    var made_b: int = b.stock("coal") - cb
    check(made_b >= int(made_a * 2.1) and made_b <= int(made_a * 2.3) + 1, "a mechanised pit digs 2.2 times as much (%d against %d)" % [made_b, made_a])
    check(int(b.deposits["coal_2"]["remaining"]) < int(a.deposits["coal_2"]["remaining"]), "and empties the deposit faster")
    check(Production.current_upkeep(b) > Production.current_upkeep(a), "at a higher upkeep")

    print("Refusals")
    var c = game()
    var mc: Dictionary = mine_at(c, "coal_2")
    c.inventory["machinery"] = 0
    var rc: Dictionary = c.upgrade(int(mc["uid"]), "goods")
    check(not rc["ok"] and rc["missing"] == {"machinery": 1}, "short of machinery: says so, and nothing changes")
    check(c.level_of(mc) == 1, "still level 1")
    c.money_cents = 100
    check(c.upgrade(int(mc["uid"]))["reason"] == "insufficient_funds", "not enough money")
    c.money_cents = 1000000000
    mc["health"] = 10
    check(c.upgrade(int(mc["uid"]))["reason"] == "damaged", "a damaged mine must be repaired first")
    mc["health"] = Crisis.max_health(c, mc)
    mc["status"] = "depleted"
    check(c.upgrade(int(mc["uid"]))["reason"] == "depleted", "a worked-out mine cannot be upgraded")
    var shelter_ok: bool = c.next_level(c.building_by_uid(int(c.build("warehouse", 10, 8)["uid"]))).is_empty()
    check(shelter_ok, "buildings without upgrades have no next level")

    print("Refunds and saves")
    var e = game()
    var me: Dictionary = mine_at(e, "coal_2")
    var land: int = int(gd["map"]["deposits"]["coal_2"]["land_cost"])
    e.upgrade(int(me["uid"]))
    e.upgrade(int(me["uid"]), "goods")
    var sv: Dictionary = e.to_dict()
    var back = GameState.new(real_data(), 1)
    check(back.load_dict(sv), "a game with upgraded mines loads")
    var mback: Dictionary = back.building_at(int(me["x"]), int(me["y"]))
    check(back.level_of(mback) == 3 and mback["mats"] == {"machinery": 2, "steel": 4}, "with its level and the goods it took")
    var refund: Dictionary = back.demolish(int(mback["uid"]))
    check(int(refund["refund"]) == int(round(float(150000 + land + 90000) * 0.3)) and refund["materials"] == {"steel": 1}, "demolishing gives back 30%% of all it cost, upgrades included (%s)" % str(refund))
    var bad_save: Dictionary = e.to_dict()
    bad_save["buildings"][0]["level"] = 7
    check(not GameState.new(real_data(), 1).load_dict(bad_save), "a save with a level the data does not have is refused")

    print("%d checks, %d failed" % [checks, failures])
    quit(1 if failures > 0 else 0)
