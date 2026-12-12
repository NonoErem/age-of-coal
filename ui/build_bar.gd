extends HFlowContainer
## One button per building. Pick one, then click the map to place it.
## Press the same button again, right-click, or Esc to stop placing.

const Style = preload("res://ui/style.gd")
const Tips = preload("res://ui/tips.gd")
const ArtLibrary = preload("res://game/art_library.gd")
const Survey = preload("res://sim/survey.gd")
const Crisis = preload("res://sim/crisis.gd")

signal tool_selected(building_id: String)
signal survey_selected(level: int)
signal pay_changed(pay: String)

var state
var buttons: Dictionary = {}
var survey_buttons: Dictionary = {}   # level -> Button
var group: ButtonGroup
var group_labels: Array = []
var pay: String = "money"      # "money" or "goods": which price the buttons show and the map charges
var pay_tabs: TabBar           # added above the bar by the main scene
const SHORT_GOODS := {"copper_ingot": "copper", "machinery": "mach.", "limestone": "lime"}
const COMPACT_BELOW := 1000.0   # narrower than this: no group labels, tighter buttons


func setup(p_state) -> void:
    state = p_state
    add_theme_constant_override("h_separation", 4)
    add_theme_constant_override("v_separation", 4)
    pay_tabs = TabBar.new()
    pay_tabs.add_tab("Build with money")
    pay_tabs.add_tab("Build with goods")
    pay_tabs.set_tab_tooltip(0, "Pay the money price. It rises 10% for each building of that kind you own; mines also pay for their land.")
    pay_tabs.set_tab_tooltip(1, "Pay from your stock (steel, tools, machinery and so on). The goods price never changes. A mine's land is still paid in money.")
    pay_tabs.add_theme_font_size_override("font_size", 13)
    pay_tabs.tab_changed.connect(func(i: int) -> void: set_pay("goods" if i == 1 else "money"))
    pay_tabs.visible = state.uses_materials()
    group = ButtonGroup.new()
    group.allow_unpress = true
    var defs: Dictionary = state.data["buildings"]
    var groups: Dictionary = {"extractor": ["extractor"], "factory": ["factory"], "storage": ["storage"], "defense": ["defense", "light", "wall"], "shelter": ["shelter", "granary"], "track": ["track"]}
    for kind in ["extractor", "factory", "storage", "defense", "shelter", "track"]:
        var label := Label.new()
        label.text = {"extractor": "Mines", "factory": "Factories", "storage": "Storage", "defense": "Defenses", "shelter": "People", "track": "Rail"}[kind]
        label.add_theme_color_override("font_color", Style.BRASS_LIGHT)   # printed on the iron frame
        label.add_theme_font_size_override("font_size", 12)
        label.custom_minimum_size = Vector2(52, 0)
        label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
        group_labels.append(label)
        add_child(label)
        for id in defs:
            if not groups[kind].has(str(defs[id]["kind"])):
                continue
            var b := Button.new()
            b.toggle_mode = true
            b.button_group = group
            b.add_theme_font_size_override("font_size", 12)
            b.custom_minimum_size = Vector2(0, 42)
            b.icon = ArtLibrary.building_icon(id, 30)
            b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
            b.expand_icon = false
            b.add_theme_constant_override("h_separation", 5)
            b.toggled.connect(func(on: bool) -> void: _on_toggled(id, on))
            buttons[id] = b
            add_child(b)
    # Surveys share the group: one tool at a time.
    var slabel := Label.new()
    slabel.text = "Survey"
    slabel.add_theme_color_override("font_color", Style.BRASS_LIGHT)
    slabel.add_theme_font_size_override("font_size", 12)
    slabel.custom_minimum_size = Vector2(52, 0)
    slabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    group_labels.append(slabel)
    add_child(slabel)
    for level in [1, 2]:
        var sb := Button.new()
        sb.toggle_mode = true
        sb.button_group = group
        sb.add_theme_font_size_override("font_size", 12)
        sb.custom_minimum_size = Vector2(0, 42)
        sb.toggled.connect(func(on: bool) -> void: survey_selected.emit(level if on else 0))
        survey_buttons[level] = sb
        add_child(sb)
    refresh()


func _notification(what: int) -> void:
    if what == NOTIFICATION_RESIZED:
        _fit()


## On a narrow window the group labels go (the icons say enough) and the buttons get tighter.
func _fit() -> void:
    var compact: bool = size.x > 0.0 and size.x < COMPACT_BELOW
    for l in group_labels:
        l.visible = not compact
    var all: Array = buttons.values() + survey_buttons.values()
    for b in all:
        b.add_theme_font_size_override("font_size", 11 if compact else 12)
        b.add_theme_constant_override("h_separation", 2 if compact else 5)
    add_theme_constant_override("h_separation", 2 if compact else 4)


func set_pay(mode: String) -> void:
    if mode == "goods" and not state.uses_materials():
        mode = "money"
    pay = mode
    pay_tabs.current_tab = 1 if pay == "goods" else 0
    for level in survey_buttons:
        survey_buttons[level].visible = pay == "money"   # surveys are paid in money only
    refresh()
    pay_changed.emit(pay)


## Goods in a few words, for a button.
func goods_short(items: Dictionary) -> String:
    var parts: Array = []
    for r in items:
        var word: String = str(SHORT_GOODS.get(r, str(state.data["resources"][r]["name"]).to_lower()))
        if int(items[r]) == 1 and word.ends_with("s"):
            word = word.left(word.length() - 1)
        parts.append("%d %s" % [int(items[r]), word])
    return " ".join(parts)


func _on_toggled(id: String, on: bool) -> void:
    tool_selected.emit(id if on else "")


func clear_tool() -> void:
    for id in buttons:
        buttons[id].set_pressed_no_signal(false)
    for level in survey_buttons:
        survey_buttons[level].set_pressed_no_signal(false)


func select_survey(level: int) -> void:
    clear_tool()
    if survey_buttons.has(level):
        survey_buttons[level].set_pressed_no_signal(true)


func select_tool(id: String) -> void:
    clear_tool()
    if buttons.has(id):
        buttons[id].set_pressed_no_signal(true)


func _refresh_surveys() -> void:
    var radius: int = int(state.data["map"]["survey"]["radius"])
    var side: int = radius * 2 + 1
    for level in survey_buttons:
        var b: Button = survey_buttons[level]
        var cost: int = Survey.cost(state, level)
        b.text = "%s\n%s" % [Survey.level_name(state, level), Style.money0(cost)]
        var deepest: String = "ore just under the surface" if level == 1 else "ore at every depth, the deepest and richest too"
        Tips.set_tip(b, "%s: %s\nReveals the deposits in a %d by %d area around the tile you click" % [Survey.level_name(state, level), Style.money0(cost), side, side], "%s\nCost %s, paid even if nothing is found.\nClick the map to survey a %d by %d area around that tile: it reveals %s.\nRevealed deposits work like any other: pay for the land, build a mine." % [Survey.level_name(state, level), Style.money0(cost), side, side, deepest])
        var col: Color = Style.INK if cost <= state.money_cents else Style.BAD_TEXT
        for k in ["font_color", "font_hover_color", "font_pressed_color"]:
            b.add_theme_color_override(k, col)


func refresh() -> void:
    _refresh_surveys()
    var defs: Dictionary = state.data["buildings"]
    var res: Dictionary = state.data["resources"]
    var idle: float = float(state.data["balance"]["idle_upkeep_factor"])
    for id in buttons:
        var def: Dictionary = defs[id]
        var cost: int = state.build_cost(id)
        var b: Button = buttons[id]
        var need: Dictionary = state.build_materials(id)
        var short: Dictionary = state.missing_materials(id)
        var goods: bool = pay == "goods"
        b.text = "%s\n%s" % [str(def.get("short_name", def["name"])), goods_short(need) if goods else Style.money0(cost)]
        var tip: Array = [str(def["name"])]
        var grow: String = "" if bool(def.get("no_growth", false)) else " (+%d%% for each you already own)" % int(round(float(state.data["balance"]["cost_growth_per_owned"]) * 100.0))
        tip.append("With money: %s%s%s" % [Style.money0(cost), grow, ", plus the land" if def["kind"] == "extractor" else ""])
        if state.uses_materials() and not need.is_empty():
            var parts: Array = []
            for r in need:
                parts.append("%d %s (you have %d)" % [int(need[r]), str(res[r]["name"]).to_lower(), state.stock(r)])
            tip.append("With goods: " + ", ".join(parts) + (", plus the land in money" if def["kind"] == "extractor" else ", and no money") + ". Always the same")
            if goods and not short.is_empty():
                tip.append("Short of: " + Style.items_text(short, res))
        if int(def.get("crew", 0)) > 0:
            tip.append("Needs a crew of %d. Short of workers, it works in proportion" % int(def["crew"]))
        if Crisis.enabled(state):
            tip.append("After the landing, hired labour is cheaper where a supplied defense protects, but scarcer each year")
        if int(def["upkeep_per_day"]) > 0:
            tip.append("Upkeep %s a day (%s when idle)" % [Style.money(int(def["upkeep_per_day"])), Style.money(int(round(float(def["upkeep_per_day"]) * idle)))])
        var kind_at: int = tip.size()
        if def["kind"] == "wall":
            tip.append("Creatures walk round it, and break through only if there is no way round")
            tip.append("%d health. Mends %d a day when nothing hits it, for free. No crew, no upkeep" % [int(def["health"]), int(def["mend_per_day"])])
            tip.append("Drag to build a line. Goes on free ground")
        elif def["kind"] == "track":
            tip.append("One tile of railway. Lay tiles edge to edge from a gate on the map edge, past a warehouse: an open line raises the shipping limit")
            tip.append("Drag to lay several. Damaged or missing track breaks the line")
        elif def["kind"] == "defense":
            tip.append("Fires at the nearest creature within %d tiles: %d damage a day, using %s" % [int(def["range"]), int(def["damage"]), Style.items_text(def.get("ammo", {}), res)])
            tip.append("Uses its ammunition only on days it fires. With none, it does not fire")
            tip.append("%d health. Keeps firing while damaged" % int(def.get("health", 150)))
            tip.append("Goes on free ground, where the creatures will come")
        elif def["kind"] == "shelter":
            tip.append("Houses %d of your people after the landing. They work for food, with no wage" % int(def["housing"]))
            tip.append("They come and stay only where a supplied defense reaches the shelter, and while you have food")
            tip.append("Each eats %s food a day, from your granaries" % str(float(state.data["balance"]["people"]["ration"])))
            tip.append("%d health. Goes on free ground" % int(def.get("health", 110)))
        elif def["kind"] == "granary":
            tip.append("Keeps %d food (food keeps nowhere else), spoiling %s%% a day" % [int(def["food_capacity"]), str(snappedf(float(def.get("spoil_per_day", 0.0)) * 100.0, 0.01))])
            for u in def.get("upgrades", []):
                tip.append("Upgrade once built: %s, keeps %d food, spoils %s%% a day" % [str(u["name"]), int(u["food_capacity"]), str(snappedf(float(u["spoil_per_day"]) * 100.0, 0.01))])
            tip.append("Goes on free ground")
        elif def["kind"] == "light":
            tip.append("Lights every defense within %d tiles at night, burning %s a night" % [int(def["range"]), Style.items_text(def.get("supplies", {}), res)])
            tip.append("Lit defenses aim as well at night as by day; unlit ones hit up to %d%% less. Only lit ground shows the creatures" % int(round(float(state.data["crisis"].get("darkness", {}).get("max_penalty", 0.0)) * 100.0)))
            tip.append("%d health. Goes on free ground" % int(def.get("health", 120)))
        elif def["kind"] == "storage":
            tip.append("Adds room for %d more units of any goods" % int(def["capacity"]))
            tip.append("Goes on free ground")
        elif def["kind"] == "extractor":
            tip.append("Makes %s a day, times the deposit's richness" % Style.items_text(def["outputs"], res))
            var ups: Array = def.get("upgrades", [])
            if not ups.is_empty():
                var names: Array = []
                for u in ups:
                    names.append("%s (x%s output, %d workers)" % [str(u["name"]), str(u["output_mult"]), int(u["crew"])])
                tip.append("Upgrades, once built: " + ", then ".join(names))
            tip.append("Goes on a %s deposit" % str(res[def["deposit"]]["name"]).to_lower())
        else:
            tip.append("Each batch turns %s into %s" % [Style.items_text(def["inputs"], res), Style.items_text(def["outputs"], res)])
            tip.append("Up to %d batches a day. Paused, never removed, when inputs run out" % int(def.get("batches_per_day", 1)))
            tip.append("Goes on free ground")
        if def.get("placeholder", false):
            tip.append("(placeholder numbers, to be confirmed)")
        # Short: name and price (money or goods, as the tabs say), upkeep, and what it does.
        var price: String = goods_short(need) if goods and not need.is_empty() else Style.money0(cost)
        if def["kind"] == "extractor":
            price += " + land" if not goods else " + land in money"
        var brief: Array = ["%s: %s" % [str(def["name"]), price]]
        if int(def["upkeep_per_day"]) > 0:
            brief.append("Upkeep %s a day (%s when idle)" % [Style.money(int(def["upkeep_per_day"])), Style.money(int(round(float(def["upkeep_per_day"]) * idle)))])
        if kind_at < tip.size():
            brief.append(str(tip[kind_at]))
        if goods and not short.is_empty():
            brief.append("Short of: " + Style.items_text(short, res))
        Tips.set_tip(b, "\n".join(brief), "\n".join(tip))
        var can: bool = short.is_empty() if goods else cost <= state.money_cents
        b.add_theme_color_override("font_color", Style.INK if can else Style.BAD_TEXT)
        b.add_theme_color_override("font_hover_color", Style.INK if can else Style.BAD_TEXT)
        b.add_theme_color_override("font_pressed_color", Style.INK if can else Style.BAD_TEXT)
