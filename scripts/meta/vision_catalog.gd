extends Object
class_name VisionCatalog
## Night / underground vision multipliers for LitCanvasModulate ambient.
## Flare (active light) restores vision while lit.


## Full day cycle length in real seconds (~8 min).
const DAY_CYCLE_SECONDS := 480.0
## Night band on day_phase [0,1) — wraps across midnight.
const NIGHT_START := 0.72
const NIGHT_END := 0.22
## Ambient energy multipliers (stacked, then clamped).
const MULT_NIGHT := 0.40
const MULT_UNDERGROUND := 0.30
const MULT_FLARE_FLOOR := 0.78
const MULT_MIN := 0.17
const MULT_MAX := 1.05


static func is_night(day_phase: float) -> bool:
	var p := _wrap01(day_phase)
	if NIGHT_START <= NIGHT_END:
		return p >= NIGHT_START and p < NIGHT_END
	## Wraps: e.g. 0.72 → 1.0 and 0.0 → 0.22
	return p >= NIGHT_START or p < NIGHT_END


static func night_factor(day_phase: float) -> float:
	## 0 = full day, 1 = deep night (smooth edges).
	if not is_night(day_phase):
		return 0.0
	var p := _wrap01(day_phase)
	var mid: float
	var half: float
	if NIGHT_START > NIGHT_END:
		## Night length across wrap.
		var len_n := (1.0 - NIGHT_START) + NIGHT_END
		half = len_n * 0.5
		if p >= NIGHT_START:
			mid = NIGHT_START + half
			if mid >= 1.0:
				mid -= 1.0
		else:
			mid = NIGHT_END - half
			if mid < 0.0:
				mid += 1.0
	else:
		half = (NIGHT_END - NIGHT_START) * 0.5
		mid = NIGHT_START + half
	var dist := _phase_dist(p, mid)
	return clampf(1.0 - dist / maxf(half, 0.01), 0.0, 1.0)


static func is_underground(player_y: float, surface_y_tiles: int, tile_size: int = 16) -> bool:
	var cell_y := int(floor(player_y / float(tile_size)))
	return cell_y > surface_y_tiles + 1


## 0 at the surface → 1 once UNDERGROUND_RAMP_TILES below it (starts after UNDERGROUND_GRACE_TILES).
const UNDERGROUND_GRACE_TILES := 3
const UNDERGROUND_RAMP_TILES := 18


static func underground_depth_factor(player_y: float, surface_y_tiles: int, tile_size: int = 16) -> float:
	var cell_y := int(floor(player_y / float(tile_size)))
	var d := float(cell_y - surface_y_tiles - UNDERGROUND_GRACE_TILES)
	return clampf(d / float(UNDERGROUND_RAMP_TILES), 0.0, 1.0)


static func has_active_light(state: GameStateStore) -> bool:
	if state == null:
		return false
	if state.flare_left > 0.0:
		return true
	if state.item_count(ItemCatalog.HEADLAMP) > 0:
		return true
	## Lamp skills: dim idle light still counts as a light source.
	return state.skill_flare_bonus > 0.0


static func ambient_multiplier(
	state: GameStateStore,
	player_y: float,
	surface_y_tiles: int
) -> float:
	if state == null:
		return 1.0
	var m := 1.0
	var nf := night_factor(state.day_phase)
	if nf > 0.0:
		m *= lerpf(1.0, MULT_NIGHT, nf)
	var under := is_underground(player_y, surface_y_tiles)
	var lit := has_active_light(state)
	## Darkness ramps in with depth instead of snapping on one tile below the surface.
	var depth_t := underground_depth_factor(player_y, surface_y_tiles)
	if not lit:
		m *= lerpf(1.0, MULT_UNDERGROUND, depth_t)
	else:
		## Flare / lamp: underground still a bit dim but readable.
		m *= lerpf(1.0, lerpf(MULT_UNDERGROUND, 0.92, 0.85), depth_t)
	if lit:
		m = maxf(m, MULT_FLARE_FLOOR)
	if state.active_threats.has(LayerThreatCatalog.DARK):
		m *= LayerThreatCatalog.DARK_VISION_MULT
	## Surface night + flare: restore most vision.
	if not under and lit and nf > 0.0:
		m = maxf(m, lerpf(MULT_FLARE_FLOOR, 0.95, 0.5))
	return clampf(m, MULT_MIN, MULT_MAX)


static func is_low_vision(state: GameStateStore, player_y: float, surface_y_tiles: int) -> bool:
	if state == null:
		return false
	if has_active_light(state):
		return false
	if is_night(state.day_phase):
		return true
	return is_underground(player_y, surface_y_tiles)


static func _wrap01(v: float) -> float:
	var p := fposmod(v, 1.0)
	if p < 0.0:
		p += 1.0
	return p


static func _phase_dist(a: float, b: float) -> float:
	var d := absf(_wrap01(a) - _wrap01(b))
	return minf(d, 1.0 - d)
