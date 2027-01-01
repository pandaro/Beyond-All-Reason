--who builds first when the metal is not enough for all (order 152, pandaro), methods of ManagementTM: the priority of the
--game for who builds, high or low (build_priority.lua), nothing between. The behaviour gives the order, only when it
--changes. Looked at in the turn of ManagementTM, from the end of the opening; with the opening open again all high.
--By the metal alive of the team (AlliesAM:LivingMetal), army against economy, equal is neither:
--  eco        the builders of level 1 of the post eco: low with more economy than army, all together
--  labs       every lab finished: low with more army than economy
--  expansion  the expanders of level 1, and
--  t2         every builder of level 2, whatever its post: low with no extractor left to make or to upgrade
--             (PlacementTM:MexLeft)
--  other      the commander, the static and the helpers of level 1, the engineers: always high
--Above all of them: with a lab of ours of level 2 or 3 under way all are low, the commander, the expanders and the labs
--too, but who builds that lab and who helps it. The nano turrets are never touched: always high. The T1 labs wait for
--the advanced lab as before (LabsTM:T1LabsHeld)
local PRIORITIES = 1 --@tune 0 1 1: on; off no command is given

function ManagementTM:initPriorities()
	self.PRIORITIES = PRIORITIES > 0 ---@type boolean
	self.LAB_YARDS = {} ---@type table<integer, true?> unit ID of our labs of level 2 or 3 under way, at the last turn
end

--our labs of level 2 or 3 under way, in LAB_YARDS: the highest level, 0 without one
function ManagementTM:lookLabYards()
	local YARDS, level = self.LAB_YARDS, 0
	for unitID in pairs(YARDS) do
		YARDS[unitID] = nil
	end
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "UNFINISHED")) do
		if CARD.UNIT.isFactory and LotsGM.IsAdvanced(CARD.UNIT) then
			YARDS[CARD.id] = true
			level = math.max(level, LotsGM.IsT3(CARD.UNIT) and 3 or 2)
		end
	end
	return level
end

local function groupOf(builder)
	if builder.isCommander or builder.engineer then
		return "other"
	elseif LotsGM.IsAdvanced(builder.UNIT) then
		return "t2"
	end
	return (builder.post == "eco" or builder.post == "expansion") and builder.post or "other"
end

--the builder makes one of LAB_YARDS or helps it: its building, the one that it guards, or the one of the builder that it
--guards
local function atLabYard(self, builder)
	local target = builder.buildingID or builder.leaderID
	local leader = self.ai.builderstm.BUILDERS[target or 0]
	target = leader and leader.buildingID or target
	return self.LAB_YARDS[target or 0] == true
end

--the rule of the group out of a lab under way (see the top)
local function lowBySide(self, group, builder, army, economy)
	if group == "eco" then
		return army < economy
	elseif group == "labs" then
		return army > economy
	end
	return group ~= "other" and not self.ai.placementtm:MexLeft(builder)
end

function ManagementTM:priorityTurn()
	if not self.PRIORITIES then
		return
	end
	local army, economy = self.ai.alliesam:LivingMetal(self.teamId)
	local level = self:lookLabYards()
	local rules = self:OpeningOver()
	local gift = self.ai.labstm.T2.GIFT.unitID --on its way to an ally: high (BuildersB:GiveTo)
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if builder.ready and builder.id ~= gift then
			local group, low = groupOf(builder), false
			if rules and level > 0 then
				low = not atLabYard(self, builder)
			elseif rules then
				low = lowBySide(self, group, builder, army, economy)
			end
			BuildPriority.Give(builder, low)
		end
	end
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if rec.ready then
			BuildPriority.Give(rec.b, rules and (level > 0 or lowBySide(self, "labs", nil, army, economy)))
		end
	end
end
