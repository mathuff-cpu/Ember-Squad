# Web and Godot: what each version has

`index.html` is the full game. The Godot version is smaller on purpose, so a "no" here is a choice, not a bug.

The Godot column describes the finished 12-chapter course ("Build Ember Squad in Godot"), not a check of the actual project, which isn't in this repo yet. Update the column when the project is added under `godot/`.

Last compared: 2026-12-29

## Rules

| Feature | Web | Godot |
|---|---|---|
| 9 by 7 board with pits, pillars and rubble | yes | yes |
| One free move, 3 action points, save 1 | yes | yes |
| Each hero draws 4 cards a turn | yes | yes |
| Push, collisions (2 damage) and pits | yes | yes |
| Exposed (+2 from later hits this turn) | yes | yes |
| Block and heal | yes | yes |
| Enemies show their attack first | yes | yes |
| Gnawers follow a hero, not a tile | yes | yes |
| Cancel an attack (Pinning Shot) | yes | yes |
| Rubble takes 1 off hits | yes | chapter 12 challenge |
| Pack bonus for rats | yes | chapter 12 challenge |
| Brute hits three tiles | yes | chapter 12 challenge |
| Shield Slam | yes, up to 20 damage | chapter 12 challenge, no cap |
| Healing past full HP becomes block | yes | no |
| Parry | yes | no |
| Burning, acid and traps | yes | no |
| Forge, healing font and rune crystal | yes | no |
| Undo move and reset turn | yes | no |

## Content

| Feature | Web | Godot |
|---|---|---|
| Heroes | 11 | 3 (Paladin, Archer, Mage) |
| Regular enemies | rats, elementals, undead, knights, void | 3 rats (Gnawer, Slinger, Brute) |
| Bosses | 13, counting the void's | none |
| Length of a run | 6 floors, plus 3 in the void | 3 fights |
| Card prizes after a fight | yes | yes |
| Relics | 35 | none |
| Hero specializations | yes | no |
| Doors, events and room twists | yes | no |
| Difficulty steps and unlocks | yes | no |

## Numbers that should match

Change these in both places. On the date above, the course matched the web game on all of them.

- HP and move for the Paladin, Archer, Mage, Gnawer, Slinger and Brute, plus damage and range for the three rats
- Cost and effect of Strike, Heavy Blow, Sunder, Guard, Shove, Shield Charge, Shoot, Aimed Shot, Quick Shot, Sidestep, Pinning Shot, Firebolt, Gust and Mend
- The upgraded cards: Strike+, Guard+, Shoot+, Quick Shot+, Firebolt+ and Mend+

Web numbers are in `STATS`, `CARDS` and `UP` in `index.html`. Godot numbers are in `data.gd`.

Starting decks are different on purpose: 6 cards per hero on the web, 5 in Godot.
