shard_include("profile") --first: the count of the calls to the engine starts before the other files
shard_include("air_switch")

SGO = class(ShardAI)

--no module in the turns of the framework: every module gets Update in every frame, and the modules of SCHEDULE run in
--the frames of their period (schedule.lua)
SGO.MScheduler = {}

--the calendar of the modules: the module, the method that runs, the period in frames (from 8 up). A module can have
--more entries; a module out of the table runs every frame. One pace for all but the hunt and the look of the dgun, the
--turn of the 8v8 (Schedule.STEP), the phases one after the other
SGO.SCHEDULE = {
	{ "EnemyAM", "Update", 57 },
	{ "EnemyAM", "UpdateThreat", 57 },
	{ "EnemyAM", "UpdateBlobs", 57 },
	{ "AlliesAM", "Update", 57 },
	{ "EcoAM", "Update", 57 },
	{ "ControlAM", "Update", 57 },
	{ "StaticAM", "Update", 57 },
	{ "DamageAM", "Update", 57 },
	{ "ScoutedAM", "Update", 57 },
	{ "EconomyTM", "Update", 57 },
	{ "ManagementTM", "Update", 57 },
	{ "TacticTM", "Update", 57 },
	{ "BuildersTM", "Update", 57 },
	{ "RaiderTM", "Hunt", 15 }, --@tune 8 30 frames: the hunters follow an enemy that turns
	{ "ScoutTM", "Alarms", 15 }, --@tune 8 30 frames: a scout leaves a new danger
	{ "CommanderTM", "LookDgun", 8 }, --@tune 8 15 frames: an enemy in the range of the dgun is not waited for
	{ "LabsTM", "Update", 57 },
	{ "RaiderTM", "Update", 57 },
	{ "MilitaryTM", "Plan", 57 },
	{ "MilitaryTM", "React", 57 },
	{ "AirTM", "Update", 57 },
	{ "ScoutTM", "Update", 57 },
}
if AirSwitch.ON then
	table.insert(SGO.SCHEDULE, { "AirTM", "Hunt", 15 }) --as RaiderTM:Hunt; the last: the phases of the others do not move
end

function SGO:Name()
	return "SGO"
end

function SGO:internalName()
	return "sgo"
end
