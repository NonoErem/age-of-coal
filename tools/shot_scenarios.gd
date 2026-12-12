extends RefCounted

const Crisis = preload("res://sim/crisis.gd")
const Chimneys = preload("res://ui/chimneys.gd")
## Sets the game up in a few interesting situations so the screens can be photographed.

func _find(state, resource: String, richness: float) -> Vector2i:
    for id in state.data["map"]["deposits"]:
        var d: Dictionary = state.data["map"]["deposits"][id]
        if d["resource"] == resource and is_equal_approx(float(d["richness"]), richness):
            return Vector2i(int(d["x"]), int(d["y"]))
    return Vector2i(-1, -1)


func _stock_up(s) -> void:
    for k in ["rails", "steel", "tools", "machinery", "copper_ingot"]:
        s.inventory[k] = maxi(s.stock(k), 400)


func run(scene: Control, name: String) -> void:
    var s = scene.state
    match name:
        "build":
            scene.set_tool("coal_mine")
            var p: Vector2i = _find(s, "coal", 1.0)
            scene.map_view.hover = p
            scene.select_tile(p.x, p.y)
        "build_bad":
            scene.set_tool("iron_mine")
            var p2: Vector2i = _find(s, "coal", 1.0)
            scene.map_view.hover = p2
            scene.select_tile(p2.x, p2.y)
        "storage":
            _stock_up(s)
            s.money_cents = 6000000
            var sc: Vector2i = _find(s, "coal", 1.0)
            var si: Vector2i = _find(s, "iron_ore", 1.0)
            scene.set_tool("coal_mine")
            scene.map_clicked(sc.x, sc.y)
            scene.set_tool("iron_mine")
            scene.map_clicked(si.x, si.y)
            scene.set_tool("coke_oven")
            scene.map_clicked(11, 9)
            scene.set_tool("warehouse")
            scene.map_clicked(14, 10)
            scene.clear_tool()
            s.demolish(int(s.buildings[3]["uid"]))  # no warehouse yet: the yard is the only storage
            s.inventory = {"coal": 110, "iron_ore": 60, "steel": 70}
            s.set_building_stopped(int(s.buildings[1]["uid"]), true)
            for d in 4:
                s.advance_day()
                scene._log_day()
            scene.select_tile(sc.x, sc.y)
            scene.tabs.current_tab = 1
            scene.refresh_all()
        "bottleneck":
            s.money_cents = 6000000
            var c1: Vector2i = _find(s, "coal", 1.0)
            scene.set_tool("coal_mine")
            scene.map_clicked(c1.x, c1.y)
            scene.set_tool("coke_oven")
            scene.map_clicked(11, 9)
            scene.set_tool("blast_furnace")
            scene.map_clicked(13, 9)
            scene.clear_tool()
            s.inventory["iron_ore"] = 0
            for d in 5:
                s.advance_day()
                scene._log_day()
            scene.select_tile(13, 9)
            scene.tabs.current_tab = 1
            scene.refresh_all()
        "telegram", "paper_warning":
            s.data["events"]["chance_per_day"] = 0.0
            for d in 329:
                s.advance_day()
            scene._log_day()
            scene.refresh_all()
        "paper_landing", "paper_collapse":
            s.data["events"]["chance_per_day"] = 0.0
            s.build("coke_oven", 11, 9)
            s.day = (int(s.data["crisis"]["landing_day"]) if name == "paper_landing" else int(Crisis.phases(s)[-1]["start"])) - 2
            Crisis.apply_market(s)
            s.advance_day()
            if name == "paper_landing":
                scene.close_messages()
                s.advance_day()
            else:
                s.advance_day()
            scene._log_day()
            scene.refresh_all()
        "invasion", "invasion_late":
            s.data["events"]["chance_per_day"] = 0.0
            s.money_cents = 50000000
            for spot in [["coke_oven", 11, 9], ["blast_furnace", 13, 9], ["steelworks", 15, 10], ["warehouse", 12, 11], ["munitions_works", 14, 12], ["mg_nest", 9, 7], ["mg_nest", 17, 8], ["mg_nest", 10, 13], ["field_battery", 14, 7]]:
                s.build(spot[0], spot[1], spot[2])
            for id in s.revealed_deposit_ids():
                var d: Dictionary = s.data["map"]["deposits"][id]
                if abs(int(d["x"]) - 13) <= 6 and abs(int(d["y"]) - 10) <= 5:
                    s.build({"coal": "coal_mine", "iron_ore": "iron_mine", "limestone": "limestone_quarry", "copper_ore": "copper_mine"}[d["resource"]], int(d["x"]), int(d["y"]))
            s.money_cents = 4200000
            for d in 455:
                if s.stock("munitions") < 20:
                    s.inventory["munitions"] = s.stock("munitions") + 20
                for b in s.buildings:
                    if Crisis.is_damaged(s, b):
                        s.money_cents += s.repair_cost(int(b["uid"]))
                        s.repair(int(b["uid"]))
                s.advance_day()
            s.money_cents = 3850000
            for d in 18:
                s.advance_day()
                scene._log_day()
            scene.close_messages()
            var hit: Dictionary = {}
            for b in s.buildings:
                if int(b["health"]) < Crisis.max_health(s, b) and str(s.data["buildings"][b["type"]]["kind"]) != "defense":
                    hit = b
            if hit.is_empty():
                hit = s.buildings[2]
                hit["health"] = 70
                hit["status"] = "damaged"
            scene.map_view.cover_button.button_pressed = true
            scene.select_tile(int(hit["x"]), int(hit["y"]))
            scene.market_panel.select_resource("munitions")
            if name == "invasion_late":
                s.day += 420
                Crisis.apply_market(s)
            scene.refresh_all()
            scene.night.color = Crisis.night_tint(s)
        "upgrades":
            s.data["events"]["chance_per_day"] = 0.0
            _stock_up(s)
            s.money_cents = 90000000
            var picks: Array = []
            for dep in ["coal_2", "coal_1", "iron_1", "limestone_1"]:
                var info: Dictionary = s.data["map"]["deposits"][dep]
                var kind: String = {"coal": "coal_mine", "iron_ore": "iron_mine", "limestone": "limestone_quarry"}[str(info["resource"])]
                var r: Dictionary = s.build(kind, int(info["x"]), int(info["y"]))
                if r["ok"]:
                    picks.append(int(r["uid"]))
            s.build("warehouse", 8, 7)
            s.upgrade(picks[0])
            s.upgrade(picks[0], "goods")
            s.upgrade(picks[1])
            s.upgrade(picks[2], "goods")
            for d in 4:
                s.advance_day()
            var sel: Dictionary = s.building_by_uid(picks[1])
            scene.build_bar.set_pay("goods")
            scene.select_tile(int(sel["x"]), int(sel["y"]))
            scene.refresh_all()
        "walls", "ledger", "problems", "highlight":
            s.data["events"]["chance_per_day"] = 0.0
            s.data["crisis"]["aliens"]["spawn_base"] = 0.0
            s.data["crisis"]["aliens"]["spawn_growth_per_day"] = 0.0
            s.data["balance"]["base_storage"] = 4000
            _stock_up(s)
            s.inventory["limestone"] = 700
            s.money_cents = 90000000
            s.day = 380
            for spot in [["coke_oven", 22, 13], ["blast_furnace", 23, 13], ["warehouse", 22, 14], ["mg_nest", 23, 14], ["searchlight", 21, 14], ["shelter", 24, 14], ["granary", 24, 13]]:
                s.build(spot[0], spot[1], spot[2])
            s.build("coal_mine", 24, 15)
            scene.build_bar.set_pay("goods")
            scene.set_tool("wall")
            for x in range(20, 27):
                scene.map_clicked(x, 9)
                if x != 21:
                    scene.map_clicked(x, 15)
            for y in range(12, 17):
                scene.map_clicked(18, y)
                scene.map_clicked(24, y)
            s.add_rule("coal", "keep", 120)
            s.add_rule("iron_ore", "keep", 60)
            s.add_rule("limestone", "keep", 60)
            s.add_rule("food", "keep", 60)
            for d in 30:
                s.inventory["munitions"] = maxi(s.stock("munitions"), 40)
                if d == 18:
                    s.aliens = [{"id": 1, "type": "strider", "x": 30, "y": 13, "hp": 120, "max_hp": 120, "attack": 14, "speed": 1, "age": 0, "wander_x": 32, "wander_y": 13}]
                s.advance_day()
            scene.close_messages()
            scene.set_tool("wall")
            scene.map_view.hover = Vector2i(27, 14)
            scene.select_tile(26, 13)
            if name == "ledger":
                scene.clear_tool()
                scene.tabs.current_tab = 1
            if name == "problems":
                scene.clear_tool()
                scene.map_view.fold_button.button_pressed = true
                scene.map_view.problems_button.button_pressed = true
                s.set_building_stopped(int(s.building_at(23, 13)["uid"]), true)
                var wh: Dictionary = s.building_at(22, 14)
                wh["health"] = 40
                wh["status"] = "damaged"
                scene.map_view.zoom_by(1.6, Vector2(820, 330))
            if name == "highlight":
                scene.set_tool("coke_oven")
                scene.map_view.hover = Vector2i(28, 14)
            scene.refresh_all()
            scene.night.color = Crisis.night_tint(s)
        "rails":
            s.data["events"]["chance_per_day"] = 0.0
            _stock_up(s)
            s.money_cents = 90000000
            for x in range(3, 10):
                scene.set_tool("track")
                scene.map_clicked(x, 10)
            for pt in [Vector2i(9, 11), Vector2i(9, 10), Vector2i(9, 9), Vector2i(10, 9)]:
                scene.map_clicked(pt.x, pt.y)
            scene.set_tool("warehouse")
            scene.map_clicked(7, 13)
            scene.map_clicked(10, 10)
            scene.set_tool("coke_oven")
            scene.map_clicked(12, 10)
            scene.set_tool("track")
            for x in range(22, 41):
                scene.map_clicked(x, 11)
            scene.map_clicked(40, 14)
            scene.clear_tool()
            for d in 3:
                s.advance_day()
            scene.market_panel.select_resource("coal")
            scene.select_tile(2, 12)
            scene.refresh_all()
        "refuge", "night_lights", "night_zoom", "night_crisis", "dusk_early", "dusk_mid":
            _stock_up(s)
            s.data["events"]["chance_per_day"] = 0.0
            s.money_cents = 90000000
            for spot in [["coke_oven", 11, 9], ["blast_furnace", 13, 9], ["steelworks", 15, 10], ["warehouse", 12, 11], ["munitions_works", 14, 12], ["mg_nest", 10, 7], ["mg_nest", 16, 8], ["field_battery", 13, 7], ["shelter", 14, 8], ["shelter", 12, 10], ["granary", 10, 11], ["searchlight", 11, 7], ["searchlight", 13, 6], ["coke_oven", 30, 18], ["mg_nest", 9, 10]]:
                var placed: bool = false
                for rr in 4:
                    for dy in range(-rr, rr + 1):
                        for dx in range(-rr, rr + 1):
                            if not placed and s.check_placement(spot[0], spot[1] + dx, spot[2] + dy) == "":
                                s.build(spot[0], spot[1] + dx, spot[2] + dy)
                                placed = true
            var days: int = 420 if name == "refuge" else (int(s.data["crisis"]["landing_day"]) - 120 if name == "dusk_early" else (int(s.data["crisis"]["landing_day"]) + 150 if name == "dusk_mid" else (900 if name == "night_crisis" else 600)))
            for d in days:
                s.inventory["munitions"] = maxi(s.stock("munitions"), 40)
                s.inventory["coal"] = maxi(s.stock("coal"), 60)
                s.inventory["food"] = maxi(s.stock("food"), mini(s.food_capacity(), 150))
                s.money_cents = maxi(s.money_cents, 5000000)
                _stock_up(s)
                for b in s.buildings:
                    if Crisis.is_damaged(s, b):
                        s.repair(int(b["uid"]))
                s.advance_day()
            scene.close_messages()
            scene.select_tile(11, 9)
            scene.refresh_all()
            scene.night.color = Crisis.night_tint(s)
            if name == "night_crisis":
                var sl: Dictionary = {}
                for b in s.buildings:
                    if str(b["type"]) == "searchlight":
                        sl = b
                var spots: Array = []
                for dy in range(-3, 6):
                    for dx in range(-6, 8):
                        if s.check_placement("warehouse", int(sl["x"]) + dx, int(sl["y"]) + dy) == "":
                            spots.append(Vector2i(int(sl["x"]) + dx, int(sl["y"]) + dy))
                var inside: Vector2i = spots[0]
                var outside: Vector2i = spots[0]
                for p in spots:
                    if maxi(absi(p.x - int(sl["x"])), absi(p.y - int(sl["y"]))) <= 3 and (inside == spots[0] or p.x > inside.x):
                        inside = p
                    if maxi(absi(p.x - int(sl["x"])), absi(p.y - int(sl["y"]))) >= 6 and (outside == spots[0] or p.x > outside.x):
                        outside = p
                s.aliens = [{"id": 1, "type": "strider", "x": inside.x, "y": inside.y, "hp": 120, "max_hp": 120, "attack": 14, "speed": 1, "age": 0, "wander_x": inside.x, "wander_y": inside.y},
                    {"id": 2, "type": "strider", "x": outside.x, "y": outside.y, "hp": 120, "max_hp": 120, "attack": 14, "speed": 1, "age": 0, "wander_x": outside.x, "wander_y": outside.y}]
                var burnt: int = 0
                for p in spots:
                    if burnt < 2 and absi(p.x - int(sl["x"])) >= 4 and absi(p.y - int(sl["y"])) <= 2 and not s.aliens.any(func(al): return int(al["x"]) == p.x and int(al["y"]) == p.y):
                        Crisis.leave_ruin(s, p.x, p.y, "coke_oven")
                        burnt += 1
                scene.map_view.zoom_by(1.7, scene.map_view.size * 0.5)
                scene.map_view.center_on(float(sl["x"]) + 3.0, float(sl["y"]) + 1.0)
                scene.refresh_all()
            if name == "night_zoom":
                # Zoomed in with the searchlights off screen to the left: their beams still reach in.
                scene.map_view.zoom_by(3.6, scene.map_view.size * 0.5)
                scene.map_view.center_on(20.0, 8.0)
        "land":
            # A working base by day: mines, ovens, furnaces, a steelworks, smelter and workshop, with their smoke.
            s.data["events"]["chance_per_day"] = 0.0
            s.data["balance"]["base_storage"] = 5000
            s.money_cents = 90000000
            _stock_up(s)
            var spots: Array = [["coal_mine", 5, 5], ["coal_mine", 10, 11], ["iron_mine", 8, 4], ["iron_mine", 14, 14], ["limestone_quarry", 12, 7], ["copper_mine", 17, 9],
                ["coke_oven", 11, 9], ["coke_oven", 12, 9], ["blast_furnace", 14, 10], ["steelworks", 16, 11], ["copper_smelter", 18, 11], ["workshop", 13, 12],
                ["munitions_works", 15, 7], ["shelter", 10, 8], ["shelter", 19, 8], ["warehouse", 13, 6]]
            for spot in spots:
                var placed2: bool = false
                for rr in 3:
                    for dy in range(-rr, rr + 1):
                        for dx in range(-rr, rr + 1):
                            if not placed2 and s.check_placement(spot[0], spot[1] + dx, spot[2] + dy) == "":
                                s.build(spot[0], spot[1] + dx, spot[2] + dy)
                                placed2 = true
            for d in 25:
                for k in ["coal", "iron_ore", "limestone", "copper_ore", "coke", "pig_iron", "steel", "food"]:
                    s.inventory[k] = maxi(s.stock(k), 120)
                s.advance_day()
            scene.map_view.center_on(14.0, 10.0)
            scene.select_tile(11, 9)
            scene.refresh_all()
            scene.chimneys.emitters = Chimneys.chimneys(s, scene.map_view.visible_range())
            scene.chimneys._t = 3.3
            scene.chimneys.queue_redraw()
        "bright":
            s.data["events"]["chance_per_day"] = 0.0
            s.money_cents = 9000000
            for spot in [["coke_oven", 11, 9], ["blast_furnace", 13, 9], ["warehouse", 12, 11]]:
                s.build(spot[0], spot[1], spot[2])
            for d in 12:
                s.advance_day()
            scene.select_tile(11, 9)
            scene.refresh_all()
        "dusk":
            s.data["events"]["chance_per_day"] = 0.0
            for d in 372:
                s.advance_day()
            scene.refresh_all()
            scene.night.color = Crisis.night_tint(s)
        "survey":
            s.money_cents = 3000000
            s.data["events"]["chance_per_day"] = 0.0
            scene.set_survey(1)
            scene.map_clicked(24, 14)
            scene.set_survey(2)
            scene.map_clicked(24, 16)
            scene.map_clicked(26, 20)
            scene.set_survey(2)
            scene.map_view.hover = Vector2i(16, 7)
            scene.select_tile(24, 15)
            scene.refresh_all()
            scene.map_view.queue_redraw()
        "rules":
            s.money_cents = 3000000
            s.data["events"]["chance_per_day"] = 0.0
            s.add_rule("coal", "keep", 100)
            s.add_rule("steel", "sell_above", 20, 9000)
            s.add_rule("iron_ore", "keep", 40, 1200, 15, 500000)
            for d in 8:
                s.advance_day()
                scene._log_day()
            scene.tabs.current_tab = 3
            scene.automation_panel.show_rules()
            scene.rules_panel.kind_pick.select(1)
            scene.rules_panel.res_pick.select(scene.rules_panel.resource_ids.find("copper_ore"))
            scene.refresh_all()
        "play", "log_detached", "market_trade", "rules_view", "production", "contracts", "menu", "news", "newsmarket", "orders", "companies", "rivalmarket":
            s.money_cents = 6000000
            var coal: Vector2i = _find(s, "coal", 1.0)
            var iron: Vector2i = _find(s, "iron_ore", 1.0)
            var lime: Vector2i = _find(s, "limestone", 1.0)
            scene.set_tool("coal_mine")
            scene.map_clicked(coal.x, coal.y)
            scene.set_tool("iron_mine")
            scene.map_clicked(iron.x, iron.y)
            scene.set_tool("limestone_quarry")
            scene.map_clicked(lime.x, lime.y)
            scene.set_tool("coke_oven")
            scene.map_clicked(11, 9)
            scene.set_tool("blast_furnace")
            scene.map_clicked(13, 9)
            scene.set_tool("steelworks")
            scene.map_clicked(15, 10)
            scene.clear_tool()
            var coal2: Vector2i = _find(s, "coal", 0.6)
            scene.set_tool("coal_mine")
            scene.map_clicked(coal2.x, coal2.y)
            scene.clear_tool()
            for d in 34:
                if d == 10:
                    s.sell("coal", 25)
                if d == 20:
                    s.sell("coal", 25)
                s.advance_day()
                scene._log_day()
            scene.accept_offer_for_test()
            scene.select_tile(11, 9)
            scene.market_panel.select_resource("coal")
            scene.refresh_all()
            if name == "rules_view":
                s.add_rule("coal", "keep", 100)
                s.add_rule("iron_ore", "sell_above", 40)
                scene.tabs.current_tab = 3
                scene.automation_panel.show_rules()
                scene.refresh_all()
            if name == "market_trade":
                s.inventory["coal"] = 60
                scene.refresh_all()
                scene.market_panel.qty_box.get_line_edit().text = "35"
                scene.market_panel.qty_box.get_line_edit().text_changed.emit("35")
                scene.market_panel.big_chart.visible = false
                scene.market_panel.detail_event.visible = false
                for _f in 3:
                    await scene.get_tree().process_frame
                scene.market_panel.ensure_control_visible(scene.market_panel.max_sell_button)
            if name == "log_detached":
                scene.event_log.float_rect = Rect2(330, 330, 420, 190)
                scene.event_log.set_detached(true, false)
            if name == "production":
                scene.tabs.current_tab = 1
            if name == "contracts":
                scene.tabs.current_tab = 2
            if name == "orders":
                s.data["events"]["chance_per_day"] = 0.0
                s.start_standing_order("coal", "sell", 20, 30)
                s.start_standing_order("iron_ore", "buy", 10, 12, 1500)
                s.start_standing_order("steel", "sell", 15, 20, 9500)
                for d in 5:
                    s.advance_day()
                    scene._log_day()
                scene.tabs.current_tab = 3
                scene.orders_panel.side_pick.select(0)
                scene.orders_panel.res_pick.select(scene.orders_panel.resource_ids.find("coal"))
                scene.refresh_all()
            if name == "news" or name == "newsmarket":
                var ME = load("res://sim/market_events.gd")
                s.data["events"]["chance_per_day"] = 0.0
                var strike: Dictionary = ME.announce(s, "miners_strike")
                strike["start_day"] = s.day + 1
                strike["end_day"] = s.day + 20
                s.advance_day()
                ME.announce(s, "shipbuilding")
                scene._log_day()
                scene.market_panel.select_resource("coal")
                scene.tabs.current_tab = 5 if name == "news" else 0
                scene.refresh_all()
            if name == "companies" or name == "rivalmarket":
                s.data["events"]["chance_per_day"] = 0.0
                s.money_cents = 6000000
                s.rivals["northern"]["cash"] = -1000000000
                s.rivals["albion"]["strength"] = 0.62
                s.rivals["albion"]["status"] = "weakened"
                s.rivals["albion"]["cash"] = 60000
                s.buy_company("midland")
                for d in 12:
                    s.advance_day()
                    scene._log_day()
                scene.tabs.current_tab = 4 if name == "companies" else 0
                scene.market_panel.select_resource("rails")
                scene.refresh_all()
            if name == "menu":
                var SaveManager = load("res://game/save_manager.gd")
                scene.save_dir = "user://shots_saves"
                for slot in SaveManager.all_slots():
                    SaveManager.delete_save(slot, scene.save_dir)
                SaveManager.save(s, "slot_1", scene.save_dir)
                for d in 6:
                    s.advance_day()
                SaveManager.save(s, SaveManager.AUTOSAVE, scene.save_dir)
                var f: FileAccess = FileAccess.open(SaveManager.path("slot_3", scene.save_dir), FileAccess.WRITE)
                f.store_string("{ broken")
                f.close()
                scene.open_menu()
                scene.menu.on_save_pressed("slot_1")
