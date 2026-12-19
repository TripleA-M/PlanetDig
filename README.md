# Planet Dig

A side-view steampunk dig-and-survive game on a finite, looping planet. You are a crashed digging robot. Dig down through the strata, fill your cargo hold, burn it at the incinerator for credits and stock, buy better drills at the HowToDig shop, and rebirth into harder worlds. The whole game is played on the keyboard.

Built with **Godot 4.8** (Forward Plus), GDScript only. Current version: see [`VERSION`](VERSION); history in [`CHANGE_LOG.md`](CHANGE_LOG.md).

## AI usage disclaimer

**Planet Dig was made with AI assistance from Claude (Anthropic).** The code, the generated pixel art (tiles, robot, items, UI, backdrops, the app icon) and the sound effects were written and produced with Claude, directed and reviewed by the project owner. Art is generated procedurally by scripts in [`tools/`](tools/), and game logic is GDScript written with Claude's help. Treat the project as an AI-assisted work, and expect rough edges. Third-party assets and code keep their own licenses, listed under Credits below.

## Play

- **Demo builds** for Windows, Linux and macOS are on the Releases page of the public repository, [TripleA-M/PlanetDig](https://github.com/TripleA-M/PlanetDig/releases). The Linux and macOS builds are untested on those systems.
- **From source:** open this folder in Godot 4.8, press **F5**. The run scene is `scenes/ui/main_menu.tscn`.

### Controls (keyboard only)

| Key | Action |
| --- | --- |
| A / D, W, S | Move, jump, drop faster |
| Arrow keys | Aim the dig in eight directions |
| Space | Dig / action |
| B | On the surface: build the incinerator, then burn your cargo hold. Underground: blast charge |
| Y | HowToDig shop (from anywhere) |
| Left Alt | Inventory and crafting (surface only) |
| K | Upgrades |
| 1 to 4 | Hotbar (press again to use) |
| F | Upgrade the dig at the bench |
| Esc | Pause: Save, Load, Settings |

### The loop

Dig ground and ore into your cargo hold. Walk back to the surface, build an incinerator on flat ground (two solid blocks under it) and burn the hold: material becomes stock for crafting, and fodder blocks pay credits. Spend credits and stock on drills and upgrades at the shop. Surface ore rocks stand above ground: walk through them or dig them by hand for early ore. Break the core to prestige.

## Credits and licenses

Additional sound effects by Ovani Sound (royalty-free licence; the sound files are bundled in game builds only, not in this repository).

Full texts are in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md); the game also shows credits in its menu.

- **Weather FX Free** by heyheythere, <https://heyheythere.itch.io/weather-fx-free>, licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- **Godot Engine**, MIT License. Copyright Juan Linietsky, Ariel Manzur and Godot Engine contributors.
- **Lit** by Shawn Deprey (Fading Lantern Games), MIT License.
- **Phantom Camera** by Marcus Skov, MIT License.
- Additional sound effects by **Ovani Sound** (royalty-free licence; the sound files ship inside game builds only, not in this repository).

## Project layout

| Path | Owns |
| --- | --- |
| `scripts/autoload/` | Run and meta state (`GameState`) |
| `scripts/world/` | Chunks, caves, crater, background, tiles |
| `scripts/player/` | Movement, hands, drone |
| `scripts/systems/` | Digging, crafting, depot, FX, survival, hazards |
| `scripts/ui/`, `scenes/ui/` | Menus, HUD, inventory, shop, pause |
| `scripts/meta/` | Catalogs: items, strata, biomes, shop, unlocks |
| `tests/`, `tools/` | Headless `verify_*.gd` checks and art/baking tools |
| `addons/` | Third-party only |

Design notes live in [`docs/`](docs/) (see [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md), [`docs/PLAYTEST.md`](docs/PLAYTEST.md), [`docs/ART_STYLE.md`](docs/ART_STYLE.md)).
