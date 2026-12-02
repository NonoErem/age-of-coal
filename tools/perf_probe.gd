extends SceneTree
## Times the costly parts of a late game: a big base, many walls and track, many creatures.
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/perf_probe.gd

const Crisis = preload("res://sim/crisis.gd")
const People = preload("res://sim/people.gd")
const Rails = preload("res://sim/rails.gd")
const Production = preload("res://sim/production.gd")
const Soundscape = preload("res://sim/soundscape.gd")

var scene: Control


func t0() -> int:
    return Time.get_ticks_usec()


func ms(start: int) -> String:
    return "%.1f ms" % (float(Time.get_ticks_usec() - start) / 1000.0)


func _initialize() -> void:
    scene = load("res://game/main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    var s = scene.state
    s.data["events"]["chance_per_day"] = 0.0
    s.data["crisis"]["aliens"]["spawn_base"] = 0.0
    s.data["crisis"]["aliens"]["spawn_growth_per_day"] = 0.0
    s.money_cents = 9000000000
    for k in s.data["resources"]:
        s.inventory[k] = 300
    s.data["balance"]["base_storage"] = 100000
    s.day = 900
    var kinds: Array = ["coke_oven", "blast_furnace", "steelworks", "shelter", "warehouse", "mg_nest", "searchlight", "granary", "copper_smelter", "machine_shop", "shelter", "shelter"]
    var n: int = 0
    for y in range(1, 22):
        for x in range(4, 36, 2):
            var r: Dictionary = s.build(kinds[n % kinds.size()], x, y)
            if r["ok"]:
                n += 1
    for x in range(1, 39):
        s.build("track", x, 23)
    for y in range(1, 23):
        s.build("wall", 2, y)
        s.build("wall", 37, y)
    s.people = 800
    for i in 30:
        s.aliens.append({"id": i, "type": "crawler", "x": i % 40, "y": 0, "hp": 40, "max_hp": 40, "attack": 6, "speed": 1, "age": 0, "wander_x": 20, "wander_y": 10})
    print("buildings: %d, aliens %d" % [s.buildings.size(), s.aliens.size()])
    scene.refresh_all()
    await process_frame
    await process_frame

    var st: int = t0()
    for i in 10:
        People.staff(s)
    print("People.staff x10: " + ms(st))
    st = t0()
    for i in 10:
        Crisis.apply_market(s)
    print("Crisis.apply_market x10: " + ms(st))
    st = t0()
    for i in 10:
        Rails.connected_map(s)
    print("Rails.connected_map x10: " + ms(st))
    st = t0()
    for i in 10:
        Soundscape.mix(s, scene.map_view.visible_range())
    print("Soundscape.mix x10: " + ms(st))
    st = t0()
    for i in 10:
        Production.current_upkeep(s)
    print("current_upkeep x10: " + ms(st))
    st = t0()
    for i in 3:
        scene.refresh_all()
    print("refresh_all x3: " + ms(st))
    for part in ["top_bar", "market_panel", "production_panel", "contracts_panel", "automation_panel", "time_bar", "night", "night_lights", "companies_panel", "news_panel", "inspector", "build_bar"]:
        st = t0()
        for i in 3:
            if part == "top_bar":
                scene.top_bar.refresh(false, 1)
            else:
                scene.get(part).refresh()
        print("  %s.refresh x3: %s" % [part, ms(st)])
    st = t0()
    for i in 20:
        scene.map_view.queue_redraw()
        await process_frame
    print("20 frames with a map redraw: " + ms(st))
    st = t0()
    for i in 20:
        await process_frame
    print("20 frames without: " + ms(st))
    st = t0()
    for i in 20:
        var ev := InputEventMouseMotion.new()
        ev.position = scene.map_view._tile_rect(5 + i, 6).get_center()
        scene.map_view._gui_input(ev)
        await process_frame
    print("20 frames with the mouse moving to a new tile each (only the hover layer redraws): " + ms(st))
    st = t0()
    for i in 10:
        scene.select_tile(10 + i, 10)
    print("select_tile x10: " + ms(st))
    st = t0()
    scene.set_tool("wall")
    for i in 10:
        scene.map_clicked(3, 1 + i)
    print("map_clicked (build wall) x10: " + ms(st))
    scene.clear_tool()
    st = t0()
    for i in 5:
        s.advance_day()
    print("advance_day x5: " + ms(st))
    quit()
