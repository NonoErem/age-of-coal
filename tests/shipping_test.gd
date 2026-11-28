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
    check(cap > 20 and gs.market.trade_room("coal") == cap, "a fresh day, a full allowance of %d" % cap)
    gs.data["crisis"]["access"]["trade_cap_halving_days"] = 100000.0   # keep the allowance steady so the numbers can be read
    Crisis.apply_market(gs)
    cap = gs.market.trade_cap
    check(gs.start_standing_order("coal", "buy", cap, 5)["ok"], "a standing order to buy the whole allowance each day")
    gs.advance_day()
    check(gs.stock("coal") == cap, "it bought %d at dawn" % cap)
    check(gs.market.trade_room("coal") == 0, "and that is today's allowance gone (%d left)" % gs.market.trade_room("coal"))
    var r: Dictionary = gs.buy("coal", 1)
    check(not r["ok"] and str(r["reason"]) == "market_limit", "so you cannot buy more by hand (%s)" % str(r.get("reason", "")))
    r = gs.sell("coal", 1)
    check(not r["ok"] and str(r["reason"]) == "market_limit", "or sell")
    check(gs.buy("iron_ore", 5)["ok"], "another good is not affected")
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
