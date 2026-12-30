# Ember Squad

This repo is the main copy of the game. It holds two versions with the same rules and numbers:

- **Web:** `index.html`. The "Ember Squad" artifact is a published copy of it, and the two should be identical.
- **Godot:** the project in `godot/`, made for Godot 4.5. Its own `README.md` explains the files and tests.

The artifact "Build Ember Squad in Godot" is a separate beginner course with a much smaller game. It is not this project.

## Making a change

1. Before editing, compare the live artifact with `index.html`. If the artifact is newer, bring it into the repo first so its changes aren't lost.
2. Work on `dev`. Change the web version, then make the same change in Godot, unless asked to do only one.
   - Numbers and card text: the tables in `index.html`, then `godot/data/game.json`.
   - Rules: `Rules` in `index.html`, then `godot/scripts/rules.gd`.
3. Check that both still run. `godot/tests/trace.gd` plays fights with fixed dice, so the same bot run on the web rules should give the same lines.
4. Update `PARITY.md` in the same commit if the two versions now differ, or no longer do.
5. Merge `dev` into `main` once the owner has approved it.
6. Publish that exact `index.html` to the existing artifact. Don't make a new artifact, and don't edit the artifact directly.

## Good to know

- `index.html` is one self-contained file with its art and sound embedded, so it is about 1.7 MB. Search it instead of reading it whole.
- The web rules are in the `Rules` object, which doesn't touch the page, so they can be tested without a browser.
- `game.json` holds card numbers after the first act's bonus. See `PARITY.md` before comparing them.
