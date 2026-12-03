shard_include("faction_lists")

--who builds and where each builder goes: the builders of the team, the job of each, the constructions they help. For
--now also what to build (wanted), until TacticTM chooses it
BuildersTM = class(Module)

--TEMPORARY, until TacticTM (with EconomyTM) says what to build: the numbers of wanted
local RULE = {
	labAfterMex = 3, --extractors, built or under way, before the lab; fewer if the commander has no more near the start
	energyFloor = 0.25, --part of the storage under which the energy is short
	solarPerMex = 0.5, --solars per extractor under which the energy is short
	pendingSolars = 2, --solars under way from which the energy is not short: it is coming
}
local LAB_BUILDERS = 10 --TEMPORARY, until LabsTM: the builders ordered to the lab when it is finished
local COMMANDER_REACH = 600 --elmos from the start where the commander takes extractors: it stays in the base
local COMMANDER_ASSIST_REACH = 1024 --elmos from the start where the commander helps a construction
local ROAD_CHOICES = 3 --the closest spots in a straight line whose path is measured: the closest by road is taken
local ORDER_GRACE = 30 --frames for an order to reach a builder: later, without its command, the order failed
local RETRIES = 2 --builders without a job that look for one again in a turn
local STATS_FRAMES = 1800 --frames between two lines of STATS
--a line "[SGO builders]" every STATS_FRAMES with what the builders of the team did: set it to true, the lines are in
--infolog.txt. MEASURE adds the milliseconds of the paths of the choice of the spots, and of the trap test of BuildingsTM
local STATS = false ---@type boolean
local MEASURE = false ---@type boolean

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetTeamResources = Spring.GetTeamResources
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetGameFrame = Spring.GetGameFrame
local spTestBuildOrder = Spring.TestBuildOrder
local spGetGroundHeight = Spring.GetGroundHeight

function BuildersTM:Name()
	return "BuildersTM"
end

function BuildersTM:internalName()
	return "builderstm"
end

function BuildersTM:Scope()
	return "team"
end

function BuildersTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("BuildersTM START")
	self.teamId = self.ai.id ---@type integer
	self.BUILDERS = {} ---@type table<integer, table?> unit ID -> its BuildersB
	self.LIST = {} ---@type table[] the same in a row, in the order they came
	self.CONSTRUCTIONS = {} ---@type table<integer, boolean?> unit ID of a building of ours under way
	self.LABS = {} ---@type table<integer, boolean?> unit ID of a lab of ours, built
	self.FACTION = nil ---@type FactionList? of the team: the side of its first builder
	self.side = "-" ---@type string
	self.DEFS = {} ---@type table<string, integer> what FACTION names -> unit def ID
	self.WANTED = {} ---@type string[] the jobs a builder tries, in order
	self.SPOT_LIST = {} ---@type integer[] the spots that BuildingsTM gives
	self.PATH = {} ---@type number[] what PathGM:Path gives
	self.LAB_ORDERS = {} ---@type integer[] the commands of the builders of the lab
	self.labFrame = nil ---@type integer? when the lab was finished
	self.nextStats = STATS_FRAMES ---@type integer
	---@type table<string, number>
	self.counts = { idle = 0, inFlight = 0, failed = 0, stalled = 0, exits = 0, paths = 0, pathMs = 0, roadDiffers = 0 }
	self:checkLists()
	self:EchoDebug("BuildersTM STOP")
end

--FactionLists against ArmyGM: every name a unit, every unit built by the one before. A side without its commander
--is not in the game (the units of Legion are there only with its modoption, gamedata/unitdefs.lua)
function BuildersTM:checkLists()
	local UNITS = self.ai.armygm.UNITS ---@type table<string, table?>
	for side, FACTION in pairs(FactionLists) do
		if UNITS[FACTION.commander] then
			for _, name in pairs(FACTION) do
				if not UNITS[name] then
					self:Warn("FactionLists", side, "has no unit", name)
				end
			end
			self:checkBuilds(FACTION.commander, FACTION.mex, FACTION.solar, FACTION.lab)
			self:checkBuilds(FACTION.builder, FACTION.mex, FACTION.solar)
			self:checkBuilds(FACTION.lab, FACTION.builder)
		end
	end
end

function BuildersTM:checkBuilds(name, ...)
	local UNIT = self.ai.armygm.UNITS[name] ---@type table?
	if not UNIT then
		return
	end
	for _, built in ipairs({ ... }) do
		local found = false
		for _, option in ipairs(UNIT.BUILDS) do
			found = found or option == built
		end
		if not found then
			self:Warn("FactionLists:", name, "does not build", built)
		end
	end
end

-- what the behaviours ask

function BuildersTM:Add(builder) --a BuildersB, made with its unit
	self.BUILDERS[builder.id] = builder
	self.LIST[#self.LIST + 1] = builder
	local FACTION = FactionLists[builder.UNIT.side]
	if not self.FACTION and FACTION then
		self:setFaction(FACTION, builder.UNIT.side)
	end
end

function BuildersTM:setFaction(FACTION, side)
	self.FACTION, self.side = FACTION, side
	local UNITS = self.ai.armygm.UNITS
	for kind, name in pairs(FACTION) do
		self.DEFS[kind] = UNITS[name] and UNITS[name].defId
	end
	local ORDERS = self.LAB_ORDERS
	for n = 1, LAB_BUILDERS do
		ORDERS[n] = -(self.DEFS.builder or 0)
	end
end

function BuildersTM:Remove(builder) --dead, or no longer ours
	self:release(builder)
	self.BUILDERS[builder.id] = nil
	for n, other in ipairs(self.LIST) do
		if other == builder then
			table.remove(self.LIST, n)
			break
		end
	end
end

function BuildersTM:Ready(builder) --built, or its job is over: the next job
	builder.ready = true
	self:release(builder)
	self:assign(builder)
end

--the reason of an idle builder, counted: the order is on its way, it has no job, or its job stopped (the place may be
--blocked now: by a building of the enemy, that nobody saw when the place was given)
function BuildersTM:Idle(builder)
	local counts = self.counts
	counts.idle = counts.idle + 1
	if spGetGameFrame() - builder.orderFrame <= ORDER_GRACE then
		counts.inFlight = counts.inFlight + 1
		return "order on its way"
	elseif not builder.job then
		return builder.waiting and "no job" or "not built"
	elseif builder.defID and not builder.buildingID then
		local x, z = builder.x, builder.z
		if spTestBuildOrder(builder.defID, x, spGetGroundHeight(x, z), z, 0) == 0 then
			return "job " .. builder.job .. " stopped, the place is blocked"
		end
	end
	return "job " .. builder.job .. " stopped"
end

function BuildersTM:CountExit()
	self.counts.exits = self.counts.exits + 1
end

-- the jobs

function BuildersTM:release(builder) --the place it has, if no building is there yet; it has no job
	if builder.key and not builder.buildingID then
		self.ai.buildingstm:Release(builder.key, builder.id)
	end
	builder:Clear()
end

function BuildersTM:assign(builder)
	if not self.FACTION then
		builder:Wait()
		return
	end
	for n = 1, self:wanted(builder) do
		if self:tryJob(builder, self.WANTED[n]) then
			return
		end
	end
	builder:Wait()
end

--TEMPORARY, until TacticTM chooses what to build and EconomyTM says whether to spend: the jobs a builder tries, in
--WANTED; how many. Extractors while the energy is enough, solars when it is short, the lab after a few extractors, one
--lab; the commander makes the lab and stays in the base. With nothing of these, help a construction
function BuildersTM:wanted(builder)
	local WANTED, count = self.WANTED, 0
	local buildingstm = self.ai.buildingstm
	local mexes = buildingstm:Count()
	local labDue = mexes >= RULE.labAfterMex or self:spotsFor(builder) == 0
	if builder.isCommander and buildingstm:Count("lab") == 0 and labDue then
		count = count + 1
		WANTED[count] = "lab"
	end
	local short = self:energyShort(mexes)
	if short then
		count = count + 1
		WANTED[count] = "solar"
	end
	WANTED[count + 1], WANTED[count + 2] = "mex", "assist"
	count = count + 2
	if builder.isCommander and not short then --more energy, rather than nothing
		count = count + 1
		WANTED[count] = "solar"
	end
	return count
end

function BuildersTM:energyShort(mexes) --TEMPORARY, see wanted
	local solars, pending = self.ai.buildingstm:Count("solar")
	if pending >= RULE.pendingSolars then
		return false
	end
	local current, storage = spGetTeamResources(self.teamId, "energy")
	return current < RULE.energyFloor * storage or solars < RULE.solarPerMex * mexes
end

function BuildersTM:tryJob(builder, job) --true if the builder has the job now
	if job == "assist" then
		return self:tryAssist(builder)
	elseif job == "mex" then
		return self:tryMex(builder)
	end
	local defID = self.DEFS[job]
	local key, x, z = self.ai.buildingstm:Place(job, defID, builder.id, builder.UNIT)
	if not key then
		return false
	end
	builder:Build(job, key, defID, x, z)
	return true
end

--the spots the builder may take, in SPOT_LIST, the closest first: for the commander only near the start; how many
function BuildersTM:spotsFor(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local centreX, centreZ, reach ---@type number?, number?, number?
	if builder.isCommander then
		centreX, _, centreZ = spGetTeamStartPosition(self.teamId)
		reach = COMMANDER_REACH
	end
	return self.ai.buildingstm:Spots(builder.UNIT, x, z, self.SPOT_LIST, centreX, centreZ, reach), x, z
end

--the spot closest by road of the closest ones in a straight line
function BuildersTM:tryMex(builder)
	local buildingstm = self.ai.buildingstm
	local SPOTS = self.SPOT_LIST
	local count, x, z = self:spotsFor(builder)
	if count == 0 then
		return false
	end
	local first = self:closestByRoad(builder, x, z, math.min(count, ROAD_CHOICES))
	for attempt = 0, count - 1 do
		local n = attempt == 0 and first or attempt < first and attempt or attempt + 1
		if n <= count then
			local key, spotX, spotZ = buildingstm:TakeSpot(SPOTS[n], self.DEFS.mex, builder.id)
			if key then
				builder:Build("mex", key, self.DEFS.mex, spotX, spotZ)
				return true
			end
		end
	end
	return false
end

function BuildersTM:closestByRoad(builder, x, z, count) --the place in SPOT_LIST of the closest by road of the first count
	if count == 1 then
		return 1
	end
	local start = MEASURE and Spring.GetTimerMicros() or nil
	local best, least = 1, math.huge
	for n = 1, count do
		local spotX, spotZ = self.ai.buildingstm:SpotAt(self.SPOT_LIST[n])
		local length = self:roadLength(builder, x, z, spotX, spotZ)
		if length < least then
			best, least = n, length
		end
	end
	local counts = self.counts
	counts.paths = counts.paths + count
	counts.roadDiffers = counts.roadDiffers + (best == 1 and 0 or 1)
	if start then
		counts.pathMs = counts.pathMs + Spring.DiffTimers(Spring.GetTimerMicros(), start, true, true)
	end
	return best
end

function BuildersTM:roadLength(builder, x, z, toX, toZ) --elmos along the path of PathGM, huge if there is none
	local PATH = self.PATH
	local count = self.ai.pathgm:Path(builder.UNIT.mtype, self.ai.allyId, x, z, toX, toZ, PATH)
	if count == 0 then
		return math.huge
	end
	local length, lastX, lastZ = 0, x, z ---@type number, number, number
	for n = 1, count do
		local pointX = PATH[2 * n - 1] --[[@as number]]
		local pointZ = PATH[2 * n] --[[@as number]]
		length = length + math.sqrt((pointX - lastX) ^ 2 + (pointZ - lastZ) ^ 2)
		lastX, lastZ = pointX, pointZ
	end
	return length
end

--the construction of ours closest to it that it reaches, or a lab of ours that is making something: guarded, so that the
--order does not end with the building (the next job comes from its events)
function BuildersTM:tryAssist(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local best, least = self:closestIn(self.CONSTRUCTIONS, builder, x, z, nil, math.huge)
	best, least = self:closestIn(self.LABS, builder, x, z, best, least)
	if not best then
		return false
	end
	builder:Assist(best, self.LABS[best] == true)
	return true
end

--of the units of SET, the closest to x, z that the builder reaches and may help, if closer than least: the unit, its
--distance squared; or best, least
function BuildersTM:closestIn(SET, builder, x, z, best, least)
	local startX, _, startZ = spGetTeamStartPosition(self.teamId)
	startX, startZ = startX or x, startZ or z ---@type number, number
	local reach = COMMANDER_ASSIST_REACH * COMMANDER_ASSIST_REACH
	for unitID in pairs(SET) do
		local targetX, _, targetZ = spGetUnitPosition(unitID)
		if targetX then
			local distance = (targetX - x) ^ 2 + (targetZ - z) ^ 2
			local working = SET ~= self.LABS or spGetUnitIsBuilding(unitID) ~= nil
			local near = not builder.isCommander or (targetX - startX) ^ 2 + (targetZ - startZ) ^ 2 <= reach
			if distance < least and working and near then
				if self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, targetX, targetZ) then
					best, least = unitID, distance
				end
			end
		end
	end
	return best, least
end

-- the turn: the orders that failed, the builders without a job, the stats

function BuildersTM:Update()
	local frame = spGetGameFrame()
	local retries = 0
	for _, builder in ipairs(self.LIST) do
		if not builder.ready then
			if not spGetUnitIsBeingBuilt(builder.id) then --no event said it: a unit given, or the AI started late
				self:Ready(builder)
			end
		elseif builder.waiting then
			if retries < RETRIES then
				retries = retries + 1
				self:assign(builder)
			end
		elseif builder.job and frame - builder.orderFrame > ORDER_GRACE then
			self:check(builder)
		end
	end
	if STATS and frame >= self.nextStats then
		self.nextStats = self.nextStats + STATS_FRAMES
		self:writeStats(frame)
	end
end

--its command is not there: the order failed (the engine drops a build order on a blocked place without a word), or a
--construction it was bound to stopped
function BuildersTM:check(builder)
	local cmdID = spGetUnitCurrentCommand(builder.id)
	local counts = self.counts
	if builder.job == "assist" then
		if cmdID == nil or builder.assistLab and spGetUnitIsBuilding(builder.buildingID) == nil then
			self:Ready(builder)
		end
	elseif builder.buildingID then
		if cmdID == nil then --the building is there, not finished: go on with it
			counts.stalled = counts.stalled + 1
			builder:Assist(builder.buildingID, false)
		end
	elseif cmdID ~= -builder.defID and cmdID ~= CMD.MOVE then
		counts.failed = counts.failed + 1
		self:EchoDebug("failed", builder.id, builder.job, builder.x, builder.z, cmdID)
		self.ai.buildingstm:Failed(builder.key)
		self:Ready(builder)
	end
end

-- the events: the buildings that the builders make or help, and the lab

function BuildersTM:UnitCreated(unit, unitDefId, teamId, builderId)
	if teamId ~= self.teamId then
		return
	end
	local unitID = unit:ID()
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if UNIT and UNIT.isImmobile and spGetUnitIsBeingBuilt(unitID) then
		self.CONSTRUCTIONS[unitID] = true
	end
	local builder = builderId and self.BUILDERS[builderId]
	if builder and builder.key and not builder.buildingID and builder.defID == unitDefId then
		builder:Bind(unitID)
	end
end

function BuildersTM:UnitBuilt(unit)
	local unitID = unit:ID()
	if not self.CONSTRUCTIONS[unitID] then
		return
	end
	self.CONSTRUCTIONS[unitID] = nil
	if spGetUnitDefID(unitID) == self.DEFS.lab then
		self:labFinished(unitID)
	end
	self:freeBound(unitID)
end

function BuildersTM:UnitDead(unit)
	local unitID = unit:ID()
	self.CONSTRUCTIONS[unitID] = nil
	self.LABS[unitID] = nil
	self:freeBound(unitID)
end

function BuildersTM:freeBound(unitID) --the builders that made or helped the building go on
	for _, builder in ipairs(self.LIST) do
		if builder.buildingID == unitID then
			self:Ready(builder)
		end
	end
end

function BuildersTM:labFinished(unitID) --TEMPORARY, until LabsTM: the builders of the team
	self.LABS[unitID] = true
	self.labFrame = self.labFrame or spGetGameFrame()
	self.game:GiveOrder(unitID, self.LAB_ORDERS, nil, nil, "2-1")
end

-- the stats

function BuildersTM:writeStats(frame)
	local buildingstm = self.ai.buildingstm
	local mexes, mexPending = buildingstm:Count()
	local solars, solarPending = buildingstm:Count("solar")
	local working, waiting, trapped = 0, 0, ""
	for _, builder in ipairs(self.LIST) do
		working = working + (builder.job and 1 or 0)
		waiting = waiting + (builder.waiting and 1 or 0)
		local x, _, z = spGetUnitPosition(builder.id)
		if x and buildingstm:Trapped(x, z, builder.UNIT.defId) then
			trapped = trapped .. string.format(" %d:%d,%d", builder.id, x, z)
		end
	end
	local counts, TRAPS = self.counts, buildingstm:Stats()
	Spring.Echo(
		string.format(
			"[SGO builders] team=%d frame=%d side=%s lab=%s mex=%d+%d solar=%d+%d builders=%d working=%d waiting=%d"
				.. " idle=%d in_flight=%d failed=%d stalled=%d exits=%d floods=%d skipped=%d flood_ms=%.3f paths=%d"
				.. " path_ms=%.3f road_differs=%d trapped=%s",
			self.teamId,
			frame,
			self.side,
			tostring(self.labFrame),
			mexes - mexPending,
			mexPending,
			solars - solarPending,
			solarPending,
			#self.LIST,
			working,
			waiting,
			counts.idle,
			counts.inFlight,
			counts.failed,
			counts.stalled,
			counts.exits,
			TRAPS.floods,
			TRAPS.skipped,
			TRAPS.ms,
			counts.paths,
			counts.pathMs,
			counts.roadDiffers,
			trapped == "" and "none" or trapped
		)
	)
end
