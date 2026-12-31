# Triaxis Prototype (Godot 4)

A local prototype of the Triaxis rules, for two players on one device or one player against the computer. It plays three rule sets, chosen on the start panel before each game:

- **Standard v3.0 候選** (default): `../Triaxis_Game_Rulebook_v3.0.md`. Everything in v0.2 below, plus defensive encirclement: a Guard or Cannon may step between two enemy soldiers, and the enemy may take it with one of those soldiers on the very next move. **王者覺醒 / Sovereign Awakening** is a checkbox for v3.0 games (off by default): once a side's Guard is removed by an enemy attack, its General may also capture one step diagonally, like a cannon.
- **v0.2 對照（C6）**: `../Triaxis_Game_Rulebook_v0.2.md` as played. Protection needs the General next to the Guard; any two soldiers next to a Guard or Cannon encircle it (90° or 180°); throne support is counted before the General steps in, with the General included; as in v0.1, the enemy Guard must be gone before the throne can be taken (designer decision C6); tie-break stages are Normal and Sudden Death, 20 quiet moves each.
- **v0.1 對照**: `../Triaxis_Game_Rulebook_v0.1.md`, as the comparison baseline.

Rule interpretations are recorded in `../RULE_DECISIONS.md`. Each change is a separate switch in `rules/config.gd`; `Config.preset("v3.0")` and `Config.preset("v0.2")` build those rule sets and `Config.new()` is the v0.1 baseline.

Requires **Godot 4.5** (standard build, not .NET). Developed and tested with 4.5-stable.

## Play

Open `project.godot` in the Godot editor and press F5, or run:

```
godot --path TriAxis/prototype
```

The board opens in a **3D view**: left click picks a node, left or right drag orbits the camera, and the wheel zooms. "層距" pulls the layers apart and "顯示 上/中/下" makes one layer solid and clickable, so the centre node is easy to reach. The camera can also look up from below, and "等角" snaps to an isometric view. A piece that hides the hovered or selected node fades out.

The look follows `../Triaxis_Art_Direction_and_Visual_Design_v0.1.md`, with pieces upgraded to `../Triaxis_Piece_Design_Technical_Specification_v0.2.md`. The two sides are 赤方 (red jade, player 0) and 青方 (teal jade, player 1). Every piece is a sphere: soldier = polished solid jade without gold; cannon = small bright core, thin glass and fine gold inlay; guard = dark jade, thick glass and one broad gold inlay; general = the largest jade core with glass and two concentric gold inlays. The lattice is floating brass, and the throne is a brass gimbal. The backdrop is a world-locked 360-degree mountain-and-lake panorama with subtle water, mist and waterfall motion.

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

## Export a game record

"匯出 CSV" (next to 重新開始) and "匯出本局紀錄（CSV）" (on the end screen) save the game so far as a CSV file. There is one row per line of the game log, with columns for move number, phase, stage, side, action, bid amount, piece, from, to, removed pieces, piece counts and the log text, followed by analysis columns: rules version, match setup, no-progress count, Guard protection and throne block per side, throne support per side, encirclement angle and the result. The file is UTF-8 with a BOM, so Excel shows the Chinese text correctly. Secret appointments are written only after they are revealed.

## Test

```
godot --headless --path TriAxis/prototype --script res://tests/run_tests.gd
```

The command exits with 0 when every test passes. Tests cover each rule-correctness item in rulebook §13.1, plus 200 random deployments and 150 random full games that check board invariants.

`tests/ui_smoke.gd` drives the real UI through a whole game and saves screenshots. It needs a window, so run it without `--headless`:

```
godot --path TriAxis/prototype --script res://tests/ui_smoke.gd -- <screenshot_dir>
```

## Compare rule sets

```
godot --headless --path TriAxis/prototype --script res://tests/balance_bench.gd -- 40 1 A,B,C,D
```

Plays computer-vs-computer games with fixed seeds (here 40 per group at Normal level) for the groups in rulebook v3.0 §14: A = v0.2 (C6), B = v3.0, C = v3.0 with Sovereign Awakening, D = v0.2 with Sovereign Awakening; `v0.1` is also accepted. It prints result types, game length, how often Sudden Death is reached, the first-mover record, how the side that first lost its Guard fared, defensive rights created and used, and awakenings.

## Layout

| Path | Role |
|---|---|
| `rules/board.gd` | Lattice geometry: nodes, neighbours, lines, diagonals. Static functions only. |
| `rules/config.gd` | Tunable parameters (§12): piece counts, weights, protection ranges, no-progress limits. |
| `rules/game.gd` | The rules engine: phases, legal actions, captures, encirclement, auction, victory checks, tie-break stages. Has no dependency on Node or the UI. |
| `ui/main.gd`, `ui/cell.gd`, `ui/board3d.gd` | Hot-seat UI. Reads `legal_actions()` and calls `apply()` / `submit_appointment()`. Contains no rule logic. |
| `ui/palette.gd`, `ui/valley_sky.gdshader` | Shared palette and the panoramic valley shader: spherical mapping, seam/pole treatment, restrained motion and scenic contrast. |
| `assets/environment/sovereign_valley_v2.png` | Generated 2:1 environment panorama, based on the user's visual reference; see the adjacent provenance notes. |
| `ui/piece_visual.gd`, `ui/piece_*.gdshader` | Reusable jade/glass/gold piece visuals, shared geometry, instance-specific material fades and colour. |
| `io/csv_export.gd` | Writes `game.records` as CSV. |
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

## Continuous valley background

The generated panorama stays fixed in world direction while the existing camera orbits. `valley_sky.gdshader` handles the horizontal seam, smooth polar caps and a pole-preserving latitude warp so the usual downward camera angle still shows the valley. It adds small lake ripples, masked waterfall brightness movement and slow horizon mist; reduced motion freezes them all. High contrast dims the scenery, and a gentle central veil keeps the board readable.

`yaw_turns`, `horizon_drop` and `board_clearance` in that shader control orientation, framing and scenic contrast. This is a spherical distant environment, not navigable 3D terrain or a physically simulated lake. The generated texture is 1774×887, so fine details remain soft at large display sizes. [Background review, screenshots and limitations](../visual-review/background-v1/REVIEW.md).

```
godot --path TriAxis/prototype --script res://tests/background_review.gd -- <output_directory>
```
