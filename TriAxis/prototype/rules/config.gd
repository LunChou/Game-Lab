## Tunable prototype parameters (rulebook §12). Both sides always share one config.
##
## Config.new() is the v0.1 baseline (rulebook v0.1 plus decisions C1–C5).
## Config.preset("v0.2") is the v0.2 candidate as played (rulebook v0.2 §0 + C6).
## Config.preset("v3.0") is the v3.0 Standard candidate (rulebook v3.0 §12.1):
## v0.2 plus defensive encirclement; Sovereign Awakening is a separate option.
## Each change is its own switch, so single changes can be tested alone.
extends RefCounted

const VERSIONS := ["v3.0", "v0.2", "v0.1"]
const VERSION_NAMES := {"v3.0": "Standard v3.0 候選", "v0.2": "v0.2 對照（C6）", "v0.1": "v0.1 對照"}

## Which preset this config came from; written to game records and CSV.
var version := "v0.1"

## Pieces each side places during deployment. The first placement is always the cannon.
var cannons_per_side := 1
var soldiers_per_side := 7

## Formation attack target (§4.2, decision C5). true: any enemy soldier on the
## board may be removed; false: only enemy soldiers orthogonally adjacent to the
## new line (rulebook v0.1 wording). Cannons are never targets during deployment.
var formation_any_target := true

## Auction weights (§3). The General can never be sacrificed.
var weight_soldier := 1
var weight_cannon := 2
var weight_guard := 3

## §9 encirclement angle. false (v0.1): the two soldiers must sit on
## different axes (90°). true (v0.2): any two soldiers orthogonally next to
## the target count, so 180° also works. The same rule decides which nodes a
## Guard or Cannon may not enter.
var encircle_any_angle := false

## §10.1 throne support. false (v0.1): counted after the General steps in, so
## only other friendly pieces count. true (v0.2): counted before the move,
## with the General itself included.
var throne_support_includes_general := false

## §10.1 Guard blocking the enemy throne. false (v0.1, and the v0.2 preset by
## the designer's decision): any living enemy Guard blocks. true (rulebook
## v0.2 proposal, off in every preset): only an enemy Guard that is
## orthogonally next to the throne and protected in the current stage blocks.
var guard_blocks_only_adjacent_protected := false

## v3.0 §8.2 defensive encirclement. false (v0.1, v0.2): a Guard or Cannon may
## not end its move on a node encircled by enemy soldiers. true (v3.0): it may,
## and the enemy gets one defensive capture right for the very next move.
var defensive_encirclement := false

## v3.0 §9 Sovereign Awakening (a new-game option, off by default). When a
## side's Guard is removed by an enemy attack in combat, that side's General
## gains the cannon's diagonal captures for the rest of the game. A Guard paid
## in the auction never triggers it.
var sovereign_awakening := false

## §11.2 tie-break stages. true (v0.1): Normal → Siege → Sudden Death.
## false (v0.2): Normal → Sudden Death, with no Siege stage.
var use_siege_stage := true

## Guard protection range per tie-break stage (§8, §11.2). -1 means no protection.
var protection_normal := 2
var protection_siege := 1
var protection_sudden_death := -1

## Consecutive no-progress single-player turns before advancing (§11.2).
var no_progress_normal := 40
var no_progress_siege := 20
var no_progress_sudden_death := 20

## A move may not create the Nth occurrence of an equivalent state (§11.1).
var forbidden_repetition := 3


## A config for a rules version: "v0.1", "v0.2" or "v3.0".
static func preset(name: String) -> RefCounted:
	var c = load("res://rules/config.gd").new()
	c.version = name
	if name == "v0.2":
		c.protection_normal = 1
		c.encircle_any_angle = true
		c.throne_support_includes_general = true
		# Rulebook v0.2 proposes a local Guard block; the designer kept the
		# v0.1 rule instead (2026-12-31): the enemy Guard must be gone first.
		c.guard_blocks_only_adjacent_protected = false
		c.use_siege_stage = false
		c.no_progress_normal = 20
		c.no_progress_sudden_death = 20
	if name == "v3.0":
		var base = preset("v0.2")
		base.version = "v3.0"
		base.defensive_encirclement = true
		return base
	return c


func placements_per_side() -> int:
	return cannons_per_side + soldiers_per_side
