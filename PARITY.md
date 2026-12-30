# Web and Godot: how the two versions compare

Both are the full game: 11 heroes, 13 bosses, 35 relics, six floors and three more in the void.

Last full comparison: 2026-12-29, `index.html` against the project in `godot/`.

Since then, on 2026-12-30, the same rule changes were made to both (see below). The Godot side of them has **not been run yet**.

## Results

| What | Result |
|---|---|
| Units, cards, decks, relics, paths, events, rooms and unlocks | the same |
| Rules, before 2026-12-30 | the same in 1,000 test runs with fixed dice (about 83,000 steps) |
| Unit, card, deck, path and relic data after the 2026-12-30 changes | the same, 3,129 fields compared |
| Rules after the 2026-12-30 changes | not compared yet: run `godot/tests/trace.gd` and the same bot on the web rules |

The test runs used a bot making random moves, so a rare rule could still differ.

## Changes on 2026-12-30, waiting for a Godot run

- A fallen Thrall leaves bones, like a fallen enemy.
- Pull Strings, Whisper, Crossed Wires and Grand Finale cancel an attack that has nobody to turn on.
- Tied in Knots deals 4 damage instead of 2.
- A turned attack follows its new target while it can still reach it.
- The Lich cannot raise a body whose bones were used, and takes the bones of one it raises.
- Vulture Charm and Bounty Notice count kills by Corpse Burst, Dark Bargain and sprung traps.

`rules.gd` and `game.gd` pass a syntax check only.

## The act map, added 2026-12-30, waiting for a Godot run

Both versions have a map in each act: a first fight, three rows of stops to choose between, then the boss. Runs saved before it keep their doors.

| What | Web | Godot |
|---|---|---|
| Rules | `drawMap`, `mapDoors`, `enter`, `onward` | `draw_map`, `map_doors`, `enter`, `onward` |
| Screen | `mapPage`, `chart`, `about` | `_map`, `_chart`, `_about` in `screens.gd` |

Godot shows the chosen stop beside the map, and the web version shows it below. The Godot side passes a syntax check only.

## Known differences

| Feature | Web | Godot |
|---|---|---|
| Text size setting | yes | no |
| Keyboard shortcuts for cards, heroes and End turn | not checked | yes |
| Layout | phone first | 1280 by 800 window |

Only the settings were compared. Other screens may differ in wording or looks.

## Where things live

| What | Web, in `index.html` | Godot, in `godot/` |
|---|---|---|
| Numbers and card text | tables in `Rules` (`STATS`, `CARDS`, `UP`, `RELICS` and so on) | `data/game.json` |
| Rules | functions in `Rules` | `scripts/rules.gd` |
| Growth with depth | `GUARDS`, `GROUPS`, `HEALS` | the same names in `scripts/rules.gd` |

`game.json` holds card numbers after the first act's bonus. Guard is 4 in the web tables and 7 in `game.json`, and both games show 7 on floor 1. Compare after calling `grow(0)` in the web rules, or every block card looks different.
