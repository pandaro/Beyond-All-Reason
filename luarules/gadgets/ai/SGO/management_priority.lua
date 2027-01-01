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

local GROUPS = { "eco", "expansion", "t2", "labs", "other" } ---@type string[] in the order of the line priority
local PARITY = 0.5 --the part of the army with as much army as economy, written without either

local spGetGameFrame = Spring.GetGameFrame

function ManagementTM:initPriorities()
	self.PRIORITIES = PRIORITIES > 0 ---@type boolean
	self.LAB_YARDS = {} ---@type table<integer, true?> unit ID of our labs of level 2 or 3 under way, at the last turn
	self.PRIORITY_ALL, self.PRIORITY_LOW = {}, {} ---@type table<string, integer>, table<string, integer> group -> how many, and low
	self.PRIORITY_STATE = {} ---@type table<string, string> group -> high, low, or part: some of them low
	self.priorityFrame = 0 ---@type integer the frame of the last line priority
	for _, group in ipairs(GROUPS) do
		self.PRIORITY_STATE[group] = "high"
	end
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

function ManagementTM:givePriority(group, behaviour, low)
	self.PRIORITY_ALL[group] = self.PRIORITY_ALL[group] + 1
	self.PRIORITY_LOW[group] = self.PRIORITY_LOW[group] + (low and 1 or 0)
	if self.PRIORITIES then
		BuildPriority.Give(behaviour, low)
	end
end

function ManagementTM:priorityTurn()
	if not self.PRIORITIES and not DebugGM.BLACKBOX then
		return
	end
	for _, group in ipairs(GROUPS) do
		self.PRIORITY_ALL[group], self.PRIORITY_LOW[group] = 0, 0
	end
	local army, economy = self.ai.alliesam:LivingMetal(self.teamId)
	local level = self:lookLabYards()
	local rules = self.PRIORITIES and self:OpeningOver()
	local gift = self.ai.labstm.T2.GIFT.unitID --on its way to an ally: high (BuildersB:GiveTo)
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if builder.ready and builder.id ~= gift then
			local group, low = groupOf(builder), false
			if rules and level > 0 then
				low = not atLabYard(self, builder)
			elseif rules then
				low = lowBySide(self, group, builder, army, economy)
			end
			self:givePriority(group, builder, low)
		end
	end
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if rec.ready then
			self:givePriority("labs", rec.b, rules and (level > 0 or lowBySide(self, "labs", nil, army, economy)))
		end
	end
	if DebugGM.BLACKBOX then
		self:priorityLines(army, economy, level)
	end
end

-- the black box

local function whyOf(self, group, army, economy, level) --what decides for the group now
	if not self:OpeningOver() then
		return "opening"
	elseif level > 0 then
		return "lab" .. level
	elseif group == "eco" or group == "labs" then
		return army < economy and "economy" or army > economy and "army" or "even"
	end
	return group == "other" and "rule" or "mex"
end

--"[SGO bb] <frame> <team> prioritychange group=eco from=high to=low why=economy low=2/2 army=900 economy=2100" when a
--group changes: high, low, or part (some of them low); why: economy, army (there is more of it), even, mex (the
--extractors left), lab2 or lab3 (one under way), rule (always high), opening (open again); how many are low, of how many.
--"[SGO bb] <frame> <team> priority army=900 economy=2100 share=0.30 eco=2/2 expansion=0/3 t2=1/2 labs=0/2 other=0/4
--lab=0" a minute: the metal alive and the part of the army (0.50: as much of each), the low ones of each group, the
--level of our lab of level 2 or 3 under way, 0 without one. This one with PRIORITIES off too
function ManagementTM:priorityLines(army, economy, level)
	local frame, ALL, LOW, STATE = spGetGameFrame(), self.PRIORITY_ALL, self.PRIORITY_LOW, self.PRIORITY_STATE
	for _, group in ipairs(GROUPS) do
		local all, low = ALL[group], LOW[group]
		local state = low == 0 and "high" or low == all and "low" or "part"
		if all > 0 and state ~= STATE[group] then
			local text = "group=%s from=%s to=%s why=%s low=%d/%d army=%d economy=%d"
			local why = whyOf(self, group, army, economy, level)
			text = string.format(text, group, STATE[group], state, why, low, all, army, economy)
			STATE[group] = state
			DebugGM.BB(frame, self.teamId, "prioritychange", text)
		end
	end
	if frame < self.priorityFrame + Toolbox.MINUTE then
		return
	end
	self.priorityFrame = frame
	local share = army + economy > 0 and army / (army + economy) or PARITY
	local text = string.format("army=%d economy=%d share=%.2f", army, economy, share)
	for _, group in ipairs(GROUPS) do
		text = string.format("%s %s=%d/%d", text, group, LOW[group], ALL[group])
	end
	DebugGM.BB(frame, self.teamId, "priority", text .. " lab=" .. level)
end
