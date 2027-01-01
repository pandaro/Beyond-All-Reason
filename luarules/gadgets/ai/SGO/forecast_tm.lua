shard_include("toolbox")
shard_include("debug_gm")

--what is expected of a choice before it is made, and how it went (order 148, pandaro): one module for all the forecasts. It
--only answers: it chooses nothing and gives no order, who decides stays where it is and asks it, or tells it what happens. It
--has no turn of its own. The counts it goes by stay where they are, one for each question: ControlAM:LocalRatio and
--ArmyShare, EnemyAM:MeetPoint and KnownMetal, TacticTM:readAt. Its files:
--  forecast_exchange.lua: the exchange of a push and of a fight on the line (lines forecast, pushlook);
--  forecast_target.lua: the target of a push with the exchange in its vote (targetways);
--  forecast_incoming.lua: the enemy groups that come to our line (incoming);
--  forecast_crossing.lua: who passes the line of the enemy toward us (crossing);
--  forecast_labs.lua: the share of the army while the level 2 is made (t2gap);
--  forecast_builders.lua: the place and the road of a builder (placelook);
--  forecast_raiders.lua: where the group of raiders meets a leak (intercept);
--  forecast_leaks.lua: the leak that other rules would choose, how a chase went (leakvote, chase);
--  forecast_need.lua: how much metal of raiders the leaks will ask for (leakneed);
--  forecast_towers.lua: the tower of a smaller vote (towersmall).
--With the black box off none of them counts anything, but the exchange, for the start of a push goes by its correction, and
--with RaiderTM.LEAK_QUOTA the leaks, that the quota of the raiders is made of
ForecastTM = class(Module)

function ForecastTM:Name()
	return "ForecastTM"
end

function ForecastTM:internalName()
	return "forecasttm"
end

function ForecastTM:Scope()
	return "team"
end

function ForecastTM:Init()
	self.teamId = self.ai.id ---@type integer
	self:initExchange()
	self:initTarget()
	self:initIncoming()
	self:initCrossing()
	self:initGap()
	self:initMeet()
	self:initLeakVote()
	self:initNeed()
end

--the one way an estimate learns from how it went: half of what it was and half of the last one, all of it the first time
function ForecastTM.Corrected(before, last)
	return before and (before + last) / 2 or last
end

--the part of the army of the enemy known that was found, 1 at most; with none known, 1 if any was: what the memory of the
--pushes (TacticTM:pushLearns) and the one of the raids (RaiderTM:raidLearns) learn
function ForecastTM.PartFound(found, known)
	return found < known and found / known or found > 0 and 1 or 0
end

shard_include("forecast_exchange")
shard_include("forecast_target")
shard_include("forecast_incoming")
shard_include("forecast_crossing")
shard_include("forecast_labs")
shard_include("forecast_builders")
shard_include("forecast_raiders")
shard_include("forecast_leaks")
shard_include("forecast_need")
shard_include("forecast_towers")
