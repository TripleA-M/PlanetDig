extends Object
class_name MachineCatalog
## Bench tier discounts + dig-mode constants (line dig).


const BENCH_MAX := 2

const LINE_LENGTH := 5


static func clamp_bench(level: int) -> int:
	return clampi(level, 0, BENCH_MAX)


## Craft cost multiplier for dig-mode charges (lower at higher bench).
static func craft_cost_mult(bench_level: int) -> float:
	match clamp_bench(bench_level):
		2:
			return 0.70
		1:
			return 0.85
		_:
			return 1.0


static func is_machine_consumable_recipe(recipe_id: String) -> bool:
	return (
		recipe_id == "blast_charge"
		or recipe_id == "line_charge"
	)


static func display_bench(level: int) -> String:
	return "Bench T%d" % clamp_bench(level)
