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
