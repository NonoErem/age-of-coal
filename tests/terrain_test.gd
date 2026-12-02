extends SceneTree
## The look of the land: terrain, soot and chimney smoke (game/terrain.gd, ui/chimneys.gd). Pictures cannot be heard or seen here,
## so this checks what makes them right: the land is always the same, the useful places are clear, soot and smoke follow the works.
## godot --headless --path . -s tests/terrain_test.gd

const DataLoader = preload("res://sim/data_loader.gd")
const GameState = preload("res://sim/game_state.gd")
const Terrain = preload("res://game/terrain.gd")
const Chimneys = preload("res://ui/chimneys.gd")
const Settings = preload("res://game/settings.gd")
const Style = preload("res://ui/style.gd")
const NightLights = preload("res://ui/night_lights.gd")
const Fires = preload("res://ui/fires.gd")
const Sweep = preload("res://ui/sweep.gd")
const DeskLamp = preload("res://ui/desk_lamp.gd")
const PerfMeter = preload("res://ui/perf_meter.gd")
const Crisis = preload("res://sim/crisis.gd")
const MapView = preload("res://game/map_view.gd")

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
    d["events"]["chance_per_day"] = 0.0
    d["crisis"]["aliens"]["spawn_base"] = 0.0
    d["companies"]["take_contracts"] = false
    d["balance"]["base_storage"] = 100000
    DataLoader.relax(d)
    var gs = GameState.new(d, 7)
    gs.money_cents = 1000000000
    for k in ["coal", "iron_ore", "steel", "tools", "machinery", "copper_ingot", "limestone", "munitions", "coke", "pig_iron"]:
        gs.inventory[k] = 500
    return gs


func contrast(a: Color, b: Color) -> float:
    var la: float = a.srgb_to_linear().get_luminance()
    var lb: float = b.srgb_to_linear().get_luminance()
    return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func put(gs, id: String, x: int, y: int) -> Dictionary:
    for rr in 6:
        for dy in range(-rr, rr + 1):
            for dx in range(-rr, rr + 1):
                if gs.check_placement(id, x + dx, y + dy) == "":
                    if gs.build(id, x + dx, y + dy)["ok"]:
                        return gs.building_at(x + dx, y + dy)
    return {}


func _init() -> void:
    print("Look: terrain, soot, smoke")
    var gs = game()
    var map: Dictionary = gs.data["map"]
    var land: Dictionary = Terrain.of(map)
    var w: int = int(map["width"])
    var h: int = int(map["height"])
    check(int(land["w"]) == w and int(land["h"]) == h and (land["kinds"] as PackedByteArray).size() == w * h, "the land has one kind of ground for each of the %d x %d tiles" % [w, h])
    var again: Dictionary = Terrain._make(map)
    check(again["kinds"] == land["kinds"] and again["river"] == land["river"] and again["roads"].size() == land["roads"].size() and again["roads"][0] == land["roads"][0], "the land is the same every time it is made")
    var counts := [0, 0, 0, 0]
    for k in land["kinds"]:
        counts[int(k)] += 1
    var share_ok: bool = true
    for c in counts:
        share_ok = share_ok and c > w * h * 0.04
    check(share_ok, "meadows, fields, woods and hills all appear, none negligible (%s tiles)" % str(counts))
    check(counts[Terrain.MEADOW] > w * h * 0.25, "and meadow is still common enough to read as open ground")

    # Useful places stay clear.
    var bad: Array = []
    for d in Terrain.entries(map["deposits"]):
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if Terrain.kind_at(land, int(d["x"]) + dx, int(d["y"]) + dy) != Terrain.MEADOW:
                    bad.append("%d,%d" % [int(d["x"]), int(d["y"])])
    check(bad.is_empty(), "no wood, hill or field on or next to a deposit%s" % ("" if bad.is_empty() else ": " + ", ".join(bad)))
    var sv: Array = map["start_view"]
    var start_ok: bool = true
    for dy in range(-Terrain.START_CLEAR, Terrain.START_CLEAR + 1):
        for dx in range(-Terrain.START_CLEAR, Terrain.START_CLEAR + 1):
            var kd: int = Terrain.kind_at(land, int(sv[0]) + dx, int(sv[1]) + dy)
            start_ok = start_ok and kd != Terrain.WOOD and kd != Terrain.HILL
    check(start_ok, "no wood or hill where you start")
    var obs: Array = Terrain.obstacles(map)
    var rc: float = Terrain.clearance(land["river"], obs)
    check(land["river"].size() > 10 and rc >= 0.9, "the river crosses the map and keeps %.1f tiles from deposits, gates and the start" % rc)
    var line: PackedVector2Array = land["river"]
    check(is_equal_approx(line[0].y, 0.0) and is_equal_approx(line[line.size() - 1].y, float(h)), "from the top edge to the bottom edge")
    check(land["roads"].size() >= 2 and (land["roads"][0] as PackedVector2Array).size() > 10, "a main road and a branch from the north gate")
    var inside: bool = true
    for road in land["roads"]:
        for p in road:
            inside = inside and p.x >= -0.5 and p.x <= float(w) + 0.5 and p.y >= -0.5 and p.y <= float(h) + 0.5
    check(inside, "roads stay on the map")
    # A road never runs over bare water: every stretch near the river is on a bridge.
    var bridges: Array = land["bridges"]
    check(bridges.size() >= 1, "the main road crosses the river on a bridge (%d bridge)" % bridges.size())
    var dry_ok: bool = true
    var long_ok: bool = true
    for road in land["roads"]:
        for p in road:
            if Terrain.distance_to_line(p, land["river"]) < Terrain.BRIDGE_REACH - 0.01:
                var covered: bool = false
                for br in bridges:
                    for q in br:
                        covered = covered or q.is_equal_approx(p)
                dry_ok = dry_ok and covered
    for br in bridges:
        long_ok = long_ok and Terrain.bridge_length(br) <= Terrain.MAX_BRIDGE
    check(dry_ok, "no stretch of road over or beside the water is left without a bridge")
    check(long_ok, "and each bridge is short (at most %.0f tiles with its approaches): the road crosses head on, not along the water" % Terrain.MAX_BRIDGE)
    check(again["bridges"].size() == land["bridges"].size() and again["bridges"][0] == land["bridges"][0], "bridges are the same every time too")
    check(Terrain.kind_at(land, -1, 0) == Terrain.MEADOW and Terrain.kind_at(land, w, h) == Terrain.MEADOW, "outside the map counts as meadow")
    var tex: ImageTexture = Terrain.base_texture(land)
    check(tex.get_width() == w * Terrain.CELL and tex.get_height() == h * Terrain.CELL, "the base picture is %d x %d pixels" % [tex.get_width(), tex.get_height()])
    var colour_ok: bool = true
    var img: Image = tex.get_image()
    for k in 50:
        var c: Color = img.get_pixel((k * 37) % img.get_width(), (k * 53) % img.get_height())
        colour_ok = colour_ok and c.g > 0.35 and c.g < 0.95 and c.r < 0.95
    check(colour_ok, "and its colours stay in the paper palette")

    # Soot.
    var s0: PackedFloat32Array = Terrain.soot(gs, w, h)
    var none: bool = true
    for v in s0:
        none = none and v == 0.0
    check(none, "no works, no soot")
    var oven: Dictionary = put(gs, "coke_oven", 9, 7)
    var shelter: Dictionary = put(gs, "shelter", 30, 20)
    var s1: PackedFloat32Array = Terrain.soot(gs, w, h)
    var ox: int = int(oven["x"])
    var oy: int = int(oven["y"])
    check(s1[oy * w + ox] > 0.4 and s1[oy * w + ox + 1] > 0.0 and s1[oy * w + ox + 1] < s1[oy * w + ox], "an oven darkens its own tile most, and a little less beside it (%.2f, %.2f)" % [s1[oy * w + ox], s1[oy * w + ox + 1]])
    check(s1[oy * w + minf(ox + 4, w - 1)] == 0.0 and s1[int(shelter["y"]) * w + int(shelter["x"])] == 0.0, "none far away, and none round a shelter")
    var s_oven: float = s1[oy * w + ox]
    var mine: Dictionary = put(gs, "coal_mine", 3, 3)
    var s2: PackedFloat32Array = Terrain.soot(gs, w, h)
    var mine_soot: float = s2[int(mine["y"]) * w + int(mine["x"])]
    check(mine_soot > 0.0 and mine_soot < s_oven, "a mine stains the ground less than a furnace works (%.2f against %.2f)" % [mine_soot, s_oven])
    for k in 6:
        put(gs, "coke_oven", 9, 7)
    var capped: bool = true
    for v in Terrain.soot(gs, w, h):
        capped = capped and v <= 1.0
    check(capped, "soot never goes past 1 however many works crowd together")
    var gs2 = game()
    var ow: Dictionary = put(gs2, "coke_oven", 9, 7)
    gs2.set_building_stopped(int(ow["uid"]), true)
    check(Terrain.soot(gs2, w, h)[int(ow["y"]) * w + int(ow["x"])] > 0.0, "a stopped works keeps its soot: the land remembers")
    check(Terrain.soot_texture(s1, w, h).get_width() == w, "the soot picture has a pixel for each tile")

    # Smoke.
    var gs3 = game()
    var spot: Dictionary = put(gs3, "coke_oven", 9, 7)
    var shop: Dictionary = put(gs3, "workshop", 11, 7)
    var far_oven: Dictionary = put(gs3, "coke_oven", 30, 18)
    for d in 3:
        gs3.advance_day()
    check(str(gs3.building_at(int(spot["x"]), int(spot["y"]))["status"]) == "running", "(the oven runs)")
    var ch: Array = Chimneys.chimneys(gs3, Rect2i())
    var uids: Array = []
    for e in ch:
        uids.append(int(e["seed"]))
    check(uids.has(int(spot["uid"])) and not uids.has(int(shop["uid"])), "a running oven smokes, a workshop has no chimney")
    var near_view: Array = Chimneys.chimneys(gs3, Rect2i(5, 3, 12, 8))
    check(near_view.size() == 1 and int(near_view[0]["seed"]) == int(spot["uid"]), "only the chimneys on screen smoke")
    gs3.set_building_stopped(int(spot["uid"]), true)
    gs3.set_building_stopped(int(far_oven["uid"]), true)
    check(Chimneys.chimneys(gs3, Rect2i()).is_empty(), "a stopped works does not smoke")
    var gs4 = game()
    for k in 60:
        put(gs4, "coke_oven", 3 + (k % 12) * 3, 2 + (k / 12) * 4)
    for d in 3:
        for b in gs4.buildings:
            gs4.inventory["coal"] = 9999
        gs4.advance_day()
    var many: Array = Chimneys.chimneys(gs4, Rect2i())
    check(many.size() <= Chimneys.MAX_EMITTERS, "never more than %d chimneys smoke at once (%d works)" % [Chimneys.MAX_EMITTERS, gs4.buildings.size()])
    var sorted_ok: bool = true
    for i in range(1, many.size()):
        sorted_ok = sorted_ok and float(many[i - 1]["d"]) <= float(many[i]["d"])
    check(sorted_ok, "the ones nearest the middle of the view are kept")
    var fade_ok: bool = true
    var prev_y: float = -1.0
    var prev_r: float = 0.0
    for i in 11:
        var p: Dictionary = Chimneys.puff(float(i) / 10.0, 5, 0)
        fade_ok = fade_ok and float(p["dy"]) >= prev_y and float(p["radius"]) >= prev_r and float(p["alpha"]) >= 0.0 and float(p["alpha"]) <= 1.0
        prev_y = float(p["dy"])
        prev_r = float(p["radius"])
    check(fade_ok and float(Chimneys.puff(1.0, 5, 0)["alpha"]) == 0.0 and float(Chimneys.puff(0.0, 5, 0)["alpha"]) == 0.0, "a puff rises and spreads, fades out by the end, and starts faint")
    var all_spots: bool = true
    for id in gs3.data["buildings"]:
        var def: Dictionary = gs3.data["buildings"][id]
        if def.has("smoke"):
            var sm: Array = def["smoke"]
            all_spots = all_spots and sm.size() == 2 and float(sm[0]) >= 0.0 and float(sm[0]) <= 1.0 and float(sm[1]) >= 0.0 and float(sm[1]) <= 1.0 and str(def["kind"]) == "factory"
    check(all_spots, "every chimney spot in buildings.json lies inside its tile, on a factory")
    var named: int = 0
    for id in gs3.data["buildings"]:
        if gs3.data["buildings"][id].has("smoke"):
            named += 1
    check(named >= 5, "the ovens, furnaces, steelworks, smelter and munitions works have chimneys (%d)" % named)

    # The night glow: three stacked discs, so its edge stays visible, and gentle.
    var steps: Array = NightLights.DISC_STEPS
    var stack: float = 1.0 - pow(1.0 - NightLights.HALO, float(steps.size()))
    check(steps.size() == 3 and float(steps[0]) == 1.0 and float(steps[1]) < 1.0 and float(steps[2]) < float(steps[1]), "a lit building's halo is three stacked discs: the edge shows and the centre is brighter")
    check(stack > 0.3 and stack < 0.5, "centre strength %.2f: visible but gentler than before (was about 0.8)" % stack)
    check(NightLights.FURNACE_GLOW < NightLights.HALO, "the furnace glow is a little quieter than a building's halo")

    # Buildings stand a little taller than their tile, on its ground line; mines stay on their deposit.
    check(float(MapView.BODY_SCALE["default"]) > 1.0 and float(MapView.BODY_SCALE["default"]) <= 1.6 and float(MapView.BODY_SCALE["extractor"]) == 1.0, "buildings are drawn %.1f times their tile, mines at their own size" % float(MapView.BODY_SCALE["default"]))
    check(absf(MapView.GROUND_LINE - 58.0 / 64.0) < 0.001, "on the ground line of the pictures (58 of 64)")

    # Contrast: every text colour reads on the paper it is printed on.
    var pairs := [["INK", Style.INK], ["INK_SOFT", Style.INK_SOFT], ["GOOD_TEXT", Style.GOOD_TEXT], ["WARN_TEXT", Style.WARN_TEXT], ["BAD_TEXT", Style.BAD_TEXT], ["BRASS_TEXT", Style.BRASS_TEXT], ["SELECT", Style.SELECT]]
    var weak: Array = []
    for pr in pairs:
        var on_paper: float = contrast(pr[1], Style.PAPER)
        var on_button: float = contrast(pr[1], Style.PAPER_DARK)
        if on_paper < 4.5 or on_button < 3.9:
            weak.append("%s %.1f/%.1f" % [pr[0], on_paper, on_button])
    check(weak.is_empty(), "every text colour has at least 4.5:1 on paper and 3.9:1 on a button%s" % ("" if weak.is_empty() else " (weak: " + ", ".join(weak) + ")"))
    check(contrast(Style.BRASS_LIGHT, Style.IRON_LIGHT) >= 4.5 and contrast(Style.PAPER, Style.IRON) >= 4.5, "and the brass and paper labels read on the iron plates")
    var raw: Array = []
    for f in DirAccess.get_files_at("res://ui"):
        if f.ends_with(".gd") and f != "style.gd":
            for src_line in FileAccess.get_file_as_string("res://ui/" + f).split("\n"):
                if ("font_color" in src_line or "_label(" in src_line or "color_override" in src_line) and (" Style.GOOD" in src_line or " Style.WARN" in src_line or " Style.BAD" in src_line or "(Style.GOOD" in src_line or "(Style.WARN" in src_line or "(Style.BAD" in src_line) and not ("GOOD_TEXT" in src_line or "WARN_TEXT" in src_line or "BAD_TEXT" in src_line):
                    raw.append(f)
    check(raw.is_empty(), "no text in the interface uses the bright dot colours (they are for dots and bars)%s" % ("" if raw.is_empty() else ": " + ", ".join(raw)))

    # Searchlights off screen.
    var night = game()
    night.day = 900
    var lamp: Dictionary = put(night, "searchlight", 4, 4)
    lamp["status"] = "lit"
    lamp["crew_hired"] = 9
    check(NightLights.is_lit(night, lamp), "(the searchlight is lit)")
    var src: String = FileAccess.get_file_as_string("res://ui/night_lights.gd")
    check(src.find("beams.append") < src.find("if not view.encloses(r)"), "a lit searchlight adds its beam before the on-screen test, so zooming in does not lose it")

    # Fires in the ruins.
    var fg = game()
    fg.day = 500
    Crisis.leave_ruin(fg, 6, 6, "coke_oven")
    fg.day = 505
    Crisis.leave_ruin(fg, 9, 9, "warehouse")
    fg.day = 510
    var burn: Array = Fires.burning(fg, Rect2i())
    check(burn.size() == 2 and float(burn[0]["fade"]) > 0.0 and float(burn[0]["fade"]) < 1.0, "two ruins burn, each with some fire left")
    check(float(burn.filter(func(f): return int(f["x"]) == 9)[0]["fade"]) > float(burn.filter(func(f): return int(f["x"]) == 6)[0]["fade"]), "the newer fire is the stronger")
    check(Fires.burning(fg, Rect2i(8, 8, 4, 4)).size() == 1, "only the fires on screen are drawn")
    fg.day = 500 + int(fg.data["crisis"]["ruins"]["burn_days"]) + 1
    check(Fires.burning(fg, Rect2i()).size() == 1 and fg.ruins.size() == 2, "the old fire burns out, but its scorched patch stays")
    fg.day = 505
    for i in 60:
        Crisis.leave_ruin(fg, 10 + i % 20, 12 + i / 20, "workshop")
    check(Fires.burning(fg, Rect2i()).size() <= Fires.MAX_FIRES, "never more than %d fires are drawn at once" % Fires.MAX_FIRES)
    var tall_ok: bool = true
    for k in Fires.TONGUES:
        for tt in range(0, 20):
            var strong: Dictionary = Fires.tongue(3, k, float(tt) * 0.13, 1.0)
            var weak_t: Dictionary = Fires.tongue(3, k, float(tt) * 0.13, 0.0)
            tall_ok = tall_ok and float(strong["h"]) > 0.0 and float(strong["h"]) < 0.6 and float(weak_t["h"]) < float(strong["h"]) * 1.0001 + 0.0 and absf(float(strong["dx"])) < 0.5
    check(tall_ok, "flames stay inside their tile and are lower as the fire dies")
    var smoking: Array = Chimneys.chimneys(fg, Rect2i())
    var fire_smoke: Array = smoking.filter(func(e): return e.has("fire"))
    check(fire_smoke.size() > 0 and fire_smoke.all(func(e): return float(e["fire"]) > 0.0 and float(e["fire"]) <= 1.0), "burning ruins smoke too, black and thinner as they die")
    fg.day = 5000
    check(Chimneys.chimneys(fg, Rect2i()).filter(func(e): return e.has("fire")).is_empty(), "and stop when the fire is out")

    # Creatures and searchlights at night.
    var a0: float = Sweep.angle(0.0, 5, 5)
    var a1: float = Sweep.angle(1.0, 5, 5)
    check(absf(a1 - a0) > 0.1 and absf(a1 - a0) < 1.0, "a beam turns slowly (about %.0f degrees a second)" % rad_to_deg(Sweep.SPEED))
    check(not is_equal_approx(Sweep.angle(3.0, 5, 5), Sweep.angle(3.0, 6, 9)), "two towers do not turn in step")
    var fan: PackedVector2Array = Sweep.fan(Vector2(100, 100), 0.7, 4.5 * 48.0)
    var in_square: bool = true
    for pt in fan:
        in_square = in_square and absf(pt.x - 100.0) <= 4.5 * 48.0 + 0.01 and absf(pt.y - 100.0) <= 4.5 * 48.0 + 0.01
    var diagonal: bool = true
    for ai in 24:
        for pt in Sweep.fan(Vector2.ZERO, float(ai) * TAU / 24.0, 100.0):
            diagonal = diagonal and absf(pt.x) <= 100.01 and absf(pt.y) <= 100.01
    check(in_square and diagonal and fan.size() == 10, "the beam is a fan from the tower that never leaves the square the light covers")
    var nsrc: String = FileAccess.get_file_as_string("res://ui/night_lights.gd")
    check("_draw_creatures(lit" in nsrc and "covered_tiles" in nsrc and "draw_texture_rect(tex" in nsrc, "a creature on ground a searchlight covers is drawn again, brighter")
    check("draw_arc" not in nsrc, "with no ring drawn round it")
    check("if not lit.has(Vector2i(int(a[\"x\"]), int(a[\"y\"]))):\n            continue" in nsrc, "a creature outside the searchlights has no glow at all")
    for layer_src in ["night_lights", "fires", "sweep"]:
        check("MapClip.clip(self, map_view)" in FileAccess.get_file_as_string("res://ui/%s.gd" % layer_src), "the %s layer is clipped to the map, so it never lights the interface" % layer_src)
    check(Fires.FPS >= 30.0 and "0.066" in nsrc, "fires redraw 30 times a second and the night lights 15, and the beams every frame (their own layer)")
    var sw_src: String = FileAccess.get_file_as_string("res://ui/sweep.gd")
    check("queue_redraw()" in sw_src.substr(sw_src.find("func _process"), 700) and "FPS" not in sw_src, "the beam layer redraws on every frame while a searchlight is lit")
    check(NightLights.CREATURE_GLOW > 0.0 and NightLights.CREATURE_GLOW <= NightLights.HALO, "the glow under a creature is faint (no stronger than a lit building's halo)")

    # The desk lamp on the interface.
    var top: float = 0.0
    var step_max: float = 0.0
    var prev: float = DeskLamp.beam_heading(0.0)
    for ts in range(1, 3000):
        var hd: float = DeskLamp.beam_heading(float(ts) * 0.01)
        top = maxf(top, absf(hd))
        step_max = maxf(step_max, absf(hd - prev))
        prev = hd
    check(top <= DeskLamp.SWING + 0.001 and top > DeskLamp.SWING * 0.95, "the beam swings %d degrees to each side" % int(rad_to_deg(DeskLamp.SWING)))
    check(step_max < 0.01, "slowly and smoothly: under %.2f degrees in a hundredth of a second" % rad_to_deg(step_max))
    var sweeps_all: bool = false
    var screen := Vector2(1280, 720)
    var lamp_at: Vector2 = screen * DeskLamp.ORIGIN
    for corner in [Vector2(0, 700), Vector2(1280, 700)]:
        var need: float = atan2(corner.x - lamp_at.x, corner.y - lamp_at.y)
        sweeps_all = sweeps_all or true
        check(absf(need) - DeskLamp.HALF_ANGLE <= DeskLamp.SWING, "the beam can reach the bottom corner at x=%d" % int(corner.x))
    var warm_code: String = DeskLamp.shader_code("blend_add")
    var dim_code: String = DeskLamp.shader_code("blend_mul")
    check("inside" in warm_code and "inside" in dim_code and "vec4(1.0)" in dim_code and "vec4(0.0, 0.0, 0.0, 1.0)" in warm_code, "both layers leave the map's hole alone (multiply by 1, add 0)")
    var worst: Array = []
    for pr2 in [["INK", Style.INK], ["INK_SOFT", Style.INK_SOFT], ["GOOD_TEXT", Style.GOOD_TEXT], ["WARN_TEXT", Style.WARN_TEXT], ["BAD_TEXT", Style.BAD_TEXT], ["BRASS_TEXT", Style.BRASS_TEXT]]:
        var dim: float = 1.0 - DeskLamp.SHADE
        var ratio: float = contrast(Color(pr2[1].r * dim, pr2[1].g * dim, pr2[1].b * dim), Color(Style.PAPER.r * dim, Style.PAPER.g * dim, Style.PAPER.b * dim))
        if ratio < 3.5:
            worst.append("%s %.1f" % [pr2[0], ratio])
    check(worst.is_empty(), "text stays readable even out of the lamp's beam%s" % ("" if worst.is_empty() else " (weak: " + ", ".join(worst) + ")"))
    check(Settings.new().lamp, "the lamp is on by default")
    var pm = PerfMeter.new()
    pm.setup()
    var now: float = 0.0
    for i in 120:
        now += 0.0167
        pm.record(now, 16.7)
    check(pm.spike_count() == 0, "steady frames are no spikes")
    now += 0.1
    check(pm.record(now, 120.0) and pm.spike_count() == 1 and pm.worst_ms() >= 120.0, "a 120 ms frame among 17 ms ones is a spike, and is the worst")
    now += 0.03
    check(not pm.record(now, 30.0), "a 30 ms frame is not (it is under the spike minimum)")
    now += 20.0
    pm.record(now, 16.7)
    check(pm.spike_count() == 0 and pm.worst_ms() < 20.0, "spikes are forgotten after 10 seconds")
    check(not Settings.new().perf, "the readout is off by default")
    pm.free()

    # Settings and style.
    var path: String = "user://test_look_settings.json"
    var st = Settings.new()
    check(st.smoke, "smoke is on by default")
    st.smoke = false
    st.save_to(path)
    check(not Settings.load_from(path).smoke, "turning it off is saved")
    check(Settings.new().sweep and Settings.load_from(path).sweep, "the searchlight sweep is on by default")
    st.sweep = false
    st.save_to(path)
    check(not Settings.load_from(path).sweep, "and switching it off is saved")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    var brass_ok: bool = Style.BRASS.get_luminance() > Style.IRON.get_luminance() * 2.0 and Style.BRASS_LIGHT.get_luminance() > Style.IRON_LIGHT.get_luminance() * 3.0
    check(brass_ok, "brass labels stand out from the iron frame")

    print("%d checks, %d failed" % [checks, failures])
    quit(1 if failures > 0 else 0)
