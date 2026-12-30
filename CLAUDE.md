# Ember Squad

This repo is the main copy of the game. There are two others:

- **The "Ember Squad" artifact** is a published copy of `index.html`. The two should be identical.
- **The Godot version** is a separate, smaller game that shares rules and numbers. Its project belongs in `godot/` once it is added.

## Changing the web game

1. Before editing, compare the live artifact with `index.html`. If the artifact is newer, bring it into the repo first so its changes aren't lost.
2. Edit `index.html` on `dev` and check that it runs.
3. Commit, then merge `dev` into `main` once the owner has approved it.
4. Publish that exact `index.html` to the existing artifact. Don't make a new artifact, and don't edit the artifact directly.

## Keeping Godot in step

- When a change touches something in `PARITY.md`, update that file in the same commit.
- If it changes a number listed under "Numbers that should match", say that `data.gd` needs the same change.
- Don't add web features to Godot unless asked. The smaller scope is intentional: it is a project for learning Godot.

## Good to know

- `index.html` is one self-contained file with its art and sound embedded, so it is about 1.7 MB. Search it instead of reading it whole.
- The rules are in the `Rules` object, which doesn't touch the page, so they can be tested without a browser.
