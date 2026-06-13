class_name WeaponDB
extends RefCounted
## Static weapon definitions. Hitscan stats tuned for snappy 1v1 duels.

static func all() -> Array[Dictionary]:
	return [
		{
			"id": "ar", "name": "ASSAULT RIFLE",
			"damage": 22.0, "rpm": 600.0, "mag": 30, "reserve": 120,
			"pellets": 1, "spread_deg": 0.9, "ads_spread_deg": 0.25,
			"move_spread_deg": 1.6, "recoil": Vector2(0.35, 1.1),
			"reload_time": 1.9, "auto": true,
			"range_full": 30.0, "range_zero": 70.0, "falloff_min": 0.55,
			"headshot_mult": 1.7, "ads_fov": 55.0,
			"tracer_color": Color(0.75, 0.45, 1.0),
			"sound": "res://audio/shot_ar.wav",
			"tint": Color(0.62, 0.35, 0.95),
		},
		{
			"id": "shotgun", "name": "PUMP SHOTGUN",
			"damage": 9.5, "rpm": 68.0, "mag": 5, "reserve": 30,
			"pellets": 9, "spread_deg": 3.4, "ads_spread_deg": 2.4,
			"move_spread_deg": 4.2, "recoil": Vector2(0.8, 3.4),
			"reload_time": 2.4, "auto": false,
			"range_full": 9.0, "range_zero": 26.0, "falloff_min": 0.2,
			"headshot_mult": 1.5, "ads_fov": 62.0,
			"tracer_color": Color(1.0, 0.62, 0.2),
			"sound": "res://audio/shot_shotgun.wav",
			"tint": Color(0.85, 0.45, 0.18),
		},
		{
			"id": "smg", "name": "SMG",
			"damage": 14.0, "rpm": 920.0, "mag": 35, "reserve": 140,
			"pellets": 1, "spread_deg": 1.5, "ads_spread_deg": 0.7,
			"move_spread_deg": 2.0, "recoil": Vector2(0.45, 0.8),
			"reload_time": 1.6, "auto": true,
			"range_full": 16.0, "range_zero": 42.0, "falloff_min": 0.45,
			"headshot_mult": 1.5, "ads_fov": 60.0,
			"tracer_color": Color(0.2, 0.95, 0.75),
			"sound": "res://audio/shot_smg.wav",
			"tint": Color(0.16, 0.8, 0.55),
		},
		{
			"id": "sniper", "name": "SNIPER RIFLE",
			"damage": 105.0, "rpm": 42.0, "mag": 5, "reserve": 20,
			"pellets": 1, "spread_deg": 2.2, "ads_spread_deg": 0.02,
			"move_spread_deg": 4.0, "recoil": Vector2(1.2, 4.5),
			"reload_time": 2.8, "auto": false,
			"range_full": 999.0, "range_zero": 999.0, "falloff_min": 1.0,
			"headshot_mult": 1.9, "ads_fov": 24.0,
			"scope": true,
			"tracer_color": Color(1.0, 0.85, 0.35),
			"sound": "res://audio/shot_sniper.wav",
			"tint": Color(0.9, 0.72, 0.25),
		},
	]

static func falloff(def: Dictionary, dist: float) -> float:
	if dist <= def.range_full:
		return 1.0
	if dist >= def.range_zero:
		return def.falloff_min
	var t: float = (dist - def.range_full) / (def.range_zero - def.range_full)
	return lerpf(1.0, def.falloff_min, t)
