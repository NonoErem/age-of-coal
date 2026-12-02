extends SceneTree
## Shipping limit: one allowance a day for everything you trade, by hand or by automation.
## Regression: automation used to run at the end of the day against the closing day's allowance, then the allowance reset,
## so a player could ship the full limit by hand on top of what automation had just bought.
##   godot --headless --path . -s tests/shipping_test.gd

const DataLoader = preload("res://sim/data_loader.gd")
const GameState = preload("res://sim/game_state.gd")
const Crisis = preload("res://sim/crisis.gd")

var checks: int = 0
var failures: int = 0


func check(cond: bool, label: String) -> void:
    checks += 1
    if cond:
        print("  ok    " + label)
    else:
        failures += 1
        print("  FAIL  " + label)


func game() -> Object:
    var d: Dictionary = DataLoader.load_game_data()
    DataLoader.relax(d)
    d["events"]["chance_per_day"] = 0.0
    d["crisis"]["aliens"]["spawn_base"] = 0.0
    d["crisis"]["aliens"]["spawn_growth_per_day"] = 0.0
    d["companies"]["take_contracts"] = false
    d["balance"]["base_storage"] = 100000
    d["crisis"]["access"]["trade_cap_start"] = 300   # one order or rule may trade up to max_qty_per_day (500): keep the whole allowance below it
    var gs = GameState.new(d, 4)
    gs.day = int(d["crisis"]["landing_day"]) + 10
    gs.money_cents = 1000000000
    gs.inventory["coal"] = 0
    gs.advance_day()
    return gs


func _init() -> void:
    print("Standing orders share the day's allowance with you")
    var gs = game()
    var cap: int = gs.market.trade_cap
    check(cap > 60 and gs.market.trade_room("coal") == cap, "a fresh day, a full allowance of %d" % cap)
    gs.data["crisis"]["access"]["trade_cap_halving_days"] = 100000.0   # keep the allowance steady so the numbers can be read
    Crisis.apply_market(gs)
    cap = gs.market.trade_cap
    check(gs.start_standing_order("coal", "buy", cap, 5)["ok"], "a standing order to buy the whole allowance each day")
    gs.advance_day()
    check(gs.stock("coal") == cap, "it bought %d at dawn" % cap)
    check(gs.market.trade_room("coal") == 0 and gs.market.trade_room("steel") == 0, "and that is today's allowance gone, for every good (%d left)" % gs.market.trade_room("coal"))
    var r: Dictionary = gs.buy("coal", 1)
    check(not r["ok"] and str(r["reason"]) == "market_limit", "so you cannot buy more by hand (%s)" % str(r.get("reason", "")))
    r = gs.sell("coal", 1)
    check(not r["ok"] and str(r["reason"]) == "market_limit", "or sell")
    check(not gs.buy("iron_ore", 5)["ok"], "and another good is stopped too: the allowance is one for all")
    gs.advance_day()
    check(gs.stock("coal") == 2 * cap, "the next morning the order runs again (%d)" % gs.stock("coal"))

    print("A manual trade does not use up the next day's automation")
    var g2 = game()
    g2.data["crisis"]["access"]["trade_cap_halving_days"] = 100000.0
    Crisis.apply_market(g2)
    cap = g2.market.trade_cap
    check(g2.buy("coal", cap)["ok"], "you buy the whole allowance by hand today")
    check(g2.start_standing_order("coal", "buy", 10, 5)["ok"], "and a standing order is set up")
    g2.advance_day()
    check(g2.stock("coal") == cap + 10, "tomorrow's order still runs in full (%d)" % g2.stock("coal"))
    check(g2.market.trade_room("coal") == cap - 10, "and leaves you the rest of tomorrow's allowance (%d)" % g2.market.trade_room("coal"))

    print("Rules too")
    var g3 = game()
    g3.data["crisis"]["access"]["trade_cap_halving_days"] = 100000.0
    Crisis.apply_market(g3)
    cap = g3.market.trade_cap
    check(g3.add_rule("coal", "keep", cap + 50)["ok"], "a rule that keeps more coal than a day can ship")
    g3.advance_day()
    check(g3.stock("coal") == cap and g3.market.trade_room("coal") == 0, "it takes exactly the allowance (%d)" % g3.stock("coal"))
    check(not g3.buy("coal", 1)["ok"], "and you cannot top it up by hand")

    print("One allowance for every good together")
    var g5 = game()
    g5.data["crisis"]["access"]["trade_cap_halving_days"] = 100000.0
    Crisis.apply_market(g5)
    cap = g5.market.trade_cap
    check(g5.buy("coal", 100)["ok"] and g5.buy("iron_ore", 100)["ok"] and g5.market.trade_used() == 200, "100 coal and 100 iron ore use 200 of the allowance")
    check(g5.market.trade_room("steel") == cap - 200 and g5.market.trade_room("coal") == cap - 200, "and what is left is the same for every good (%d)" % g5.market.trade_room("steel"))
    var over: Dictionary = g5.buy("limestone", cap - 199)
    check(not over["ok"] and str(over["reason"]) == "market_limit" and int(over["room"]) == cap - 200, "a third good asking for more than is left is refused, with what is left")
    check(g5.sell("coal", 50)["ok"] and g5.market.trade_used() == 250, "selling counts too")
    g5.advance_day()
    check(g5.market.trade_used() == 0 and g5.market.trade_room("coal") == g5.market.trade_cap, "the next day it is whole again")
    var ids: Array = g5.data["resources"].keys()
    var mid_price: float = g5.market.spot_price("coal")
    g5.buy("coal", 100)
    check(g5.market.volume_today["coal"] == 100.0 and g5.market.volume_today["iron_ore"] == 0.0, "each good still keeps its own price impact: only coal's pressure moved (%d goods)" % ids.size())

    print("Before the landing there is no limit and nothing changes")
    var d: Dictionary = DataLoader.load_game_data()
    DataLoader.relax(d)
    d["events"]["chance_per_day"] = 0.0
    d["balance"]["base_storage"] = 100000
    var g4 = GameState.new(d, 4)
    g4.money_cents = 1000000000
    check(g4.market.trade_room("coal") == -1 and g4.buy("coal", 100)["ok"], "no limit early on")

    print("%d checks, %d failed" % [checks, failures])
    quit(1 if failures > 0 else 0)
