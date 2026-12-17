extends Resource
class_name CaveGenerationSettings
## Tunable parameters for the staged cave pipeline.


@export_group("Seed")
@export var seed_salt: int = 0xCAFE42

@export_group("Systems")
@export var regional_system_count_base: int = 2
@export var systems_per_256_width: int = 2
@export var max_branch_depth: int = 8
@export var max_node_degree: int = 3
@export var min_major_room_distance: int = 18
@export var branch_probability: float = 0.55
@export var loop_probability: float = 0.18
@export var shaft_chance: float = 0.22

@export_group("Tunnel")
@export var tunnel_width_min: int = 1
@export var tunnel_width_max: int = 3
@export var tunnel_curve_amp: float = 3.5

@export_group("Rooms")
@export var small_room_radius: Vector2i = Vector2i(2, 3)
@export var medium_room_radius: Vector2i = Vector2i(3, 5)
@export var large_room_radius: Vector2i = Vector2i(5, 8)
@export var treasure_room_radius: Vector2i = Vector2i(3, 4)

@export_group("Smoothing")
@export var ca_iterations: int = 3
@export var ca_birth_limit: int = 5
@export var ca_survive_limit: int = 4
@export var fbm_frequency: float = 0.07
@export var fbm_amplitude: float = 0.55
@export var fbm_fractal_octaves: int = 3

@export_group("Validation")
@export var max_retries: int = 3
@export var min_pocket_fill_size: int = 8
@export var widen_on_retry: int = 1

@export_group("Content")
@export var wall_ore_chance: float = 0.12
@export var dead_end_secret_chance: float = 0.85
@export var chamber_lake_chance: float = 0.35
@export var chamber_crystal_chance: float = 0.55
@export var spawn_marker_chance: float = 0.4
@export var entrance_safe_radius: int = 14

@export_group("Debug")
@export var debug_draw: bool = false


static func make_default() -> Resource:
	return new()


func regional_system_count(world_width: int) -> int:
	var extra: int = int(floor(float(world_width) / 256.0)) * systems_per_256_width
	return clampi(regional_system_count_base + extra, 1, 8)
