--the orders (the user, 9 December 2026): the orders of StrategyAM to the team (Orders) and the towers of a role under its
--LAB_MIN are strong options of TacticTM, the option order: a builder of ours that builds what an order asks (OrderDef)
--makes it where PlacementTM says (OrderPlace), and the order is closed (StrategyAM:Close) when its building is finished. The
--weight of the option is of the level of the first order a builder may do (ORDER_WEIGHTS). An urgent order not started
--is the first job of the builders that may do it; started, it stops every other spending until it is funded
--(EconomyTM:Blocked); hold keeps the antiair at its least
--(PlacementTM:SetAir). Out: the attacks (raid, bomb, sweep), for the actuators, and the experimental units, that a lab SGO
--does not run would make
local LEVEL_RANK = { urgent = 1, high = 2, normal = 3, hold = 4 } ---@type table<string, integer> the first first (was of StrategyAM)

--TEMPORARY, all the numbers
---@type table<string, number> lab:t2, the highest else, 2.5
local ORDER_WEIGHTS = { urgent = 6, high = 3, normal = 1.5 }
local ROLE_TOWER_FLAG = 10 --@tune 5 20 a tower of a role under its LAB_MIN for every so many points of its flag
local FAIL_FRAMES = 900 --@tune 450 1800 frames an order that found no place is not tried again
--order 35, the reaction to the air of StrategyAM back for the team: without enemies in the air seen for so long, the
--antiair holds at its least
local NO_AIR_MINUTES = 10 --@tune 5 20
--the kinds of the orders that a building does: antiair (light or heavy), defence (by type), intrusion, the big projects
--and the long range cannon of an economy far away
local BUILT = { antiair = true, defence = true, intrusion = true, bigProject = true, lrpc = true } ---@type table<string, boolean>

local spGetGameFrame = Spring.GetGameFrame

local INPUTS = TacticTM.INPUTS

function TacticTM:initOrders()
	self.ORDER_JOBS = {} ---@type table[] the orders that a building does, the first to do first: of StrategyAM and of the role
	self.jobCount = 0 ---@type integer
	--key -> the builder that goes to do it (builderId, defId), then its building (unitID); one with no place is in the
	--trace (FAILED, kind order) instead
	self.ORDER_STATE = {} ---@type table<string, table?>
	--the orders of the roles under their LAB_MIN: towers against the air, and in the water if we touch it
	self.ROLE_JOBS = {
		air = { kind = "defence", type = "antiair", level = "normal", key = "role:antiair", internal = true, since = 0 },
		water = { kind = "defence", type = "naval", level = "normal", key = "role:naval", internal = true, since = 0 },
	}
	self.ORDER_DEFS = {} ---@type table<string, table<integer, integer|false>> what an order asks -> builder -> its building
	self.BUILDER_DEFS = {} ---@type table<integer, boolean> the unit def IDs of our builders, at the last look
	self.airState = nil ---@type string? of the antiair for PlacementTM: more, hold or nil
	--order 35 (the reaction of StrategyAM to the planes, for the team only): once armed planes of the enemy are seen
	--(EnemyAM:AirMetal) or planes hurt us (DamageAM:AirDamage), a light antiair, urgent, and a heavy one, each once; in
	--the base (base: near its middle, BuildingsTM:BaseCentre; pandaro, order 36), not at the point of OrderPlace
	self.AIR_JOBS = {
		{ kind = "antiair", level = "urgent", size = "light", key = "air:light", since = 0, base = true },
		{ kind = "antiair", level = "high", size = "heavy", key = "air:heavy", since = 0, base = true },
	}
	self.airFrame = nil ---@type integer? the frame the reaction started
	self.touchesSea = nil ---@type boolean? a shipyard of ours has a place, once known
end

local function earlier(a, b) --the higher level first, then the oldest, then the key
	local rankA, rankB = LEVEL_RANK[a.level] or 9, LEVEL_RANK[b.level] or 9
	if rankA ~= rankB then
		return rankA < rankB
	elseif a.since ~= b.since then
		return a.since < b.since
	end
	return a.key < b.key
end

--in the turn: the orders that a building does, from StrategyAM and from the roles, in order; and the state of the air
function TacticTM:watchOrders()
	local JOBS, count = self.ORDER_JOBS, 0
	local strategyam = self.ai.strategyam
	local airState = nil ---@type string?
	for _, ORDER in ipairs(strategyam and strategyam:Orders(self.teamId) or {}) do
		if ORDER.kind == "antiair" and ORDER.level == "hold" then
			airState = airState or "hold"
		elseif BUILT[ORDER.kind] and ORDER.project ~= "experimental" then
			count = count + 1
			JOBS[count] = ORDER
			if ORDER.kind == "antiair" or ORDER.type == "antiair" then
				airState = "more"
			end
		end
	end
	local frame = spGetGameFrame()
	if not airState and frame - self.ai.enemyam:LastAir() >= NO_AIR_MINUTES * Toolbox.MINUTE then
		airState = "hold"
	end
	for _, JOB in ipairs(self:airReaction(frame) and self.AIR_JOBS or {}) do
		if not JOB.done then
			count = count + 1
			JOBS[count], airState = JOB, "more"
		end
	end
	for _, role in ipairs({ "air", "water" }) do
		if self:roleTowers(role) then
			count = count + 1
			JOBS[count] = self.ROLE_JOBS[role]
			airState = role == "air" and airState ~= "hold" and "more" or airState
		end
	end
	Toolbox.ClearTail(JOBS, count)
	table.sort(JOBS, earlier)
	self.jobCount = count
	if airState ~= self.airState then
		self.airState = airState
		self.ai.placementtm:SetAir(airState)
	end
	self:lookBuilders()
end

--the reaction to the air has started (armed planes of the enemy seen, or damage by planes): true from then on
function TacticTM:airReaction(frame)
	if not self.airFrame then
		local damageam = self.ai.damageam ---@type table?
		local hurt = damageam and damageam.AirDamage and damageam:AirDamage() > 0
		if (self.ai.enemyam.AirMetal and self.ai.enemyam:AirMetal() > 0) or hurt then
			self.airFrame = frame
			for _, JOB in ipairs(self.AIR_JOBS) do
				JOB.since = frame
			end
		end
	end
	return self.airFrame ~= nil
end

--a role under its LAB_MIN, over 0, wants towers: one for every ROLE_TOWER_FLAG of its flag, of ours on its layer;
--in the water only if a shipyard of ours would have a place
function TacticTM:roleTowers(role)
	local flag = self.FLAGS[role] or 0
	if flag <= 0 or flag >= TacticTM.LAB_MIN[role] then
		return false
	end
	if role == "water" and not self:TouchesSea() then
		return false
	end
	local wanted, have = math.ceil(flag / ROLE_TOWER_FLAG), 0
	for _, TOWER in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		local RANGE = TOWER.UNIT.RANGE
		have = have + ((role == "air" and RANGE.A > 0 or role == "water" and RANGE.S > 0) and 1 or 0)
	end
	return have < wanted
end

function TacticTM:TouchesSea() --a shipyard of ours would have a place (PlacementTM:LabSite), once known
	local FACTION = self.ai.builderstm.FACTION ---@type table?
	if self.touchesSea == nil and FACTION then
		local COMMANDER = self.ai.armygm.UNITS[FACTION.commander]
		self.touchesSea = false
		for _, LAB in ipairs(self:labsOfKind("water")) do
			self.touchesSea = self.touchesSea or self.ai.placementtm:LabSite(LAB.defId, COMMANDER) ~= nil
		end
	end
	return self.touchesSea == true
end

function TacticTM:lookBuilders() --the unit def IDs of our builders now
	local DEFS = self.BUILDER_DEFS
	for defId in pairs(DEFS) do
		DEFS[defId] = nil
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		DEFS[builder.UNIT.defId] = true
	end
end

-- what an order asks

local function cheapest(BUILDER, UNITS, test) --of what BUILDER builds, the cheapest building that passes test
	local best = nil ---@type table?
	for _, name in ipairs(BUILDER.BUILDS) do
		local UNIT = UNITS[name]
		if UNIT and UNIT.isImmobile and test(UNIT) and (not best or UNIT.metalCost < best.metalCost) then
			best = UNIT
		end
	end
	return best and best.defId
end

---@type table<string, fun(UNIT: table): boolean>
local TESTS = {
	naval = function(UNIT)
		return PlacementTM.IsTower(UNIT) and UNIT.RANGE.S > 0
	end,
	shield = function(UNIT)
		return UNIT.shieldRadius > 0
	end,
	intrusion = function(UNIT) --the intrusion countermeasure: a seismic detector, it finds what moves hidden
		return UNIT.seismicDistance > 0
	end,
	antinuke = function(UNIT)
		return UNIT.antiNuke
	end,
	nuke = function(UNIT)
		return UNIT.category == "nuke"
	end,
	lrpc = function(UNIT)
		return UNIT.isLRPC
	end,
}

--the heavy antiair: the antiair tower of level 2 with the most dps on the air that BUILDER builds; nil if none
local function heavyAntiair(BUILDER, UNITS)
	local best = nil ---@type table?
	for _, name in ipairs(BUILDER.BUILDS) do
		local UNIT = UNITS[name]
		local tower = UNIT and PlacementTM.IsTower(UNIT) and (UNIT.techLevel or 1) >= 2 and UNIT.DPS.A > 0
		if tower and (not best or UNIT.DPS.A > best.DPS.A) then
			best = UNIT
		end
	end
	return best and best.defId
end

--what the order asks of a builder of type BUILDER (its UNIT): the unit def ID of the building, nil if it builds none.
--The towers of the ground and of the air of CompositionTM (ChooseTower: of level 1); the heavy antiair of level 2 if
--the builder makes one, else the one of level 1; the cheapest of the others. The type of the place, for OrderPlace
function TacticTM:OrderDef(JOB, BUILDER)
	local what = JOB.type or JOB.project or JOB.kind
	if JOB.kind == "antiair" then
		what = "antiair"
	end
	local compositiontm = self.ai.compositiontm ---@type table?
	if what == "antiair" or what == "ground" then
		local heavy = JOB.size == "heavy" and heavyAntiair(BUILDER, self.ai.armygm.UNITS)
		return heavy or compositiontm and (compositiontm:ChooseTower(BUILDER, what == "antiair" and "A" or "G")), what
	end
	local CACHE = self.ORDER_DEFS[what] or {}
	self.ORDER_DEFS[what] = CACHE
	local found = CACHE[BUILDER.defId]
	if found == nil then
		found = TESTS[what] and cheapest(BUILDER, self.ai.armygm.UNITS, TESTS[what]) or false
		CACHE[BUILDER.defId] = found
	end
	return found or nil, what
end

function TacticTM:busy(JOB) --a builder of ours goes to do the order, or its building is under way; or it failed lately
	local STATE = self.ORDER_STATE[JOB.key]
	if not STATE then
		return Trace.Failed(self.FAILED, "order", JOB.key, spGetGameFrame())
	elseif STATE.unitID then
		return true
	end
	local builder = self.ai.builderstm.BUILDERS[STATE.builderId] ---@type table?
	return builder ~= nil and builder.orderKey == JOB.key
end

function TacticTM:doable(JOB) --a builder of ours builds what it asks: for a tower of CompositionTM, one of its layer
	local compositiontm = self.ai.compositiontm ---@type table?
	for defId in pairs(self.BUILDER_DEFS) do
		local BUILDER = self.ai.armygm.DEFS[defId]
		local what = JOB.kind == "antiair" and "antiair" or JOB.type
		if (what == "antiair" or what == "ground") and JOB.size ~= "heavy" then
			if compositiontm and #compositiontm:towersOf(BUILDER, what == "antiair" and "A" or "G") > 0 then
				return true
			end
		elseif self:OrderDef(JOB, BUILDER) then
			return true
		end
	end
	return false
end

-- what the executors ask

function INPUTS.orders(self) --the orders that a builder of ours may do now, not under way
	local count = 0
	for n = 1, self.jobCount do
		local JOB = self.ORDER_JOBS[n] --[[@as table]]
		count = count + ((not self:busy(JOB) and self:doable(JOB)) and 1 or 0)
	end
	return count
end

function TacticTM:OrderWeight() --the weight of the option order: of the level of the first order a builder may do
	for n = 1, self.jobCount do
		local JOB = self.ORDER_JOBS[n] --[[@as table]]
		if not self:busy(JOB) and self:doable(JOB) then
			local level = JOB.level ---@type string
			return ORDER_WEIGHTS[level] or 0
		end
	end
	return 0
end

--the first order that the builder may do now: the order, the unit def ID of its building, and where (x, z and the role of
--the cell of BuildingsTM); nil if none
function TacticTM:OrderJob(builder)
	for n = 1, self.jobCount do
		local JOB = self.ORDER_JOBS[n] --[[@as table]]
		local defId, what = nil, nil ---@type integer?, string?
		if not self:busy(JOB) then
			defId, what = self:OrderDef(JOB, builder.UNIT)
		end
		if defId then
			local x, z, role = self.ai.placementtm:OrderPlace(what, JOB.x, JOB.z)
			if JOB.base then
				x, z = self.ai.buildingstm:BaseCentre()
				role = "mix"
			end
			if x then
				return JOB, defId, x, z, role
			end
		end
	end
end

function TacticTM:OrderTaken(JOB, builder, defId) --a builder goes to do the order: of StrategyAM, it does not expire
	self.ORDER_STATE[JOB.key] = { builderId = builder.id, defId = defId }
	local strategyam = self.ai.strategyam ---@type table?
	if strategyam and strategyam.Taken and not JOB.internal then
		strategyam:Taken(self.teamId, JOB.key)
	end
	Trace.Forget(self.FAILED, "order", JOB.key)
	builder.orderKey = JOB.key
	self:orderLine("taken", JOB.key, defId, builder.id)
end

function TacticTM:OrderFailed(JOB) --no place for the order: it is not tried for FAIL_FRAMES
	self.ORDER_STATE[JOB.key] = nil
	Trace.Fail(self.FAILED, "order", JOB.key, spGetGameFrame() + FAIL_FRAMES)
end

--the urgent order of StrategyAM that a builder of ours may do, the first: its key, and the unit ID and def ID of its
--building once it is started; nil if none
function TacticTM:Urgent()
	for n = 1, self.jobCount do
		local JOB = self.ORDER_JOBS[n] --[[@as table]]
		if JOB.level == "urgent" and not JOB.internal and self:doable(JOB) then
			local key = JOB.key ---@type string
			local STATE = self.ORDER_STATE[key]
			if not Trace.Failed(self.FAILED, "order", key, spGetGameFrame()) then
				return key, STATE and STATE.unitID, STATE and STATE.defId
			end
		end
	end
end

-- the events of the buildings of the orders

function TacticTM:orderCreated(unitID, defId, builderId) --the building of a builder that goes to do an order
	for key, STATE in pairs(self.ORDER_STATE) do
		if STATE.builderId == builderId and STATE.defId == defId and not STATE.unitID then
			STATE.unitID = unitID
			self:orderLine("started", key, defId, unitID)
		end
	end
end

--the building of an order finished: it is closed, of StrategyAM with Close; a tower of a role is counted again next turn
function TacticTM:orderBuilt(unitID)
	for key, STATE in pairs(self.ORDER_STATE) do
		if STATE.unitID == unitID then
			self.ORDER_STATE[key] = nil
			self:orderLine("done", key, STATE.defId, unitID)
			for _, JOB in ipairs(self.AIR_JOBS) do
				if JOB.key == key then
					JOB.done = true
					self:watchOrders()
				end
			end
			local strategyam = self.ai.strategyam ---@type table?
			if strategyam and string.sub(key, 1, 5) ~= "role:" then
				strategyam:Close(self.teamId, key)
				self:watchOrders() --else a builder free in this frame takes the closed order again
			end
		end
	end
end

function TacticTM:orderDead(unitID) --the building of an order died before it was finished: the order is free again
	for key, STATE in pairs(self.ORDER_STATE) do
		if STATE.unitID == unitID then
			self.ORDER_STATE[key] = nil
			self:orderLine("lost", key, STATE.defId, unitID)
		end
	end
end

--"[SGO tactic] team=1 frame=9000 order taken key=antiair:light unit=armrl id=12" (DebugGM.LINES.tactic)
function TacticTM:orderLine(event, key, defId, id)
	if not DebugGM.LINES.tactic then
		return
	end
	local UNIT = defId and self.ai.armygm.DEFS[defId] ---@type table?
	local text = "%s key=%s unit=%s id=%d"
	self:roleLine("order", string.format(text, event, key, UNIT and UNIT.name or "-", id or 0))
end
