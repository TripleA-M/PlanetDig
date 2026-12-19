extends Node
## Sfx autoload: pooled one-shot players for SfxCatalog ids, plus global UI sounds
## (focus move → ui_move, button press → ui_confirm) so every menu gets feedback for free.
## Also owns the weather bed (set_ambient): variants crossfade into one another, never twice in a row.
## Gameplay wiring lives in SfxDirector (scripts/systems/sfx_director.gd).

const POOL_SIZE := 12
const SETTINGS_PATH := "user://settings.cfg"
const AMBIENT_FADE_SEC := 3.0
const SILENT_DB := -60.0

var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _cache: Dictionary = {}
var _last_play_ms: Dictionary = {}
var sfx_volume: float = 1.0
var _last_variant: Dictionary = {}
## Two players so one weather bed can fade out while the next fades in.
var _beds: Array[AudioStreamPlayer] = []
var _bed: int = 0
var _ambient_id: String = ""
var _bed_gain: Array[float] = [0.0, 0.0]
var _bed_db: Array[float] = [SILENT_DB, SILENT_DB]
## Surface biome bed (pack loops): two players crossfade between biomes; fades out underground.
var _biome_players: Array[AudioStreamPlayer] = []
var _biome_id: String = ""
var _biome_cur: int = 0
var _biome_gain: Array[float] = [0.0, 0.0]
var _biome_db: Array[float] = [SILENT_DB, SILENT_DB]
var _biome_on: bool = true
## Seconds until the current bed variant hands over to the next one.
var _bed_left: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		_players.append(p)
	for i in 2:
		var bed := AudioStreamPlayer.new()
		bed.bus = &"Master"
		bed.volume_db = SILENT_DB
		add_child(bed)
		_beds.append(bed)
	for i in 2:
		var bp := AudioStreamPlayer.new()
		bp.bus = &"Master"
		bp.volume_db = SILENT_DB
		add_child(bp)
		_biome_players.append(bp)
	_load_volume()
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	get_tree().node_added.connect(_on_node_added)


## Play a sound id. pitch_var = random ± spread; min_gap_ms throttles rapid repeats of one id.
## pitch_base > 1 raises the note (dig combo chains).
func play(id: String, pitch_var: float = 0.06, vol_offset_db: float = 0.0, min_gap_ms: int = 25, pitch_base: float = 1.0) -> void:
	if sfx_volume <= 0.001 or not SfxCatalog.SOUNDS.has(id):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_play_ms.get(id, -100000)) < min_gap_ms:
		return
	_last_play_ms[id] = now
	var stream := _pick(id)
	if stream == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = stream
	p.pitch_scale = pitch_base + randf_range(-pitch_var, pitch_var)
	p.volume_db = float(SfxCatalog.SOUNDS[id]) + vol_offset_db + linear_to_db(sfx_volume)
	p.play()


## Crossfade to a weather bed ("" = fade to silence).
func set_ambient(id: String) -> void:
	if id == _ambient_id:
		return
	_ambient_id = id
	if SfxCatalog.SOUNDS.has(id):
		_start_bed()


## Crossfade to a surface biome bed ("" = silence). Needs the pack loop; silent without it.
func set_biome_ambient(id: String) -> void:
	if id == _biome_id:
		return
	_biome_id = id
	var list := _streams(id) if SfxCatalog.SOUNDS.has(id) else []
	if list.is_empty():
		return
	var stream: AudioStream = list[0]
	if "loop" in stream:
		stream.set("loop", true)
	_biome_cur = 1 - _biome_cur
	_biome_gain[_biome_cur] = 0.0
	_biome_db[_biome_cur] = float(SfxCatalog.SOUNDS[id])
	var p := _biome_players[_biome_cur]
	p.stream = stream
	p.volume_db = SILENT_DB
	p.play()


## The bed plays on the surface only.
func set_biome_audible(on: bool) -> void:
	_biome_on = on


func _update_biome(delta: float) -> void:
	var live := SfxCatalog.SOUNDS.has(_biome_id) and _biome_on
	for i in _biome_players.size():
		var p := _biome_players[i]
		var target := 1.0 if live and i == _biome_cur else 0.0
		_biome_gain[i] = move_toward(_biome_gain[i], target, delta / AMBIENT_FADE_SEC)
		if not p.playing:
			continue
		if _biome_gain[i] <= 0.0 and target <= 0.0:
			p.stop()
			continue
		var amp := sqrt(_biome_gain[i]) * sfx_volume
		p.volume_db = maxf(_biome_db[i] + linear_to_db(maxf(amp, 0.001)), SILENT_DB)


## Start another variant of the current bed on the idle player.
func _start_bed() -> void:
	var stream := _pick(_ambient_id)
	if stream == null:
		return
	_bed = 1 - _bed
	_bed_gain[_bed] = 0.0
	_bed_db[_bed] = float(SfxCatalog.SOUNDS[_ambient_id])
	_bed_left = stream.get_length() - AMBIENT_FADE_SEC
	var p := _beds[_bed]
	p.stream = stream
	p.volume_db = SILENT_DB
	p.play()


func _process(delta: float) -> void:
	_update_biome(delta)
	var live := SfxCatalog.SOUNDS.has(_ambient_id)
	if live:
		_bed_left -= delta
		if _bed_left <= 0.0:
			_start_bed()
	for i in _beds.size():
		var p := _beds[i]
		var target := 1.0 if live and i == _bed else 0.0
		_bed_gain[i] = move_toward(_bed_gain[i], target, delta / AMBIENT_FADE_SEC)
		if not p.playing:
			continue
		if _bed_gain[i] <= 0.0 and target <= 0.0:
			p.stop()
			continue
		## Equal power, so a handover between variants keeps one loudness.
		var amp := sqrt(_bed_gain[i]) * sfx_volume
		p.volume_db = maxf(_bed_db[i] + linear_to_db(maxf(amp, 0.001)), SILENT_DB)


func set_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.save(SETTINGS_PATH)


func _load_volume() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		sfx_volume = float(cfg.get_value("audio", "sfx", 1.0))


func _streams(id: String) -> Array:
	if not _cache.has(id):
		var found: Array = []
		for path in SfxCatalog.paths_for(id):
			if ResourceLoader.exists(path):
				found.append(load(path))
		_cache[id] = found
	return _cache[id]


## Random variant, never the same file twice in a row.
func _pick(id: String) -> AudioStream:
	var list := _streams(id)
	if list.is_empty():
		return null
	var i := randi() % list.size()
	if list.size() > 1 and i == int(_last_variant.get(id, -1)):
		i = (i + 1) % list.size()
	_last_variant[id] = i
	return list[i]


func _on_focus_changed(_c: Control) -> void:
	play("ui_move", 0.03, 0.0, 40)


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta(&"sfx_wired"):
		n.set_meta(&"sfx_wired", true)
		(n as BaseButton).pressed.connect(_on_button_pressed.bind(n))


func _on_button_pressed(button: Node) -> void:
	var label: String = str(button.get("text")).to_lower()
	var back := label.begins_with("back") or label.begins_with("cancel") or label.begins_with("close")
	play("ui_back" if back else "ui_confirm", 0.02)
