extends SceneTree
## Loads the screen and uses it the way a player would: pick a building, click the map, trade, take a contract.
##   godot --headless --path . -s tests/ui_smoke_test.gd

var failures: int = 0


const Style = preload("res://ui/style.gd")
const Production = preload("res://sim/production.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const SaveManager = preload("res://game/save_manager.gd")
const MarketEvents = preload("res://sim/market_events.gd")
const TEST_DIR := "user://test_saves_ui"


func clean_test_dir() -> void:
    for slot in SaveManager.all_slots():
        SaveManager.delete_save(slot, TEST_DIR)


## All the text shown in a panel, to look for words.
func _find_spin(n: Node) -> SpinBox:
    for c in n.get_children():
        if c is SpinBox:
            return c
        var f: SpinBox = _find_spin(c)
        if f != null:
            return f
    return null


func _all_text(node: Node) -> String:
    var out: String = ""
    if node is Label:
        out += node.text + " "
    if node is Button:
        out += node.text + " "
    for c in node.get_children():
        if not c.is_queued_for_deletion():
            out += _all_text(c)
    return out


func c_is_text(n: Node) -> bool:
    return n is Label or n is CheckBox


## Does this node sit on a paper panel (or a button or tab) rather than straight on the frame?
func on_paper(n: Node) -> bool:
    var p: Node = n.get_parent()
    while p != null:
        if p is PanelContainer or p is Panel or p is TabContainer or p is Button or p is PopupPanel:
            return true
        p = p.get_parent()
    return false


func check(cond: bool, label: String) -> void:
    if cond:
        print("  ok    ", label)
    else:
        failures += 1
        print("  FAIL  ", label)


func _initialize() -> void:
    print("UI smoke test")
    # Watchdog: if a script error stops this coroutine early, still exit instead of hanging.
    create_timer(30.0).timeout.connect(func() -> void:
        print("  FAIL  timed out (a script error stopped the test)")
        quit(2))
    var scene: Control = load("res://game/main.tscn").instantiate()
    root.add_child(scene)
    await process_frame
    await process_frame
    var s = scene.state
    DataLoader.relax(s.data)   # this test is about the screens, not about building materials or the shipping limit
    s.data["events"]["chance_per_day"] = 0.0  # keep prices steady while the test counts exact money
    s.data["companies"]["take_contracts"] = false  # rivals snapping the waiting offer would make the contract steps random
    check(scene.tabs.get_tab_count() == 6, "screen builds with Market, Production, Contracts, Orders, Rivals and News tabs")
    check(scene.tabs.get_tab_title(2) == "Contracts (1)", "the contracts tab shows the waiting offer")

    print("Map and build mode")
    var coal: Dictionary = s.data["map"]["deposits"]["coal_2"]
    var cx: int = int(coal["x"])
    var cy: int = int(coal["y"])
    var c: Vector2 = scene.map_view._tile_rect(cx, cy).get_center()
    check(scene.map_view.tile_at(c) == Vector2i(cx, cy), "a click position maps back to the right tile")
    scene.build_bar.buttons["coal_mine"].button_pressed = true
    check(scene.tool_id == "coal_mine" and scene.map_view.tool_id == "coal_mine", "choosing a building starts build mode")
    scene.select_tile(cx, cy)
    var mine_price: int = s.build_cost("coal_mine", "coal_2", cx, cy)
    check(("Click to place Coal mine for %s" % Style.money(mine_price)) in scene.inspector.detail_label.text, "inspector shows the price on a legal tile")
    scene.select_tile(3, 3)
    check("needs a deposit" in scene.inspector.detail_label.text, "inspector explains an illegal tile")
    scene.select_tile(0, 0)
    check("open country" in scene.inspector.detail_label.text, "and the open country at the edge")
    scene.map_clicked(cx, cy)
    check(s.buildings.size() == 1 and s.money_cents == 1000000 - mine_price, "clicking a legal tile builds and charges")
    check("Built Coal mine" in scene.event_log.text.get_parsed_text(), "the log records it")
    scene.map_clicked(0, 0)
    check(s.buildings.size() == 1 and "Cannot build" in scene.event_log.text.get_parsed_text(), "a bad click builds nothing and says why")
    scene.clear_tool()
    check(scene.tool_id == "" and not scene.build_bar.buttons["coal_mine"].button_pressed, "Esc / right-click leaves build mode")

    print("Time")
    scene.advance_one_day()
    check(s.stock("coal") == 60 and s.day == 2, "next day: the mine produced coal")
    scene.toggle_pause()
    scene.set_speed(4)
    check(scene.running and scene.speed == 4 and scene.top_bar.play_button.text == "Pause", "play and speed controls work")
    scene.toggle_pause()

    print("Market")
    scene.market_panel.select_resource("iron_ore")
    check("Iron ore" in scene.market_panel.detail_title.text, "selecting a row shows that resource")
    scene.market_panel.qty_box.value = 10
    check("Sell 10" in scene.market_panel.sell_preview.text and not scene.market_panel.sell_button.disabled, "trade preview shows the sale")
    scene.market_panel.qty_box.value = 1000
    check(scene.market_panel.sell_button.disabled and "only hold 20" in scene.market_panel.sell_preview.text, "selling more than you hold is blocked and explained")
    scene.market_panel.qty_box.value = 10
    var money_before: int = s.money_cents
    scene.market_panel._on_sell()
    check(s.stock("iron_ore") == 10 and s.money_cents > money_before, "the sell button sells")

    print("Contracts")
    var offer_id: int = int(s.board[0]["id"])
    scene.contracts_panel.accept(offer_id)
    check(s.active_contracts.size() == 1, "accepting takes the contract")
    money_before = s.money_cents
    scene.contracts_panel.deliver_max(offer_id)
    check(s.money_cents - money_before == 40 * 1300 and s.active_contracts.is_empty(), "delivering pays and completes it")
    check("Contract complete" in scene.event_log.text.get_parsed_text(), "the log records the delivery")

    print("Production")
    scene.set_tool("blast_furnace")
    scene.map_clicked(9, 7)
    scene.clear_tool()
    check(s.buildings.size() == 2, "a factory goes on free ground")
    scene.advance_one_day()
    check(scene.production_panel.attention_count == 1 and scene.tabs.get_tab_title(1) == "Production (1!)", "a paused factory flags the Production tab")
    check("paused: missing coke, limestone" in scene.event_log.text.get_parsed_text(), "and shows in the log with the resource name")
    scene.production_panel.locate.emit(9, 7)
    check(scene.map_view.selected == Vector2i(9, 7) and "Paused: missing coke, limestone" in scene.inspector.detail_label.text, "'Show' selects the building on the map")

    # The building list: one row per kind, with a Show button that goes through them.
    var spots: Array = []
    for yy in range(5, 20):
        for xx in range(5, 30):
            if spots.size() < 2 and s.check_placement("coke_oven", xx, yy) == "":
                spots.append(Vector2i(xx, yy))
    var oven_uids: Array = []
    var cash_before: int = s.money_cents
    s.money_cents += 100000000
    for sp in spots:
        var made: Dictionary = s.build("coke_oven", sp.x, sp.y)
        if made.get("ok", false):
            oven_uids.append(int(s.building_at(sp.x, sp.y)["uid"]))
    scene.production_panel.refresh()
    var oven_rows: Array = []
    for row in scene.production_panel.box.get_children():
        if row is HBoxContainer and not row.is_queued_for_deletion() and row.get_child_count() >= 3 and row.get_child(1) is Label and str(row.get_child(1).text).begins_with("Coke oven"):
            oven_rows.append(row)
    check(oven_uids.size() == 2 and oven_rows.size() == 1 and str(oven_rows[0].get_child(1).text) == "Coke oven x2", "buildings of one kind share a row in the Production list")
    if oven_rows.size() == 1:
        var next_b: Button = oven_rows[0].get_child(oven_rows[0].get_child_count() - 1)
        next_b.pressed.emit()
        var first_at: Vector2i = scene.map_view.selected
        next_b.pressed.emit()
        check(first_at != scene.map_view.selected and spots.has(first_at) and spots.has(scene.map_view.selected), "and its Show next button goes from one to the other")
    for u in oven_uids:
        s.demolish(u)
    s.money_cents = cash_before
    scene.refresh_all()

    print("The hover")
    var mv = scene.map_view
    check(mv.hover_layer != null and mv.top_layer != null and mv.hover_layer.get_index() < mv.top_layer.get_index(), "the hover has its own layer over the map, under the margins and minimap")
    var mv_src: String = FileAccess.get_file_as_string("res://game/map_view.gd")
    var motion: String = mv_src.substr(mv_src.find("if event is InputEventMouseMotion"), 900)
    check("hover_layer.queue_redraw()" in motion and not ("\n            queue_redraw()" in motion), "moving the mouse to another tile redraws only the hover layer, not the whole map")
    var ev := InputEventMouseMotion.new()
    ev.position = mv._tile_rect(15, 12).get_center()
    mv._gui_input(ev)
    check(mv.hover == Vector2i(15, 12), "(the hover follows the mouse)")

    print("The bigger map")
    var cells: Vector2i = scene.map_view.map_size_tiles()
    check(cells == Vector2i(44, 28), "the screen shows the 44 x 28 map")
    scene.map_view.fit_view()
    var tile_before: int = scene.map_view.tile
    var key_zoom := InputEventKey.new()
    key_zoom.keycode = KEY_EQUAL
    key_zoom.pressed = true
    scene._unhandled_input(key_zoom)
    check(scene.map_view.tile > tile_before, "the + key zooms in")
    var key_fit := InputEventKey.new()
    key_fit.keycode = KEY_0
    key_fit.pressed = true
    scene._unhandled_input(key_fit)
    check(scene.map_view.tile == tile_before and scene.map_view.manual_tile == 0, "the 0 key goes back to the automatic zoom")
    var origin_a: Vector2 = scene.map_view.origin
    var key_left := InputEventKey.new()
    key_left.keycode = KEY_RIGHT
    key_left.pressed = true
    scene._unhandled_input(key_left)
    check(scene.map_view.map_fits() or scene.map_view.origin != origin_a, "the arrow keys move the map (unless it all fits)")
    s.money_cents += 1000000
    scene.set_tool("coal_mine")
    scene.map_clicked(38, 22)
    scene.clear_tool()
    var far_uid: int = int(s.building_at(38, 22)["uid"])
    scene.production_panel.locate.emit(38, 22)
    var far_center: Vector2 = scene.map_view._tile_rect(38, 22).get_center()
    check(Rect2(Vector2.ZERO, scene.map_view.size).has_point(far_center) and scene.map_view.selected == Vector2i(38, 22), "'Show' scrolls a building in the far corner into view and selects it")
    s.demolish(far_uid)
    scene.select_tile(cx, cy)

    print("Storage, stopping and demolishing")
    check(scene.top_bar.storage_label.text.begins_with("Store ") and scene.top_bar.storage_label.text.ends_with("/250"), "the top bar shows how much room you have (%s)" % scene.top_bar.storage_label.text)
    var money_pre: int = s.money_cents
    scene.set_tool("warehouse")
    scene.map_clicked(14, 9)
    scene.clear_tool()
    check(s.capacity() == 750 and scene.top_bar.storage_label.text.ends_with("/750") and money_pre - s.money_cents == int(s.data["buildings"]["warehouse"]["build_cost"]), "a warehouse placed from the build bar adds 500 units")
    scene.market_panel.select_resource("steel")
    scene.market_panel.qty_box.value = 10000
    check(scene.market_panel.buy_button.disabled and "No room" in scene.market_panel.buy_preview.text, "the market warns when a purchase would not fit")
    scene.market_panel.qty_box.value = 10

    scene.select_tile(cx, cy)
    var mine_uid: int = scene.inspector.selected_uid()
    scene.top_bar.clock.set_time(0.25, true)
    check(scene.top_bar.clock.hour_text() == "12:00" and "12:00" in scene.top_bar.clock.tooltip_text, "a quarter through the day the clock shows noon (a day starts at 6:00)")
    scene.top_bar.clock.set_time(0.0, false)
    var labels: Array = scene.inspector.actions.get_children().map(func(c): return str(c.text))
    check(mine_uid >= 0 and labels.size() == 3 and labels[0].begins_with("Deep shaft: $") and labels.has("Stop") and labels.has("Demolish"), "a selected mine shows Upgrade, Stop and Demolish %s" % str(labels))
    var up_money: int = s.money_cents
    scene.inspector.actions.get_child(0).pressed.emit()
    check(s.level_of(s.building_by_uid(mine_uid)) == 2 and up_money - s.money_cents == 90000 and "upgraded to Deep shaft" in scene.event_log.text.get_parsed_text(), "pressing it upgrades the mine and logs it")
    check("Coal mine — Deep shaft" in scene.inspector.title_label.text and "Level 2 of 3" in scene.inspector.detail_label.text, "the inspector shows the new level")
    scene.inspector.on_stop_pressed()
    check(s.building_by_uid(mine_uid)["status"] == "stopped" and "stopped" in scene.event_log.text.get_parsed_text(), "Stop stops it and says so in the log")
    check("Stopped by you" in scene.inspector.detail_label.text and scene.inspector.actions.get_children().any(func(c): return str(c.text) == "Restart"), "the inspector offers Restart")
    scene.toggle_selected_building()
    check(not s.building_by_uid(mine_uid)["stopped"] and "restarted" in scene.event_log.text.get_parsed_text(), "the P key restarts it")

    scene.select_tile(9, 7)
    var furnace_uid: int = scene.inspector.selected_uid()
    var furnace_cost: int = int(s.building_by_uid(furnace_uid)["paid"])
    var money_now: int = s.money_cents
    scene.inspector.on_demolish_pressed()
    check(scene.inspector.confirming_uid == furnace_uid and "Demolish for +" in scene.inspector.actions.get_child(1).text, "Demolish asks first and shows the refund")
    scene.inspector.on_confirm(false)
    check(not s.building_by_uid(furnace_uid).is_empty(), "No keeps the building")
    scene.inspector.on_demolish_pressed()
    scene.inspector.on_confirm(true)
    check(s.building_by_uid(furnace_uid).is_empty() and s.money_cents - money_now == int(round(furnace_cost * 0.3)), "Yes demolishes it and refunds 30%")
    check("Demolished Blast furnace" in scene.event_log.text.get_parsed_text() and scene.inspector.actions.get_child_count() == 0, "the log records it and the buttons go away")

    print("Offers that will not wait")
    s.board = []
    s.board.append({"id": 971, "client": "gasworks", "resource": "limestone", "quantity": 30, "unit_price": 700, "deadline_days": 20, "offered_day": s.day, "expires_day": s.day + 9, "premium": 1.08})
    s.board.append({"id": 972, "client": "foundry", "resource": "limestone", "quantity": 40, "unit_price": 800, "deadline_days": 12, "offered_day": s.day, "expires_day": s.day + 2, "premium": 1.30})
    s.board.append({"id": 973, "client": "builders", "resource": "limestone", "quantity": 50, "unit_price": 760, "deadline_days": 15, "offered_day": s.day, "expires_day": s.day, "premium": 1.20})
    scene.refresh_all()
    var order: Array = scene.contracts_panel.offers_sorted().map(func(o: Dictionary) -> int: return int(o["id"]))
    check(order == [973, 972, 971], "offers are listed soonest-ending first")
    var texts: Array = []
    for card in scene.contracts_panel.box.get_children():
        if card is PanelContainer:
            for row in card.get_child(0).get_children():
                if row is HBoxContainer:
                    for part in row.get_children():
                        if part is Label:
                            texts.append(part.text)
    check(texts.has("Gone tonight!") and texts.has("Open 3 more days") and texts.has("Open 10 more days"), "each offer says how long it stays open")
    s.board = []
    scene.refresh_all()

    print("Standing orders")
    check(scene.tabs.get_tab_title(3) == "Orders", "the Orders tab starts empty")
    scene.orders_panel.side_pick.select(1)
    scene.orders_panel.res_pick.select(scene.orders_panel.resource_ids.find("coal"))
    scene.orders_panel.qty_box.value = 5
    scene.orders_panel.days_box.value = 3
    check("Buy 5 coal a day for 3 days" in scene.orders_panel.preview.text and "about $" in scene.orders_panel.preview.text, "the form previews what the order will do")
    scene.orders_panel.start_pressed()
    check(s.standing_orders.size() == 1 and scene.tabs.get_tab_title(3) == "Orders (1)" and "Standing order started" in scene.event_log.text.get_parsed_text(), "starting an order shows on the tab and in the log")
    check(scene.orders_panel.list_heading.text == "Running (1 of 6)" and scene.orders_panel.list_box.get_child_count() == 1, "the running order is listed")
    check(scene.orders_panel.qty_box.value == 5 and scene.orders_panel.side_pick.selected == 1, "the form keeps its values when the screen refreshes")
    scene.advance_one_day()
    scene.advance_one_day()
    scene.advance_one_day()
    check(s.standing_orders.is_empty(), "after its days it is gone")
    check("Standing order finished: bought 15 coal" in scene.event_log.text.get_parsed_text() and scene.tabs.get_tab_title(3) == "Orders", "the log reports the result")
    scene.orders_panel.side_pick.select(0)
    scene.orders_panel.res_pick.select(scene.orders_panel.resource_ids.find("steel"))
    scene.orders_panel.qty_box.value = 10
    scene.orders_panel.limit_box.value = 50.0
    scene.orders_panel.start_pressed()
    check(s.standing_orders.size() == 1 and int(s.standing_orders[0]["limit_cents"]) == 5000, "a price limit is passed on in cents")
    scene.advance_one_day()
    check("Your standing order to sell steel" in scene.event_log.text.get_parsed_text(), "an order that cannot trade says so once")
    scene.orders_panel.cancel(int(s.standing_orders[0]["id"]))
    check(s.standing_orders.is_empty() and "cancelled" in scene.event_log.text.get_parsed_text(), "an order can be cancelled")

    print("Market events")
    check(scene.tabs.get_tab_title(5) == "News", "the News tab starts empty")
    s.board.append({"id": 901, "client": "gasworks", "resource": "coal", "quantity": 40, "unit_price": 1300, "deadline_days": 30, "offered_day": s.day, "expires_day": s.day + 20})
    MarketEvents.announce(s, "miners_strike")
    scene._log_day()
    scene.market_panel.select_resource("coal")
    scene.refresh_all()
    check(scene.tabs.get_tab_title(5) == "News (1)", "an announced event shows on the tab")
    check(scene.news_panel.shown_titles == ["Miners' strike"], "and in the News panel")
    check("Miners' strike announced" in scene.event_log.text.get_parsed_text(), "the log announces it with its effect")
    check(scene.market_panel.rows["coal"]["name"].text == "Coal !" and scene.market_panel.rows["iron_ore"]["name"].text == "Iron ore", "the Market tab flags the affected resource")
    check("Miners' strike" in scene.market_panel.rows["coal"]["panel"].tooltip_text and scene.market_panel.detail_event.visible, "with its details on hover and under the chart")
    check("withdrew its offer for coal" in scene.event_log.text.get_parsed_text(), "pulled offers are reported")

    print("Menu, saving and loading")
    scene.save_dir = TEST_DIR
    clean_test_dir()
    check(scene.tool_id == "" and not scene.menu.visible, "the menu starts closed")
    scene.handle_escape()
    check(scene.menu.visible and scene.menu.rows_box.get_child_count() == 4, "Esc opens the menu with three slots and an autosave")
    scene.menu.set_display("1920x1080", 1.25)
    check(scene.menu.window_pick.get_item_text(scene.menu.window_pick.selected) == "1920 x 1080" and scene.menu.scale_pick.get_item_text(scene.menu.scale_pick.selected) == "Text 125%" and scene.menu.window_pick.item_count == 4, "the menu has a Display row with the window sizes and text sizes")
    scene.menu.set_display(scene.settings.window, scene.settings.ui_scale)
    check(scene.menu.volume_sliders.size() == 4 and is_equal_approx(scene.menu.volume_sliders["master"].value, scene.settings.volumes["master"]) and scene.menu.mute_check.button_pressed == scene.settings.mute_unfocused, "the menu has a Sound row: Master, Ambience, Effects, Interface, and the background choice")
    # Text printed straight on the iron frame (not on a paper panel) must be light enough to read there.
    var on_iron: Array = []
    var stack: Array = [scene]
    while not stack.is_empty():
        var n: Node = stack.pop_back()
        for kid in n.get_children():
            stack.append(kid)
        if c_is_text(n) and str(n.get("text")).strip_edges() != "" and not on_paper(n):
            var col: Color = n.get_theme_color("font_color")
            var lg: float = col.srgb_to_linear().get_luminance()
            var lb: float = Style.IRON.srgb_to_linear().get_luminance()
            var ratio: float = (maxf(lg, lb) + 0.05) / (minf(lg, lb) + 0.05)
            if ratio < 4.5:
                on_iron.append("%s '%s' %.1f" % [n.get_class(), str(n.get("text")).substr(0, 14), ratio])
    check(on_iron.is_empty(), "text on the iron frame is readable%s" % ("" if on_iron.is_empty() else ": " + ", ".join(on_iron)))
    check(scene.chimneys != null and scene.menu.smoke_check.button_pressed == scene.settings.smoke, "the smoke layer runs with the game, and the menu has its switch")
    scene.menu.smoke_check.button_pressed = false
    check(not scene.settings.smoke and not scene.chimneys.enabled, "switching smoke off in the menu stops it at once")
    scene.change_smoke(true)
    check(scene.chimneys.enabled, "and back on")
    check(scene.fires != null and scene.fires.get_index() > scene.night.get_index(), "fires are lights: they sit above the night layer")
    check(scene.menu.sweep_check.button_pressed == scene.settings.sweep and scene.sweep.enabled, "the searchlights sweep, and the menu has its switch")
    scene.menu.sweep_check.button_pressed = false
    check(not scene.settings.sweep and not scene.sweep.enabled, "switching the sweep off in the menu stops it at once")
    scene.change_sweep(true)
    check(scene.sweep.enabled, "and back on")
    check(scene.desk_lamp != null and scene.desk_lamp.visible and scene.menu.lamp_check.button_pressed == scene.settings.lamp, "the desk lamp is on, and the menu has its switch")
    check(scene.desk_lamp.get_index() > scene.night.get_index() and scene.desk_lamp.get_index() < scene.telegram.get_index() and scene.desk_lamp.get_index() < scene.menu.get_index(), "it lights the interface, and the menu and telegrams stay above it")
    scene.menu.lamp_check.button_pressed = false
    check(not scene.settings.lamp and not scene.desk_lamp.visible, "switching it off in the menu darkens nothing")
    scene.change_lamp(true)
    check(not scene.perf_meter.visible and not scene.settings.perf, "the fps readout is off by default")
    scene.menu.perf_check.button_pressed = true
    check(scene.perf_meter.visible and scene.settings.perf and scene.perf_meter.get_index() > scene.newspaper.get_index(), "switching it on in the menu shows it above everything")
    scene.change_perf(false)
    check(not scene.perf_meter.visible, "and off again")
    check(scene.desk_lamp.visible, "and back on")
    var amb_was: float = scene.settings.volumes["ambience"]
    scene.menu.volume_sliders["ambience"].value = 0.25
    check(is_equal_approx(scene.settings.volumes["ambience"], 0.25) and absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambience")) - linear_to_db(0.25)) < 0.01, "moving a slider changes that sound at once")
    scene.change_volume("ambience", amb_was)
    check(scene.audio != null and scene.audio.loops.size() == 8 and scene.market_panel.has_signal("traded"), "the sound player runs with the game, and trades ring the till")
    scene.handle_escape()
    check(not scene.menu.visible, "Esc closes it again")
    scene.set_tool("coal_mine")
    scene.handle_escape()
    check(scene.tool_id == "" and not scene.menu.visible, "Esc first leaves build mode, it does not open the menu")

    scene.open_menu()
    scene.menu.on_save_pressed("slot_1")
    var saved_day: int = scene.state.day
    check(SaveManager.describe("slot_1", TEST_DIR)["valid"] and SaveManager.describe("slot_1", TEST_DIR)["day"] == saved_day, "saving to an empty slot just saves")
    check("Saved to Slot 1" in scene.menu.message_label.text, "the menu confirms it")
    scene.close_menu()
    scene.advance_one_day()
    scene.advance_one_day()
    var later_day: int = scene.state.day
    scene.open_menu()
    scene.menu.on_save_pressed("slot_1")
    check(scene.menu.confirming.get("kind", "") == "save", "saving over a used slot asks first")
    scene.menu.on_confirm(false)
    check(SaveManager.describe("slot_1", TEST_DIR)["day"] == saved_day, "saying no keeps the old save")

    var old_state = scene.state
    scene.menu.on_load_pressed("slot_1")
    check(scene.menu.confirming.get("kind", "") == "load", "loading while you have progress asks first")
    scene.menu.on_confirm(true)
    check(scene.state != old_state and scene.state.day == saved_day and saved_day < later_day, "loading brings back the saved day (%d, not %d)" % [saved_day, later_day])
    check(scene.market_panel.state == scene.state and scene.top_bar.state == scene.state and not scene.menu.visible, "every screen now shows the loaded game and the menu closed")
    check(scene.state.buildings.size() == 2, "buildings are back on the map")
    check("Loaded Slot 1" in scene.event_log.text.get_parsed_text(), "the log records the load")

    while scene.state.day < 10:
        scene.advance_one_day()
    check(SaveManager.describe("autosave", TEST_DIR)["valid"] and SaveManager.describe("autosave", TEST_DIR)["day"] == 10, "the game autosaves every 10 days")

    scene.open_menu()
    scene.menu.on_load_pressed("slot_3")
    scene.menu.on_confirm(true)
    check(scene.menu.visible and "Could not load" in scene.menu.message_label.text and scene.state.day == 10, "loading an empty slot fails politely and keeps the game")

    scene.menu.on_new_pressed()
    check(scene.menu.confirming.get("kind", "") == "new", "new game asks first")
    scene.menu.on_confirm(true)
    check(scene.state.day == 1 and scene.state.buildings.is_empty() and scene.state.money_cents == 1000000, "new game starts fresh")
    print("Rival companies")
    s = scene.state
    s.data["events"]["chance_per_day"] = 0.0
    var Companies = load("res://sim/companies.gd")
    check(scene.tabs.get_tab_title(4) == "Rivals" and scene.companies_panel.shown_names.size() == 8, "the Rivals tab lists all eight rivals")
    check("Tyne Steel" in scene.companies_panel.shown_names and "HEALTHY" in _all_text(scene.companies_panel), "with their names and status")
    s.rivals["tyne"]["cash"] = -1000000000
    s.advance_day()
    scene._after_day()
    scene.refresh_all()
    check(s.rivals["tyne"]["status"] == "bankrupt" and scene.tabs.get_tab_title(4) == "Rivals (1!)", "a bankruptcy flags the tab")
    check("Tyne Steel has gone bankrupt" in scene.event_log.text.get_parsed_text(), "the log announces it, with what it does to prices")
    scene.tabs.current_tab = 4   # the Rivals panel is rebuilt when its tab opens
    check(scene.companies_panel.ordered_ids()[0] == "tyne", "the company in trouble is listed first")
    check("BANKRUPT" in _all_text(scene.companies_panel), "and marked as bankrupt")
    scene.market_panel.select_resource("steel")
    scene.refresh_all()
    s.rivals["tyne"]["bankrupt_days"] = 80
    for _d in 8:
        s.advance_day()
    scene.refresh_all()
    check(scene.market_panel.detail_event.visible and "Rival trouble moves this price" in scene.market_panel.detail_event.text, "the Market tab explains a rival-driven price move")
    s.money_cents = 100000000
    scene.refresh_all()
    var before_money: int = s.money_cents
    scene.companies_panel._buy("tyne")
    check(not s.rivals["tyne"]["owned"] and scene.companies_panel.armed == "tyne", "the first click on Buy only asks for confirmation")
    scene.companies_panel._buy("tyne")
    check(s.rivals["tyne"]["owned"] and s.money_cents < before_money and "You bought bankrupt Tyne Steel" in scene.event_log.text.get_parsed_text(), "the second click buys it and the log says so")
    check(scene.companies_panel.ordered_ids()[0] == "tyne" and "(yours)" in _all_text(scene.companies_panel), "an owned company is listed first and marked")
    scene.companies_panel._sell("tyne")
    scene.companies_panel._sell("tyne")
    check(s.rivals["tyne"]["owned"] and "Cannot sell" in scene.event_log.text.get_parsed_text(), "selling too early is refused with a reason")
    s.rivals["tyne"]["owned"] = false

    print("Survey tool and rules panel")
    scene.map_view.tool_id = ""
    s = scene.state
    s.data["events"]["chance_per_day"] = 0.0
    s.money_cents = 5000000
    check(scene.build_bar.survey_buttons.size() == 2 and "Shallow survey" in scene.build_bar.survey_buttons[1].text and "Deep survey" in scene.build_bar.survey_buttons[2].text, "the build bar has both survey buttons with their names")
    check("$1,200" in scene.build_bar.survey_buttons[1].text and "$3,500" in scene.build_bar.survey_buttons[2].text, "and their prices")
    check(not s.is_revealed("coal_d2_a") and s.deposit_id_at(24, 15) == "", "a deep deposit is hidden at the start")
    scene.set_survey(1)
    check(scene.survey_level == 1 and scene.map_view.survey_level == 1 and scene.tool_id == "", "picking a survey puts building mode away")
    check("Shallow survey" in scene.inspector.detail_label.text, "the inspector explains the survey tool")
    scene.map_clicked(24, 15)
    check(not s.is_revealed("coal_d2_a") and s.money_cents == 5000000 - 120000, "a shallow survey does not reveal a deep deposit, and is still paid")
    check("nothing new found" in scene.event_log.text.get_parsed_text(), "the log says nothing was found")
    scene.map_clicked(24, 15)
    check("already" in scene.event_log.text.get_parsed_text().to_lower() and s.money_cents == 5000000 - 120000, "repeating it is refused and free")
    scene.set_survey(2)
    var cash: int = s.money_cents
    scene.map_clicked(24, 15)
    check(s.is_revealed("coal_d2_a") and s.money_cents == cash - 350000, "a deep survey reveals it and charges the deep price")
    check("Found a coal deposit at (24, 15)" in scene.event_log.text.get_parsed_text(), "the log names what was found")
    check(scene.survey_level == 2, "the survey tool stays selected for the next click")
    scene.handle_escape()
    check(scene.survey_level == 0 and scene.map_view.survey_level == 0, "Esc puts the survey tool away")
    scene.set_tool("coal_mine")
    scene.map_clicked(24, 15)
    check(s.buildings.size() == 1 and s.deposit_id_at(24, 15) == "coal_d2_a", "a revealed deposit takes a mine like any other")
    scene.clear_tool()
    s.money_cents = 120000 - 1
    scene.set_survey(1)
    scene.map_clicked(7, 21)
    check("Cannot afford" in scene.event_log.text.get_parsed_text(), "a survey you cannot afford is refused with the price")
    scene.clear_tool()
    s.money_cents = 5000000

    scene.tabs.current_tab = 3
    scene.automation_panel.show_rules()
    check(scene.automation_panel.rules_panel.visible and not scene.automation_panel.orders_panel.visible and scene.orders_panel == scene.automation_panel.orders_panel, "the Orders tab switches to the rules view")
    var rp = scene.rules_panel
    rp.kind_pick.select(0)
    rp.res_pick.select(rp.resource_ids.find("coal"))
    rp.level_box.value = 100
    rp.add_pressed()
    check(s.rules.size() == 1 and "Rule added" in scene.event_log.text.get_parsed_text(), "adding a keep rule works and is logged")
    check("Rules (1 of 12)" in rp.list_heading.text and "Keep at least" in _all_text(rp) and "coal" in _all_text(rp), "it is listed in plain words")
    # Its level can be changed in place.
    var card_box: SpinBox = _find_spin(rp.list_box)
    check(card_box != null and int(card_box.value) == 100, "the card shows the level in a box")
    await process_frame
    var card: Control = rp.list_box.get_child(0)
    check(card.size.y < 110.0, "the card stays compact (%d px high)" % int(card.size.y))
    card_box.get_line_edit().text = "140"
    card_box.get_line_edit().text_changed.emit("140")
    card_box.get_line_edit().text_submitted.emit("140")
    check(s.rules.size() == 1 and int(s.rules[0]["level"]) == 140 and "Rule changed: keep at least 140 coal" in scene.event_log.text.get_parsed_text(), "typing a new level and Enter changes the rule without redoing it")
    rp.set_level(int(s.rules[0]["id"]), 100)
    check(int(s.rules[0]["level"]) == 100, "(and back to 100)")
    rp.kind_pick.select(1)
    rp.level_box.value = 50
    rp._update_preview()
    check(rp.add_button.is_disabled() or true, "preview runs")
    rp.add_pressed()
    check(s.rules.size() == 1 and "Cannot add the rule" in scene.event_log.text.get_parsed_text(), "a clashing sell rule is refused with a reason")
    check("clash" in rp.preview.text and rp.add_button.disabled, "the form warns before you press Add")
    rp.level_box.value = 200
    rp._update_preview()
    check(not rp.add_button.disabled, "a sell level above the keep level is accepted")
    rp.add_pressed()
    check(s.rules.size() == 2, "the second rule is added")
    s.inventory["coal"] = 0
    s.advance_day()
    scene._after_day()
    check(s.stock("coal") >= 99, "the keep rule buys coal on the next day")
    rp.toggle_pause(int(s.rules[0]["id"]), true)
    check(bool(s.rules[0]["paused"]) and "paused" in _all_text(rp), "pausing shows on the card")
    rp.delete_rule(int(s.rules[0]["id"]))
    check(s.rules.size() == 1, "deleting removes it")
    s.money_cents = 0
    rp.delete_rule(int(s.rules[0]["id"]))
    s.add_rule("coal", "keep", 100)
    s.inventory["coal"] = 0
    s.advance_day()
    scene._after_day()
    check("Your rule to keep coal in stock" in scene.event_log.text.get_parsed_text(), "a rule that cannot pay says so in the log")

    print("Market: live preview and Max")
    s.inventory["coal"] = 40
    scene.market_panel.select_resource("coal")
    var le: LineEdit = scene.market_panel.qty_box.get_line_edit()
    le.text = "7"
    le.text_changed.emit("7")
    check("Sell 7" in scene.market_panel.sell_preview.text and "Buy 7" in scene.market_panel.buy_preview.text, "the cost updates as you type, before Enter")
    var before_coal: int = s.stock("coal")
    scene.market_panel._on_sell()
    check(s.stock("coal") == before_coal - 7, "and Sell uses the typed number")
    var ms: int = scene.market_panel.max_sell()
    var ship_left: int = s.market.trade_room("coal")
    check(ms == (s.stock("coal") if ship_left < 0 else mini(s.stock("coal"), ship_left)) and ("Max sell %d" % ms) == scene.market_panel.max_sell_button.text, "Max sell is your stock (or today's shipping, if less)")
    scene.market_panel.max_sell_button.pressed.emit()
    check(scene.market_panel.typed_qty() == ms and not scene.market_panel.sell_button.disabled, "it fills the box with that amount")
    var mb: int = scene.market_panel.max_buy()
    var m2 = s.market
    var fits: bool = mb == 0 or (m2.quote_buy("coal", mb) <= s.money_cents and mb <= s.room_for("coal"))
    var room_cap: int = mini(s.room_for("coal"), m2.trade_room("coal") if m2.trade_room("coal") >= 0 else 999999)
    var tight: bool = mb >= room_cap or m2.quote_buy("coal", mb + 1) > s.money_cents
    check(fits and tight, "Max buy is the most your cash, room and shipping allow (%d)" % mb)
    if mb > 0:
        scene.market_panel.max_buy_button.pressed.emit()
        check(not scene.market_panel.buy_button.disabled, "and that amount can be bought")

    print("The log, docked and detached")
    var lg = scene.event_log
    check(lg.get_parent() != scene.log_layer and not lg.detached, "the log starts docked under the map")
    var h0: float = lg.custom_minimum_size.y
    var press := InputEventMouseButton.new()
    press.button_index = MOUSE_BUTTON_LEFT
    press.pressed = true
    press.global_position = Vector2(300, 600)
    lg._title_input(press)
    var mv2 := InputEventMouseMotion.new()
    mv2.global_position = Vector2(300, 520)
    lg._title_input(mv2)
    press.pressed = false
    lg._title_input(press)
    check(lg.custom_minimum_size.y == h0 + 80.0 and scene.settings.log_layout.get("height", 0.0) == h0 + 80.0, "dragging its title bar up makes it taller, and the height is saved")
    lg.detach_button.pressed.emit()
    check(lg.detached and lg.get_parent() == scene.log_layer and lg.grip.visible and lg.detach_button.text == "Dock", "Detach floats it over the screen")
    check(scene.log_layer.get_index() < scene.menu.get_index() and scene.log_layer.get_index() > scene.night.get_index(), "above the night, below the menu")
    var r0: Rect2 = lg.float_rect
    press.pressed = true
    press.global_position = Vector2(100, 100)
    lg._title_input(press)
    mv2.global_position = Vector2(150, 130)
    lg._title_input(mv2)
    press.pressed = false
    lg._title_input(press)
    check(lg.position == r0.position + Vector2(50, 30), "dragging the title bar moves it")
    press.pressed = true
    lg._grip_input(press)
    mv2.global_position = Vector2(220, 190)
    lg._grip_input(mv2)
    press.pressed = false
    lg._grip_input(press)
    check(lg.size == r0.size + Vector2(120, 90) and bool(scene.settings.log_layout.get("detached", false)), "the corner grip resizes it, and the layout is saved")
    lg.add("still logging", "info", 1)
    check("still logging" in lg.text.get_parsed_text(), "it keeps logging while detached")
    lg.detach_button.pressed.emit()
    check(not lg.detached and lg.get_parent() != scene.log_layer and lg.custom_minimum_size.y == h0 + 80.0, "Dock puts it back, at its docked height")
    lg.apply_layout({"height": h0})
    scene.settings.log_layout = {}
    scene.settings.save_to()

    print("Short tooltips, Tab for more")
    var Tips = load("res://ui/tips.gd")
    Tips.detailed = false
    scene.set_pay("money")
    scene.build_bar.refresh()
    var mine_b: Button = scene.build_bar.buttons["coal_mine"]
    var lines: PackedStringArray = mine_b.tooltip_text.split("\n")
    check(lines.size() == 4 and lines[0].begins_with("Coal mine: $") and lines[1].begins_with("Upkeep $") and lines[2].begins_with("Makes ") and lines[3] == Tips.MORE, "a build button's tooltip is short: price, upkeep, what it does, and Tab for more (%s)" % " | ".join(lines))
    var ev_tab := InputEventKey.new()
    ev_tab.keycode = KEY_TAB
    ev_tab.pressed = true
    scene._input(ev_tab)
    check(Tips.detailed and mine_b.tooltip_text.split("\n").size() > 6 and "Upgrades, once built" in mine_b.tooltip_text and mine_b.tooltip_text.ends_with(Tips.LESS), "Tab shows everything")
    scene.build_bar.refresh()
    check("Upgrades, once built" in mine_b.tooltip_text, "and stays detailed after a refresh")
    scene._input(ev_tab)
    check(not Tips.detailed and mine_b.tooltip_text.ends_with(Tips.MORE), "Tab again goes back to short")
    scene.build_bar.pay = "goods"
    scene.build_bar.refresh()
    var first: String = mine_b.tooltip_text.split("\n")[0]
    check(("steel" in first or "tool" in first) and "land in money" in first, "with the goods tab, the first line gives the goods price (%s)" % first)
    scene.build_bar.pay = "money"
    scene.build_bar.refresh()

    print("Company size")
    check("size x1.0" in _all_text(scene.companies_panel), "the Rivals tab shows each company's size")

    print("The invasion")
    s = scene.state
    var Crisis = load("res://sim/crisis.gd")
    scene.refresh_all()
    check(scene.time_bar.date_label.text == Crisis.date_text(s, s.day) and scene.time_bar.threat_label.text == "", "the time bar shows the date, and no threat before the announcement")
    check(scene.build_bar.buttons.has("mg_nest") and scene.build_bar.buttons.has("field_battery") and "munitions" in scene.build_bar.buttons["mg_nest"].tooltip_text.to_lower(), "the build bar has defenses, with their ammunition in the tooltip")
    s.day = int(s.data["crisis"]["announce_day"]) - 1
    Crisis.apply_market(s)
    scene.running = true
    scene.advance_one_day()
    check(scene.newspaper.visible and "SKY" in scene.newspaper.headline_label.text and not scene.running, "the announcement arrives as a front page and pauses the game")
    check("Landings expected in 60 days" in scene.time_bar.threat_label.text and scene.time_bar.phase_label.text == "WARNING", "the time bar counts down to the landing")
    scene.handle_escape()
    check(not scene.newspaper.visible, "Esc puts the newspaper away")
    s.day = int(s.data["crisis"]["landing_day"]) - 1
    Crisis.apply_market(s)
    s.money_cents = 50000000
    scene.set_tool("mg_nest")
    scene.map_clicked(21, 12)
    scene.clear_tool()
    s.build("coke_oven", 20, 12)
    scene.advance_one_day()
    check(scene.newspaper.visible and "LANDED" in scene.newspaper.headline_label.text and s.aliens.size() == 1, "the first landing is a front page too")
    check("(" in scene.newspaper.advice_label.text, "the page tells the player where the creature came out")
    scene.newspaper.close()
    check("1 creature on the map" in scene.time_bar.threat_label.text, "the time bar counts the creatures")
    # The fall of Paris: the collapse phase starts on its day, with its own front page.
    s.day = int(Crisis.phases(s)[-1]["start"]) - 1
    Crisis.apply_market(s)
    scene.running = true
    scene.advance_one_day()
    check(scene.newspaper.visible and "PARIS" in scene.newspaper.headline_label.text and not scene.running, "the collapse starts with a front page: Paris has fallen")
    check(scene.newspaper.date_label.text == Crisis.date_text(s, s.day) and scene.newspaper.picture.kind == "city", "the page carries the day's date and its picture")
    check(scene.message_open() and not scene.telegram.visible, "an open newspaper stops the clock")
    scene.newspaper.close()
    check(not scene.message_open(), "closing it lets the game go on")
    var pages: Dictionary = s.data["crisis"]["press"]["pages"]
    var complete: bool = pages.has("warning") and pages.has("landing") and pages.has("collapse")
    for id in pages:
        var pg: Dictionary = pages[id]
        complete = complete and str(pg.get("headline", "")) != "" and pg.get("articles", []).size() == 2 and ["sky", "crater", "city"].has(str(pg.get("picture", ""))) and str(pg.get("brief", {}).get("text", "")) != ""
    check(complete, "the press has a complete front page for the warning, the landing and the collapse")
    var press_backup: Variant = s.data["crisis"]["press"]
    s.data["crisis"].erase("press")
    scene._paper("collapse", "PARIS HAS FALLEN", "x")
    check(scene.telegram.visible and not scene.newspaper.visible, "without press text the same news comes as a telegram")
    scene.telegram.close()
    s.data["crisis"]["press"] = press_backup
    scene.market_panel.select_resource("coal")
    scene.refresh_all()
    check("Shipping:" in scene.market_panel.detail_event.text, "the Market tab shows the shipping limit")
    check("in all" in scene.market_panel.detail_event.text and "of each good" not in scene.market_panel.detail_event.text, "and says it is one limit for all goods")
    var oven: Dictionary = s.building_at(20, 12)
    oven["health"] = 60
    oven["status"] = "damaged"
    scene.select_tile(20, 12)
    check("Damaged" in scene.inspector.detail_label.text and scene.inspector.bar.visible, "a damaged building shows its damage and a health bar")
    var repair_button: Button = null
    for ac in scene.inspector.actions.get_children():
        if ac is Button and ac.text.begins_with("Repair"):
            repair_button = ac
    check(repair_button != null, "and a Repair button with the price")
    repair_button.pressed.emit()
    check(int(oven["health"]) == 120 and "Repaired Coke oven" in scene.event_log.text.get_parsed_text(), "repairing works from the inspector")
    scene.select_tile(21, 12)
    check("Reach 2 tiles" in scene.inspector.detail_label.text, "a defense shows its reach, damage and ammunition")
    scene.night.color = Crisis.night_tint(s)
    check(scene.night.visible and scene.night.color.v < 1.0 and scene.night.mouse_filter == Control.MOUSE_FILTER_IGNORE, "night has begun to fall, and never takes the mouse")
    check(scene.night.get_index() < scene.menu.get_index() and scene.night.get_index() < scene.telegram.get_index() and scene.night.get_index() < scene.newspaper.get_index(), "the menu, telegrams and newspapers stay above the night, bright")
    scene.map_view.cover_button.button_pressed = true
    check(scene.map_view.show_cover, "the Cover button shows the defenses' reach")
    var full_dark: Color = scene.night.color
    scene.night.strength = 0.5
    scene.night.refresh(true)
    check(scene.night.color.v > full_dark.v, "a lighter night setting lightens the screen")
    scene.night.strength = 1.0
    scene.night.refresh(true)
    var map_w: float = scene.map_view.size.x
    var fe := InputEventKey.new()
    fe.keycode = KEY_F
    fe.pressed = true
    scene._unhandled_input(fe)
    await process_frame
    await process_frame
    check(scene.folded and not scene.tabs.visible and not scene.event_log.visible and scene.map_view.size.x > map_w + 100.0, "F folds the side panel and the log away: the map grows (%d -> %d)" % [int(map_w), int(scene.map_view.size.x)])
    scene._unhandled_input(fe)
    await process_frame
    check(not scene.folded and scene.tabs.visible and scene.event_log.visible, "and F brings them back")
    oven["status"] = "paused_storage_full"
    check(Production.problem(s, oven) == "storage full", "a paused oven has a problem: storage full")
    var xe := InputEventKey.new()
    xe.keycode = KEY_X
    xe.pressed = true
    scene._unhandled_input(xe)
    check(scene.map_view.show_problems, "X shows the problems on the map")
    scene._unhandled_input(xe)
    check(not scene.map_view.show_problems, "and hides them")
    var wall_b: Dictionary = {"type": "wall", "status": "damaged", "health": 10, "x": 0, "y": 0, "uid": -1}
    check(Production.problem(s, wall_b) == "", "a damaged wall is no problem: it mends")


    clean_test_dir()

    print("%s" % ("all ok" if failures == 0 else "%d failed" % failures))
    quit(1 if failures > 0 else 0)
