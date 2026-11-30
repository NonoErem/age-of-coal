extends Node
## Plays the sound of the land. It follows sim/soundscape.gd: the loops fade slowly toward the volumes it gives,
## and the day's guns and losses are spread over the next few seconds. No music.
## Buses: Master > Ambience (loops), Effects (guns, crashes, landings), Interface (build, trade, telegrams).
## Sounds are made by tools/make_sounds.py into res://audio.

const Soundscape = preload("res://sim/soundscape.gd")
const DisplaySettings = preload("res://game/settings.gd")

const BUSES := {"ambience": "Ambience", "effects": "Effects", "interface": "Interface"}
const FADE_PER_SECOND := 0.35       # how fast a loop moves toward its volume (a full fade takes about 3 s)
const MIX_EVERY := 0.5              # seconds between two looks at the map
const SHOT_PLAYERS := 8
const UI_PLAYERS := 3
const DAY_CAPS := {"mg_burst": 6, "battery": 4, "crash": 3, "screech": 2}
const SHOT_GAIN := {"mg_burst": 0.55, "battery": 0.7, "crash": 0.8, "screech": 0.5}
const UI_GAIN := {"build": 0.8, "demolish": 0.8, "upgrade": 0.8, "coin": 0.7, "telegraph": 0.8, "error": 0.6, "click": 0.5}
const SILENT_DB := -60.0

var state
var map_view
var settings
var streams: Dictionary = {}        # name -> AudioStream
var loops: Dictionary = {}          # name -> AudioStreamPlayer
var level: Dictionary = {}          # name -> current volume 0..1
var target: Dictionary = {}         # name -> volume to reach
var duck: float = 1.0               # less ambience while a menu or telegram is open
var queue: Array = []               # [seconds left, name] for the day's one-shots
var _shot_pool: Array = []
var _ui_pool: Array = []
var _since_mix: float = 999.0
var _last_view: Rect2i = Rect2i(-1, -1, 0, 0)
var _dirty: bool = true
var _focused: bool = true
var _rng := RandomNumberGenerator.new()


func setup(p_state, p_map_view, p_settings) -> void:
    state = p_state
    map_view = p_map_view
    settings = p_settings
    _rng.seed = 1925
    _make_buses()
    apply_volumes()
    for n in Soundscape.LOOPS:
        var st: AudioStream = _stream(n)
        var p := AudioStreamPlayer.new()
        p.bus = BUSES["ambience"]
        p.volume_db = SILENT_DB
        if st != null:
            if "loop" in st:
                st.loop = true
            p.stream = st
        add_child(p)
        loops[n] = p
        level[n] = 0.0
        target[n] = 0.0
    for i in SHOT_PLAYERS:
        _shot_pool.append(_player(BUSES["effects"]))
    for i in UI_PLAYERS:
        _ui_pool.append(_player(BUSES["interface"]))


func set_state(p_state) -> void:
    state = p_state
    queue.clear()
    _dirty = true


func _player(bus: String) -> AudioStreamPlayer:
    var p := AudioStreamPlayer.new()
    p.bus = bus
    add_child(p)
    return p


func _stream(n: String) -> AudioStream:
    if streams.has(n):
        return streams[n]
    var path: String = "res://audio/%s.ogg" % n
    var st: AudioStream = load(path) if ResourceLoader.exists(path) else null
    streams[n] = st
    return st


## The three buses under Master, made once.
func _make_buses() -> void:
    for key in BUSES:
        var name_text: String = BUSES[key]
        if AudioServer.get_bus_index(name_text) == -1:
            AudioServer.add_bus()
            var i: int = AudioServer.bus_count - 1
            AudioServer.set_bus_name(i, name_text)
            AudioServer.set_bus_send(i, "Master")


static func to_db(v: float) -> float:
    return SILENT_DB if v <= 0.001 else maxf(SILENT_DB, linear_to_db(v))


## Sets the bus volumes from the settings (and silence when the window is in the background, if wanted).
func apply_volumes() -> void:
    var vol: Dictionary = settings.volumes if settings != null else DisplaySettings.SOUND_DEFAULTS
    var master: float = float(vol.get("master", 1.0))
    if not _focused and settings != null and settings.mute_unfocused:
        master = 0.0
    AudioServer.set_bus_volume_db(0, to_db(master))
    AudioServer.set_bus_mute(0, master <= 0.001)
    for key in BUSES:
        var i: int = AudioServer.get_bus_index(BUSES[key])
        if i >= 0:
            var v: float = float(vol.get(key, 1.0))
            AudioServer.set_bus_volume_db(i, to_db(v))
            AudioServer.set_bus_mute(i, v <= 0.001)


func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        _focused = false
        apply_volumes()
    elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
        _focused = true
        apply_volumes()


## Something changed on the map (a day passed, a building went up): look again soon.
func mark_dirty() -> void:
    _dirty = true


## A day has passed: queue its guns, losses and landings over the next seconds (a new day replaces the old queue,
## so pressing Next day quickly never piles sounds up). spread is how many real seconds a day lasts now.
func on_day(spread: float) -> void:
    _dirty = true
    queue.clear()
    var sounds: Dictionary = Soundscape.day_sounds(state)
    var window: float = clampf(spread * 0.9, 0.5, 8.0)
    for n in sounds:
        var times: int = mini(int(sounds[n]), int(DAY_CAPS.get(n, 2)))
        for k in times:
            queue.append([_rng.randf_range(0.05, window), n])


## A sound of the interface: build, demolish, upgrade, coin, telegraph, error, click.
func ui(n: String) -> void:
    _play(_ui_pool, n, float(UI_GAIN.get(n, 0.7)), 0.03)


func _play(pool: Array, n: String, gain: float, pitch_spread: float) -> void:
    var st: AudioStream = _stream(n)
    if st == null or pool.is_empty() or not is_inside_tree():
        return
    var p: AudioStreamPlayer = null
    for q in pool:
        if not q.playing:
            p = q
            break
    if p == null:
        p = pool[0]   # all busy: the oldest one gives way
        pool.push_back(pool.pop_front())
    p.stream = st
    p.volume_db = to_db(gain)
    p.pitch_scale = 1.0 + _rng.randf_range(-pitch_spread, pitch_spread)
    p.play()


func _process(delta: float) -> void:
    if state == null:
        return
    _since_mix += delta
    if _since_mix >= MIX_EVERY:
        var view: Rect2i = map_view.visible_range() if map_view != null and map_view.is_inside_tree() else Rect2i()
        if _dirty or view != _last_view:
            target = Soundscape.mix(state, view)
            _last_view = view
            _dirty = false
        _since_mix = 0.0
    for n in loops:
        var want: float = float(target.get(n, 0.0)) * duck
        var now: float = float(level[n])
        if not is_equal_approx(now, want):
            now = move_toward(now, want, FADE_PER_SECOND * delta)
            level[n] = now
        var p: AudioStreamPlayer = loops[n]
        if p.stream == null:
            continue
        if not is_inside_tree():
            continue
        if now > 0.002 and not p.playing:
            # Start somewhere in the loop, so loops never line up the same way twice.
            p.play(_rng.randf_range(0.0, maxf(0.0, p.stream.get_length() - 0.1)))
        elif now <= 0.002 and p.playing:
            p.stop()
        p.volume_db = to_db(now)
    for i in range(queue.size() - 1, -1, -1):
        queue[i][0] -= delta
        if queue[i][0] <= 0.0:
            var n: String = queue[i][1]
            _play(_shot_pool, n, float(SHOT_GAIN.get(n, 0.6)), 0.06)
            queue.remove_at(i)
