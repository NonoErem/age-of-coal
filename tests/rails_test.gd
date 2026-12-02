extends SceneTree
## Materials in every building, shipping limited from day one and raised only by railways, tools for your own people.
## Uses the real rules (no relax). godot --headless --path . -s tests/rails_test.gd

const DataLoader = preload("res://sim/data_loader.gd")
const GameState = preload("res://sim/game_state.gd")
const Crisis = preload("res://sim/crisis.gd")
const People = preload("res://sim/people.gd")
const Rails = preload("res://sim/rails.gd")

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


func game(day: int = 0, money: int = 1000000000) -> Object:
    var gs = GameState.new(real_data(), 5)
    gs.day = day
    gs.money_cents = money
    Crisis.apply_market(gs)
    return gs


func rich(gs) -> Object:
    for k in ["rails", "steel", "tools", "machinery", "copper_ingot", "limestone"]:
        gs.inventory[k] = 500
    return gs


func put(gs, id: String, x: int, y: int) -> Dictionary:
    var r: Dictionary = gs.build(id, x, y)
    if not r["ok"]:
        print("    could not place %s at %d,%d: %s" % [id, x, y, str(r)])
        return {}
    return gs.building_by_uid(int(r["uid"]))


func line_to_warehouse(gs, gate_y: int = 12) -> Array:
    # West gate is at (2, 12): track on (3..7, 12), a warehouse at (7, 13) beside the last tile.
    var tiles: Array = []
    for x in range(3, 8):
        tiles.append(put(gs, "track", x, gate_y))
    return tiles


func _init() -> void:
    var gd: Dictionary = real_data()
    var landing: int = int(gd["crisis"]["landing_day"])

    print("Data")
    check(DataLoader.validate(gd).is_empty(), "the real data is consistent %s" % str(DataLoader.validate(gd)))
    check(is_equal_approx(float(gd["balance"]["tools"]["per_worker_day"]), 0.1), "a tenth of a tool a day for each of your people at work")
    for id in gd["buildings"]:
        check(gd["buildings"][id].has("materials"), "%s takes goods as well as cash" % id)
    var bad: Dictionary = real_data()
    bad["map"]["railheads"][0]["x"] = 5
    bad["map"]["railheads"][0]["y"] = 5
    check(not DataLoader.validate(bad).is_empty(), "a railhead that is not on the map edge is refused")
    var bad2: Dictionary = real_data()
    bad2["buildings"]["track"]["materials"] = {"steel": 1}
    check(not DataLoader.validate(bad2).is_empty(), "track that takes no rails is refused")
    var bad3: Dictionary = real_data()
    bad3["map"]["railheads"] = []
    check(not DataLoader.validate(bad3).is_empty(), "a shipping limit with no railhead to raise it is refused")
    var bad4: Dictionary = real_data()
    bad4["buildings"]["coal_mine"]["materials"] = {"unobtainium": 3}
    check(not DataLoader.validate(bad4).is_empty(), "materials must be real goods")

    print("Two ways to pay")
    var g = game()
    var coal: Vector2i = Vector2i(int(gd["map"]["deposits"]["coal_2"]["x"]), int(gd["map"]["deposits"]["coal_2"]["y"]))
    var coal2: Vector2i = Vector2i(int(gd["map"]["deposits"]["coal_1"]["x"]), int(gd["map"]["deposits"]["coal_1"]["y"]))
    var land2: int = int(gd["map"]["deposits"]["coal_2"]["land_cost"])
    check(g.build_materials("coal_mine") == {"tools": 9, "steel": 6}, "a coal mine's goods price: 9 tools, 6 steel (%s)" % str(g.build_materials("coal_mine")))
    check(g.build_cost("coal_mine") == 150000, "its money price: $1,500")
    g.inventory["tools"] = 9
    g.inventory["steel"] = 6
    var m0: int = g.money_cents
    var r: Dictionary = g.build("coal_mine", coal.x, coal.y, "goods")
    check(r["ok"] and g.stock("tools") == 0 and g.stock("steel") == 0, "paying with goods uses them up")
    check(m0 - g.money_cents == land2, "and no money but the land (%d)" % (m0 - g.money_cents))
    check(g.build_materials("coal_mine") == {"tools": 9, "steel": 6}, "the goods price never rises, however many you own")
    check(g.build_cost("coal_mine") == 165000, "the money price does: +10%")
    g.inventory["tools"] = 20
    g.inventory["steel"] = 3
    m0 = g.money_cents
    var r2: Dictionary = g.build("coal_mine", coal2.x, coal2.y, "goods")
    check(not r2["ok"] and r2["reason"] == "missing_materials" and r2["missing"] == {"steel": 3}, "short of steel, it says what is missing (%s)" % str(r2.get("missing", {})))
    check(g.money_cents == m0 and g.stock("tools") == 20 and g.stock("steel") == 3 and g.buildings.size() == 1, "and takes nothing")
    var r3: Dictionary = g.build("coal_mine", coal2.x, coal2.y)
    check(r3["ok"] and g.stock("tools") == 20 and g.stock("steel") == 3 and m0 - g.money_cents == 165000 + int(gd["map"]["deposits"]["coal_1"]["land_cost"]), "paying with money uses no goods at all")
    var uid: int = int(g.buildings[0]["uid"])
    var back: Dictionary = g.demolish(uid)
    check(back["materials"] == {"tools": 2, "steel": 1} and int(back["refund"]) == int(round(land2 * 0.3)), "pulling down a goods-built mine gives back 30%% of its goods and of its land (%s)" % str(back["materials"]))
    var relaxed = GameState.new(DataLoader.relax(real_data()), 5)
    relaxed.money_cents = 1000000000
    relaxed.inventory["tools"] = 100
    relaxed.inventory["steel"] = 100
    check(relaxed.build("coal_mine", coal.x, coal.y, "goods")["reason"] == "no_goods_price", "a relaxed game has no goods prices")
    var poor = game(0, 100)
    poor.inventory["limestone"] = 20
    poor.inventory["steel"] = 1
    check(poor.build("wall", 12, 10, "goods")["ok"] and poor.money_cents == 100, "with goods you can build with no money at all")
    var debt = game(0, -50000)
    debt.inventory["limestone"] = 20
    debt.inventory["steel"] = 1
    check(debt.build("wall", 12, 10, "goods")["ok"] and debt.money_cents == -50000, "even in debt")
    var dm: Dictionary = debt.data["map"]["deposits"]["coal_2"]
    debt.inventory["tools"] = 20
    debt.inventory["steel"] = 20
    check(debt.build("coal_mine", int(dm["x"]), int(dm["y"]), "goods")["reason"] == "insufficient_funds", "but a mine's land still needs money")

    print("Two ways to repair")
    var g2 = rich(game())
    var mine: Dictionary = put(g2, "coal_mine", coal.x, coal.y)
    mine["health"] = 50
    var rep: Dictionary = Crisis.repair_materials(g2, mine)
    check(rep == {"tools": 3, "steel": 2}, "half-damaged, with goods: 9 x 50%% x 50%% rounded up, 6 x 50%% x 50%% (%s)" % str(rep))
    var cash: int = g2.repair_cost(int(mine["uid"]))
    var tools_before: int = g2.stock("tools")
    var mb: int = g2.money_cents
    check(g2.repair(int(mine["uid"]), "goods")["ok"] and g2.stock("tools") == tools_before - 3 and g2.money_cents == mb, "repairing with goods uses goods and no money")
    mine["health"] = 50
    mb = g2.money_cents
    tools_before = g2.stock("tools")
    check(g2.repair(int(mine["uid"]))["ok"] and mb - g2.money_cents == cash and g2.stock("tools") == tools_before, "repairing with money uses money and no goods (%s)" % str(cash))
    mine["health"] = 10
    g2.inventory["tools"] = 0
    var rr: Dictionary = g2.repair(int(mine["uid"]), "goods")
    check(not rr["ok"] and rr["reason"] == "missing_materials" and int(mine["health"]) == 10, "without tools it cannot be repaired with goods")

    print("Shipping is limited from the first day")
    var s = game()
    check(s.market.trade_cap == 180 and s.market.trade_room("coal") == 180, "180 units a day in all, from day one")
    check(not s.buy("coal", 181)["ok"] and str(s.buy("coal", 181)["reason"]) == "market_limit", "181 is too many")
    check(s.buy("coal", 100)["ok"] and s.market.trade_room("coal") == 80, "100 is fine, and leaves 80 for any good")
    check(s.buy("iron_ore", 80)["ok"] and not s.buy("coal", 1)["ok"] and not s.sell("steel", 1)["ok"], "the allowance is shared: 80 of another good uses up the rest, and then no good can be traded")
    check(s.shipping_bonus() == 0, "with no railway there is no bonus")
    var s2 = game(landing + 180)
    check(s2.market.trade_cap == 90, "after the landing the allowance halves every 180 days (%d)" % s2.market.trade_cap)
    var sx = GameState.new(DataLoader.relax(real_data()), 5)
    check(sx.market.trade_cap == -1, "a relaxed game has no limit before the landing")

    print("Railways")
    var w = rich(game())
    var t1: Dictionary = put(w, "track", 5, 12)
    check(Rails.shipping_bonus(w) == 0 and Rails.connected_gate(w, 5, 12) == "", "a lone tile that does not touch a gate is cut off")
    check(w.build("track", 2, 12)["reason"] == "railhead_tile", "the gate tile itself cannot be built on")
    w.demolish(int(t1["uid"]))
    var tiles: Array = line_to_warehouse(w)
    check(Rails.connected_gate(w, 7, 12) == "west_gate", "track laid edge to edge from the gate is joined to it")
    check(w.shipping_bonus() == 0 and w.market.trade_cap == 180, "but a line that reaches no warehouse opens nothing")
    var wh: Dictionary = put(w, "warehouse", 7, 13)
    check(w.shipping_bonus() == 270 and w.market.trade_cap == 450, "a warehouse beside it opens the line: +270 a day, 450 in all (%d)" % w.market.trade_cap)
    check(w.market.trade_room("coal") == 450, "and the new room is there at once")
    var wh2: Dictionary = put(w, "warehouse", 6, 11)
    check(w.shipping_bonus() == 345 and w.market.trade_cap == 525, "a second warehouse on the line adds 75 (%d)" % w.market.trade_cap)
    var cut: Dictionary = tiles[2]
    var cut_uid: int = int(cut["uid"])
    w.demolish(cut_uid)
    check(w.shipping_bonus() == 0 and w.market.trade_cap == 180, "one tile missing cuts the line: back to 180")
    put(w, "track", 5, 12)
    check(w.shipping_bonus() == 345, "lay it again and the line is back")
    var diag: Dictionary = tiles[0]
    diag["health"] = 10
    Crisis.apply_market(w)
    check(w.shipping_bonus() == 0, "a damaged tile breaks the line too")
    var rep_r: Dictionary = w.repair(int(diag["uid"]))
    check(rep_r["ok"] and w.shipping_bonus() == 345 and w.market.trade_cap == 525, "repair it and it works again")
    var far = rich(game())
    for x in range(3, 6):
        put(far, "track", x, 12)
    put(far, "track", 6, 11)    # diagonal: not joined
    put(far, "warehouse", 7, 14)
    check(far.shipping_bonus() == 0, "track joined only at a corner is not a line")
    check(not w.set_building_stopped(int(tiles[0]["uid"]), true)["ok"], "track cannot be stopped")
    var cost1: int = w.build_cost("track")
    for x in range(8, 14):
        put(w, "track", x, 12)
    check(w.build_cost("track") == cost1 and cost1 == 30000, "every tile costs the same ($300, or one rail), however long the line")
    check(w.build_materials("track") == {"rails": 1}, "with goods: one rail")
    var landed_w = rich(game(landing + 180))
    line_to_warehouse(landed_w)
    put(landed_w, "warehouse", 7, 13)
    check(landed_w.market.trade_cap == 225, "after the landing a line's allowance halves too: (180 + 270) / 2 = %d" % landed_w.market.trade_cap)
    var e = rich(game())
    put(e, "track", 40, 14)
    for x in range(22, 41):
        put(e, "track", x, 13)
    put(e, "warehouse", 22, 14)
    check(Rails.connected_gate(e, 22, 13) == "east_gate" and e.shipping_bonus() == 600, "a long line to the east gate is worth more: +600 (%d)" % e.shipping_bonus())

    print("Tools for your own people")
    var gt = rich(game(landing))
    gt.inventory["food"] = 500
    gt.inventory["munitions"] = 100
    var shel: Dictionary = put(gt, "shelter", 12, 10)
    var sg = gt.building_at(12, 10)
    put(gt, "field_battery", 13, 10)
    put(gt, "granary", 11, 10)
    gt.inventory["tools"] = 500
    var oven: Dictionary = put(gt, "coke_oven", 14, 9)
    gt.inventory["tools"] = 0
    gt.inventory["munitions"] = 100
    gt.inventory["food"] = 300
    gt.people = 20
    People.staff(gt)
    check(int(oven["crew_yours"]) == 0 and int(oven["crew_hired"]) > 0, "with no tools none of your people can work, hired workers fill in")
    check(People.toolless(gt) > 0, "and the interface can say %d of your people stand idle" % People.toolless(gt))
    gt.inventory["tools"] = 40
    People.staff(gt)
    check(int(oven["crew_yours"]) == 5 and int(oven["crew_hired"]) == 0, "with tools they take the crew")
    var bat: Dictionary = gt.building_at(13, 10)
    check(int(bat["crew_yours"]) == 5, "defenses first")
    var at_work: int = 0
    for b in gt.buildings:
        at_work += int(b.get("crew_yours", 0))
    gt.inventory["tools"] = 0
    gt.tool_carry = 0.0
    People.staff(gt)
    gt.inventory["tools"] = 1
    People.staff(gt)
    check(People.at_work(gt) == 10, "one tool keeps ten of your people at work (0.1 a day each): %d" % People.at_work(gt))
    gt.inventory["tools"] = 40
    People.staff(gt)
    var t0: int = gt.stock("tools")
    check(People.tools_today(gt) == 2, "11 at work wear out 1.1 tools a day, shown as 2 (%d)" % People.tools_today(gt))
    var worn_total: int = 0
    for d in 10:
        worn_total += People.wear_tools(gt)
    check(worn_total == 11 and t0 - gt.stock("tools") == 11, "over ten days they use up 11 tools (%d)" % worn_total)
    check(int(gt.flows["tools"].get("your people", 0)) == -11, "the ledger records them under your people")
    print("  (tool debt)")
    gt.inventory["tools"] = 40
    gt.tool_carry = 0.0
    People.staff(gt)
    gt.inventory["tools"] = 0      # the tools go in the day (sold, built with, lost in ruins) after the crews were set
    People.wear_tools(gt)
    check(gt.tool_carry < 1.0, "what could not be taken is not owed (carry %s)" % str(gt.tool_carry))
    gt.inventory["tools"] = 40
    var before: int = gt.stock("tools")
    People.staff(gt)
    check(People.at_work(gt) == 11, "so with tools back, everybody can work at once (%d)" % People.at_work(gt))
    People.wear_tools(gt)
    check(before - gt.stock("tools") <= 2, "and the next day takes a normal day's wear, not a pile of debt (%d)" % (before - gt.stock("tools")))
    var old_save: Dictionary = gt.to_dict()
    old_save["tool_carry"] = 153.0
    var fixed = GameState.new(real_data(), 1)
    fixed.load_dict(old_save)
    check(fixed.tool_carry < 1.0, "a save holding an old debt loads without it")
    gt.inventory["tools"] = 0
    gt.tool_carry = 0.0
    People.staff(gt)
    check(People.at_work(gt) == 0 and People.toolless(gt) == mini(gt.people, int(People.totals(gt)["needed"])), "with no tools nobody of yours can work (%d idle for tools)" % People.toolless(gt))
    var pre = rich(game(10))
    var o2: Dictionary = put(pre, "coke_oven", 14, 9)
    pre.inventory["tools"] = 0
    People.staff(pre)
    check(int(o2["crew_hired"]) == 5 and People.crew_ratio(pre, o2) == 1.0, "hired workers need no tools: before the landing a full hired crew works with none in stock")

    print("Saving")
    var sv: Dictionary = w.to_dict()
    check(int(sv["version"]) == 13, "saves are version 13")
    var back_g = GameState.new(real_data(), 1)
    check(back_g.load_dict(sv), "a game with track loads")
    check(back_g.shipping_bonus() == w.shipping_bonus() and back_g.count_owned("track") == w.count_owned("track"), "with its railway and shipping limit")
    var carry = game(landing)
    carry.tool_carry = 0.4
    var back2 = GameState.new(real_data(), 1)
    check(back2.load_dict(carry.to_dict()) and absf(back2.tool_carry - 0.4) < 0.0001, "a part-used tool carries over a save")

    print("%d checks, %d failed" % [checks, failures])
    quit(1 if failures > 0 else 0)
