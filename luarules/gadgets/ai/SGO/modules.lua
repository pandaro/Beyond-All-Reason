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
shard_include("eco_am")
shard_include("control_am")
shard_include("static_am")
shard_include("fronts_am")
shard_include("damage_am")
shard_include("scouted_am")
shard_include("signals_am")
shard_include("buildings_tm")
shard_include("economy_tm")
shard_include("placement_tm")
shard_include("management_tm")
shard_include("nanos_tm")
shard_include("forecast_tm")
shard_include("tactic_tm")
shard_include("static_tm")
shard_include("builders_tm")
shard_include("commander_tm")
shard_include("labs_tm")
shard_include("raider_tm")
shard_include("military_tm")
shard_include("air_tm")
shard_include("scout_tm")
shard_include("debug_gm")
shard_include("schedule")

--the units of the team: the behaviours of SGO act on events alone, so with the empty Update of AIBase the framework leaves
--the units out of the round of every frame (ShardAI:BuildHandlers)
local SgoUnitHandler = class(UnitHandler)
SgoUnitHandler.Update = AIBase.Update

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
	EcoAM,
	ControlAM,
	StaticAM,
	FrontsAM,
	DamageAM,
	ScoutedAM,
	SignalsAM,
	BuildingsTM,
	EconomyTM,
	PlacementTM,
	ManagementTM,
	NanosTM,
	ForecastTM,
	TacticTM,
	StaticTM,
	BuildersTM,
	CommanderTM,
	LabsTM,
	RaiderTM,
	MilitaryTM,
	AirTM,
	ScoutTM,
	DebugGM,
	SgoUnitHandler,
}
