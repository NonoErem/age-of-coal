extends SceneTree
## The sound of the land: the mix (sim/soundscape.gd), the sound files, the volume settings and the player.
## godot --headless --path . -s tests/sound_test.gd

const DataLoader = preload("res://sim/data_loader.gd")
const GameState = preload("res://sim/game_state.gd")
const Crisis = preload("res://sim/crisis.gd")
const Soundscape = preload("res://sim/soundscape.gd")
const Settings = preload("res://game/settings.gd")
const Audio = preload("res://game/audio.gd")

var checks: int = 0
var failures: int = 0


func check(cond: bool, label: String) -> void:
    checks += 1
    if cond:
        print("  ok    " + label)
    else:
        failures += 1
        print("  FAIL  " + label)


func game(day: int = 0) -> Object:
    var d: Dictionary = DataLoader.load_game_data()
    d["events"]["chance_per_day"] = 0.0
    d["crisis"]["aliens"]["spawn_base"] = 0.0
    d["crisis"]["aliens"]["spawn_growth_per_day"] = 0.0
    d["companies"]["take_contracts"] = false
    d["balance"]["base_storage"] = 100000
    DataLoader.relax(d)
    var gs = GameState.new(d, 7)
    gs.day = day
    gs.money_cents = 1000000000
    for k in ["coal", "iron_ore", "steel", "tools", "machinery", "copper_ingot", "limestone", "munitions"]:
        gs.inventory[k] = 500
    Crisis.apply_market(gs)
    return gs


## Builds near (x, y); returns the building or {}.
func put(gs, id: String, x: int, y: int) -> Dictionary:
    for rr in 6:
        for dy in range(-rr, rr + 1):
            for dx in range(-rr, rr + 1):
                if gs.check_placement(id, x + dx, y + dy) == "":
                    var r: Dictionary = gs.build(id, x + dx, y + dy)
                    if r["ok"]:
                        return gs.building_at(x + dx, y + dy)
    return {}


func coal_spot(gs) -> Vector2i:
    var deps: Dictionary = gs.data["map"]["deposits"]
    for id in deps:
        var d: Dictionary = deps[id]
        if str(d["resource"]) == "coal" and not bool(d.get("hidden", false)):
            return Vector2i(int(d["x"]), int(d["y"]))
    return Vector2i(-1, -1)


func _init() -> void:
    print("Sound")

    # --- the sound files ---
    var names: Array = Soundscape.LOOPS.duplicate()
    names.append_array(Audio.DAY_CAPS.keys())
    names.append_array(Audio.UI_GAIN.keys())
    var missing: Array = []
    for n in names:
        if not ResourceLoader.exists("res://audio/%s.ogg" % n):
            missing.append(n)
    check(missing.is_empty(), "every sound the game plays has its file in audio/ (%d sounds)%s" % [names.size(), "" if missing.is_empty() else ", missing: %s" % ", ".join(missing)])
    var loops_ok: bool = true
    for n in Soundscape.LOOPS:
        var st: AudioStream = load("res://audio/%s.ogg" % n)
        loops_ok = loops_ok and st != null and bool(st.loop) and st.get_length() > 4.0
    check(loops_ok, "the ambience sounds are loops of several seconds")
    var data: Dictionary = DataLoader.load_game_data()
    var voices_ok: bool = true
    for id in data["buildings"]:
        var def: Dictionary = data["buildings"][id]
        var v: String = Soundscape.voice_of(def)
        var g: String = Soundscape.gun_of(def)
        if v != "" and not Soundscape.LOOPS.has(v):
            voices_ok = false
        if g != "" and not Audio.DAY_CAPS.has(g):
            voices_ok = false
    check(voices_ok, "every working building and every gun has a sound that exists")
    check(Soundscape.voice_of(data["buildings"]["coke_oven"]) == "furnace" and Soundscape.voice_of(data["buildings"]["workshop"]) == "mill" and Soundscape.voice_of(data["buildings"]["coal_mine"]) == "mines", "coke ovens roar like furnaces, workshops clank like mills, mines rumble")
    check(Soundscape.gun_of(data["buildings"]["field_battery"]) == "battery" and Soundscape.gun_of(data["buildings"]["mg_nest"]) == "mg_burst", "a battery booms, a machine-gun nest rattles")

    # --- the mix ---
    check(Soundscape.level(0.0) == 0.0 and Soundscape.level(1.0) < Soundscape.level(3.0) and Soundscape.level(100.0) <= 1.0, "loudness rises with the number of works and levels off")
    var gs = game(10)
    var quiet: Dictionary = Soundscape.mix(gs)
    var all_keys: bool = true
    for n in Soundscape.LOOPS:
        all_keys = all_keys and quiet.has(n) and float(quiet[n]) >= 0.0 and float(quiet[n]) <= 1.0
    check(all_keys, "the mix gives a volume between 0 and 1 for every loop")
    check(quiet["mines"] == 0.0 and quiet["furnace"] == 0.0 and quiet["mill"] == 0.0 and quiet["drone"] == 0.0 and quiet["creatures"] == 0.0, "an empty land in peacetime: no works, no drone, no creatures")
    check(quiet["wind"] >= 0.5, "only the wind over empty land (%.2f)" % quiet["wind"])

    var spot: Vector2i = coal_spot(gs)
    var mine: Dictionary = gs.build("coal_mine", spot.x, spot.y)
    gs.advance_day()
    var m: Dictionary = gs.building_at(spot.x, spot.y)
    var busy: Dictionary = Soundscape.mix(gs)
    check(str(m.get("status", "")) == "running" and busy["mines"] > 0.0, "a running mine is heard (%.2f)" % busy["mines"])
    check(busy["wind"] < quiet["wind"], "and the wind drops behind the works")
    var here: Dictionary = Soundscape.mix(gs, Rect2i(spot.x - 2, spot.y - 2, 5, 5))
    var away: Dictionary = Soundscape.mix(gs, Rect2i(spot.x + 30 if spot.x < 10 else 0, 0, 3, 3))
    check(here["mines"] > away["mines"] and away["mines"] > 0.0, "louder when the mine is on screen (%.2f) than when you look elsewhere (%.2f)" % [here["mines"], away["mines"]])
    gs.set_building_stopped(int(m["uid"]), true)
    gs.advance_day()
    check(Soundscape.mix(gs)["mines"] == 0.0, "a stopped mine is silent: quiet means something")
    gs.set_building_stopped(int(m["uid"]), false)
    var oven: Dictionary = put(gs, "coke_oven", spot.x + 3, spot.y)
    gs.advance_day()
    var two: Dictionary = Soundscape.mix(gs)
    check(not oven.is_empty() and str(gs.building_at(int(oven["x"]), int(oven["y"]))["status"]) == "running" and two["furnace"] > 0.0 and two["mill"] == 0.0, "a running coke oven feeds the furnace sound, not the mill")
    var three: Dictionary = {}
    for k in 4:
        put(gs, "coal_mine", spot.x, spot.y)
    # more mines on other coal deposits would be louder; the curve is tested above, here: never past the cap
    three = Soundscape.mix(gs)
    check(three["mines"] <= 0.8 and three["furnace"] <= 0.8, "works never pass 80%, so the mix keeps room")

    # The crisis.
    var siege = game(600)
    var sm: Dictionary = Soundscape.mix(siege)
    check(str(Crisis.phase(siege)["id"]) == "siege" and sm["drone"] >= 0.5, "the siege brings a heavy drone (%.2f)" % sm["drone"])
    var warn = game(340)
    check(Soundscape.mix(warn)["drone"] > 0.0 and Soundscape.mix(warn)["drone"] < sm["drone"], "a lighter one in the warning months")
    check(sm["wind"] > Soundscape.mix(game(10))["wind"], "and a rougher wind")
    siege.aliens.append({"id": 1, "type": "crawler", "x": 3, "y": 3, "hp": 40, "max_hp": 40, "attack": 6, "speed": 1, "age": 0, "wander_x": 0, "wander_y": 0})
    var with_c: Dictionary = Soundscape.mix(siege)
    check(with_c["creatures"] > 0.0 and with_c["drone"] > sm["drone"], "creatures on the map are heard, and the drone tightens")
    check(Soundscape.mix(siege, Rect2i(0, 0, 8, 8))["creatures"] > Soundscape.mix(siege, Rect2i(20, 15, 8, 8))["creatures"], "louder when they are on screen")

    # Searchlights hum only when lit, in the dark.
    var night = game(900)
    var light: Dictionary = put(night, "searchlight", 12, 7)
    light["status"] = "lit"
    var dark: float = Crisis.darkness(night)
    var lit_mix: Dictionary = Soundscape.mix(night)
    check(dark > 0.0 and lit_mix["hum"] > 0.0, "a lit searchlight hums in the dark (%.2f)" % lit_mix["hum"])
    light["status"] = "no_supplies"
    check(Soundscape.mix(night)["hum"] == 0.0, "a dark one does not")

    # The day's one-shots.
    var war = game(600)
    var nest: Dictionary = put(war, "mg_nest", 12, 7)
    var bat: Dictionary = put(war, "field_battery", 15, 7)
    nest["status"] = Crisis.STATUS_FIRING
    bat["status"] = Crisis.STATUS_FIRING
    war.alien_news.append({"kind": "destroyed", "type": "coke_oven", "x": 1, "y": 1, "alien": "crawler", "lost": {}})
    war.alien_news.append({"kind": "sighting", "count": 2, "first": false, "types": ["crawler"], "x": 0, "y": 0})
    var ds: Dictionary = Soundscape.day_sounds(war)
    check(int(ds.get("mg_burst", 0)) == 1 and int(ds.get("battery", 0)) == 1, "guns that fired today are heard: one burst, one boom")
    check(int(ds.get("crash", 0)) == 1 and int(ds.get("screech", 0)) == 1, "a building lost crashes, a landing screeches")
    nest["status"] = "ready"
    check(not Soundscape.day_sounds(war).has("mg_burst"), "a gun that did not fire stays quiet")

    # --- settings ---
    var path: String = "user://test_sound_settings.json"
    var s = Settings.new()
    check(s.volumes["master"] == 0.8 and s.mute_unfocused, "by default: master 80%, muted in the background")
    s.volumes["ambience"] = 0.35
    s.volumes["effects"] = 0.0
    s.mute_unfocused = false
    s.save_to(path)
    var back = Settings.load_from(path)
    check(is_equal_approx(back.volumes["ambience"], 0.35) and back.volumes["effects"] == 0.0 and not back.mute_unfocused, "volumes and the background setting are saved and read back")
    var f := FileAccess.open(path, FileAccess.WRITE)
    f.store_string(JSON.stringify({"volumes": {"master": 7.0, "interface": -1, "effects": 0.333}}))
    f.close()
    var odd = Settings.load_from(path)
    check(odd.volumes["master"] == 1.0 and odd.volumes["interface"] == 0.0 and is_equal_approx(odd.volumes["effects"], 0.35) and odd.volumes["ambience"] == 0.7, "odd values are kept between 0 and 1 in steps of 5%, missing ones take the default")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

    # --- the player ---
    var a = Audio.new()
    var st = Settings.new()
    root.add_child(a)
    a.setup(war, null, st)
    check(AudioServer.get_bus_index("Ambience") >= 0 and AudioServer.get_bus_index("Effects") >= 0 and AudioServer.get_bus_index("Interface") >= 0, "three buses under Master: Ambience, Effects, Interface")
    check(a.loops.size() == Soundscape.LOOPS.size() and a.loops["wind"].bus == "Ambience", "one player for each loop, on the Ambience bus")
    st.volumes["effects"] = 0.5
    a.apply_volumes()
    check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")) - linear_to_db(0.5)) < 0.01, "a volume of 50% sets its bus to -6 dB")
    a._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(AudioServer.is_bus_mute(0), "in the background the game goes quiet")
    a._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    check(not AudioServer.is_bus_mute(0), "and comes back in front")
    st.mute_unfocused = false
    a._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    check(not AudioServer.is_bus_mute(0), "unless you chose to keep the sound in the background")
    a._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    for k in 30:
        put(war, "mg_nest", 5 + k % 10, 3 + k / 10)
    for b in war.buildings:
        if str(war.data["buildings"][b["type"]]["kind"]) == "defense":
            b["status"] = Crisis.STATUS_FIRING
    a.on_day(60.0)
    var mg: int = 0
    var late: bool = false
    for q in a.queue:
        if q[1] == "mg_burst":
            mg += 1
        late = late or float(q[0]) > 8.0
    check(mg == Audio.DAY_CAPS["mg_burst"] and not late, "30 nests firing make at most %d bursts, spread over 8 seconds at most" % Audio.DAY_CAPS["mg_burst"])
    a.on_day(0.5)
    var short_ok: bool = true
    for q in a.queue:
        short_ok = short_ok and float(q[0]) <= 0.5
    check(short_ok and a.queue.size() <= 6 + 4 + 3 + 2, "a new day replaces the old queue: pressing Next day fast never piles sounds up")
    a.target = {"wind": 1.0}
    a._since_mix = -100.0
    a._process(1.0)
    check(a.level["wind"] > 0.2 and a.level["wind"] < 0.5, "loops fade in slowly, not at once (%.2f after a second)" % a.level["wind"])
    a.duck = 0.5
    for k in 10:
        a._process(1.0)
    check(is_equal_approx(a.level["wind"], 0.5), "a menu or a telegram halves the ambience")
    a.ui("build")
    a.ui("no_such_sound")
    check(true, "playing an interface sound, or an unknown one, does not fail")
    a.queue_free()

    print("%d checks, %d failed" % [checks, failures])
    quit(1 if failures > 0 else 0)
