# Ember Squad

A turn-based squad tactics game with cards, ported from the web version to Godot 4.5.
Open this folder in Godot and press F5.

## Where things are

| File | What it does |
| --- | --- |
| `data/game.json` | Every unit, card, relic, path, event and unlock, with its numbers and text |
| `data/ui.json` | Small icons drawn as letter grids, sound volumes, squad presets |
| `scripts/rules.gd` | The rules. No screen code: a fight is a plain Dictionary |
| `scripts/game.gd` | Turn flow, input, forecasts, saving |
| `scripts/board.gd` | Draws everything standing in the room |
| `scripts/room.gd` | Draws the painted room: floor, lava, torch wall and light |
| `scripts/sound.gd` | Plays sounds and the background of each act |
| `art/rooms/` | The paintings, numbered by act: 0 sewer, 1 forge, 2 crypt, 3 keep, 4 void |
| `sound/kenney/` | Takes layered from recordings |
| `scripts/words.gd` | Turns the state of a fight into sentences |
| `scripts/screens.gd` | Everything between fights, and the menu |
| `scripts/lessons.gd` | The five lessons |

To rebalance the game, edit `data/game.json`. Card numbers there are for the first act; block, healing and
enemy strength grow with depth in `rules.gd`.

## Keys

1-9 pick a card, Tab next hero, E end turn, U undo, Esc put a card back.

## Saves

`%APPDATA%\Godot\app_userdata\Ember Squad\ember-squad.json`. Delete it to start fresh.

## Credits

Steel, footsteps, cards, doors and traps are layered from recordings by Kenney (kenney.nl, CC0).
They can be switched off in Menu > Settings. The other sounds are generated.

`art/set/` holds the older pixel tiles, which the game no longer uses.

## Tests

Each uses its own save file, so your runs are safe.

```
godot --path . -s tests/input.gd -- OUTPUT_FOLDER
godot --path . -s tests/play.gd -- OUTPUT_FOLDER 3
godot --path . -s tests/gallery.gd -- OUTPUT_FOLDER fights
godot --path . -s tests/gallery.gd -- OUTPUT_FOLDER pages
```
