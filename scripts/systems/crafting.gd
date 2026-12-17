extends Object
class_name Crafting
## Run crafting recipes: spend inventory → tools / gear / consumables / smelts.


## Craft UI filter tabs (Phase 5). Recipe data lives in RecipeCatalog.
const TAB_ALL := RecipeCatalog.TAB_ALL
const TAB_TOOLS := RecipeCatalog.TAB_TOOLS
const TAB_GEAR := RecipeCatalog.TAB_GEAR
const TAB_PARTS := RecipeCatalog.TAB_PARTS
const TAB_CONSUMABLES := RecipeCatalog.TAB_CONSUMABLES
const TAB_SMELT := RecipeCatalog.TAB_SMELT
const TAB_UPGRADES := RecipeCatalog.TAB_UPGRADES

const TAB_LABELS := {
	TAB_ALL: "All",
	TAB_TOOLS: "Tools",
	TAB_GEAR: "Gear",
	TAB_PARTS: "Parts",
	TAB_CONSUMABLES: "Consumables",
	TAB_SMELT: "Smelt",
	TAB_UPGRADES: "Upgrades",
}


static func recipes() -> Array[Dictionary]:
	return RecipeCatalog.all()


## Discovery gate: a recipe is listed once its rarest cost item has been discovered
## (ItemCatalog.rarity; when several share the top rarity, any of them counts).
static func is_known(state: GameStateStore, recipe: Dictionary) -> bool:
	if state == null or recipe.is_empty():
		return false
	## A tool tier stays hidden until the tier it needs is known or owned (no Drill before Pickaxe).
	var need_tool: int = int(recipe.get("need_tool", -1))
	if str(recipe.get("effect", "")) == "tool" and need_tool > 0 and state.dig_level < need_tool:
		var prev := _tool_recipe(need_tool)
		if not prev.is_empty() and not is_known(state, prev):
			return false
	for k in key_components(recipe):
		if state.is_discovered(k):
			return true
	return false


static func _tool_recipe(level: int) -> Dictionary:
	for r in recipes():
		if str(r.get("effect", "")) == "tool" and int(r.get("tool_level", -1)) == level:
			return r
	return {}


## The rarest cost items of a recipe: the ones that reveal it.
static func key_components(recipe: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var top := -1
	for k in (recipe.get("costs", {}) as Dictionary).keys():
		var r := ItemCatalog.rarity(str(k))
		if r > top:
			top = r
			out.clear()
		if r == top:
			out.append(str(k))
	return out


static func known_recipes(state: GameStateStore) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in recipes():
		if is_known(state, r):
			out.append(r)
	return out


## Items (id -> amount) a recipe puts in the bag. Tools / minimap / drone / bench give none.
static func recipe_outputs(recipe: Dictionary) -> Dictionary:
	var effect := str(recipe.get("effect", ""))
	match effect:
		"make", "smelt":
			return (recipe.get("gives", {}) as Dictionary).duplicate()
		"give_item":
			return {str(recipe.get("item", "")): int(recipe.get("amount", 1))}
		"ration":
			return {ItemCatalog.RATION: 1}
		"flare":
			return {ItemCatalog.FLARE: 1}
		"resonance_charge":
			return {ItemCatalog.RESONANCE_CHARGE: 1}
		"blast_charge":
			return {ItemCatalog.BLAST_CHARGE: 1}
		"line_charge":
			return {ItemCatalog.LINE_CHARGE: 1}
		_:
			return {}


## Recipes whose effect works on the rig directly (no bag item).
static func is_direct_effect(recipe: Dictionary) -> bool:
	return str(recipe.get("effect", "")) in ["tool", "minimap", "drone", "bench_upgrade"]


static func recipe_by_id(id: String) -> Dictionary:
	for r in recipes():
		if str(r.get("id", "")) == id:
			return r
	return {}


static func recipe_tab(recipe: Dictionary) -> String:
	if recipe.has("tab"):
		return str(recipe["tab"])
	var effect := str(recipe.get("effect", ""))
	if effect == "tool":
		return TAB_TOOLS
	if effect == "minimap" or effect == "drone" or effect == "bench_upgrade":
		return TAB_GEAR
	if effect == "smelt":
		return TAB_SMELT
	if effect == "make":
		return TAB_PARTS
	return TAB_CONSUMABLES


static func matches_tab(recipe: Dictionary, tab: String) -> bool:
	if tab == "" or tab == TAB_ALL:
		return true
	return recipe_tab(recipe) == tab


## Ordered dig-tool upgrade path for visual nodes (Hands → … → Singularity).
static func tool_upgrade_path() -> Array[Dictionary]:
	var path: Array[Dictionary] = [{"id": "hands", "name": "Hands", "tool_level": 0}]
	for r in recipes():
		if str(r.get("effect", "")) == "tool":
			path.append({
				"id": str(r.get("id", "")),
				"name": str(r.get("name", "")),
				"tool_level": int(r.get("tool_level", 0)),
			})
	return path


static func craft_block_reason(state: GameStateStore, recipe: Dictionary) -> String:
	if state == null or recipe.is_empty():
		return "unknown"
	if can_craft(state, recipe):
		return ""
	if not is_known(state, recipe):
		return "Unknown"
	var need_tool: int = int(recipe.get("need_tool", -1))
	if need_tool >= 0 and state.dig_level < need_tool:
		return "Need %s" % WorldTiles.tool_tier_name(need_tool)
	var need_unlock := str(recipe.get("need_unlock", ""))
	if need_unlock != "" and not state.has_unlock(need_unlock):
		return "Locked"
	if str(recipe.get("effect", "")) == "minimap" and state.has_minimap:
		return "Owned"
	if str(recipe.get("effect", "")) == "drone" and state.has_drone:
		return "Owned"
	if str(recipe.get("effect", "")) == "tool":
		var tl: int = int(recipe.get("tool_level", 0))
		if state.dig_level >= tl:
			return "Owned"
	if str(recipe.get("effect", "")) == "bench_upgrade" and state.bench_level >= MachineCatalog.BENCH_MAX:
		return "Max bench"
	if _at_max_owned(state, recipe):
		return "Owned" if int(recipe.get("max_owned", 0)) == 1 else "Maxed"
	var costs := scaled_costs(state, recipe)
	for k in costs.keys():
		if state.item_count(str(k)) < int(costs[k]):
			return "Missing mats"
	return "Cannot craft"


## Costs after bench discounts (dig charges) and per-stack growth (cost_growth upgrades).
static func scaled_costs(state: GameStateStore, recipe: Dictionary) -> Dictionary:
	var costs: Dictionary = (recipe.get("costs", {}) as Dictionary).duplicate()
	if state == null:
		return costs
	var mult := 1.0
	if MachineCatalog.is_machine_consumable_recipe(str(recipe.get("id", ""))):
		mult = MachineCatalog.craft_cost_mult(int(state.effective_bench_level()))
	var growth := float(recipe.get("cost_growth", 0.0))
	if growth > 0.0:
		mult *= 1.0 + growth * float(state.item_count(str(recipe.get("item", ""))))
	if is_equal_approx(mult, 1.0):
		return costs
	var out: Dictionary = {}
	for k in costs.keys():
		out[k] = maxi(1, int(ceil(float(costs[k]) * mult)))
	return out


static func can_craft(state: GameStateStore, recipe: Dictionary) -> bool:
	if state == null or recipe.is_empty():
		return false
	if not is_known(state, recipe):
		return false
	var need_tool: int = int(recipe.get("need_tool", -1))
	if need_tool >= 0 and state.dig_level < need_tool:
		return false
	var need_unlock := str(recipe.get("need_unlock", ""))
	if need_unlock != "" and not state.has_unlock(need_unlock):
		return false
	if str(recipe.get("effect", "")) == "minimap" and state.has_minimap:
		return false
	if str(recipe.get("effect", "")) == "drone" and state.has_drone:
		return false
	if str(recipe.get("effect", "")) == "tool":
		var tl: int = int(recipe.get("tool_level", 0))
		if state.dig_level >= tl:
			return false
	if str(recipe.get("effect", "")) == "bench_upgrade":
		if state.bench_level >= MachineCatalog.BENCH_MAX:
			return false
	if _at_max_owned(state, recipe):
		return false
	var costs := scaled_costs(state, recipe)
	return state.can_afford(costs)


static func _at_max_owned(state: GameStateStore, recipe: Dictionary) -> bool:
	var cap: int = int(recipe.get("max_owned", 0))
	if cap <= 0:
		return false
	return state.item_count(str(recipe.get("item", ""))) >= cap


static func try_craft(state: GameStateStore, recipe_id: String) -> Dictionary:
	var recipe := recipe_by_id(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "detail": "unknown recipe"}
	if not can_craft(state, recipe):
		return {"ok": false, "detail": "cannot craft"}
	if not state.spend_items(scaled_costs(state, recipe)):
		return {"ok": false, "detail": "missing mats"}
	match str(recipe.get("effect", "")):
		"tool":
			state.dig_level = maxi(state.dig_level, int(recipe.get("tool_level", 0)))
		"minimap":
			state.unlock_minimap()
		"drone":
			state.unlock_drone()
		"ration":
			state.add_ration(1)
		"flare":
			state.add_flare(1)
		"resonance_charge":
			state.add_item(ItemCatalog.RESONANCE_CHARGE, 1)
		"blast_charge":
			state.add_item(ItemCatalog.BLAST_CHARGE, 1)
		"line_charge":
			state.add_item(ItemCatalog.LINE_CHARGE, 1)
		"bench_upgrade":
			state.bench_level = MachineCatalog.clamp_bench(state.bench_level + 1)
			if state.bench_level >= 2:
				## Crafting path also grants the unlock so prestige catalog stays consistent.
				state.grant_unlock(WorldUnlockCatalog.MACHINES_2)
		"give_item":
			var item_id := str(recipe.get("item", ""))
			var hp_before := state.max_hp()
			state.add_item(item_id, int(recipe.get("amount", 1)))
			## Hull plating raises max hull — top up by the gain.
			if state.max_hp() > hp_before:
				state.heal_player(state.max_hp() - hp_before)
		"smelt", "make":
			var gives: Dictionary = recipe.get("gives", {})
			for k in gives.keys():
				state.add_item(str(k), int(gives[k]))
		_:
			return {"ok": false, "detail": "bad effect"}
	state.crafted.emit(recipe_id)
	return {"ok": true, "detail": str(recipe.get("name", recipe_id))}
