extends SceneTree
## Refuge: wages, repairs and new buildings get cheaper where supplied defenses keep people safe; shelters add more.
## Sam's checks: spam does not stack past full safety, unsupplied defenses and shelters give nothing, the discount never
## reaches zero cost, idle upkeep follows the lowered wage, and nothing changes before the landing.
##   godot --headless --path . -s tests/labour_test.gd

const DataLoader = preload("res://sim/data_loader.gd")
const GameState = preload("res://sim/game_state.gd")
const Crisis = preload("res://sim/crisis.gd")
const Production = preload("res://sim/production.gd")
const SaveManager = preload("res://game/save_manager.gd")

var checks: int = 0
var failures: int = 0


func check(cond: bool, label: String) -> void:
    checks += 1
    if cond:
        print("  ok    " + label)
    else:
        failures += 1
        print("  FAIL  " + label)


func near(a: float, b: float) -> bool:
    return absf(a - b) < 0.0005


func data() -> Dictionary:
    var d: Dictionary = DataLoader.load_game_data()
    d["events"]["chance_per_day"] = 0.0
    return d


func game_at(day: int) -> Object:
    var gs = GameState.new(data(), 3)
    gs.day = day
    gs.money_cents = 1000000000
    return gs


func put(gs, id: String, x: int, y: int) -> Dictionary:
    var r: Dictionary = gs.build(id, x, y)
    if not r["ok"]:
        print("    could not place %s at %d,%d: %s" % [id, x, y, str(r)])
        return {}
    return gs.building_by_uid(int(r["uid"]))


func _init() -> void:
    var gd: Dictionary = data()
    var lb: Dictionary = gd["crisis"]["labour"]
    var landing: int = int(gd["crisis"]["landing_day"])
    var year1: int = landing + 365   # exactly one year of invasion

    print("Data")
    check(DataLoader.validate(gd).is_empty(), "the data is consistent %s" % str(DataLoader.validate(gd)))
    var bad: Dictionary = data()
    bad["crisis"]["labour"]["max_discount"] = 1.0
    check(not DataLoader.validate(bad).is_empty(), "a discount of 100% (free work) is refused")
    var bad2: Dictionary = data()
    bad2["crisis"]["labour"].erase("wage_share")
    check(not DataLoader.validate(bad2).is_empty(), "a missing labour setting is refused")
    var bad3: Dictionary = data()
    bad3["buildings"] = bad3["buildings"].duplicate(true)
    bad3["buildings"]["shelter"]["comfort"] = 0.0
    check(not DataLoader.validate(bad3).is_empty(), "a shelter with no comfort is refused")

    print("Before the landing nothing changes")
    var g0 = game_at(landing - 1)
    var oven0: Dictionary = put(g0, "coke_oven", 12, 10)
    check(Crisis.labour_discount(g0, 12, 10) == 0.0 and Crisis.upkeep_mult(g0, oven0) == 1.0, "no discount before the landing")
    check(g0.build_cost("coke_oven", "", 12, 10) == g0.build_cost("coke_oven"), "buildings cost the same")
    check(Production.current_upkeep(g0) == int(gd["buildings"]["coke_oven"]["upkeep_per_day"]), "upkeep is the listed upkeep")

    print("Exposed sites get very little")
    var g = game_at(year1)
    var oven: Dictionary = put(g, "coke_oven", 12, 10)
    check(near(Crisis.wage_drop(g), 0.45), "after one year the best wage drop is 15%% + 30%% = 45%% (%.4f)" % Crisis.wage_drop(g))
    var exposed: float = 0.45 * float(lb["exposed_share"])
    check(near(Crisis.labour_discount(g, 12, 10), exposed), "an undefended works gets only the exposed share (%.4f)" % Crisis.labour_discount(g, 12, 10))
    var mult_exposed: float = 0.8 * (1.0 - exposed) + 0.2
    check(near(Crisis.upkeep_mult(g, oven), mult_exposed), "its upkeep is 80%% wages, 20%% materials (%.4f)" % Crisis.upkeep_mult(g, oven))
    var base_up: int = int(gd["buildings"]["coke_oven"]["upkeep_per_day"])
    check(Production.current_upkeep(g) == int(round(float(base_up) * mult_exposed)), "and that is what is charged (%d)" % Production.current_upkeep(g))

    print("Supplied defenses make people feel safe")
    var nest: Dictionary = put(g, "mg_nest", 13, 10)
    g.inventory["munitions"] = 0
    check(Crisis.safety(g, 12, 10) == 0.0, "a machine-gun nest with no munitions protects nobody")
    g.inventory["munitions"] = 10
    check(near(Crisis.safety(g, 12, 10), 0.5), "with munitions it gives half safety")
    var half: float = 0.45 * (float(lb["exposed_share"]) + (1.0 - float(lb["exposed_share"])) * 0.5)
    check(near(Crisis.labour_discount(g, 12, 10), half), "wage drop %.4f" % Crisis.labour_discount(g, 12, 10))
    nest["stopped"] = true
    check(Crisis.safety(g, 12, 10) == 0.0, "a nest you stopped protects nobody")
    nest["stopped"] = false
    check(Crisis.safety(g, 30, 20) == 0.0 or Crisis.safety(g, 30, 20) < 0.5, "far away it does nothing")
    nest["health"] = 20
    check(near(Crisis.safety(g, 12, 10), 0.5), "a damaged nest still protects")
    nest["health"] = Crisis.max_health(g, nest)

    print("Spam does not stack past full safety")
    var nest2: Dictionary = put(g, "mg_nest", 12, 11)
    var nest3: Dictionary = put(g, "mg_nest", 11, 10)
    var nest4: Dictionary = put(g, "mg_nest", 11, 11)
    check(near(Crisis.safety(g, 12, 10), 1.0), "four nests give 100%, no more")
    check(near(Crisis.labour_discount(g, 12, 10), 0.45), "so the wage drop is the year's best, 45%")
    for n in [nest2, nest3, nest4]:
        g.demolish(int(n["uid"]))
    check(near(Crisis.safety(g, 12, 10), 0.5), "demolish them and the safety goes back")

    print("Shelters")
    var sh1: Dictionary = put(g, "shelter", 14, 10)
    check(near(Crisis.shelter_comfort(g, 12, 10), 0.15), "one fed shelter in reach adds 15 points")
    check(near(Crisis.labour_discount(g, 12, 10), half + 0.15 * 0.5), "but only in proportion to how safe the ground is (%.4f)" % Crisis.labour_discount(g, 12, 10))
    var far: float = Crisis.labour_discount(g, 30, 20)
    check(near(Crisis.shelter_comfort(g, 30, 20), 0.0) and far < half, "a shelter out of reach helps nobody")
    sh1["status"] = "no_supplies"
    check(near(Crisis.shelter_comfort(g, 12, 10), 0.0), "an unfed shelter helps nobody")
    sh1["status"] = "sheltering"
    var g_exp = game_at(year1)
    put(g_exp, "shelter", 14, 10)
    put(g_exp, "coke_oven", 12, 10)
    check(near(Crisis.labour_discount(g_exp, 12, 10), exposed), "a shelter alone, with no defense, adds nothing: refugees will not stay on open ground")
    var sh2: Dictionary = put(g, "shelter", 15, 10)
    var sh3: Dictionary = put(g, "shelter", 16, 10)
    check(near(Crisis.shelter_comfort(g, 12, 10), float(lb["shelter_max"])), "shelters stop adding at the cap (%.2f)" % Crisis.shelter_comfort(g, 12, 10))
    sh3["status"] = "sheltering"

    print("Never free")
    var g3 = game_at(landing + 365 * 5)
    put(g3, "coke_oven", 12, 10)
    var bat: Dictionary = put(g3, "field_battery", 13, 11)
    g3.inventory["munitions"] = 100
    put(g3, "shelter", 14, 10)
    put(g3, "shelter", 15, 10)
    var d5: float = Crisis.labour_discount(g3, 12, 10)
    check(near(d5, float(lb["max_discount"])), "five years in, a fully protected, sheltered works pays at most 90%% less wages (%.3f)" % d5)
    check(Crisis.upkeep_mult(g3, g3.building_at(12, 10)) > 0.25, "and still pays more than a quarter of its upkeep (%.3f)" % Crisis.upkeep_mult(g3, g3.building_at(12, 10)))

    print("Idle upkeep follows the lowered wage")
    var idle: float = float(gd["balance"]["idle_upkeep_factor"])
    var m: float = Crisis.upkeep_mult(g3, g3.building_at(12, 10))
    var def_oven: Dictionary = gd["buildings"]["coke_oven"]
    check(Production.upkeep_of(def_oven, "paused_missing_input", idle, m) == int(round(float(def_oven["upkeep_per_day"]) * m * idle)), "a paused works pays idle share of the lowered upkeep")
    check(Production.upkeep_of(def_oven, "built", idle) == int(def_oven["upkeep_per_day"]), "the old call without a multiplier still works")

    print("Repairs and new buildings")
    var oven2: Dictionary = g3.building_at(12, 10)
    oven2["health"] = 60
    var base_repair: float = float(def_oven["build_cost"]) * float(gd["crisis"]["damage"]["repair_rate"]) * 60.0 / 120.0
    var expect_repair: int = int(ceil(base_repair * (1.0 - float(lb["repair_labour_share"]) * d5)))
    check(g3.repair_cost(int(oven2["uid"])) == expect_repair and expect_repair < int(base_repair), "repairs are cheaper on protected ground (%d against %d)" % [expect_repair, int(base_repair)])
    var spot := Vector2i(12, 12)
    for dy in range(0, 4):
        for dx in range(-2, 3):
            if g3.check_placement("coke_oven", 12 + dx, 11 + dy) == "" and spot == Vector2i(12, 12) and g3.check_placement("coke_oven", 12, 12) != "":
                spot = Vector2i(12 + dx, 11 + dy)
    check(g3.check_placement("coke_oven", spot.x, spot.y) == "", "found a free tile inside the protected area (%s)" % str(spot))
    var plain: int = g3.build_cost("coke_oven")
    var disc_build: int = g3.build_cost("coke_oven", "", spot.x, spot.y)
    check(disc_build < plain and disc_build > int(plain * 0.4), "a new works inside the protected area costs less (%d against %d)" % [disc_build, plain])
    var far_build: int = g3.build_cost("coke_oven", "", 40, 25)
    check(far_build > disc_build, "and one out in the open costs more than that (%d)" % far_build)
    check(g3.build_cost("coal_mine", "coal_1", spot.x, spot.y) - g3.build_cost("coal_mine", "coal_1", 40, 25) <= 0, "the land price is never discounted")
    var quote: int = g3.build_cost("coke_oven", "", spot.x, spot.y)
    var cash: int = g3.money_cents
    var res: Dictionary = g3.build("coke_oven", spot.x, spot.y)
    check(res["ok"] and int(res["cost"]) == quote and cash - g3.money_cents == quote, "building charges the quoted price (%d)" % quote)

    print("The day")
    var g4 = game_at(year1)
    put(g4, "mg_nest", 13, 10)
    var shl: Dictionary = put(g4, "shelter", 14, 10)
    g4.inventory["munitions"] = 5
    g4.inventory["coal"] = 10
    g4.advance_day()
    check(str(shl["status"]) == "sheltering" and g4.stock("coal") <= 10 - 3, "a fed shelter eats its coal and houses people (coal %d)" % g4.stock("coal"))
    check(g4.last_report["upkeep_cents"] > 0 and g4.last_report["upkeep_cents"] < int(gd["buildings"]["mg_nest"]["upkeep_per_day"]) + int(gd["buildings"]["shelter"]["upkeep_per_day"]), "the day's upkeep is charged, and is lower than the listed prices (%d)" % int(g4.last_report["upkeep_cents"]))
    g4.inventory["coal"] = 0
    g4.advance_day()
    check(str(shl["status"]) == "no_supplies" and g4.alien_news.any(func(n: Dictionary) -> bool: return n["kind"] == "no_supplies"), "out of coal it stops and you are told once")
    g4.advance_day()
    check(not g4.alien_news.any(func(n: Dictionary) -> bool: return n["kind"] == "no_supplies"), "not every day")
    g4.inventory["coal"] = 30
    g4.advance_day()
    check(str(shl["status"]) == "sheltering", "feed it and it opens again")
    shl["stopped"] = true
    var coal_before: int = g4.stock("coal")
    g4.advance_day()
    check(g4.stock("coal") == coal_before and g4.set_building_stopped(int(shl["uid"]), true)["ok"], "a stopped shelter eats nothing and can be stopped by hand")

    print("Shelters in the invasion")
    var g5 = game_at(landing + 2)
    var s5: Dictionary = put(g5, "shelter", 20, 15)
    s5["health"] = 30
    check(Crisis.is_damaged(g5, s5) and g5.repair_cost(int(s5["uid"])) > 0, "a shelter can be damaged and repaired")
    check(g5.repair(int(s5["uid"]))["ok"] and int(s5["health"]) == Crisis.max_health(g5, s5), "repairing it restores it")
    check(str(s5["status"]) != "damaged", "and a damaged shelter keeps working")

    print("Saving")
    var s: Dictionary = g4.to_dict()
    var g6 = GameState.new(data(), 1)
    check(g6.load_dict(s), "a game with a shelter loads")
    check(g6.count_owned("shelter") == 1 and Production.current_upkeep(g6) == Production.current_upkeep(g4), "same buildings and same upkeep after loading")

    print("%d checks, %d failed" % [checks, failures])
    quit(1 if failures > 0 else 0)
