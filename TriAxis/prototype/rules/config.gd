## Tunable prototype parameters (rulebook §12). Both sides always share one config.
extends RefCounted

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


func placements_per_side() -> int:
	return cannons_per_side + soldiers_per_side
