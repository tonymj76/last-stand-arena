# Last Stand Arena

Top-down wave survival shooter for 1–4 players, built with Godot 4.7.

- Play solo, or host a room and share its 4-letter code.
- Five waves; score for kills and cleared waves; coin reward at the end of a match.

## First-time setup

After cloning, build Godot's import cache once. The game and the tests will not load
without it.

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

Then run the tests:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- --suite=unit
```

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- --suite=known_issues
```

See [docs/TECHNICAL_REQUIREMENTS.md](docs/TECHNICAL_REQUIREMENTS.md) for the
architecture, how to run the game and tests from a terminal, and the open known issues.
