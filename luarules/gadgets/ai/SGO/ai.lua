shard_include("profile") --first: the count of the calls to the engine starts before the other files

SGO = class(ShardAI)

--the turns of the scheduler of the framework (shard_runtime/loader/scheduler.lua): none. Every module gets Update in
--every frame, and the modules of SCHEDULE run in the frames of their period (schedule.lua)
SGO.MScheduler = {}

--the calendar of the modules: the module, the method that runs, the period in frames (from 15 up). A module can have
--more entries; a module out of the table runs every frame
SGO.SCHEDULE = {
	{ "EnemyAM", "Update", 57 },
	{ "AlliesAM", "Update", 57 },
	{ "ThreatAM", "Update", 57 },
	{ "BlobsAM", "Update", 57 },
	{ "EcoAM", "Update", 57 },
	{ "ControlAM", "Update", 57 },
	{ "StaticAM", "Update", 57 },
	{ "DamageAM", "Update", 57 },
	{ "ScoutedAM", "Update", 57 },
	{ "EconomyTM", "Update", 57 },
	{ "PlacementTM", "Update", 57 },
	{ "TacticTM", "Update", 57 },
	{ "BuildersTM", "Update", 57 },
	{ "LabsTM", "Update", 57 },
	{ "MilitaryTM", "Plan", 57 },
	{ "MilitaryTM", "React", 57 },
}

SGO.BScheduler = {}

function SGO:Name()
	return "SGO"
end

function SGO:internalName()
	return "sgo"
end
