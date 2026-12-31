# Triaxis Prototype (Godot 4)

A local two-player (hot-seat) prototype of the Triaxis Standard v0.1 rules. The rules come from `../Triaxis_Game_Rulebook_v0.1.md`; rule interpretations are recorded in `../RULE_DECISIONS.md`.

Requires **Godot 4.5** (standard build, not .NET). Developed and tested with 4.5-stable.

## Play

Open `project.godot` in the Godot editor and press F5, or run:

```
godot --path TriAxis/prototype
```

The board opens in a **3D view**: left click picks a node, left or right drag orbits the camera, and the wheel zooms. "層距" pulls the layers apart and "顯示 上/中/下" makes one layer solid and clickable, so the centre node is easy to reach. The camera can also look up from below, and "等角" snaps to an isometric view. A piece that hides the hovered or selected node fades out.

The look follows `../Triaxis_Art_Direction_and_Visual_Design_v0.1.md`, with pieces upgraded to `../Triaxis_Piece_Design_Technical_Specification_v0.2.md`. The two sides are 赤方 (red jade, player 0) and 青方 (teal jade, player 1). Every piece is a sphere: soldier = polished solid jade without gold; cannon = small bright core, thin glass and fine gold inlay; guard = dark jade, thick glass and one broad gold inlay; general = the largest jade core with glass and two concentric gold inlays. The lattice is floating brass, and the throne is a brass gimbal. The backdrop is a procedural ink-wash valley.

The v0.2 materials were verified on **Godot 4.8 / Compatibility**. They use shared sphere geometry, object-space mineral noise, one glass shell per non-soldier, and view-normal gold bands that stay concentric when orbiting. Glass uses a Fresnel/reflection approximation, without screen refraction or bloom. Sizes, core ratios, glass opacity and inlay widths are centralized in `ui/piece_visual.gd`; materials are in `piece_jade.gdshader` and `piece_glass.gdshader`. See [visual review and limitations](../visual-review/v0.2/REVIEW.md).

The right panel has display settings: 陣營辨識 (ring, brightness or colour only, so sides are not told apart by colour alone), 棋子文字 (piece glyphs), 高對比配色 (high contrast) and 減少動態 (reduced motion).

The "2D 三平面" button switches to three flat 3×3 layers (z = +1, 0, -1). Within a layer, x runs left to right and y runs top to bottom. A node is orthogonally adjacent to the node with the same (x, y) in the next layer. Both views show the same game, so you can switch at any time.

## Playing against the computer

The start panel defaults to **對電腦** (against the computer). Pick a difficulty and your side, then choose who deploys first.

| Level | How it plays |
|---|---|
| 簡單 Easy | Random legal moves, but always takes a winning throne move and usually a capture. |
| 普通 Normal | Scores every move one ply ahead and avoids leaving pieces to be captured. Bids at most 1 in the auction. |
| 困難 Hard | Alpha-beta search with iterative deepening and a capture-only quiescence search, about 1.5 s per move. |

The computer thinks on a worker thread, so the window stays responsive. It works on `game.clone(bot_player)`, a copy that hides your secret appointment, and only ever returns an action from `legal_actions()`. Its last move is marked with a lilac halo. Choose **雙人對戰** for two people on one device.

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
| `ui/main.gd`, `ui/cell.gd`, `ui/board3d.gd` | Hot-seat UI. Reads `legal_actions()` and calls `apply()` / `submit_appointment()`. Contains no rule logic. |
| `ui/palette.gd`, `ui/valley_sky.gdshader` | Shared colour palette (normal and high contrast) and the procedural valley backdrop shader. |
| `ui/piece_visual.gd`, `ui/piece_*.gdshader` | Reusable jade/glass/gold piece visuals, shared geometry, instance-specific material fades and colour. |
| `ai/bot.gd` | Computer opponent (Easy / Normal / Hard). Uses only the engine's public queries, `clone()` and `apply_trusted()`. |
| `tests/` | Headless rule tests and the UI smoke test. |

### Engine API in brief

```gdscript
var g := Game.new()            # optionally Game.new(config)
g.new_game(first_deployer)     # 0 = 赤方, 1 = 青方
g.legal_actions()              # Array of action dictionaries for g.current_player
g.apply(action)                # false + g.last_error if illegal
g.submit_appointment(player, general_id, guard_id)  # secret; reveals when both are in
g.phase / g.winner / g.result / g.event_log
```

Each combat action is a fully resolved move: `{type: "move", piece, to, capture, encircle, throne}`. A move that has several possible encirclement targets appears once per target, so a UI never has to resolve a rule itself.

## Piece visual review

Run the display-only fixture with a rendering window to save four board angles, layer/state checks, eight-role comparisons, high contrast, grayscale and the supplied reference side by side:

```
godot --path TriAxis/prototype --script res://tests/visual_review.gd -- <output_directory>
```

It uses production visuals and lighting, checks node picking and material fading, and does not instantiate or change game rules. The reference comparison loads `../ChatGPT Image Dec 24, 2026, 03_57_36 PM.png` directly.
