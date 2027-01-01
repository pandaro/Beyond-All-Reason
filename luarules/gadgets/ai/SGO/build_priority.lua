shard_include("order_queue")

--the priority of who builds, of the game (unit_builder_priority.lua), as its behaviour gives it (BuildersB, LabsB): high,
--as every unit is born, or low: it builds only with what the high ones leave. Its command is a state: it never goes in the
--queue of the unit, so it drops no order. Who has which one is for ManagementTM (management_priority.lua). A nano turret
--has none of this (order 152, pandaro)
BuildPriority = {}

local CMD_PRIORITY = GameCMD and GameCMD.PRIORITY
local RULES_PARAM = "builderPriority" --where the game writes the last one given to the unit, 0 low; nil: never given
local LOW, HIGH = { 0 }, { 1 } ---@type integer[], integer[] the parameters of the command

local spGetUnitRulesParam = Spring.GetUnitRulesParam

--at the Init of the behaviour: the one that the unit has. A unit given keeps the one of its old team
function BuildPriority.Born(behaviour)
	behaviour.lowPriority = spGetUnitRulesParam(behaviour.id, RULES_PARAM) == LOW[1] ---@type boolean
end

function BuildPriority.Give(behaviour, low) --one order, only if the unit has the other
	if behaviour.lowPriority == low or not CMD_PRIORITY then
		return
	elseif behaviour.game:GiveOrder(behaviour.id, CMD_PRIORITY, low and LOW or HIGH, 0, "1-1") then
		behaviour.lowPriority = low
	else
		OrderQueue.Refused(behaviour.ai, behaviour:Name(), behaviour.id, CMD_PRIORITY, 1)
	end
end
