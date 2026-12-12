extends RefCounted
## Two-level tooltips: a short one by default, the full one after Tab (Tab again goes back). Any control can have both:
## Tips.set_tip(control, short_text, full_text). Tab is caught by the main screen, which calls Tips.toggle(tree).

const GROUP := "two_level_tip"
const MORE := "Tab: more details"
const LESS := "Tab: fewer details"

static var detailed: bool = false


## Gives `c` a short and a full tooltip, and shows the one that matches the current mode.
static func set_tip(c: Control, short_text: String, full_text: String) -> void:
    c.set_meta("tip_short", short_text)
    c.set_meta("tip_full", full_text)
    if not c.is_in_group(GROUP):
        c.add_to_group(GROUP)
    _apply(c)


static func _apply(c: Control) -> void:
    var full: String = str(c.get_meta("tip_full", ""))
    var short: String = str(c.get_meta("tip_short", ""))
    if full == short or full == "":
        c.tooltip_text = short
    elif detailed:
        c.tooltip_text = full + "\n" + LESS
    else:
        c.tooltip_text = short + "\n" + MORE


## Switches between short and full tooltips everywhere. A tooltip on screen is shown again with the new text.
static func toggle(tree: SceneTree) -> void:
    detailed = not detailed
    for c in tree.get_nodes_in_group(GROUP):
        _apply(c)
    # The tooltip on screen only updates when the mouse moves: a motion on the spot makes it reappear with the new text.
    var vp: Viewport = tree.root
    var motion := InputEventMouseMotion.new()
    motion.position = vp.get_mouse_position()
    motion.global_position = motion.position
    Input.parse_input_event(motion)
