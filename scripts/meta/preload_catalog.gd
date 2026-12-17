extends Object
class_name PreloadCatalog
## The only things the boot loading screen brings in: what is too heavy to load in the middle of play.
## Everything else (sounds, icons, art) stays with its owner and loads on first use.

## Weather shaders: drawn once while loading so their first real use does not stall.
const WARM_SHADERS: Array[String] = [
	"res://addons/weather_fx/shaders/rain.gdshader",
	"res://addons/weather_fx/shaders/snow.gdshader",
	"res://addons/weather_fx/shaders/fog.gdshader",
	"res://addons/weather_fx/shaders/heat_haze.gdshader",
]
## Heaviest single load (gameplay hub and all its scripts), streamed on a thread.
const GAME_SCENE := "res://scenes/main.tscn"

## Set once per run; references keep the loaded resources in the cache.
static var loaded: bool = false
static var _held: Array[Resource] = []


## Build mode loads everything on demand instead.
static func needs_load() -> bool:
	return not loaded and not BuildMode.enabled()


static func hold(path: String) -> void:
	if ResourceLoader.exists(path):
		hold_resource(load(path))


static func hold_resource(res: Resource) -> void:
	if res != null:
		_held.append(res)
