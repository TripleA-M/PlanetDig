@tool
extends Node2D
## Owns dig TileMapLayer + chunk-streamed seamless planet world.
## In the editor, bakes a local dig preview so the 2D viewport stays editable.

@export var generate_on_ready: bool = true
@export var player_path: NodePath = NodePath("../Player")
@export var camera_path: NodePath = NodePath("../Camera2D")
@export var stream_margin_chunks: int = 2

@export_group("Editor preview")
@export var editor_preview_half_width: int = 40
@export var editor_preview_depth: int = 56
@export var editor_preview_seed: int = 1
## Click in the inspector (World node) to refill Ground for the 2D editor.
@export_tool_button("Bake editor dig preview") var _bake_editor_preview_btn = bake_editor_preview

@onready var ground: TileMapLayer = $Ground

var grid: WorldGrid = WorldGrid.new()
var last_gen_info: Dictionary = {}
var _force_restream: bool = true
var _last_cam_cell: Vector2i = Vector2i(999999, 999999)


func _ready() -> void:
	if ground == null:
		ground = get_node_or_null("Ground") as TileMapLayer
	if ground != null:
		ground.scale = Vector2.ONE * WorldTiles.ART_SCALE
	if Engine.is_editor_hint():
		## Auto-fill so opening main.tscn is never a blank void.
		if ground != null and ground.get_used_cells().is_empty():
			bake_editor_preview()
		_brighten_editor_lit()
		return
	add_to_group("tile_world")
	var state := GameStateStore.get_state()
	## Prefer slot dig deltas, then generation cache, then full CaveGenerator.
	if state != null and state.can_resume_world_without_regen():
		resume_world()
	elif state != null and _world_cache_ready(state):
		regenerate(state.world_seed if state.world_seed != 0 else state.last_world_seed)
	elif generate_on_ready:
		regenerate()
	elif state != null and (state.world_seed != 0 or state.last_world_seed != 0):
		## Old saves without world_changes still need one regen; then they persist.
		regenerate(state.world_seed if state.world_seed != 0 else state.last_world_seed)
	else:
		regenerate()
	_attach_terrain_decor()


## Procedural caps / rims / tunnel shade drawn over Ground (same transform + Lit material).
func _attach_terrain_decor() -> void:
	if ground == null or ground.has_node("TerrainDecor"):
		return
	var decor := TerrainDecor.new()
	decor.name = "TerrainDecor"
	ground.add_child(decor)
	decor.setup(ground, grid)
	var lights := CaveLights.new()
	add_child(lights)
	lights.setup(grid, ground)


func _world_cache_ready(state: GameStateStore) -> bool:
	if state.world_seed == 0 and state.last_world_seed == 0:
		return false
	if state.world_seed == 0:
		state.world_seed = state.last_world_seed
	state.apply_world_size_from_tier()
	var w: int = state.world_width_tiles
	var h: int = state.world_height_tiles
	var cs: int = ChunkWorld.CHUNK_SIZE
	w = maxi(cs, (w / cs) * cs)
	h = maxi(cs, (h / cs) * cs)
	return WorldCache.is_valid_for(state, w, h)


func _brighten_editor_lit() -> void:
	## Lit ambient is cave-dark at runtime; lift it only while editing.
	var lit := get_node_or_null("../LitCanvasModulate")
	if lit == null:
		return
	lit.set("ambient_energy", 1.15)
	lit.set("color", Color(0.45, 0.48, 0.55, 1.0))


var _last_player_chunk := Vector2i(-99999, -99999)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_stream_visible()
	_stream_under_player()


## Keep collision built around the body even if the camera lags (fast falls).
func _stream_under_player() -> void:
	var player := get_node_or_null(player_path) as CharacterBody2D
	if player == null or grid == null or grid.width <= 0:
		return
	var tile: float = float(GameStateStore.TILE_SIZE)
	var ch := Vector2i(int(floor(player.global_position.x / tile / 16.0)), int(floor(player.global_position.y / tile / 16.0)))
	if ch == _last_player_chunk:
		return
	_last_player_chunk = ch
	_stream_around_world_pos(player.global_position, 24)


func get_ground() -> TileMapLayer:
	return ground


func get_grid() -> WorldGrid:
	return grid


func get_chunks() -> ChunkWorld:
	return grid.chunks


## Paint a local dig column into Ground for the 2D editor (saved with the scene).
func bake_editor_preview() -> void:
	var layer := ground
	if layer == null:
		layer = get_node_or_null("Ground") as TileMapLayer
	if layer == null:
		push_warning("TileWorld.bake_editor_preview: Ground missing")
		return
	if layer.tile_set == null:
		layer.tile_set = load("res://resources/tiles/dig_tileset.tres")
	layer.scale = Vector2.ONE * WorldTiles.ART_SCALE

	var circ: int = GameStateStore.WORLD_WIDTH_TILES
	var height: int = GameStateStore.WORLD_HEIGHT_TILES
	var surface_y: int = GameStateStore.SURFACE_Y_TILES
	var map_seed: int = editor_preview_seed
	var state := GameStateStore.get_state()
	if state != null and state.world_seed != 0:
		map_seed = state.world_seed
		circ = maxi(ChunkGenerator.CHUNK_SIZE, state.world_width_tiles)
		height = maxi(ChunkGenerator.CHUNK_SIZE, state.world_height_tiles)
		surface_y = state.surface_y_tiles

	## Sample mid-world terrain (interesting dig column) but paint near the scene
	## origin so the default 2D editor view isn't staring at empty space at x=4096.
	var world_spawn_x: int = circ / 2
	var spawn_sy: int = ChunkGenerator.surface_at(map_seed, world_spawn_x, surface_y, height)
	var paint_origin_x: int = 32
	var half_w: int = maxi(8, editor_preview_half_width)
	var y0: int = 0
	var y1: int = mini(height - 1, spawn_sy + maxi(16, editor_preview_depth))
	var cs: int = ChunkGenerator.CHUNK_SIZE
	var cache: Dictionary = {}

	layer.clear()
	for y in range(y0, y1 + 1):
		for dx in range(-half_w, half_w + 1):
			var wx: int = posmod(world_spawn_x + dx, circ)
			var paint_x: int = paint_origin_x + dx
			var ch := Vector2i(int(floor(float(wx) / float(cs))), int(floor(float(y) / float(cs))))
			if ch.y < 0:
				continue
			if not cache.has(ch):
				cache[ch] = ChunkGenerator.generate(map_seed, ch, circ, height, surface_y)
			var data: PackedInt32Array = cache[ch]
			var lx: int = wx - ch.x * cs
			var ly: int = y - ch.y * cs
			if lx < 0 or ly < 0 or lx >= cs or ly >= cs:
				continue
			var atlas: int = data[ly * cs + lx]
			if atlas >= 0:
				layer.set_cell(
					Vector2i(paint_x, y),
					WorldTiles.paint_source_id(atlas),
					WorldTiles.paint_coords(atlas, Vector2i(wx, y))
				)

	## Align player / cameras on the preview dig site.
	var tile: float = float(GameStateStore.TILE_SIZE)
	var stand := Vector2((float(paint_origin_x) + 0.5) * tile, float(spawn_sy) * tile - 8.0)
	var player := get_node_or_null(player_path) as Node2D
	if player != null:
		player.global_position = stand
	var cam := get_node_or_null(camera_path) as Node2D
	if cam != null:
		cam.global_position = stand
	var phantom := get_node_or_null("../PhantomCamera2D") as Node2D
	if phantom != null:
		phantom.global_position = stand

	print(
		"Editor dig preview baked: seed=%s cells=%s paint_origin=%s surface_y=%s"
		% [map_seed, layer.get_used_cells().size(), paint_origin_x, spawn_sy]
	)


func ensure_visible(cell: Vector2i) -> void:
	## Accept canonical or virtual; align X to player's current virtual strip.
	var state := GameStateStore.get_state()
	var player := get_node_or_null(player_path) as Node2D
	var ref := Vector2i(cell.x, cell.y)
	if player != null and ground != null and state != null:
		var pref := ground.local_to_map(ground.to_local(player.global_position))
		var canon := state.wrap_cell(cell)
		ref = state.nearest_virtual_cell(pref, canon)
	var margin: int = stream_margin_chunks * ChunkWorld.CHUNK_SIZE
	var x0: int = ref.x - margin
	var y0: int = maxi(0, ref.y - margin)
	var x1: int = ref.x + margin
	var y1: int = mini(grid.height - 1, ref.y + margin)
	grid.chunks.ensure_virtual_window(ground, x0, y0, x1, y1)
	_force_restream = true


func export_changes_to_state() -> void:
	var state := GameStateStore.get_state()
	if state == null or grid == null or grid.chunks == null:
		return
	state.capture_world_changes_from(grid.chunks)


## Load seed + saved dig/cave overrides; stream visible chunks. No CaveGenerator.
func resume_world() -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		push_error("TileWorld.resume_world: GameState missing")
		return {}
	if state.world_seed == 0:
		state.world_seed = state.last_world_seed
	if state.world_seed == 0 or state.world_changes.is_empty():
		return regenerate()

	state.apply_world_size_from_tier()
	if state.world_width_tiles <= 0:
		state.world_width_tiles = GameStateStore.WORLD_WIDTH_TILES
	if state.world_height_tiles <= 0:
		state.world_height_tiles = GameStateStore.WORLD_HEIGHT_TILES

	if ground.tile_set == null:
		ground.tile_set = load("res://resources/tiles/dig_tileset.tres")

	ground.clear()
	grid.chunks.clear_all_loaded()
	grid.chunks.setup(
		state.world_seed,
		state.world_width_tiles,
		state.world_height_tiles,
		state.surface_y_tiles
	)
	grid.chunks.disk_cache_enabled = true
	grid.bind_chunks(grid.chunks)
	## Drop pre-0.6.14 forced shaft empties before applying dig overlays.
	if state.scrub_legacy_access_shaft_holes() > 0:
		state.flush_save("scrub_access_shaft")
	state.apply_world_changes_to(grid.chunks)

	var spawn_x: int = state.world_spawn_x if state.world_spawn_x > 0 else state.world_width_tiles / 2
	var spawn_y: int = (
		state.world_spawn_y
		if state.world_spawn_y > 0
		else ChunkGenerator.surface_at(
			state.world_seed, spawn_x, state.surface_y_tiles, state.world_height_tiles
		)
	)
	var crater_y: int = (
		state.world_crater_floor_y if state.world_crater_floor_y > 0 else spawn_y + 2
	)
	last_gen_info = {
		"seed": state.world_seed,
		"width": state.world_width_tiles,
		"height": state.world_height_tiles,
		"spawn_x": spawn_x,
		"spawn_y": spawn_y,
		"crater_floor_y": crater_y,
		"used_cells": state.world_changes.size(),
		"chunk_size": ChunkWorld.CHUNK_SIZE,
		"chunks_x": grid.chunks.chunks_x(),
		"chunks_y": grid.chunks.chunks_y(),
		"resumed": true,
	}
	_force_restream = true
	_last_cam_cell = Vector2i(999999, 999999)
	_place_surface_props(last_gen_info)
	_stream_visible()
	state.notify_world_resumed(last_gen_info)
	print(
		"World resumed from save seed=%s changes=%s streamed=%s"
		% [state.world_seed, state.world_changes.size(), ground.get_used_cells().size()]
	)
	return last_gen_info


## Milliseconds per step of the last regenerate() (tools/profile_worldgen.gd).
var regen_timings: Dictionary = {}

func regenerate(new_seed: int = -1) -> Dictionary:
	var state := GameStateStore.get_state()
	if state == null:
		push_error("TileWorld.regenerate: GameState missing")
		return {}
	if new_seed >= 0:
		state.world_seed = new_seed
	elif state.world_seed == 0:
		state.world_seed = randi()

	## Size from resource tier unless Esc debug override is active.
	state.apply_world_size_from_tier()
	if state.world_width_tiles <= 0:
		state.world_width_tiles = GameStateStore.WORLD_WIDTH_TILES
	if state.world_height_tiles <= 0:
		state.world_height_tiles = GameStateStore.WORLD_HEIGHT_TILES

	if ground.tile_set == null:
		ground.tile_set = load("res://resources/tiles/dig_tileset.tres")

	var t0 := Time.get_ticks_usec()
	ground.clear()
	grid.chunks.clear_all_loaded()
	state.clear_world_terrain_save()
	var t1 := Time.get_ticks_usec()
	last_gen_info = WorldGenerator.fill(grid, state)
	var t2 := Time.get_ticks_usec()
	export_changes_to_state()
	var t3 := Time.get_ticks_usec()
	_force_restream = true
	_last_cam_cell = Vector2i(999999, 999999)
	_place_surface_props(last_gen_info)
	var t4 := Time.get_ticks_usec()
	_stream_visible()
	var t5 := Time.get_ticks_usec()
	state.notify_world_regenerated(last_gen_info)
	var t6 := Time.get_ticks_usec()
	regen_timings = {"clear": (t1 - t0) / 1000.0, "generate": (t2 - t1) / 1000.0,
		"export_changes": (t3 - t2) / 1000.0, "props": (t4 - t3) / 1000.0,
		"stream": (t5 - t4) / 1000.0, "notify": (t6 - t5) / 1000.0, "total": (t6 - t0) / 1000.0}
	print(
		"World generated seed=%s size=%sx%s chunks=%sx%s solids~%s streamed=%s changes=%s"
		% [
			last_gen_info.get("seed"),
			last_gen_info.get("width"),
			last_gen_info.get("height"),
			last_gen_info.get("chunks_x"),
			last_gen_info.get("chunks_y"),
			last_gen_info.get("used_cells"),
			ground.get_used_cells().size(),
			state.world_changes.size(),
		]
	)
	return last_gen_info


func _stream_visible() -> void:
	if grid.width <= 0:
		return
	var cam := get_node_or_null(camera_path) as Camera2D
	if cam == null:
		cam = get_viewport().get_camera_2d()
	if cam == null:
		return

	var tile: float = float(GameStateStore.TILE_SIZE)
	var center: Vector2 = cam.get_screen_center_position()
	var cam_cell := Vector2i(int(floor(center.x / tile)), int(floor(center.y / tile)))
	## Restream when camera crosses a chunk boundary (or forced).
	var cam_ch := Vector2i(
		int(floor(float(cam_cell.x) / float(ChunkWorld.CHUNK_SIZE))),
		int(floor(float(cam_cell.y) / float(ChunkWorld.CHUNK_SIZE)))
	)
	var last_ch := Vector2i(
		int(floor(float(_last_cam_cell.x) / float(ChunkWorld.CHUNK_SIZE))),
		int(floor(float(_last_cam_cell.y) / float(ChunkWorld.CHUNK_SIZE)))
	)
	if not _force_restream and cam_ch == last_ch:
		return

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	grid.chunks.sync_camera(ground, center, cam.zoom, vp_size, stream_margin_chunks)
	_last_cam_cell = cam_cell
	_force_restream = false


func _place_surface_props(info: Dictionary) -> void:
	## Crater hub is player-only — craft/upgrade via inventory (LAlt).
	var spawn_x: int = int(info.get("spawn_x", 0))
	var floor_y: int = int(info.get("crater_floor_y", info.get("spawn_y", GameStateStore.SURFACE_Y_TILES)))
	var player := get_node_or_null(player_path) as CharacterBody2D
	if player == null:
		return
	var state := GameStateStore.get_state()
	var used_resume := false
	if state != null and state.take_resume_player_position(player):
		used_resume = true
		## Paint dig/pad collision under the feet *before* physics can shove the body.
		_stream_around_world_pos(player.global_position)
	else:
		## New crash lands in the crater (below surrounding hills).
		_snap_player_to_crater(player, spawn_x, floor_y)
	player.velocity = Vector2.ZERO
	## Player-first: never leave a digger overlapping solid tiles (bad resume / corrupted pad).
	if _player_overlaps_solid(player):
		if used_resume:
			if not _unstick_player(player):
				_snap_player_to_crater(player, spawn_x, floor_y)
			else:
				_stream_around_world_pos(player.global_position)
		else:
			## Fresh crater land still clipped — reseal pad once more, then unstick.
			_snap_player_to_crater(player, spawn_x, floor_y)
			if _player_overlaps_solid(player):
				_unstick_player(player)
				_stream_around_world_pos(player.global_position)
	_sync_camera_to_player(player)
	player.velocity = Vector2.ZERO
	## TileMap collision can lag one physics frame behind ensure_virtual_window — re-settle after.
	call_deferred("_settle_player_spawn", player, spawn_x, floor_y)


func _settle_player_spawn(player: CharacterBody2D, spawn_x: int, floor_y: int) -> void:
	if not is_instance_valid(player):
		return
	## Wait until TileMap physics shapes exist for the streamed pad/dig cells.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(player):
		return
	_stream_around_world_pos(player.global_position)
	if _player_overlaps_solid(player):
		if not _unstick_player(player):
			_snap_player_to_crater(player, spawn_x, floor_y)
		else:
			_stream_around_world_pos(player.global_position)
	## If we fell through air into a shaft, climb back onto a stand.
	elif not player.is_on_floor():
		var tile: float = float(GameStateStore.TILE_SIZE)
		var cy: int = int(floor(player.global_position.y / tile))
		var local_sy: int = GameStateStore.SURFACE_Y_TILES
		var state := GameStateStore.get_state()
		if state != null:
			local_sy = state.local_surface_y_at(
				posmod(int(floor(player.global_position.x / tile)), maxi(1, state.world_width_tiles))
			)
		## Only auto-climb when clearly below the dig-line (buried fall), not a normal jump.
		if cy > local_sy + 2:
			if not _unstick_player(player):
				_snap_player_to_crater(player, spawn_x, floor_y)
			else:
				_stream_around_world_pos(player.global_position)
	player.velocity = Vector2.ZERO
	_sync_camera_to_player(player)


## Death respawn / Recall Beacon: put the robot back on the crash-site pad.
func respawn_player_at_crater() -> void:
	var player := get_node_or_null(player_path) as CharacterBody2D
	if player == null:
		return
	var spawn_x: int = int(last_gen_info.get("spawn_x", 0))
	var floor_y: int = int(last_gen_info.get("crater_floor_y", last_gen_info.get("spawn_y", GameStateStore.SURFACE_Y_TILES)))
	var st := GameStateStore.get_state()
	if st != null and not last_gen_info.has("spawn_x") and st.world_spawn_x != 0:
		spawn_x = st.world_spawn_x
		floor_y = st.world_crater_floor_y
	_snap_player_to_crater(player, spawn_x, floor_y)
	player.velocity = Vector2.ZERO
	_sync_camera_to_player(player)
	_force_restream = true


func _snap_player_to_crater(player: CharacterBody2D, spawn_x: int, floor_y: int) -> void:
	_ensure_crater_stand_pad(spawn_x, floor_y)
	var stand := _stand_world_pos(spawn_x, floor_y)
	## Stream magma pad into the TileMap before placing — otherwise the body falls through stale dirt.
	_stream_around_world_pos(stand)
	player.global_position = stand


func _stream_around_world_pos(world_pos: Vector2, radius_tiles: int = 32) -> void:
	if ground == null or grid == null or grid.chunks == null:
		return
	var tile: float = float(GameStateStore.TILE_SIZE)
	var cx: int = int(floor(world_pos.x / tile))
	var cy: int = int(floor(world_pos.y / tile))
	var h: int = maxi(1, grid.height)
	grid.chunks.ensure_virtual_window(
		ground,
		cx - radius_tiles,
		maxi(0, cy - radius_tiles),
		cx + radius_tiles,
		mini(h - 1, cy + radius_tiles),
	)


func _sync_camera_to_player(player: CharacterBody2D) -> void:
	if player == null:
		return
	var cam := get_node_or_null(camera_path) as Node2D
	if cam != null:
		cam.global_position = player.global_position
	var phantom := get_node_or_null("../PhantomCamera2D") as Node2D
	if phantom != null:
		phantom.global_position = player.global_position


func _stand_world_pos(cell_x: int, floor_cell_y: int) -> Vector2:
	var tile: float = float(GameStateStore.TILE_SIZE)
	## Body is 10×16 centered on origin → feet sit on the top edge of floor_cell_y.
	return Vector2((float(cell_x) + 0.5) * tile, float(floor_cell_y) * tile - 8.0)


func _player_overlaps_solid(player: CharacterBody2D) -> bool:
	if player == null or grid == null or grid.chunks == null:
		return false
	var tile: float = float(GameStateStore.TILE_SIZE)
	var w: int = maxi(1, grid.chunks.circumference)
	## Sample the 10×16 body (half extents 5×8).
	for oy in [-7.0, 0.0, 7.0]:
		for ox in [-4.0, 0.0, 4.0]:
			var wx: int = posmod(int(floor((player.global_position.x + ox) / tile)), w)
			var wy: int = int(floor((player.global_position.y + oy) / tile))
			if wy < 0:
				continue
			## Use effective tiles (dig/pad changes), not seed base — get_atlas is base-only.
			if WorldTiles.is_solid(grid.get_effective(wx, wy)):
				return true
	return false


## Lift/drop onto the nearest free stand in this column (air above a solid floor).
func _unstick_player(player: CharacterBody2D) -> bool:
	if player == null or grid == null or grid.chunks == null:
		return false
	var tile: float = float(GameStateStore.TILE_SIZE)
	var w: int = maxi(1, grid.chunks.circumference)
	var h: int = maxi(1, grid.chunks.height)
	var cx: int = posmod(int(floor(player.global_position.x / tile)), w)
	var cy: int = clampi(int(floor(player.global_position.y / tile)), 1, h - 2)
	## Prefer upward first (buried under grass / filled digs).
	for y in range(cy, 0, -1):
		if _can_stand_at(cx, y):
			player.global_position = _stand_world_pos(cx, y)
			return true
	for y in range(cy + 1, h - 1):
		if _can_stand_at(cx, y):
			player.global_position = _stand_world_pos(cx, y)
			return true
	return false


func _can_stand_at(cell_x: int, floor_y: int) -> bool:
	if floor_y < 1 or grid == null:
		return false
	if not WorldTiles.is_solid(grid.get_effective(cell_x, floor_y)):
		return false
	## Need one clear body tile above the floor (player height ≈ 1 tile).
	return not WorldTiles.is_solid(grid.get_effective(cell_x, floor_y - 1))


## Restore the 3-wide magma crash pad so a new digger never falls through dug air.
func _ensure_crater_stand_pad(spawn_x: int, floor_y: int) -> void:
	if grid == null or grid.chunks == null:
		return
	var w: int = maxi(1, grid.chunks.circumference)
	var h: int = maxi(1, grid.chunks.height)
	var fy: int = clampi(floor_y, 1, h - 3)
	var rock: int = WorldTiles.MAGMA_ROCK
	for dx in range(-1, 2):
		var x: int = posmod(spawn_x + dx, w)
		## Clear stand space above the pad (snow/dirt refill must not bury the digger).
		for y in range(maxi(0, fy - 3), fy):
			grid.erase(x, y)
		grid.set_atlas(x, fy, rock)
		grid.set_atlas(x, fy + 1, rock)
	_force_restream = true
	var state := GameStateStore.get_state()
	if state != null:
		state.capture_world_changes_from(grid.chunks)
		state.request_save("crater_pad", false)
