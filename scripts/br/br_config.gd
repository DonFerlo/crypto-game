class_name BrConfig
extends RefCounted
## Battle-royale variant parameters (spec §1/§6). One mode, two configs:
## Mini Royale ships first; Duelverse Island reuses everything with bigger
## numbers in BR-5.

var map_size := 200.0
var max_players := 8
var drop_height := 150.0
## Per phase: [wait s, shrink s, end radius m, damage/s]
var zone_table: Array = [
	[35.0, 40.0, 70.0, 1.0],
	[25.0, 35.0, 40.0, 3.0],
	[20.0, 30.0, 18.0, 6.0],
	[15.0, 25.0, 0.0, 12.0],
]

static func mini() -> BrConfig:
	return BrConfig.new()  # defaults ARE the mini config

## Battle Royale: Duelverse Island, 16 players, ~12-minute timetable (spec §6).
static func full() -> BrConfig:
	var c := BrConfig.new()
	c.map_size = 400.0
	c.max_players = 16
	c.zone_table = [
		[50.0, 60.0, 140.0, 1.0],
		[40.0, 50.0, 90.0, 2.0],
		[35.0, 40.0, 55.0, 4.0],
		[30.0, 35.0, 30.0, 7.0],
		[25.0, 30.0, 12.0, 10.0],
		[20.0, 30.0, 0.0, 15.0],
	]
	return c

static func by_variant(variant: String) -> BrConfig:
	return BrConfig.full() if variant == "full" else BrConfig.mini()

## The map each variant plays on. Maps are class-built, so client and server
## agree on geometry by construction. Defaults to the tropical maps (Tropic Atoll
## mini / Duelverse Archipelago full); set DUELVERSE_BR_MAP=neon to play the
## original neon-night maps (kept for tests/dev).
func make_map() -> BrMapKit:
	if str(OS.get_environment("DUELVERSE_BR_MAP")) == "neon":
		return DuelverseIsland.new() if max_players > 8 else NeonBasin.new()
	return DuelverseArchipelago.new() if max_players > 8 else TropicAtoll.new()
