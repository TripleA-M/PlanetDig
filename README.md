# Planet Dig

A side-view steampunk dig-and-survive game on a finite, looping planet. You are a crashed digging robot. Dig down through the strata, fill your cargo hold, burn it at the incinerator for credits and stock, buy better drills at the HowToDig shop, and rebirth into harder worlds. The whole game is played on the keyboard.

Built with **Godot 4.8** (Forward Plus), GDScript only. Version: see [`VERSION`](VERSION).

## AI usage disclaimer

**Planet Dig was made with AI assistance from Claude (Anthropic).** The code, the generated pixel art (tiles, robot, items, UI, backdrops, the app icon) and the sound effects were written and produced with Claude, directed and reviewed by the project owner. Art is generated procedurally by scripts, and game logic is GDScript written with Claude's help. Treat this as an AI-assisted work, and expect rough edges. Third-party assets and code keep their own licenses, listed under Credits below.

## Play

Download the build for your system from the [Releases](https://github.com/TripleA-M/PlanetDig/releases) page: Windows (zip), Linux (tar.gz) or macOS (zip). The Linux and macOS builds have not been tested on those systems. To run from source, open the folder in Godot 4.8 and press F5.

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

Dig ground and ore into your cargo hold, walk back to the surface, build an incinerator on flat ground (two solid blocks under it) and burn the hold. Material becomes stock for crafting, and fodder blocks pay credits to spend at the shop. Ore rocks stand above ground: walk through them or dig them by hand.

## Credits and licenses

Full texts are in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md); the game also shows credits in its menu.

- **Weather FX Free** by heyheythere, <https://heyheythere.itch.io/weather-fx-free>, licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- **Godot Engine**, MIT License. Copyright Juan Linietsky, Ariel Manzur and Godot Engine contributors.
- **Lit** by Shawn Deprey (Fading Lantern Games), MIT License.
- **Phantom Camera** by Marcus Skov, MIT License.
- **Boot Splash Plus** by GamingFirstOne, MIT License.

The game itself is all rights reserved, see [`LICENSE`](LICENSE).
