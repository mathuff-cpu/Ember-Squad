# Web and Godot: how the two versions compare

Both are the full game: 11 heroes, 13 bosses, 35 relics, six floors and three more in the void.

Last compared: 2026-12-29, `index.html` against the project in `godot/`.

## Results

| What | Result |
|---|---|
| Units, cards, decks, relics, paths, events, rooms and unlocks | the same |
| Rules | the same in 1,000 test runs with fixed dice (about 83,000 steps) |

The test runs used a bot making random moves, so a rare rule could still differ.

## On `main`, the web version is ahead

Since 2026-12-30 `index.html` here has the act map and that day's rule changes. The Godot project here does not. Its versions of them are on `dev` until they have been run.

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
