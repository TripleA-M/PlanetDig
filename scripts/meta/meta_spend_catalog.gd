extends Object
class_name MetaSpendCatalog
## Mid-run / pause shard+essence sinks for permanent meta upgrades.
## Ids mirror GameStateStore.PERM_* (string literals avoid autoload parse cycles).


static func entries() -> Array[Dictionary]:
	return [
		{
			"id": "start_pickaxe",
			"name": "Start with Drill Mk I",
			"desc": "Begin every run at tool tier 1",
			"shard_cost": 3,
			"essence_cost": 0,
			"once": true,
		},
		{
			"id": "minimap_start",
			"name": "Cartographer",
			"desc": "Minimap every run",
			"shard_cost": 2,
			"essence_cost": 0,
			"once": true,
		},
		{
			"id": "drone_start",
			"name": "Drone Bay",
			"desc": "Dig drone every run",
			"shard_cost": 4,
			"essence_cost": 0,
			"once": true,
		},
		{
			"id": "heat_master",
			"name": "Heat Mastery",
			"desc": "Full deep-heat resist every run",
			"shard_cost": 5,
			"essence_cost": 1,
			"once": true,
		},
		{
			"id": "void_affinity",
			"name": "Void Affinity",
			"desc": "Faster in Voidscar",
			"shard_cost": 6,
			"essence_cost": 2,
			"once": true,
		},
		{
			"id": "dig_speed",
			"name": "Servo Tuning",
			"desc": "+15% dig speed (stackable)",
			"shard_cost": 2,
			"essence_cost": 0,
			"once": false,
		},
		{
			"id": "ore_sense",
			"name": "Ore Sense",
			"desc": "+20% ore from digs (stackable)",
			"shard_cost": 2,
			"essence_cost": 1,
			"once": false,
		},
		{
			"id": "resource_tier_up",
			"name": "Deeper Veins",
			"desc": "+1 resource tier (stackable, max 3)",
			"shard_cost": 4,
			"essence_cost": 1,
			"once": false,
		},
	]


static func entry_by_id(id: String) -> Dictionary:
	var sid := id.strip_edges()
	for e in entries():
		if str(e.get("id", "")) == sid:
			return e
	return {}
