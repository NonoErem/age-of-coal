extends ScrollContainer
## What needs attention, what flows where, and every building at a glance.

const Style = preload("res://ui/style.gd")
const ArtLibrary = preload("res://game/art_library.gd")
const People = preload("res://sim/people.gd")

const TRADE_CAUSES := ["bought", "sold", "contracts"]
const CAUSE_NAMES := {"factories": "factories", "searchlights": "searchlights", "ammunition": "guns", "your people": "your people's tools",
    "eaten": "eaten", "spoiled": "spoiled", "building": "building and repairs", "refund": "demolition (back)", "lost": "lost in the ruins",
    "bought": "bought", "sold": "sold", "contracts": "contracts"}

signal locate(x: int, y: int)

var state
var box: VBoxContainer
var attention_count: int = 0


func setup(p_state) -> void:
    state = p_state
    horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    box = VBoxContainer.new()
    box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    box.add_theme_constant_override("separation", 4)
    add_child(box)
    refresh()


func _label(text: String, size: int = 13, color: Color = Style.INK, width: int = 0, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    l.horizontal_alignment = align
    if width > 0:
        l.custom_minimum_size = Vector2(width, 0)
        l.clip_text = true
    return l


func _heading(text: String) -> Label:
    return _label(text, 15)


const ATTENTION := ["paused_missing_input", "depleted", "paused_storage_full", "damaged", "no_ammo", "no_crew", "no_supplies", "unsafe"]


const MAX_ATTENTION_ROWS := 30
## How bad each state is, for the order and colour of the list: 3 bad, 2 a warning, 1 stopped by you, 0 fine.
const STATUS_RANK := {"damaged": 3, "no ammunition": 2, "no crew": 2, "dark, no coal": 2, "unprotected": 2, "paused": 2, "storage full": 2, "short crew": 2, "stopped": 1, "exhausted": 1}


static func _needs_attention(def: Dictionary, b: Dictionary) -> bool:
    if str(def["kind"]) == "wall":
        return false   # walls mend by themselves
    return ATTENTION.has(str(b["status"])) or (str(def["kind"]) == "defense" and int(b.get("health", 0)) < int(def.get("health", 0)))


## The tab badge alone, without rebuilding the panel (it is rebuilt only while it is on screen).
func _signed_money(cents: float) -> String:
    return ("+" if cents >= 0.0 else "-") + Style.money0(int(round(absf(cents))))


## A building's state in a word or two, for the list.
static func status_text(def2: Dictionary, b: Dictionary) -> String:
    match str(b["status"]):
        "stopped":
            return "stopped"
        "paused_storage_full":
            return "storage full"
        "running":
            if def2["kind"] == "storage":
                return "+%d room" % int(def2["capacity"])
            if def2["kind"] == "factory" and int(def2.get("crew", 0)) > int(b.get("crew_yours", 0)) + int(b.get("crew_hired", 0)):
                return "short crew"
            return "running"
        "paused_missing_input":
            return "paused"
        "depleted":
            return "exhausted"
        "damaged":
            return "damaged"
        "ready":
            return "ready"
        "firing":
            return "firing"
        "no_ammo":
            return "no ammunition"
        "no_crew":
            return "no crew"
        "no_supplies":
            return "dark, no coal"
        "unsafe":
            return "unprotected"
        "lit":
            return "lit"
        "housing":
            return "housing"
    return "new"


func count_attention() -> void:
    attention_count = 0
    var defs: Dictionary = state.data["buildings"]
    for b in state.buildings:
        if _needs_attention(defs[b["type"]], b):
            attention_count += 1


func refresh() -> void:
    for c in box.get_children():
        c.queue_free()
    var defs: Dictionary = state.data["buildings"]
    var res: Dictionary = state.data["resources"]
    attention_count = 0

    # ----- needs attention -----
    box.add_child(_heading("Needs attention"))
    var any: bool = false
    for b in state.buildings:
        var def: Dictionary = defs[b["type"]]
        var status: String = str(b["status"])
        if not _needs_attention(def, b):
            continue
        any = true
        attention_count += 1
        if attention_count > MAX_ATTENTION_ROWS:
            continue
        var text: String
        if status == "paused_missing_input":
            text = "%s (%d,%d): paused, missing %s" % [str(def["name"]), int(b["x"]), int(b["y"]), Style.names_text(b["missing"], res)]
        elif status == "paused_storage_full":
            text = "%s (%d,%d): stopped, the store is full or holds its share of this good" % [str(def["name"]), int(b["x"]), int(b["y"])]
        elif status == "damaged" and str(def["kind"]) == "track":
            text = "%s (%d,%d): damaged, the line is cut here until repaired (%d health left)" % [str(def["name"]), int(b["x"]), int(b["y"]), int(b["health"])]
        elif status == "damaged":
            text = "%s (%d,%d): damaged, idle until repaired (%d health left)" % [str(def["name"]), int(b["x"]), int(b["y"]), int(b["health"])]
        elif status == "no_ammo":
            text = "%s (%d,%d): no ammunition" % [str(def["name"]), int(b["x"]), int(b["y"])]
        elif status == "no_crew":
            text = "%s (%d,%d): nobody to work it" % [str(def["name"]), int(b["x"]), int(b["y"])]
        elif status == "no_supplies":
            text = "%s (%d,%d): out of %s, dark" % [str(def["name"]), int(b["x"]), int(b["y"]), Style.names_text(def.get("supplies", {}).keys(), res)]
        elif status == "unsafe":
            text = "%s (%d,%d): no supplied defense reaches it, nobody will stay" % [str(def["name"]), int(b["x"]), int(b["y"])]
        elif str(def["kind"]) == "defense":
            text = "%s (%d,%d): damaged, %d health left" % [str(def["name"]), int(b["x"]), int(b["y"]), int(b["health"])]
        else:
            text = "%s (%d,%d): deposit exhausted" % [str(def["name"]), int(b["x"]), int(b["y"])]
        var row := HBoxContainer.new()
        row.add_child(Style.icon_rect(ArtLibrary.building_icon(str(b["type"]), 24), 24))
        var warn_l: Label = _label(text, 13, Style.WARN_TEXT)
        warn_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        warn_l.custom_minimum_size = Vector2(320, 0)
        warn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(warn_l)
        var bx: int = int(b["x"])
        var by: int = int(b["y"])
        var show := Button.new()
        show.text = "Show"
        show.add_theme_font_size_override("font_size", 12)
        show.pressed.connect(func() -> void: locate.emit(bx, by))
        row.add_child(show)
        box.add_child(row)
    if attention_count > MAX_ATTENTION_ROWS:
        box.add_child(_label("... and %d more. The Problems button on the map rings them all." % (attention_count - MAX_ATTENTION_ROWS), 12, Style.WARN_TEXT))
    if not any:
        box.add_child(_label("Everything is running." if not state.buildings.is_empty() else "No buildings yet.", 13, Style.INK_SOFT))

    # ----- storage -----
    box.add_child(HSeparator.new())
    box.add_child(_heading("Storage"))
    var stored: int = state.stored_units()
    var cap: int = state.capacity()
    var bar := ProgressBar.new()
    bar.show_percentage = false
    bar.max_value = float(cap)
    bar.value = float(stored)
    bar.custom_minimum_size = Vector2(0, 10)
    var ratio: float = float(stored) / float(maxi(1, cap))
    var fill: Color = Style.BAD if ratio >= 1.0 else (Style.WARN if ratio >= 0.9 else Style.GOOD)
    bar.add_theme_stylebox_override("fill", Style.box(fill, fill, 0, 2, 0))
    box.add_child(bar)
    var warehouses: int = state.count_owned("warehouse")
    var storage_note: Label = _label("%d of %d units. %d warehouse%s (+%d each). Full storage stops mines and blocks buying." % [stored, cap, warehouses, "" if warehouses == 1 else "s", int(state.data["buildings"]["warehouse"]["capacity"])], 12, Style.INK_SOFT)
    storage_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    box.add_child(storage_note)

    # ----- flows -----
    box.add_child(HSeparator.new())
    box.add_child(_heading("Stock changes, last day"))
    var flows: Dictionary = state.last_flows
    var expl: Label = _label("Made: by your mines and factories. Used: by factories, searchlights, guns, your people, building and repairs, spoilage and losses. Before trade = made - used: what your works alone add or take. Traded: bought and sold at the market (by hand and automation) and delivered on contracts. After trade = before trade + traded: exactly how the stock moved. Hover a number for the detail.", 11, Style.INK_SOFT)
    expl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    box.add_child(expl)
    var head := HBoxContainer.new()
    head.add_theme_constant_override("separation", 4)
    head.add_child(Style.icon_rect(null, 0))
    for h in [["Resource", 92, HORIZONTAL_ALIGNMENT_LEFT], ["Stock", 46, HORIZONTAL_ALIGNMENT_RIGHT], ["Made", 40, HORIZONTAL_ALIGNMENT_RIGHT], ["Used", 40, HORIZONTAL_ALIGNMENT_RIGHT], ["Before\ntrade", 46, HORIZONTAL_ALIGNMENT_RIGHT], ["Traded", 46, HORIZONTAL_ALIGNMENT_RIGHT], ["After\ntrade", 46, HORIZONTAL_ALIGNMENT_RIGHT], ["Lasts", 50, HORIZONTAL_ALIGNMENT_RIGHT]]:
        head.add_child(_label(str(h[0]), 11, Style.INK_SOFT, int(h[1]), int(h[2])))
    box.add_child(head)
    var shown: int = 0
    var value_before: float = 0.0
    var value_after: float = 0.0
    for id in res:
        var f: Dictionary = flows.get(id, {})
        var s: int = state.stock(id)
        if f.is_empty() and s == 0:
            continue
        shown += 1
        var m: int = 0
        var u: int = 0
        var t: int = 0
        var used_parts: Array = []
        var trade_parts: Array = []
        for cause in f:
            var q: int = int(f[cause])
            if cause == "made":
                m += q
            elif TRADE_CAUSES.has(cause):
                t += q
                trade_parts.append("%s %+d" % [str(CAUSE_NAMES.get(cause, cause)), q])
            else:
                u -= q
                used_parts.append("%s %d" % [str(CAUSE_NAMES.get(cause, cause)), -q])
        var change: int = m - u + t
        var price: float = state.market.spot_price(id)   # cents a unit, today
        value_before += float(m - u) * price
        value_after += float(change) * price
        var lasts: String = ""
        var lasts_color: Color = Style.INK_SOFT
        var burn: int = m - u
        if burn < 0:
            if s <= 0:
                lasts = "out"
                lasts_color = Style.BAD_TEXT
            else:
                var days: float = float(s) / float(-burn)
                lasts = "%.0f days" % days
                lasts_color = Style.BAD_TEXT if days < 3.0 else (Style.WARN_TEXT if days < 7.0 else Style.INK_SOFT)
        var r := HBoxContainer.new()
        r.add_theme_constant_override("separation", 4)
        r.add_child(Style.icon_rect(ArtLibrary.resource_icon(id, 18), 18, Color.html(str(res[id]["color"]))))
        r.add_child(_label(str(res[id]["name"]), 13, Style.INK, 74))
        r.add_child(_label(str(s), 13, Style.INK, 46, HORIZONTAL_ALIGNMENT_RIGHT))
        r.add_child(_label(str(m), 13, Style.INK_SOFT, 40, HORIZONTAL_ALIGNMENT_RIGHT))
        var ul: Label = _label(str(u), 13, Style.INK_SOFT, 40, HORIZONTAL_ALIGNMENT_RIGHT)
        ul.mouse_filter = Control.MOUSE_FILTER_PASS
        ul.tooltip_text = "Used: " + (", ".join(used_parts) if not used_parts.is_empty() else "nothing")
        r.add_child(ul)
        var before: int = m - u
        r.add_child(_label("%+d" % before if before != 0 else "0", 13, Style.GOOD_TEXT if before > 0 else (Style.BAD_TEXT if before < 0 else Style.INK_SOFT), 46, HORIZONTAL_ALIGNMENT_RIGHT))
        var tl: Label = _label("%+d" % t if t != 0 else "0", 13, Style.INK_SOFT, 46, HORIZONTAL_ALIGNMENT_RIGHT)
        tl.mouse_filter = Control.MOUSE_FILTER_PASS
        tl.tooltip_text = "Traded: " + (", ".join(trade_parts) if not trade_parts.is_empty() else "nothing")
        r.add_child(tl)
        r.add_child(_label("%+d" % change if change != 0 else "0", 13, Style.GOOD_TEXT if change > 0 else (Style.BAD_TEXT if change < 0 else Style.INK_SOFT), 46, HORIZONTAL_ALIGNMENT_RIGHT))
        var ll: Label = _label(lasts, 12, lasts_color, 50, HORIZONTAL_ALIGNMENT_RIGHT)
        ll.mouse_filter = Control.MOUSE_FILTER_PASS
        ll.tooltip_text = "How long the stock lasts if made - used stays the same and nothing is bought."
        r.add_child(ll)
        box.add_child(r)
    if shown == 0:
        box.add_child(_label("Nothing produced or stored yet.", 13, Style.INK_SOFT))
    else:
        var tot := HBoxContainer.new()
        tot.add_theme_constant_override("separation", 4)
        var tl2: Label = _label("Total value of the day's stock change, at today's prices:", 12, Style.INK, 0)
        tl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        tl2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        tot.add_child(tl2)
        var vb: Label = _label("before trade %s" % _signed_money(value_before), 12, Style.GOOD_TEXT if value_before >= 0.0 else Style.BAD_TEXT)
        vb.tooltip_text = "What your works added to (or took from) your stock, valued at today's market prices."
        vb.mouse_filter = Control.MOUSE_FILTER_PASS
        tot.add_child(vb)
        var va: Label = _label("after trade %s" % _signed_money(value_after), 12, Style.GOOD_TEXT if value_after >= 0.0 else Style.BAD_TEXT)
        va.tooltip_text = "The same after the day's buying, selling and contracts: the money side of those shows in your cash instead."
        va.mouse_filter = Control.MOUSE_FILTER_PASS
        tot.add_child(va)
        box.add_child(tot)
    if state.last_flow_end.is_empty():
        box.add_child(_label("The changes appear after the first day.", 12, Style.INK_SOFT))
    else:
        box.add_child(_label("Counted from the end of the day before (your own trades in between included) to the end of day %d. Trades you make now count for the next day." % (state.day - 1), 11, Style.INK_SOFT))

    # ----- workers and people -----
    box.add_child(HSeparator.new())
    box.add_child(_heading("Workers and your people"))
    var pt: Dictionary = People.totals(state)
    var prow: Array = [
        ["Places to fill (buildings at work)", str(pt["needed"]), Style.INK],
        ["  filled by your people", str(pt["yours"]), Style.INK],
        ["  filled by hired workers (paid a wage)", str(pt["hired"]), Style.INK],
        ["  empty: those buildings run in proportion", str(pt["empty"]), Style.WARN_TEXT if int(pt["empty"]) > 0 else Style.INK_SOFT],
        ["Your people (in shelters, room for %d)" % int(pt["housing"]), str(pt["people"]), Style.INK],
        ["  at work, each wearing out %s of a tool a day" % str(People.tools_per_worker(state)), str(pt["yours"]), Style.INK],
        ["  idle: no tools", str(pt["no_tools"]), Style.WARN_TEXT if int(pt["no_tools"]) > 0 else Style.INK_SOFT],
        ["  idle: no place to fill", str(pt["no_job"]), Style.INK_SOFT],
    ]
    for pr in prow:
        var hr := HBoxContainer.new()
        hr.add_child(_label(str(pr[0]), 13, pr[2], 300))
        hr.add_child(_label(str(pr[1]), 13, pr[2], 50, HORIZONTAL_ALIGNMENT_RIGHT))
        box.add_child(hr)
    var tnote: Label = _label("Tools: %d in stock, %d used tomorrow by your people at work. Hired workers bring their own." % [state.stock("tools"), int(pt["tools_today"])], 12, Style.INK_SOFT)
    tnote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    box.add_child(tnote)

    # ----- buildings -----
    box.add_child(HSeparator.new())
    box.add_child(_heading("Buildings (%d)" % state.buildings.size()))
    # One row per kind of building (a large base has hundreds, walls and track included): how many, how they stand,
    # and a Show button that goes through them, the ones in trouble first.
    var groups: Dictionary = {}    # type -> {status text -> [buildings]}
    var order: Array = []
    for b in state.buildings:
        var tp: String = str(b["type"])
        if not groups.has(tp):
            groups[tp] = {}
            order.append(tp)
        var st: String = status_text(defs[tp], b)
        if not groups[tp].has(st):
            groups[tp][st] = []
        groups[tp][st].append(b)
    for tp in order:
        var def2: Dictionary = defs[tp]
        var parts: Array = []
        var worst: int = 0
        var listed: Array = []
        var keys: Array = groups[tp].keys()
        keys.sort_custom(func(a, b2) -> bool: return STATUS_RANK.get(a, 0) > STATUS_RANK.get(b2, 0))
        for st2 in keys:
            var n2: int = groups[tp][st2].size()
            parts.append(("%d %s" % [n2, st2]) if groups[tp].size() > 1 or n2 > 1 else str(st2))
            worst = maxi(worst, int(STATUS_RANK.get(st2, 0)))
            listed.append_array(groups[tp][st2])
        var count: int = listed.size()
        var color: Color = Style.BAD_TEXT if worst >= 3 else (Style.WARN_TEXT if worst >= 2 else (Style.SELECT if worst == 1 else Style.INK_SOFT))
        var row2 := HBoxContainer.new()
        row2.add_theme_constant_override("separation", 6)
        row2.add_child(Style.icon_rect(ArtLibrary.building_icon(tp, 24), 24))
        row2.add_child(_label(str(def2["name"]) + (" x%d" % count if count > 1 else ""), 13, Style.INK, 130))
        var sl: Label = _label(", ".join(parts), 12, color, 0)
        sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        row2.add_child(sl)
        var go := Button.new()
        go.text = "Show" if count == 1 else "Show next"
        go.tooltip_text = "Centre the map on it" if count == 1 else "Centre the map on the next one (those in trouble first)"
        go.add_theme_font_size_override("font_size", 12)
        var cursor: Array = [0]
        go.pressed.connect(func() -> void:
            var target: Dictionary = listed[cursor[0] % listed.size()]
            cursor[0] += 1
            locate.emit(int(target["x"]), int(target["y"])))
        row2.add_child(go)
        box.add_child(row2)
    if state.buildings.is_empty():
        box.add_child(_label("Pick a building at the bottom left, then click the map.", 13, Style.INK_SOFT))
