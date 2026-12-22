shard_include("unithandler")
shard_include("grid_gm")
shard_include("army_gm")
shard_include("map_gm")
shard_include("build_gm")
shard_include("places_gm")
shard_include("lots_gm")
shard_include("path_gm")
shard_include("zones_gm")
shard_include("enemy_am")
shard_include("allies_am")
shard_include("threat_am")
shard_include("cover_am")
shard_include("blobs_am")
shard_include("eco_am")
shard_include("control_am")
shard_include("static_am")
shard_include("damage_am")
shard_include("scouted_am")
shard_include("buildings_tm")
shard_include("economy_tm")
shard_include("placement_tm")
shard_include("management_tm")
shard_include("tactic_tm")
shard_include("composition_tm")
shard_include("builders_tm")
shard_include("labs_tm")
shard_include("squads_tm")
shard_include("military_tm")
shard_include("debug_gm")
shard_include("schedule")

Profile.Install() --nothing with the profile off
--the calendar of the modules (ai.lua); without ai.lua, as in the specs of the modules, every module runs every frame
Schedule.Install(SGO and SGO.SCHEDULE or {}, DebugGM.LINES.schedule)

return {
	GridGM,
	ArmyGM,
	MapGM,
	BuildGM,
	PlacesGM,
	LotsGM,
	PathGM,
	ZonesGM,
	EnemyAM,
	AlliesAM,
	ThreatAM,
	CoverAM,
	BlobsAM,
	EcoAM,
	ControlAM,
	StaticAM,
	DamageAM,
	ScoutedAM,
	BuildingsTM,
	EconomyTM,
	PlacementTM,
	ManagementTM,
	TacticTM,
	CompositionTM,
	BuildersTM,
	LabsTM,
	SquadsTM,
	MilitaryTM,
	DebugGM,
	UnitHandler,
}
