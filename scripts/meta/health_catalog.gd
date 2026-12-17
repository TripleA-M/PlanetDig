extends Object
class_name HealthCatalog
## Hull (HP) tuning: max hull, damage sources, regen, death penalty.
## HealthSystem applies these; GameState stores hp. Tune here, not in systems.

const BASE_MAX_HP := 100.0
const PLATING_HP := 25.0
const PLATING_MAX_STACKS := 3

## Falls: no damage below SAFE_FALL_SPEED (≈ 6 tiles); then DAMAGE_PER_SPEED per px/s over it.
const SAFE_FALL_SPEED := 430.0
const FALL_DAMAGE_PER_SPEED := 0.12

## Damage per second while a layer threat is active (applied in 1 s ticks).
## A pressure to gear up or push through, not an instant death (LayerThreatCatalog).
const DPS := {
	"heat": 3.0,
	"cold": 2.0,
	"toxic": 2.5,
}

## Out-of-danger regen.
const REGEN_DELAY := 6.0
const REGEN_PER_SEC := 1.5
## At the crash site: no delay, much faster repair.
const CRASH_SITE_REGEN_PER_SEC := 10.0
## Crash-site zone: half-width in tiles around the spawn column, and tiles below the crater floor.
const CRASH_SITE_RADIUS := 8
const CRASH_SITE_DEPTH := 4

const RATION_HEAL := 35.0

## After a respawn / scene load / teleport: no damage for this long.
const GRACE_SECONDS := 3.0

## Death: fraction of each resource stack dropped (tools, kits, gear and key items are kept).
const DEATH_LOSS_FRACTION := 0.25
const RESPAWN_DELAY := 2.4


static func max_hp(plating_stacks: int) -> float:
	return BASE_MAX_HP + PLATING_HP * float(clampi(plating_stacks, 0, PLATING_MAX_STACKS))


static func fall_damage(fall_speed: float) -> float:
	if fall_speed <= SAFE_FALL_SPEED:
		return 0.0
	return roundf((fall_speed - SAFE_FALL_SPEED) * FALL_DAMAGE_PER_SPEED)


static func source_label(source: String) -> String:
	match source:
		"fall":
			return "Impact"
		"heat":
			return "Overheat"
		"cold":
			return "Freeze"
		"toxic":
			return "Toxic gas"
		_:
			return "Hull damage"


## Item ids that lose DEATH_LOSS_FRACTION on death (bag resources only).
static func is_droppable_on_death(item_id: String) -> bool:
	return ItemCatalog.category(item_id) == ItemCatalog.CAT_RESOURCES
