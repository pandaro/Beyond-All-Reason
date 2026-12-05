shard_include("faction_lists")

--who builds and where each builder goes: the builders of the team, the job of each, the constructions they help. A free
--builder takes the first intent to build of TacticTM that it can do; with none, it helps the lab or a construction
BuildersTM = class(Module)

--TEMPORARY, until the openings: the lab is the first thing of the commander after a few extractors, built or under way; fewer
--if it has no more near the start
local LAB_AFTER_MEX = 3
--TEMPORARY, until the openings: the commander starts the base (starter). It makes the lab, then helps it, with a solar
--when the energy is short (EconomyTM); after the first builder of the lab, a light laser tower in the base, the last
--thing: then it is a builder as the others
local STARTER_RECHECK = 450 --frames on the lab before the energy may take it away again: the short average sees a solar
local COMMANDER_REACH = 600 --elmos from the start where the starter takes extractors: it stays in the base
local COMMANDER_ASSIST_REACH = 1024 --elmos from the start where the starter helps a construction
local LAB_NANOS = 1 --nano turrets in the cell of the lab, if there is room: the others in cells of the role nano
local LAB_TOWERS = 1 --light laser towers in the cell of the lab, if there is room: else in a cell of the role mix
--TEMPORARY: elmos from the middle of the base beyond which a builder leaves the intents of the base (energy, storage,
--buildpower, defence) to a builder within them, if there is one: else the walk back takes minutes
local BASE_REACH = 1500
local HELP_RECHECK = 300 --frames a builder that helps goes on before it looks at the intents again
local ROAD_CHOICES = 3 --the closest spots in a straight line whose path is measured: the closest by road is taken
local ORDER_GRACE = 30 --frames for an order to reach a builder: later, without its command, the order failed
local RETRIES = 2 --builders without a job that look for one again in a turn
local STATS_FRAMES = 1800 --frames between two lines of STATS
--a line "[SGO builders]" every STATS_FRAMES with what the builders of the team did, and a line "[SGO starter]" at
--each step of the starter: set it to true, the lines are in infolog.txt. MEASURE adds the milliseconds of the paths
--of the choice of the spots, and of the trap test of BuildingsTM
local STATS = false ---@type boolean
local MEASURE = false ---@type boolean

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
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
	self.WANTED = {} ---@type string[] the jobs the starter tries, in order
	self.CAN_BUILD = {} ---@type table<integer, table<integer, boolean>> unit def ID -> the def IDs it builds
	self.HELP_IDS = {} ---@type integer[] the constructions closest in a straight line, for the help
	self.HELP_DISTANCES = {} ---@type number[]
	self.SPOT_LIST = {} ---@type integer[] the spots that BuildingsTM gives
	self.PATH = {} ---@type number[] what PathGM:Path gives
	self.labFrame = nil ---@type integer? when the lab was finished
	self.outFrame = nil ---@type integer? when the first builder came out of the lab
	self.lltFrame = nil ---@type integer? when the light laser tower of the starter was started
	self.nextStats = STATS_FRAMES ---@type integer
	--labFrames and solars are of the starter after the lab: the frames it helped the lab, the solars it made
	---@type table<string, number>
	self.counts = {
		idle = 0,
		inFlight = 0,
		failed = 0,
		stalled = 0,
		exits = 0,
		paths = 0,
		pathMs = 0,
		roadDiffers = 0,
		labFrames = 0,
		solars = 0,
		idleLines = 0,
		leftHelp = 0,
	}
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
			self:checkBuilds(FACTION.commander, FACTION.mex, FACTION.solar, FACTION.lab, FACTION.llt)
			self:checkBuilds(FACTION.commander, FACTION.wind, FACTION.storage)
			self:checkBuilds(FACTION.builder, FACTION.mex, FACTION.solar, FACTION.wind, FACTION.storage, FACTION.nano)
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
	builder.starter = builder.isCommander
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
	local built = not builder.ready
	builder.ready = true
	self:release(builder)
	self:assign(builder)
	if built and not builder.isCommander and not self.outFrame then
		self:firstOut()
	end
end

function BuildersTM:Waiting() --the builders without a job
	local count = 0
	for _, builder in ipairs(self.LIST) do
		count = count + (builder.waiting and 1 or 0)
	end
	return count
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

--the line of a builder that stops, counted: a problem (idle builders are a serious error), or the end of the game
function BuildersTM:IdleLine(builder, reason)
	self.counts.idleLines = self.counts.idleLines + 1
	Spring.Echo(
		string.format(
			"[SGO idle] builder team=%d unit=%d name=%s job=%s last=%s frame=%d reason=%s",
			self.teamId,
			builder.id,
			builder.UNIT.name,
			tostring(builder.job),
			builder.lastOrder,
			spGetGameFrame(),
			reason
		)
	)
end

function BuildersTM:NeedStats() --"12:mex,13:help": the intent of every builder, for the line of EconomyTM
	local parts = {}
	for n, builder in ipairs(self.LIST) do
		parts[n] = builder.id .. ":" .. (builder.waiting and "idle" or builder.need or "-")
	end
	return #parts > 0 and table.concat(parts, ",") or "none"
end

-- the jobs

function BuildersTM:release(builder) --the place it has, if no building is there yet; it has no job
	if builder.key and not builder.buildingID then
		self.ai.buildingstm:Release(builder.key, builder.id)
	end
	if builder.starter and builder.assistLab then
		self.counts.labFrames = self.counts.labFrames + spGetGameFrame() - builder.orderFrame
	end
	builder:Clear()
end

--the job of a free builder: the starter's own jobs, else the first intent it can do, else help. With nothing, it waits:
--written once, and the turns look for a job again
function BuildersTM:assign(builder)
	if self.FACTION and (builder.starter and self:starterJob(builder) or self:intentJob(builder)) then
		return
	elseif self.FACTION and self:tryHelp(builder) then
		return
	end
	local wasWaiting = builder.waiting
	builder:Wait()
	if not wasWaiting then
		self:IdleLine(
			builder,
			string.format(
				"nothing to do: %d intents to build, none it can do; no lab making, no construction, no builder",
				self:buildIntents()
			)
		)
	end
end

--TEMPORARY, until the openings: the starter with the lab started or finished does its own jobs (starterWanted); without the
--lab, the lab when it is due, else the intents as the others (near the start: spotsFor)
function BuildersTM:starterJob(builder)
	local buildingstm = self.ai.buildingstm
	if buildingstm:Count("lab") == 0 then
		local labDue = buildingstm:Count() >= LAB_AFTER_MEX or self:spotsFor(builder) == 0
		if labDue and self:tryJob(builder, "lab") then
			builder.need = "starter"
			return true
		end
		return false
	end
	local energy = self.ai.economytm:EnergyKind()
	for n = 1, self:starterWanted(builder, energy) do
		local job = self.WANTED[n]
		if self:tryJob(builder, job) then
			builder.need = "starter"
			if job == energy then
				self.counts.solars = self.counts.solars + 1
			end
			return true
		end
	end
	return false
end

--TEMPORARY, see starterJob: after the first builder of the lab, the light laser tower; energy when it is short, not
--twice in a row (it goes back to the lab between them); the lab
function BuildersTM:starterWanted(builder, energy)
	local WANTED, count = self.WANTED, 0
	if self.outFrame then
		count = count + 1
		WANTED[count] = "llt"
	end
	if builder.lastJob ~= energy and self.ai.economytm:EnergyShort() then
		count = count + 1
		WANTED[count] = energy
	end
	WANTED[count + 1] = "helpLab"
	return count + 1
end

--the first intent to build of TacticTM that the builder can do, taken: true if so. Far from the base, the extractors
--only, if a builder is near the base
function BuildersTM:intentJob(builder)
	local INTENTS, count = self.ai.tactictm:Intents()
	local far = self:farFromBase(builder)
	for n = 1, count do
		local INTENT = INTENTS[n]
		if INTENT.family == "build" and (not far or INTENT.job == "mex") and self:tryIntent(builder, INTENT) then
			builder.need = INTENT.name
			return true
		end
	end
	return false
end

function BuildersTM:buildIntents() --the intents to build of TacticTM with a score over 0
	local INTENTS, count = self.ai.tactictm:Intents()
	local builds = 0
	for n = 1, count do
		builds = builds + (INTENTS[n].family == "build" and 1 or 0)
	end
	return builds
end

--the builder is beyond BASE_REACH from the middle of the base, and another builder is within it
function BuildersTM:farFromBase(builder)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local x, _, z = spGetUnitPosition(builder.id)
	local reach = BASE_REACH * BASE_REACH
	if not baseX or not x or (x - baseX) ^ 2 + (z - baseZ) ^ 2 <= reach then
		return false
	end
	for unitID, other in pairs(self.BUILDERS) do
		local otherX, _, otherZ = spGetUnitPosition(unitID)
		if other ~= builder and otherX and (otherX - baseX) ^ 2 + (otherZ - baseZ) ^ 2 <= reach then
			return true
		end
	end
	return false
end

--an intent done by the builder, if it builds its building, fewer than its pending are under way, and there is a place
--for it: true if so. energy: the solar or the wind generator of EconomyTM; storage: near the middle of the base;
--defence: a light laser tower in the base, on the side of the threat
function BuildersTM:tryIntent(builder, INTENT)
	local job = INTENT.job
	if job == "mex" then
		return self:tryMex(builder)
	elseif job == "buildpower" then
		return self:tryBuildpower(builder, INTENT)
	end
	local kind = job == "energy" and self.ai.economytm:EnergyKind() or job == "defence" and "llt" or job
	local defID = self.DEFS[kind]
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	elseif kind == "llt" then
		return self:tryDefence(builder, defID)
	elseif kind == "storage" then
		return self:tryNear(builder, kind, "mix", defID)
	end
	return self:tryJob(builder, kind)
end

function BuildersTM:builds(builder, defID) --the builder has defID in its build options
	local UNIT = builder.UNIT
	local CAN = self.CAN_BUILD[UNIT.defId]
	if not CAN then
		CAN = {}
		for _, name in ipairs(UNIT.BUILDS) do
			local BUILT = self.ai.armygm.UNITS[name] ---@type table?
			if BUILT then
				CAN[BUILT.defId] = true
			end
		end
		self.CAN_BUILD[UNIT.defId] = CAN
	end
	return CAN[defID] == true
end

function BuildersTM:underWay(defID, INTENT) --the buildings of defID not finished are as many as the intent allows
	local _, pending = self.ai.buildingstm:CountOf(defID)
	return INTENT.pending ~= nil and pending >= INTENT.pending
end

--more buildpower: a nano turret in the cell of the lab, else in a cell of the role nano, close to the lab. The builders
--of the lab are an intent of their own (TacticTM)
function BuildersTM:tryBuildpower(builder, INTENT)
	local defID = self.DEFS.nano
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	local buildingstm = self.ai.buildingstm
	local x, z = self:labPosition()
	if not x then
		x, z = buildingstm:BaseCentre()
	end
	if not x or not z then
		return false
	end
	local key, placeX, placeZ = buildingstm:PlaceInLab(defID, builder.id, x, z, LAB_NANOS)
	if not key then
		key, placeX, placeZ = buildingstm:PlaceNear("nano", defID, builder.id, builder.UNIT, x, z)
	end
	if key then
		builder:Build("nano", key, defID, placeX, placeZ)
		return true
	end
	return false
end

--a light laser tower in a cell of the role mix, on the free place closest to the most threat on the base (TacticTM)
function BuildersTM:tryDefence(builder, defID)
	local x, z = self.ai.tactictm:ThreatPosition()
	if not x then
		x, z = self.ai.buildingstm:BaseCentre()
	end
	if not x or not z then
		return false
	end
	local key, placeX, placeZ = self.ai.buildingstm:PlaceNear("mix", defID, builder.id, builder.UNIT, x, z)
	if not key then
		return false
	end
	builder:Build("llt", key, defID, placeX, placeZ)
	return true
end

function BuildersTM:labPosition() --x, z of a lab of ours, finished or under way; nil if none
	for _, SET in ipairs({ self.LABS, self.CONSTRUCTIONS }) do
		for unitID in pairs(SET) do
			if spGetUnitDefID(unitID) == self.DEFS.lab then
				local x, _, z = spGetUnitPosition(unitID)
				if x then
					return x, z
				end
			end
		end
	end
end

--the building of kind in a cell of the role, on the free place closest to the middle of the base
function BuildersTM:tryNear(builder, kind, role, defID)
	local buildingstm = self.ai.buildingstm
	local x, z = buildingstm:BaseCentre()
	if not x then
		return false
	end
	local key, placeX, placeZ = buildingstm:PlaceNear(role, defID, builder.id, builder.UNIT, x, z)
	if not key then
		return false
	end
	builder:Build(kind, key, defID, placeX, placeZ)
	return true
end

--the starter on the lab for a while: the energy is short, or the tower is due (it had no place when the first builder
--came out)
function BuildersTM:starterCalled(builder, frame)
	if frame - builder.orderFrame <= STARTER_RECHECK then
		return false
	end
	return self.outFrame ~= nil or self.ai.economytm:EnergyShort()
end

function BuildersTM:firstOut() --the first builder of the lab: the starter that helps the lab goes to its tower
	self.outFrame = spGetGameFrame()
	for _, builder in ipairs(self.LIST) do
		if builder.starter then
			self:starterLine(builder, "first builder out")
			if builder.assistLab then
				self:Ready(builder)
			end
		end
	end
end

function BuildersTM:endStarter(builder) --its tower is finished: a builder as the others from now on
	builder.starter = false
	self:starterLine(builder, "tower finished, starter over")
end

--true if the builder has the job now: helpLab (the starter helps the lab), llt, or a building of the role named as its
--kind in FactionLists (lab, solar, wind)
function BuildersTM:tryJob(builder, job)
	if job == "helpLab" then
		return self:tryLab(builder)
	elseif job == "llt" then
		return self:tryTower(builder)
	end
	local defID = self.DEFS[job]
	local key, x, z = self.ai.buildingstm:Place(job, defID, builder.id, builder.UNIT)
	if not key then
		return false
	end
	builder:Build(job, key, defID, x, z)
	return true
end

--the light laser tower in the cell of the lab if there is room, else in a cell of the role mix: on the free place
--closest to the middle of the buildings of the base
function BuildersTM:tryTower(builder)
	local buildingstm = self.ai.buildingstm
	local x, z = buildingstm:BaseCentre()
	if not x then
		return false
	end
	local defID = self.DEFS.llt
	local key, placeX, placeZ = buildingstm:PlaceInLab(defID, builder.id, x, z, LAB_TOWERS)
	if not key then
		return self:tryNear(builder, "llt", "mix", defID)
	end
	builder:Build("llt", key, defID, placeX, placeZ)
	return true
end

--the starter helps the lab: guarded while it is built, and while it makes something or not (LabsTM keeps it busy)
function BuildersTM:tryLab(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local lab = self:closestLab(self.LABS, x, z)
	if lab then
		builder:Assist(lab, true)
		return true
	end
	lab = self:closestLab(self.CONSTRUCTIONS, x, z)
	if lab then
		builder:Assist(lab, false)
		return true
	end
	return false
end

function BuildersTM:closestLab(SET, x, z) --of the units of SET, the closest to x, z that is the lab of FactionLists
	local best, least = nil, math.huge ---@type integer?, number
	for unitID in pairs(SET) do
		local labX, _, labZ = spGetUnitPosition(unitID)
		if labX and spGetUnitDefID(unitID) == self.DEFS.lab then
			local distance = (labX - x) ^ 2 + (labZ - z) ^ 2
			if distance < least then
				best, least = unitID, distance
			end
		end
	end
	return best
end

--the spots the builder may take, in SPOT_LIST, the closest first: for the starter only near the start; how many
function BuildersTM:spotsFor(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local centreX, centreZ, reach ---@type number?, number?, number?
	if builder.starter then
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

--with no intent it can do: the lab of ours that makes something, else the construction of ours closest by road, else the
--builder of ours closest by road that goes to build something (it helps when the building starts); that it reaches.
--Guarded, so that the order does not end with the building (the next job comes from its events). It looks at the intents
--again every HELP_RECHECK frames
function BuildersTM:tryHelp(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	if not x then
		return false
	end
	local target, isLab = self:closestIn(self.LABS, builder, x, z, nil, math.huge), true
	if not target then
		target, isLab = self:closestByRoadIn(self.CONSTRUCTIONS, builder, x, z), false
	end
	if not target then
		target = self:closestByRoadIn(self.BUILDERS, builder, x, z)
	end
	if not target then
		return false
	end
	builder:Assist(target, isLab)
	builder.need, builder.helping, builder.checkFrame = "help", true, spGetGameFrame()
	return true
end

--of the units of SET that the builder may help, the closest by road of the ROAD_CHOICES closest in a straight line. Of
--BUILDERS, the others that have a building to make
function BuildersTM:closestByRoadIn(SET, builder, x, z)
	local IDS, DISTANCES, count = self.HELP_IDS, self.HELP_DISTANCES, 0
	for unitID, value in pairs(SET) do
		local targetX, _, targetZ = spGetUnitPosition(unitID)
		local helpful = SET ~= self.BUILDERS or value ~= builder and value.defID ~= nil
		if targetX and helpful and self:mayHelp(builder, x, z, targetX, targetZ) then
			local distance = (targetX - x) ^ 2 + (targetZ - z) ^ 2
			local n = math.min(count, ROAD_CHOICES - 1) + 1
			--by insertion, of two as close the lower ID first: SET has no order
			while n > 1 and (DISTANCES[n - 1] > distance or DISTANCES[n - 1] == distance and IDS[n - 1] > unitID) do
				IDS[n], DISTANCES[n] = IDS[n - 1], DISTANCES[n - 1]
				n = n - 1
			end
			if n <= ROAD_CHOICES then
				IDS[n], DISTANCES[n] = unitID, distance
				count = math.min(count + 1, ROAD_CHOICES)
			end
		end
	end
	if count <= 1 then
		return count == 1 and IDS[1] or nil
	end
	local best, least = nil, math.huge ---@type integer?, number
	for n = 1, count do
		local targetX, _, targetZ = spGetUnitPosition(IDS[n] --[[@as integer]])
		local length = self:roadLength(builder, x, z, targetX, targetZ)
		if length < least then
			best, least = IDS[n], length
		end
	end
	return best or IDS[1]
end

--the builder at x, z reaches the target at targetX, targetZ; the starter only near the start
function BuildersTM:mayHelp(builder, x, z, targetX, targetZ)
	if builder.starter then
		local startX, _, startZ = spGetTeamStartPosition(self.teamId)
		startX, startZ = startX or x, startZ or z ---@type number, number
		local reach = COMMANDER_ASSIST_REACH * COMMANDER_ASSIST_REACH
		if (targetX - startX) ^ 2 + (targetZ - startZ) ^ 2 > reach then
			return false
		end
	end
	return self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, targetX, targetZ)
end

--of the units of SET, the closest to x, z that the builder may help, if closer than least: the unit, its distance
--squared; or best, least. A lab only while it makes something
function BuildersTM:closestIn(SET, builder, x, z, best, least)
	for unitID in pairs(SET) do
		local targetX, _, targetZ = spGetUnitPosition(unitID)
		if targetX then
			local distance = (targetX - x) ^ 2 + (targetZ - z) ^ 2
			local working = SET ~= self.LABS or spGetUnitIsBuilding(unitID) ~= nil
			if distance < least and working and self:mayHelp(builder, x, z, targetX, targetZ) then
				best, least = unitID, distance
			end
		end
	end
	return best, least
end

-- the turn: the orders that failed, the builders without a job or that help, the stats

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
		else
			if builder.helping and frame - builder.checkFrame > HELP_RECHECK and retries < RETRIES then
				retries = retries + 1
				self:recheck(builder, frame)
			end
			if builder.job and frame - builder.orderFrame > ORDER_GRACE then
				self:check(builder)
			end
		end
	end
	if STATS and frame >= self.nextStats then
		self.nextStats = self.nextStats + STATS_FRAMES
		self:writeStats(frame)
	end
end

--a builder that helps takes an intent that it can do now, else it goes on helping
function BuildersTM:recheck(builder, frame)
	builder.checkFrame = frame
	if builder.starter and self:starterJob(builder) or self:intentJob(builder) then
		self.counts.leftHelp = self.counts.leftHelp + 1
	end
end

--its command is not there: the order failed (the engine drops a build order on a blocked place without a word), or a
--construction it was bound to stopped
function BuildersTM:check(builder)
	local cmdID = spGetUnitCurrentCommand(builder.id)
	local counts = self.counts
	if builder.job == "assist" then
		if builder.starter and builder.assistLab then
			if cmdID == nil or self:starterCalled(builder, spGetGameFrame()) then
				self:Ready(builder)
			end
		elseif cmdID == nil or builder.assistLab and spGetUnitIsBuilding(builder.buildingID) == nil then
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
		if builder.starter and builder.job == "llt" and not self.lltFrame then
			self.lltFrame = spGetGameFrame()
			self:starterLine(builder, "tower started")
		end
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
	for _, builder in ipairs(self.LIST) do
		if builder.starter and builder.job == "llt" and builder.buildingID == unitID then
			self:endStarter(builder)
		end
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

function BuildersTM:labFinished(unitID) --the builders of the team come from it (LabsTM), and help it
	self.LABS[unitID] = true
	if not self.labFrame then
		self.labFrame = spGetGameFrame()
		for _, builder in ipairs(self.LIST) do
			if builder.starter then
				self:starterLine(builder, "lab finished")
			end
		end
	end
end

-- the stats

function BuildersTM:starterLine(builder, step) --with STATS, a line at each step of the starter
	if not STATS then
		return
	end
	local counts = self.counts
	Spring.Echo(
		string.format(
			"[SGO starter] team=%d unit=%d frame=%d step=%s lab=%s out=%s tower=%s lab_frames=%d solars=%d",
			self.teamId,
			builder.id,
			spGetGameFrame(),
			step,
			tostring(self.labFrame),
			tostring(self.outFrame),
			tostring(self.lltFrame),
			counts.labFrames,
			counts.solars
		)
	)
end

--"mex=3,help=2": how many builders are on each intent (help, starter), in the order they come
function BuildersTM:onNeeds()
	local COUNTS, ORDER = {}, {}
	for _, builder in ipairs(self.LIST) do
		local need = builder.need
		if need and not builder.waiting then
			if not COUNTS[need] then
				ORDER[#ORDER + 1] = need
			end
			COUNTS[need] = (COUNTS[need] or 0) + 1
		end
	end
	for n, need in ipairs(ORDER) do
		ORDER[n] = need .. "=" .. COUNTS[need]
	end
	return #ORDER > 0 and table.concat(ORDER, ",") or "none"
end

function BuildersTM:countOf(kind) --"built+pending" of the buildings of kind
	local defID = self.DEFS[kind]
	if not defID then
		return "-"
	end
	local total, pending = self.ai.buildingstm:CountOf(defID)
	return string.format("%d+%d", total - pending, pending)
end

function BuildersTM:writeStats(frame)
	local buildingstm = self.ai.buildingstm
	local mexes, mexPending = buildingstm:Count()
	local working, waiting, helping, trapped = 0, 0, 0, ""
	for _, builder in ipairs(self.LIST) do
		working = working + (builder.job and 1 or 0)
		waiting = waiting + (builder.waiting and 1 or 0)
		helping = helping + (builder.helping and 1 or 0)
		local x, _, z = spGetUnitPosition(builder.id)
		if x and buildingstm:Trapped(x, z, builder.UNIT.defId) then
			trapped = trapped .. string.format(" %d:%d,%d", builder.id, x, z)
		end
	end
	local counts, TRAPS = self.counts, buildingstm:Stats()
	Spring.Echo(
		string.format(
			"[SGO builders] team=%d frame=%d side=%s lab=%s mex=%d+%d solar=%s wind=%s storage=%s nano=%s llt=%s"
				.. " builders=%d working=%d waiting=%d helping=%d on=%s idle_lines=%d left_help=%d"
				.. " idle=%d in_flight=%d failed=%d stalled=%d exits=%d floods=%d skipped=%d flood_ms=%.3f paths=%d"
				.. " path_ms=%.3f road_differs=%d trapped=%s",
			self.teamId,
			frame,
			self.side,
			tostring(self.labFrame),
			mexes - mexPending,
			mexPending,
			self:countOf("solar"),
			self:countOf("wind"),
			self:countOf("storage"),
			self:countOf("nano"),
			self:countOf("llt"),
			#self.LIST,
			working,
			waiting,
			helping,
			self:onNeeds(),
			counts.idleLines,
			counts.leftHelp,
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
