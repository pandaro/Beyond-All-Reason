shard_include("profile") --first: the count of the calls to the engine starts before the other files

SGO = class(ShardAI)

--the turns of the scheduler of the framework (shard_runtime/loader/scheduler.lua): none. Every module gets Update in
--every frame, and the modules of SCHEDULE run in the frames of their period (schedule.lua)
SGO.MScheduler = {}

--the calendar of the modules: the module, the method that runs, the period in frames (from 15 up). A module can have
--more entries; a module out of the table runs every frame
SGO.SCHEDULE = {
	{ "EnemyAM", "Update", 15 },
	{ "AlliesAM", "Update", 30 },
	{ "ThreatAM", "Update", 30 },
	{ "BlobsAM", "Update", 15 },
	{ "EcoAM", "Update", 150 },
	{ "ControlAM", "Update", 60 },
	{ "StaticAM", "Update", 60 },
	{ "DamageAM", "Update", 30 },
	{ "ScoutedAM", "Update", 30 },
	{ "EconomyTM", "Update", 30 },
	{ "PlacementTM", "Update", 60 },
	{ "TacticTM", "Update", 60 },
	{ "BuildersTM", "Update", 30 },
	{ "LabsTM", "Update", 30 },
	{ "MilitaryTM", "Plan", 60 },
	{ "MilitaryTM", "React", 15 },
}

SGO.BScheduler = {}

function SGO:Name()
	return "SGO"
end

function SGO:internalName()
	return "sgo"
end
