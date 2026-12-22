# Shockblessed

A Shockadin war room for **WoW: Forever**: nameplates, a ready square, a consumables wheel, gear and gold planning, and a hand-painted look for level 60 Paladins.

![Shockblessed](docs/page-1.jpg)

**[See everything it does (PDF, 19 pages)](docs/Shockblessed-showcase.pdf)**

## Download

| | What you get | Where |
|---|---|---|
| **1. Shockblessed** | The addon | [**Download ZIP**](https://github.com/petepopov95-cpu/shockblessed/archive/refs/heads/main.zip) |
| **2. EllesmereUI** (optional) | Lets Shockblessed paint the rest of the screen: action bar, portraits, bags, talents, spellbook, minimap | [**Official download**](https://github.com/EllesmereGaming/EllesmereUI/releases/latest) or [CurseForge](https://www.curseforge.com/wow/addons/ellesmereui) |

EllesmereUI is made by someone else and is not free to redistribute, so it is linked here and not included. Please get it from its author.

## Install

1. Open the ZIP and find the folder called `Shockblessed`.
2. Drag it into `World of Warcraft\_forever_\Interface\AddOns`.
3. If you want the painted screen, put the EllesmereUI folders in the same place.
4. Restart the game fully. A `/reload` is not enough the first time.
5. Click the lightning gauntlet on your minimap, or type `/sb`.
6. With EllesmereUI, type `/sb skin on`, then `/reload`. `/sb skin off` puts everything back.

## Do I need other addons?

**No.** Shockblessed runs on its own. These add to it if you have them:

| Addon | What it adds |
|---|---|
| EllesmereUI | The painted screen described above |
| [Forever Guide](https://www.curseforge.com/wow/addons/forever-guide) | Auction prices, craft profit, item cards and dungeon pages |
| Auctionator | Auction prices, if you do not use Forever Guide |
| Plater | The nameplate marks draw on its bars. Without it they use the game's own nameplates |
| RestedXP Guides | Opens a guide in its own window. The guides Shockblessed uses are already included |

## A look inside

| | |
|---|---|
| ![History](docs/page-2.jpg) | ![Overview](docs/page-3.jpg) |
| ![Gear](docs/page-4.jpg) | ![In a fight](docs/page-13.jpg) |

![Painted UI, with EllesmereUI](docs/page-17.jpg)

## Good to know

- It was built for one character: a level 60 Human Shockadin with Alchemy and Leatherworking. Gear grades, gold plans and stat marks assume that.
- Nothing is installed until you type `/sb macros`, which adds 21 macros to your account list. It never deletes a macro. It overwrites one that already has the same name, such as `Judge` or `Heal`, and `/sb macros undo` puts yours back.
- The mouse pointer is the game's own, with a glowing ring so you can find it in a fight. A painted pointer is an option in Settings, Mouse; it uses the game's software pointer and can flicker.
- The History page keeps your fights, gold, gear and craft prices on your own computer. After each fight it tells you how many enemies, how long, your DPS, and whether that was above or below your usual. `/sb fight` lists the last five.
- `tools/shockblessed_import.py` copies that history, and your Forever Guide and Auctionator prices, into a DuckDB database for your own analysis. It needs Python 3 and `pip install duckdb`. See `tools/README.md`.
- `/sb settings` has seven tabs for colours, sizes and what shows, and can keep separate settings for the open world, dungeons, raids and battlegrounds.
- `/sb help` lists every command. `/sb move` unlocks every button so you can place it.
- Each gold rate says whether it is measured, reported or an estimate, and you can time a farm yourself with Start this farm.

## Credits

- Libraries: LibStub, CallbackHandler, LibDataBroker, LibDBIcon and AceGUI-3.0, by their authors. The AceGUI licence is in `Shockblessed/Libs/AceGUI-3.0/LICENSE.txt`.
- The guide files in `Shockblessed/RXP` come from RestedXP Guides, © RestedXP, under CC BY-NC-SA 4.0. See `NOTICE.txt` and `LICENSE` in that folder.
- Code written with Claude.

An unofficial fan project. World of Warcraft is a trademark of Blizzard Entertainment.
