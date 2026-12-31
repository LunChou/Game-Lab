# Triaxis Prototype (Godot 4)

A local two-player (hot-seat) prototype of the Triaxis Standard v0.1 rules. The rules come from `../Triaxis_Game_Rulebook_v0.1.md`; rule interpretations are recorded in `../RULE_DECISIONS.md`.

Requires **Godot 4.5** (standard build, not .NET). Developed and tested with 4.5-stable.

## Play

Open `project.godot` in the Godot editor and press F5, or run:

```
godot --path TriAxis/prototype
```

The board is shown as three 3×3 layers (z = +1, 0, -1). Within a layer, x runs left to right and y runs top to bottom. A node is orthogonally adjacent to the node with the same (x, y) in the next layer.

## Test

```
godot --headless --path TriAxis/prototype --script res://tests/run_tests.gd
```

The command exits with 0 when every test passes. Tests cover each rule-correctness item in rulebook §13.1, plus 200 random deployments and 150 random full games that check board invariants.

`tests/ui_smoke.gd` drives the real UI through a whole game and saves screenshots. It needs a window, so run it without `--headless`:

```
godot --path TriAxis/prototype --script res://tests/ui_smoke.gd -- <screenshot_dir>
```

## Layout

| Path | Role |
|---|---|
| `rules/board.gd` | Lattice geometry: nodes, neighbours, lines, diagonals. Static functions only. |
| `rules/config.gd` | Tunable parameters (§12): piece counts, weights, protection ranges, no-progress limits. |
| `rules/game.gd` | The rules engine: phases, legal actions, captures, encirclement, auction, victory checks, tie-break stages. Has no dependency on Node or the UI. |
| `ui/main.gd`, `ui/cell.gd` | Hot-seat UI. Reads `legal_actions()` and calls `apply()` / `submit_appointment()`. Contains no rule logic. |
| `tests/` | Headless rule tests and the UI smoke test. |

### Engine API in brief

```gdscript
var g := Game.new()            # optionally Game.new(config)
g.new_game(first_deployer)     # 0 = Red, 1 = Blue
g.legal_actions()              # Array of action dictionaries for g.current_player
g.apply(action)                # false + g.last_error if illegal
g.submit_appointment(player, general_id, guard_id)  # secret; reveals when both are in
g.phase / g.winner / g.result / g.event_log
```

Each combat action is a fully resolved move: `{type: "move", piece, to, capture, encircle, throne}`. A move that has several possible encirclement targets appears once per target, so a UI never has to resolve a rule itself.
