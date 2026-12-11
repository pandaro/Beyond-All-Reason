shard_include("profile") --first: the count of the calls to the engine starts before the other files

SGO = class(ShardAI)

-- the modules and the behaviours that run in turns, one a frame (shard_runtime/loader/scheduler.lua)
SGO.MScheduler = {
	"EnemyAM",
	"AlliesAM",
	"ThreatAM",
	"BlobsAM",
	"EcoAM",
	"ControlAM",
	"StaticAM",
	"DamageAM",
	"ScoutedAM",
	"EconomyTM",
	"PlacementTM",
	"TacticTM",
	"BuildersTM",
	"LabsTM",
	"MilitaryTM",
}

SGO.BScheduler = {}

function SGO:Name()
	return "SGO"
end

function SGO:internalName()
	return "sgo"
end
