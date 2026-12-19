shard_include("toolbox")
shard_include("faction_lists")

shard_include("openings")
shard_include("debug_gm")
shard_include("schedule")

--who builds and where each builder goes: the builders of the team, the job of each, the constructions they help. A free
--builder does the first job of the opening that it can do (TacticTM:OpeningJobs), else the first intent to build of
--TacticTM that it can do; with none, it helps the lab or a construction
BuildersTM = class(Module)

local LAB_NANOS = 2 --@tune 1 2 nano turrets in the cell of the lab, if there is room: the others in cells of the role nano

--TEMPORARY: elmos from the middle of the base beyond which a builder leaves the intents of the base (energy, storage,
--buildpower) to a builder within them, if there is one: else the walk back takes minutes. Within it is in the base
--(InBase): one of the expansion does not work there (decision 66). An eco builder has no limit of distance (order 14)
local BASE_REACH = Toolbox.BASE_REACH
--the intents to build that an eco builder takes (TacticTM:BuilderRole), by their kind, wherever (order 14): energy,
--storages, converters, nano turrets, labs. Never a tower, an extractor, an order, a radar. The ones of the base that a
--builder of the expansion leaves are BASE_JOBS
---@type table<string, boolean>
local ECO_JOBS = {
	energy = true,
	storage = true,
	mstorage = true,
	converter = true,
	buildpower = true,
	lab = true,
	rolelab = true,
	t2lab = true,
}
--the categories of ArmyGM of what an eco builder helps (mayHelp): the same kinds as ECO_JOBS
---@type table<string, boolean>
local ECO_HELP = {
	factory = true,
	nano = true,
	converter = true,
	wind = true,
	tidal = true,
	solar = true,
	fusion = true,
	geo = true,
	estor = true,
	mstor = true,
}
--the jobs of a builder (BuildersB.job) that an eco builder never holds: one that becomes eco with one of them, out of the
--opening, leaves it (order 14bis: two eco died 2.300 elmos from the base with an order taken before)
local ECO_DROP = { order = true, mex = true, mex2 = true, defence = true, llt = true, radar = true } ---@type table<string, boolean>
---@type table<string, boolean>
local BASE_JOBS = {
	storage = true,
	mstorage = true,
	converter = true,
	buildpower = true,
	lab = true,
	rolelab = true,
	t2lab = true,
}

--order 50 (pandaro): a builder flees if r * FLEE_SAFETY + its health < 1, r ours over the enemy that may fire where it is
--(BuildersTM:balanceParts), its health a part of the most; and under FLEE_LEAST of its health anyway (flee)
local FLEE_SAFETY = 0.9 --@tune 0.5 1
local FLEE_LEAST = 0.2 --@tune 0.1 0.4
local HELP_RECHECK = 150 --@tune 150 600 frames a builder that helps goes on before it looks at the intents again
BuildersTM.HELP_RECHECK = HELP_RECHECK --the commander looks again for a tower after it (CommanderB)
local OPENING_RECHECK = 150 --@tune 75 300 and a builder that helps in the opening, before it looks at the jobs before its own
local ROAD_CHOICES = PlacementTM.ROAD_CHOICES --the closest units in a straight line whose path is measured
local ORDER_GRACE = 30 --@tune 15 60 frames for an order to reach a builder: later, without its command, the order failed
BuildersTM.ORDER_GRACE = ORDER_GRACE --read by the dgun (CommanderB:dgun)
local RETRIES = 2 --@tune 1 4 builders without a job that look for one again in a step (every Schedule.STEP frames)
local SQUARE = Game.squareSize --elmos: the footprint of a unit def is in squares
local STATS_FRAMES = 1800 --frames between two lines [SGO builders] (DebugGM.LINES.buildersStats)
local ROLE_ENERGY = { job = "energy" } --the energy of the role of a builder (roleJob): no cap
--the advanced solar of STAI (buildersbst.lua, specialFilter of _solar_; pandaro, order 15): an eco builder makes it
--instead of the solar or the wind generator, in a cell of the role mix near the base (advancedSolar). Pandaro (order 19):
--with the incomes able to pay it in ADVSOL_SECONDS (order 34: nothing on the stores); tied to its own cost, so to every
--faction and map. Not the wind: the solar is steady
local ADVSOL_SECONDS = 30 --@tune 15 60
--order 73: the kinds of the buildings of the economy that tryPlace puts near a nano turret finished (the extractors and the
--geothermal have a fixed point)
local ECO_PLACED = {
	solar = true,
	wind = true,
	tide = true,
	advsol = true,
	fusion = true,
	aconverter = true,
	storage = true,
	mstorage = true,
	converter = true,
} ---@type table<string, boolean>
local ENERGY_KINDS = { "solar", "advsol", "wind", "tide" } ---@type string[] the buildings of the energy under way
local VERY_BIG_KINDS = { "fusion", "afusion" } ---@type string[] with the lab of level 3, one at a time (bigWait)
--the keys of the lists of AlliesAM: the labs (their category of ArmyGM), the units under way
local LAB_KEY = "factory"
local UNFINISHED_KEY = "UNFINISHED"
--order 53 (pandaro): the tower of the group before its extractor with the metal stored over this part of the storage
local GROUP_TOWER_METAL = 0.1 --@tune 0.05 0.3

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetGameFrame = Spring.GetGameFrame
local spTestBuildOrder = Spring.TestBuildOrder
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitsInRectangle = Spring.GetUnitsInRectangle
local spGetFeaturesInRectangle = Spring.GetFeaturesInRectangle
local spGetFeatureDefID = Spring.GetFeatureDefID
local NO_LIST = {} --no builder (pushExpander out of a push)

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
	self.pushExpanderID = nil ---@type integer? the expander that goes with the push (pushExpander, order 53)
	self.FACTION = nil ---@type FactionList? of the team: the side of its first builder
	self.side = "-" ---@type string
	self.DEFS = {} ---@type table<string, integer> what FACTION names -> unit def ID
	self.CAN_BUILD = {} ---@type table<integer, table<integer, boolean>> unit def ID -> the def IDs it builds
	self.HELP_IDS = {} ---@type integer[] the units to help closest in a straight line, and their places in ROAD_XS, ROAD_ZS
	self.HELP_DISTANCES = {} ---@type number[]
	self.ROAD_XS, self.ROAD_ZS = {}, {} ---@type number[], number[] the places whose road is measured (PathGM:ClosestByRoad)
	self.labFrame = nil ---@type integer? when the lab was finished
	self.STATIC_NEXT = {} ---@type table<integer, integer?> unit ID of a static -> the job it looks at first (staticJob)
	self.STATIC_HOLE = {} ---@type table<integer, boolean?> unit ID of a static -> its last job was an urgent tower
	self.AA_DONE = {} ---@type table<integer, true?> unit ID -> its line aatower finished is written (order 63)
	self:initVote() --builders_vote.lua
	self:initPosts() --builders_posts.lua
	self.BIG = {} ---@type table<integer, table?> level -> the big tower of ours started (builders_big.lua): id, need, defID
	self.bigWaitDef, self.bigWaitBusy = nil, nil ---@type integer?, integer? the last line bigwait (bigWait, order 75)
	self.exits = 0 ---@type integer the builders that came out (Ready, built): the place in the row of the last one
	self.version = 0 ---@type integer another number when a builder comes out or dies (for the eco of TacticTM)
	self.nextStats = STATS_FRAMES ---@type integer
	---@type table<string, number>
	self.counts = {
		idle = 0,
		inFlight = 0,
		failed = 0,
		stalled = 0,
		stuck = 0,
		exits = 0,

		idleLines = 0,
		leftHelp = 0,
		taken = 0,
		home = 0, --a builder fled with its health low (flee)
		ecoDrop = 0, --a builder that became eco left a job of the expansion (ecoDrop)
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
			self:checkBuilds(FACTION.commander, FACTION.wind, FACTION.storage, FACTION.tide, FACTION.radar)
			self:checkBuilds(FACTION.builder, FACTION.mex, FACTION.solar, FACTION.wind, FACTION.storage, FACTION.nano)
			self:checkBuilds(FACTION.builder, FACTION.mstorage, FACTION.converter, FACTION.radar, FACTION.llt)
			self:checkBuilds(FACTION.builder, FACTION.advsol)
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
	self.ai.controlam:TeamBuilder(self.teamId, builder.id, true)
	local FACTION = FactionLists[builder.UNIT.side]
	if not self.FACTION and FACTION then
		self:setFaction(FACTION, builder.UNIT.side)
	end
end

--the units of the team: the ones of FactionLists for the side, but the lab that TacticTM chooses (FirstLab) and the
--cheapest builder that it makes
function BuildersTM:setFaction(FACTION, side)
	---@diagnostic disable-next-line: missing-fields
	local TEAM = {} ---@type FactionList
	for kind, name in pairs(FACTION) do
		TEAM[kind] = name
	end
	local armygm = self.ai.armygm
	local labId = self.ai.tactictm:FirstLab(side)
	if labId then
		local BUILDERS = self.ai.lotsgm:Candidates(labId, "builder")
		TEAM.lab = armygm.DEFS[labId].name
		TEAM.builder = BUILDERS and BUILDERS[1] and armygm.DEFS[BUILDERS[1]].name or TEAM.builder
	end
	self.FACTION, self.side = TEAM, side
	for kind, name in pairs(TEAM) do
		self.DEFS[kind] = armygm.UNITS[name] and armygm.UNITS[name].defId
	end
end

function BuildersTM:isLab(defID) --a lab, of any kind
	local UNIT = defID and self.ai.armygm.DEFS[defID] ---@type table?
	return UNIT ~= nil and UNIT.isFactory == true
end

function BuildersTM:Remove(builder) --dead, or no longer ours: its post left (builders_posts.lua)
	self.version = self.version + 1
	if builder.post then
		self:leavePost(builder, "dead")
	end
	self:release(builder)
	self.BUILDERS[builder.id] = nil
	self.STATIC_NEXT[builder.id], self.STATIC_HOLE[builder.id] = nil, nil
	self.ai.controlam:TeamBuilder(self.teamId, builder.id, false)
	for n, other in ipairs(self.LIST) do
		if other == builder then
			table.remove(self.LIST, n)
			break
		end
	end
	self:posts(nil)
end

--built, or its job is over: the posts again (builders_posts.lua), then the next job. A builder of the labs out tells the
--opening; the helpers of an expander of level 1 that made an extractor choose again
function BuildersTM:Ready(builder)
	local built = not builder.ready
	local tactictm = self.ai.tactictm ---@type table
	builder.ready = true
	if built then
		self.exits, self.version = self.exits + 1, self.version + 1
		builder.exit = builder.exit or self.exits
	end
	local extractor = builder.job == "mex" or builder.job == "geo"
	if extractor and builder.pairNext == "tower" then --the extractor made, or not: its tower next (pairJob)
		builder.pairID = builder.buildingID or false
	end
	if extractor and builder.post == "expansion" then
		self:extractorDone(builder)
	end
	self:release(builder)
	local advanced = TacticTM.IsAdvanced(builder.UNIT)
	if built and advanced and tactictm:GiftOut(builder) then
		return
	end
	local event = built and not builder.isCommander and not advanced and tactictm:BuilderOut(builder)
	if built and advanced and not builder.engineer then
		tactictm:T2BuilderOut(builder)
	end
	self:posts(builder)
	self:assign(builder)
	if event then
		self:OpeningChanged()
	end
end

function BuildersTM:Commander() --the BuildersB of the commander, nil if none
	for _, builder in ipairs(self.LIST) do
		if builder.isCommander then
			return builder
		end
	end
end

--a builder of ours goes to make a tower whose range on the layer reaches x, z (the tower is not there yet)
function BuildersTM:Planned(layer, x, z)
	local DEFS = self.ai.armygm.DEFS
	for _, builder in ipairs(self.LIST) do
		if builder.job == "defence" and not builder.buildingID then
			local range = DEFS[builder.defID].RANGE[layer]
			if range > 0 and (builder.x - x) ^ 2 + (builder.z - z) ^ 2 <= range * range then
				return true
			end
		end
	end
	return false
end

function BuildersTM:Doing(job) --the builders on the job of the opening
	local count = 0
	for _, builder in ipairs(self.LIST) do
		count = count + ((builder.opening and builder.need == job) and 1 or 0)
	end
	return count
end

--the opening changed (TacticTM:OpeningEvent): the builders that help or wait take their next job, the others when their
--building is done
function BuildersTM:OpeningChanged()
	for _, builder in ipairs(self.LIST) do
		if builder.ready and (builder.waiting or builder.job == "assist") then
			self:Ready(builder)
		end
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
--blocked now, with its cause: see blockedCause)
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
			return "job " .. builder.job .. " stopped, the place is blocked " .. self:blockedCause(builder.defID, x, z)
		end
	end
	return "job " .. builder.job .. " stopped"
end

--what blocks the footprint of defID at x, z (facing 0, as the test of Idle), for the line: "cause=fixed by=<name>
--team=<whose>" for a building (whose: ours, ally or enemy) or a wreck (feature), "cause=mobile by=<name> team=<team>"
--for a unit that stands there, else "cause=terrain" with what BuildGM says of the place now (fits=true, false, or none
--without a class). Only a measure: nothing acts on it
function BuildersTM:blockedCause(defID, x, z)
	local UNIT = self.ai.armygm.DEFS[defID] ---@type table
	local halfX, halfZ = UNIT.xsize * SQUARE / 2, UNIT.zsize * SQUARE / 2
	local x1, z1, x2, z2 = x - halfX, z - halfZ, x + halfX, z + halfZ
	for _, featureID in ipairs(spGetFeaturesInRectangle(x1, z1, x2, z2)) do
		local FEATURE = self.ai.armygm.FEATURES[FeatureDefs[spGetFeatureDefID(featureID)].name]
		if FEATURE.blocking then
			return "cause=fixed by=" .. FEATURE.name .. " team=feature"
		end
	end
	local mobile
	for _, unitID in ipairs(spGetUnitsInRectangle(x1, z1, x2, z2)) do
		local OTHER = self.ai.armygm.DEFS[spGetUnitDefID(unitID)]
		if OTHER and OTHER.isImmobile then
			return "cause=fixed by=" .. OTHER.name .. " team=" .. self:whose(unitID)
		end
		mobile = mobile or unitID
	end
	if mobile then
		local OTHER = self.ai.armygm.DEFS[spGetUnitDefID(mobile)]
		return "cause=mobile by=" .. (OTHER and OTHER.name or "?") .. " team=" .. tostring(spGetUnitTeam(mobile))
	end
	local fits = self.ai.buildgm:ClassOf(defID) and tostring(self.ai.buildgm:Fits(defID, x, z, 0)) or "none"
	return "cause=terrain fits=" .. fits
end

function BuildersTM:whose(unitID) --of a unit: ours, ally (another team of the alliance) or enemy
	if spGetUnitTeam(unitID) == self.teamId then
		return "ours"
	end
	return spGetUnitAllyTeam(unitID) == self.ai.allyId and "ally" or "enemy"
end

function BuildersTM:CountExit()
	self.counts.exits = self.counts.exits + 1
end

--the line of a builder that stops, counted: a problem (idle builders are a serious error), or the end of the game
function BuildersTM:IdleLine(builder, reason)
	self.counts.idleLines = self.counts.idleLines + 1
	if not DebugGM.LINES.idle then
		return
	end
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

--a builder of ours is dead: the line bdead of the black box, with its job and need then, its role, and how far it was
--from the base centre, in elmos and in parts of the diagonal of the map (-1 without a base centre)
function BuildersTM:BBDead(builder)
	if builder.home then
		self:FleeEnd(builder, "dead", spGetGameFrame())
	end
	local x, _, z = spGetUnitPosition(builder.id)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local base = -1
	if x and baseX then
		base = Toolbox.Distance(x, z, baseX, baseZ)
	end
	local gridgm = self.ai.gridgm
	local diagonal = math.sqrt(gridgm.elmoMapSizeX ^ 2 + gridgm.elmoMapSizeZ ^ 2)
	local text = string.format(
		"unit=%d def=%s job=%s need=%s role=%s base=%d part=%.3f step=%d",
		builder.id,
		builder.UNIT.name,
		tostring(builder.job),
		tostring(builder.need),
		self.ai.tactictm:BuilderRole(builder),
		base,
		base < 0 and -1 or base / diagonal,
		builder.step or 0 --of the commander (CommanderB)
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "bdead", text)
end

function BuildersTM:NeedStats() --"12:mex,13:help": the intent of every builder, for the line of EconomyTM
	local parts = {}
	for n, builder in ipairs(self.LIST) do
		parts[n] = builder.id .. ":" .. (builder.waiting and "idle" or builder.need or "-")
	end
	return #parts > 0 and table.concat(parts, ",") or "none"
end

-- the jobs

--the place it has, if no building is there yet (of a reclaim, the panel keeps its place); it has no job
function BuildersTM:release(builder)
	if builder.job == "reclaim" and builder.key then
		self.ai.buildingstm:ReclaimFailed(builder.key, builder.id, builder.buildingID)
	elseif builder.key and not builder.buildingID then
		self.ai.buildingstm:Release(builder.key, builder.id)
	end
	local dropped = builder.job == "defence" and not builder.buildingID
	builder:Clear()
	if dropped then
		self.ai.placementtm:Dropped()
	end
end

--the job of a free builder: the first job of the opening it can do, else the first intent it can do, else help. While
--an urgent order stops the spending (EconomyTM:Blocked), it helps the building of the order, or takes the order; an
--urgent order not started it takes first if it may (urgentOrder). Order 64: the commander after the opening, out of
--home, only its own jobs (CommanderB:Job). Order 72 (pandaro): a builder of level 2 only the jobs of its post (roleJob:
--t2Job), no urgent order, no help, no job of the opening. With nothing, it waits: written once, and the turns look for
--a job again
function BuildersTM:assign(builder)
	if builder.engineer then --order 60: it only reclaims; order 72: it does not help
		if not self:engineerJob(builder) then
			builder:Wait()
		end
		return
	elseif self.FACTION and builder.id == self.pushExpanderID and self:pushJob(builder) then
		return
	elseif self.FACTION and self:pairJob(builder) then
		return
	elseif self.FACTION and builder.isCommander and not builder.home and self.ai.tactictm:OpeningOver() then
		builder:Job() --order 64: the commander only by CommanderB, no urgent order nor intent of others
		self:pairStart(builder)
		return
	elseif self.FACTION and TacticTM.IsAdvanced(builder.UNIT) and not builder.isCommander then
		if self:roleJob(builder) then
			self:pairStart(builder)
		else
			builder:Wait()
		end
		return
	elseif
		self.FACTION
		and self.ai.economytm:Blocked()
		and (self:tryUrgent(builder) or self:intentJob(builder, false))
	then
		self:pairStart(builder)
		return
	elseif self.FACTION and self:urgentOrder(builder) then
		return
	elseif self.FACTION and (self:openingJob(builder, nil) or self:roleJob(builder)) then
		self:pairStart(builder)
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

--the job of the post (builders_posts.lua), taken: true if so. A T1 lab to reclaim first (tryReclaimLab); an advanced
--builder its own jobs (advancedJob). In the opening, the first intent it can do; after it, a static its own jobs
--(staticJob); energy if its role wants it (TacticTM:RoleEnergy); then an eco builder another T1 lab or the nano turret
--if TacticTM wants one (order 14, pandaro: no energy, no nano), before the storages, else the intents but the
--extractors; an expander its own jobs (expansionJob); a helper helps (helpJob)
function BuildersTM:roleJob(builder)
	local tactictm = self.ai.tactictm
	if self:tryReclaimLab(builder) then
		return true
	elseif TacticTM.IsAdvanced(builder.UNIT) then
		return self:advancedJob(builder)
	elseif not tactictm:OpeningOver() then
		return self:intentJob(builder, false)
	end
	if builder.home then --fled home: the jobs of the base (limitOf)
		return self:intentJob(builder, true)
	elseif builder.isCommander then
		return builder:Job() --CommanderB
	end
	local role = tactictm:BuilderRole(builder)
	if role == "static" then
		return self:staticJob(builder)
	elseif tactictm:RoleEnergy(role) and self:tryEnergy(builder, ROLE_ENERGY) then
		builder.need = "energy:" .. role
		return true
	elseif role == "eco" then --order 58: with no job of its own it helps as a helper (helpJob)
		return self:ecoJob(builder) or self:helpJob(builder)
	elseif role == "expansion" then
		return self:expansionJob(builder)
	end
	return self:helpJob(builder)
end

--the jobs of its own of an eco builder of level 1 after the opening (roleJob): the advanced lab when it is due (order
--60, pandaro: the T2 first; t2First), the lab or the nano turret (nanoFirst), then the intents but the extractors; true
--if taken. Order 60: while it follows, again every HELP_RECHECK (ecoRecheck)
function BuildersTM:ecoJob(builder)
	return self:t2First(builder) or self:tryT1Again(builder) or self:nanoFirst(builder) or self:intentJob(builder, true)
end

--the T1 lab made again (order 60, TacticTM:T1Again), in a cell of the labs: true if taken, a line t1lab of the black box.
--By the eco of level 1 (ecoJob: after the T2, before the nano turrets), the eco of level 2 (t2Job), the commander
--without an eco (CommanderB:Job)
function BuildersTM:tryT1Again(builder)
	local defID, why = self.ai.tactictm:T1Again()
	if not defID or not self:builds(builder, defID) or not self:tryPlace(builder, "lab", defID) then
		return false
	end
	builder.need = "t1lab"
	if DebugGM.BLACKBOX then
		local legal, alive = self:LegalBuilders()
		local text = string.format("unit=%d why=%s builders=%d legal=%d", builder.id, why, alive, legal)
		DebugGM.BB(spGetGameFrame(), self.teamId, "t1lab", text)
	end
	return true
end

function BuildersTM:EcoAlive() --a builder of the post eco, of level 1 or 2
	return self:holder(1, "eco") ~= nil or self:holder(2, "eco") ~= nil
end

--the intent lab:t2 of TacticTM with a score over 0 (due, none of ours yet), taken: true
function BuildersTM:t2First(builder)
	local INTENTS, count = self.ai.tactictm:Intents()
	for n = 1, count do
		local INTENT = INTENTS[n]
		if INTENT.job == "t2lab" and self:tryIntent(builder, INTENT) then
			builder.need = INTENT.name
			return true
		end
	end
	return false
end

--an eco builder of level 1 that follows (helpJob) looks at its jobs (ecoJob, order 60: the four eco of the 59-guarda
--followed the eco of level 2 from the 16' to the end, no nano made): one it can do, it leaves and does it, a line
--ecoleave of the black box; else it goes on following, no new order
function BuildersTM:ecoRecheck(builder, frame)
	builder.checkFrame = frame
	local leaderID = builder.leaderID
	if not self:ecoJob(builder) then
		return
	end
	self.counts.leftHelp = self.counts.leftHelp + 1
	if DebugGM.BLACKBOX then
		local text = string.format("unit=%d leader=%s need=%s", builder.id, tostring(leaderID), tostring(builder.need))
		DebugGM.BB(frame, self.teamId, "ecoleave", text)
	end
end

--order 60 (pandaro: treated as rez, only for the reclaim): an engineer of level 2 reclaims its cell of wrecks (as the
--rez that reclaims, MilitaryTM:RezCell: safe, the closest to the base, one a cell for the rez and the engineers) by
--RECLAIM on its area, a job wrecks. Order 72 (pandaro: a builder of level 2 never helps): else it waits, a line t2idle
--why=nowrecks, and the turns look at the wrecks again. True if it has a job
function BuildersTM:engineerJob(builder)
	return self:engineerWrecks(builder) or self:t2Idle(builder, "nowrecks", "")
end

function BuildersTM:engineerWrecks(builder) --its cell of wrecks (engineerJob), RECLAIM on it: true if so
	local i = self.ai.militarytm:RezCell(builder)
	if not i then
		builder.rezCell = nil
		return false
	end
	local grid = self.ai.gridgm
	local POS = grid.CELLS[i].POS
	self:release(builder)
	builder:ReclaimArea(i, POS.x, POS.z, grid.gridSize * 0.71)
	builder.need = "engineer:wrecks"
	return true
end

--the intent lab or buildpower of TacticTM, the higher first, if there is one (its rule true): taken, true. The lab too
--(order 15): a lab spends at most what its units take to come out, and more nanos by it do not make them come out faster
function BuildersTM:nanoFirst(builder)
	local INTENTS, count = self.ai.tactictm:Intents()
	for n = 1, count do
		local INTENT = INTENTS[n]
		if (INTENT.job == "buildpower" or INTENT.job == "lab") and self:tryIntent(builder, INTENT) then
			builder.need = INTENT.name
			return true
		end
	end
	return false
end

--the first advanced builder upgrades our extractors first (TacticTM:FirstT2Mex); then the job of its post
--(builders_posts.lua)
function BuildersTM:advancedJob(builder)
	if self.ai.tactictm:FirstT2Mex(builder) and self:tryMex2(builder) then
		builder.need = "t2first"
		return true
	end
	return self:t2Job(builder)
end

--the builder helps the building of the urgent order (TacticTM:Urgent) once it is started, if it reaches it
function BuildersTM:tryUrgent(builder)
	local _, unitID = self.ai.tactictm:Urgent()
	local x, _, z = spGetUnitPosition(builder.id)
	local targetX, _, targetZ = spGetUnitPosition(unitID or 0)
	local UNIT = targetX and self.ai.armygm.DEFS[spGetUnitDefID(unitID)]
	if not unitID or not x or not targetX or not self:mayHelp(builder, x, z, targetX, targetZ, UNIT, true) then
		return false
	end
	builder:Assist(unitID, false)
	builder.need = "urgent"
	return true
end

--the urgent order of TacticTM not started (Urgent), taken by the builder if it is the first order that it may do
--(tryOrder, by its role): true if so
function BuildersTM:urgentOrder(builder)
	local key, unitID = self.ai.tactictm:Urgent()
	if not key or unitID or not self:tryOrder(builder, key) then
		return false
	end
	builder.need = "urgent"
	return true
end

--the T1 lab that TacticTM wants reclaimed (LabToReclaim), if no other builder reclaims it and the builder reaches it;
--a lab of ours finished, by its card: not once it is dead, as LabsTM hears of it after this module
function BuildersTM:tryReclaimLab(builder)
	local labId = self.ai.tactictm:LabToReclaim()
	local x, _, z = spGetUnitPosition(builder.id)
	local LAB = labId and self.ai.alliesam:Unit(labId) ---@type table?
	local ours = LAB ~= nil and not LAB.dead and LAB.team == self.teamId and LAB.finished and LAB.x ~= nil
	if not labId or not LAB or not ours or not x then
		return false
	end
	local labX, labZ = LAB.x, LAB.z
	if not self:mayHelp(builder, x, z, labX, labZ, LAB.UNIT) then
		return false
	end
	for _, other in ipairs(self.LIST) do
		if other.job == "reclaim" and other.buildingID == labId then
			return false
		end
	end
	builder:Reclaim(labId, nil, nil, labX, labZ)
	builder.need = "reclaimLab"
	self.ai.tactictm:ReclaimStarted(builder, labId)
	return true
end

--an expander (order 49): the radar of its last extractor (expanderRadar, order 58), a geothermal or an extractor, else it
--keeps its post and helps (helpJob)
function BuildersTM:expansionJob(builder)
	if self:expanderRadar(builder) or self:tryGeo(builder) or self:expanderMex(builder) then
		return true
	end
	return self:helpJob(builder)
end

function BuildersTM:expanderMex(builder) --the next extractor (tryMex), of the expansion
	if self:tryMex(builder) then
		builder.need = "expansion"
		return true
	end
	return false
end

--order 24: a free geo spot in our area (BuildingsTM:FreeGeo, the closest to the builder) is taken as an extractor, with
--the geothermal of the faction, by the closest builder in expansion to it (closestExpansion)
function BuildersTM:tryGeo(builder)
	local defID = self.DEFS.geo
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x or not self:builds(builder, defID) then
		return false
	end
	local buildingstm = self.ai.buildingstm
	local g, geoX, geoZ = buildingstm:FreeGeo(builder.UNIT, x, z)
	if not g or not self:closestExpansion(builder, defID, geoX, geoZ) then
		return false
	end
	local key, placeX, placeZ = buildingstm:TakeGeo(g, defID, builder.id)
	if not key then
		return false
	end
	builder:Build("geo", key, defID, placeX, placeZ)
	builder.need = "geo"
	return true
end

--the builder is the closest to x, z (in a straight line) of the builders in expansion that make defID and reach it
function BuildersTM:closestExpansion(builder, defID, x, z)
	local tactictm, least, best = self.ai.tactictm, math.huge, nil ---@type table, number, table?
	for _, other in ipairs(self.LIST) do
		local expanding = other == builder
			or other.ready and not other.home and tactictm:BuilderRole(other) == "expansion"
		if expanding and self:mayDefend(other, defID, x, z) then
			local otherX, _, otherZ = spGetUnitPosition(other.id)
			local distance = (otherX - x) ^ 2 + (otherZ - z) ^ 2
			if distance < least or distance == least and best and other.id < best.id then
				least, best = distance, other
			end
		end
	end
	return best == builder
end

--pandaro (order 24): a light laser tower that covers every group of extractors; not one for each, but where one covers
--three, there. Order 53 (pandaro: «you are there for that, you do not leave without the mex and the tower»): a builder
--that takes an extractor or a geothermal (not of the start, not an eco builder) makes there both before another job;
--with the metal stored over GROUP_TOWER_METAL of the storage the tower first, else the extractor first. The tower by the
--vote (mexTower, order 57); one try for the tower, if it has none the builder goes on. Fled, it finishes what is left when it is back: the extractor if the place is still free (the place is
--let go while the tower is made), the tower if the extractor is alive. A line of the pair: none
function BuildersTM:pairStart(builder)
	local kind = builder.job
	if kind ~= "mex" and kind ~= "geo" or builder.need == "startMex" or self:limitOf(builder) == "eco" then
		return
	end
	local x, z, key, defID = builder.x, builder.z, builder.key, builder.defID
	builder.pairNext, builder.pairX, builder.pairZ, builder.pairKey = "tower", x, z, key
	builder.pairDef, builder.pairJob, builder.pairID = defID, kind, false
	builder.pairPush = builder.need == "push"
	local economytm = self.ai.economytm
	local storage = economytm:Now("metal", "storage")
	local metal = storage > 0 and economytm:Now("metal", "level") / storage or 0
	if metal <= GROUP_TOWER_METAL then
		return
	end
	if self:mexTower(builder, x, z) then
		self.ai.buildingstm:Release(key, builder.id) --the place of the extractor let go: taken again after (pairJob)
		builder.pairNext = "mex"
	else
		builder.pairNext = nil --the tower has no place: the extractor alone, its order stays
	end
end

--the other one of the pair (pairStart) after one is done, out of home: true if it took it. The tower if the extractor
--made first is alive; the extractor if its place is free
function BuildersTM:pairJob(builder)
	local next = builder.pairNext
	if not next or builder.home then
		return false
	end
	builder.pairNext = nil
	if next == "tower" then
		return builder.pairID
			and spGetUnitDefID(builder.pairID) ~= nil
			and self:mexTower(builder, builder.pairX, builder.pairZ)
	end
	local key, x, z = self.ai.buildingstm:Retake(builder.pairKey, builder.pairDef, builder.id)
	if not key then
		return false
	end
	builder:Build(builder.pairJob, key, builder.pairDef, x, z)
	builder.need = "pair"
	return true
end

--the build jobs of the opening, as intents of their own: what they build and how many may be under way
local ENERGY_INTENT = { job = "energy", pending = 2 }
local OPENING_INTENTS = {
	energy = ENERGY_INTENT,
	startEnergy = ENERGY_INTENT,
	energyUntilUp = ENERGY_INTENT,
	energyShort = ENERGY_INTENT,
	energyStall = ENERGY_INTENT,
	converter = { job = "converter", pending = 1 },
	mstorage = { job = "mstorage", pending = 1 },
	nano = { job = "buildpower", pending = 1 },
}
---@type table<string, boolean> the jobs that help
local ASSISTS = { assistLab = true, assistNano = true, assistRadar = true, assistLlt = true }

--the first job of the opening for the builder that it can do, taken: true if so. Of the ones before the job before,
--if given
function BuildersTM:openingJob(builder, before)
	local tactictm = self.ai.tactictm
	local JOBS, count = tactictm:OpeningJobs(builder)
	for n = 1, count do
		local job = JOBS[n] --[[@as string]]
		if job == before then
			return false
		elseif self:tryOpening(builder, job) then
			builder.need, builder.opening = builder.need or job, true
			if ASSISTS[job] then
				builder.helping, builder.checkFrame = true, spGetGameFrame()
			end
			tactictm:OpeningLine(builder, builder.need)
			return true
		end
	end
	return false
end

--what a builder does for a job: of an intent of TacticTM (INTENT its record) or of the opening (see Openings; INTENT
--nil, but for the build jobs of OPENING_INTENTS). True if it took it. A job that is not here builds near the middle of
--the base (nearBase)
local JOBS = {} ---@type table<string, fun(self: table, builder: table, INTENT: table?): boolean>

--the building of FactionLists named as the job near the middle of the base, in a cell of the role mix, while fewer than
--pending are under way: storage, mstorage, converter
local function nearBase(self, builder, INTENT)
	local job = INTENT.job
	local defID = self.DEFS[job]
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	return self:tryPlace(builder, job, defID, "mix")
end

function JOBS.mex(self, builder)
	return self:tryMex(builder)
end
JOBS.expand = JOBS.mex

function JOBS.buildpower(self, builder, INTENT)
	return self:tryBuildpower(builder, INTENT)
end

function JOBS.energy(self, builder, INTENT)
	return self:tryEnergy(builder, INTENT)
end

function JOBS.defence(self, builder, INTENT)
	return self:tryDefence(builder, INTENT)
end

--another lab of the kind of TacticTM (an intent); in the opening, the lab of FactionLists in a cell of its own
function JOBS.lab(self, builder, INTENT)
	if not INTENT then
		return self:tryPlace(builder, "lab", self.DEFS.lab)
	end
	return self:tryLabOf(builder, INTENT, "NewLab")
end

function JOBS.rolelab(self, builder, INTENT)
	return self:tryLabOf(builder, INTENT, "RoleLab")
end

function JOBS.t2lab(self, builder, INTENT)
	return self:tryLabOf(builder, INTENT, "T2Lab")
end

function JOBS.order(self, builder)
	return self:tryOrder(builder)
end

function JOBS.mex2(self, builder)
	return self:tryMex2(builder)
end

function JOBS.fusion(self, builder, INTENT)
	return self:tryFusion(builder, INTENT)
end

function JOBS.aconverter(self, builder, INTENT)
	return self:tryAconverter(builder, INTENT)
end

--the extractors of the start, within the walk of START_MEX_LEAST, then of MEX_WALK, seconds
function JOBS.startMex(self, builder)
	local walk = self.ai.buildingstm:Count() < Openings.START_MEX_LEAST and Openings.MEX_WALK_LEAST or Openings.MEX_WALK
	local x, _, z = spGetUnitPosition(builder.id)
	return x ~= nil and self:tryMex(builder, x, z, walk * (builder.UNIT.speed or 0))
end

function JOBS.assistLab(self, builder)
	return self:tryLab(builder)
end

function JOBS.assistNano(self, builder)
	return self:tryAssist(builder, self.DEFS.nano)
end

function JOBS.assistRadar(self, builder) --order 75
	return self:tryAssist(builder, self.DEFS.radar)
end

function JOBS.assistLlt(self, builder) --order 75
	return self:tryAssist(builder, self.DEFS.llt)
end

function JOBS.llt(self, builder)
	return self:Doing("llt") == 0 and self:tryTower(builder)
end

function JOBS.baseRadar(self, builder)
	local defID = self.DEFS.radar
	return defID ~= nil
		and self:Doing("baseRadar") == 0
		and self:builds(builder, defID)
		and self:tryPlace(builder, "radar", defID, "mix")
end

function JOBS.eco(self, builder)
	return self:intentJob(builder, true)
end

--the job of the opening (see Openings), if the builder can do it now: true if so
function BuildersTM:tryOpening(builder, job)
	local INTENT = OPENING_INTENTS[job]
	if INTENT then
		return self:tryIntent(builder, INTENT)
	end
	return JOBS[job](self, builder, nil)
end

--the builder helps the construction of defID of ours closest to it, else the builder of ours that goes to build one
function BuildersTM:tryAssist(builder, defID)
	local x, _, z = spGetUnitPosition(builder.id)
	if not x or not defID then
		return false
	end
	local best, least = nil, math.huge ---@type integer?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, UNFINISHED_KEY)) do
		local distance = CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 or math.huge
		if CARD.defId == defID and distance < least then
			best, least = CARD.id, distance
		end
	end
	for unitID, other in pairs(self.BUILDERS) do
		if not best and other ~= builder and other.defID == defID and not other.buildingID then
			best = unitID
		end
	end
	if not best then
		return false
	end
	builder:Assist(best, false)
	return true
end

--the building of kind (llt, radar) in a cell of the role outpost, on the free place closest to x, z
function BuildersTM:tryOutpost(builder, kind, x, z)
	local defID = self.DEFS[kind]
	if not defID or not self:builds(builder, defID) then
		return false
	end
	local key, placeX, placeZ = self.ai.placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, x, z)
	if not key then
		return false
	end
	builder:Build(kind, key, defID, placeX, placeZ)
	return true
end

--the first intent to build of TacticTM that the builder can do, taken: true if so; but the extractors with noMex (the
--advanced ones too, order 48: the eco of level 2). Far
--from the base, the extractors and the towers only, if a builder is near the base (but an eco builder, that goes back).
--An eco builder only ECO_JOBS, one of the expansion none of BASE_JOBS, a static only the defence (limitOf)
local FAR_JOBS = { mex = true, mex2 = true, defence = true } ---@type table<string, boolean>
function BuildersTM:intentJob(builder, noMex)
	local tactictm = self.ai.tactictm
	local INTENTS, count = tactictm:Intents()
	local limit = self:limitOf(builder)
	local far = limit ~= "eco" and self:farFromBase(builder)
	--after the opening a builder of level 1 makes energy by its role (roleJob), not for the option
	local noEnergy = tactictm:OpeningOver() and not TacticTM.IsAdvanced(builder.UNIT)
	for n = 1, count do
		local INTENT = INTENTS[n]
		local job = INTENT.job
		local allowed = (not far or FAR_JOBS[job])
			and not (noMex and (job == "mex" or job == "mex2"))
			and not (noEnergy and job == "energy")
			and (limit ~= "eco" and limit ~= "home" or ECO_JOBS[job])
			and not (limit == "expansion" and BASE_JOBS[job])
			and not (limit == "static" and job ~= "defence")
		if INTENT.family == "build" and allowed and self:tryIntent(builder, INTENT) then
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

--x, z is in the base: within BASE_REACH from its middle (true without a middle)
function BuildersTM:InBase(x, z)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	return not baseX or (x - baseX) ^ 2 + (z - baseZ) ^ 2 <= BASE_REACH * BASE_REACH
end

--the role of the builder that limits what it does (decision 66): eco (ECO_JOBS, ECO_HELP), expansion (not back to the
--base for its jobs) or static (the defences, order 25), of a builder of level 1 after the opening
--(TacticTM:BuilderRole); nil for the
--commander (home at its step home, order 64), an advanced builder and in the opening. A builder fled home (flee): home, the jobs of eco in the base
function BuildersTM:limitOf(builder)
	if builder.home then
		return "home"
	elseif builder.isCommander then
		return builder.step == 4 and "home" or nil --order 64: home (CommanderB)
	end
	local role = self.ai.tactictm:BuilderRole(builder)
	return (role == "eco" or role == "expansion" or role == "static") and role or nil
end

--an intent done by the builder, if it builds its building, fewer than its pending are under way, and there is a place
--for it: true if so. energy: a tidal generator in the water, else the solar or the wind generator of EconomyTM;
--storage, mstorage, converter: near the middle of the base; defence: a tower for the point of PlacementTM; radar: near the
--extractor or point out of radar closest to the builder
function BuildersTM:tryIntent(builder, INTENT)
	return (JOBS[INTENT.job] or nearBase)(self, builder, INTENT)
end

--the lab that TacticTM chooses with choose (NewLab: another lab; RoleLab: of planes, a shipyard, of the land; T2Lab:
--the advanced lab, told to TacticTM when taken), in a cell of its own, while fewer than pending are under way
function BuildersTM:tryLabOf(builder, INTENT, choose)
	local tactictm = self.ai.tactictm
	local defID = tactictm[choose](tactictm)
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	elseif not self:tryPlace(builder, "lab", defID) then
		return false
	end
	if choose == "T2Lab" then
		tactictm:T2LabTaken(builder, defID, INTENT)
	end
	return true
end

--the first order of TacticTM that the builder may do (OrderJob), on the free place closest to where PlacementTM says, if
--the builder reaches it (the commander only where it may work); an order with no place is left for a while (OrderFailed).
--An eco builder none (order 14), one of the expansion not one of the base but a tower, a static only a tower. With
--key, only that order
function BuildersTM:tryOrder(builder, key)
	local tactictm = self.ai.tactictm
	local JOB, defID, x, z, role = tactictm:OrderJob(builder)
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not JOB or not builderX or not self:builds(builder, defID) or key and JOB.key ~= key then
		return false
	elseif not self:orderAllowed(builder, defID, x, z) then
		return false
	elseif not self.ai.mapgm:Reachable(builder.UNIT.mtype, builderX, builderZ, x, z) then
		return false
	elseif builder.isCommander and not self.ai.buildingstm:MayWork(x, z) then
		return false
	end
	local key, placeX, placeZ = self.ai.placementtm:PlaceNear(role, defID, builder.id, builder.UNIT, x, z)
	if not key then
		tactictm:OrderFailed(JOB)
		return false
	end
	builder:Build("order", key, defID, placeX, placeZ)
	tactictm:OrderTaken(JOB, builder, defID)
	return true
end

function BuildersTM:orderAllowed(builder, defID, x, z) --by the role of the builder (limitOf), the order of defID at x, z
	local limit = self:limitOf(builder)
	if not limit then
		return true
	end
	if limit == "eco" or limit == "home" then
		return false
	end
	local tower = PlacementTM.IsTower(self.ai.armygm.DEFS[defID])
	return tower or limit ~= "static" and not self:InBase(x, z)
end

--an advanced extractor on the spot of PlacementTM:Mex2: on an extractor of ours, that the engine reclaims when it is
--finished, or on an empty spot (order 58: a line emptymex of the black box; no tower of its own, the vote sees it)
function BuildersTM:tryMex2(builder)
	local defID = self.DEFS.mex2
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x or not self:builds(builder, defID) then
		return false
	end
	local key, spotX, spotZ, empty = self.ai.placementtm:Mex2(builder, defID, x, z)
	if not key then
		return false
	end
	builder:Build("mex2", key, defID, spotX, spotZ)
	if empty and DebugGM.BLACKBOX then
		local text = string.format("unit=%d spot=%d x=%d z=%d", builder.id, -key, spotX, spotZ)
		DebugGM.BB(spGetGameFrame(), self.teamId, "emptymex", text)
	end
	return true
end

--the fusion of the level 2, or the advanced one if the builder builds it, TacticTM wants it (AdvancedFusion) and fewer
--than pending are under way, and no very big building is (bigWait, order 75); in a cell of its own (tryPlace)
function BuildersTM:tryFusion(builder, INTENT)
	local tactictm = self.ai.tactictm
	local defID, advanced = self.DEFS.fusion, self.DEFS.afusion
	local wanted = advanced and self:builds(builder, advanced) and tactictm:AdvancedFusion(defID)
	if wanted and not self:underWay(advanced, INTENT) then
		defID = advanced
	end
	if not defID or not self:builds(builder, defID) or self:bigWait(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	return self:tryPlace(builder, "fusion", defID)
end

--order 75 (pandaro): at most one very big building under way for the team, among the fusion, the advanced fusion and
--the lab of level 3. Under way: a building of ours started and not finished, or a place promised to a builder that has
--not started it (BuildingsTM:CountOf, TacticTM:T3Building). The def ID of the one under way (of the lab of level 3, the
--one the builder builds, -1 if none); nil if none
function BuildersTM:bigBusy(builder)
	local tactictm = self.ai.tactictm
	if tactictm:T3Building() then
		return tactictm:T3Lab(builder) or -1
	end
	for _, kind in ipairs(VERY_BIG_KINDS) do
		local defID = self.DEFS[kind]
		local _, pending = self.ai.buildingstm:CountOf(defID or 0)
		if defID and pending > 0 then
			return defID
		end
	end
	return nil
end

--the very big building defID waits while another one is under way (bigBusy): true if so. The black box: "[SGO bb]
--<frame> <team> bigwait def=armfus busy=armafus", the one that waits and the one under way, once for every change
function BuildersTM:bigWait(builder, defID)
	local busy = self:bigBusy(builder)
	if busy and DebugGM.BLACKBOX and (defID ~= self.bigWaitDef or busy ~= self.bigWaitBusy) then
		local DEFS = self.ai.armygm.DEFS
		local text = string.format("def=%s busy=%s", DEFS[defID].name, DEFS[busy] and DEFS[busy].name or "t3")
		DebugGM.BB(spGetGameFrame(), self.teamId, "bigwait", text)
	end
	self.bigWaitDef, self.bigWaitBusy = busy and defID, busy
	return busy ~= nil
end

--the advanced converter, while fewer than pending are under way, in a cell of its own (tryPlace)
function BuildersTM:tryAconverter(builder, INTENT)
	local defID = self.DEFS.aconverter
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	return self:tryPlace(builder, "aconverter", defID)
end

--the advanced geothermal (order 72, the eco of level 2: BuildersTM:t2EcoJob) on the closest free geo spot that the
--builder reaches (BuildingsTM:FreeGeo): true if taken
function BuildersTM:tryAgeo(builder)
	local defID = self.DEFS.ageo
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x or not self:builds(builder, defID) then
		return false
	end
	local buildingstm = self.ai.buildingstm
	local g = buildingstm:FreeGeo(builder.UNIT, x, z)
	local key, placeX, placeZ = nil, nil, nil ---@type integer?, number?, number?
	if g then
		key, placeX, placeZ = buildingstm:TakeGeo(g, defID, builder.id)
	end
	if not key then
		return false
	end
	builder:Build("geo", key, defID, placeX, placeZ)
	return true
end

--the building defID for the job kind: in a cell of a role of its own (PlacementTM:Place: next to the base, decision 78);
--with role, on the free place of a cell of the role closest to the middle of the base (PlacementTM:NearBase)
function BuildersTM:tryPlace(builder, kind, defID, role)
	local placementtm = self.ai.placementtm
	local key, x, z ---@type integer?, number?, number?
	local eco = ECO_PLACED[kind]
	if eco then --order 73 (pandaro): the economy on the place closest to a nano turret finished, if there is one
		key, x, z = placementtm:EcoPlace(role or kind, defID, builder.id, builder.UNIT, role == nil)
	end
	if not key and role then
		key, x, z = placementtm:NearBase(role, defID, builder)
	elseif not key then
		key, x, z = placementtm:Place(kind, defID, builder.id, builder.UNIT)
	end
	if not key then
		return false
	end
	if eco and DebugGM.BLACKBOX then
		local text = string.format(
			"def=%s cell=%d nano=%d",
			self.ai.armygm.DEFS[defID].name,
			math.floor(key / BuildingsTM.KEY_STEP),
			placementtm:NanoDistance(x, z)
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "ecoplace", text)
	end
	builder:Build(kind, key, defID, x, z)
	return true
end

--a tidal generator in a cell of the role mix if the tides are enough and the builder makes it, else the solar or the
--wind generator of EconomyTM, the advanced solar instead of them if due (advancedSolar: on Isidis the wind falls to 4
--a generator for minutes, order 15); while fewer energy buildings than pending are under way. A builder of the expansion makes it where it is, in a cell of the role outpost
--(order 15; STAI: the role expansion builds it by itself), else in the base. With a fusion of ours finished (order 58)
--only the solar, wherever the wind
function BuildersTM:tryEnergy(builder, INTENT)
	local economytm = self.ai.economytm
	local pending = 0
	for _, kind in ipairs(ENERGY_KINDS) do
		local _, under = self.ai.buildingstm:CountOf(self.DEFS[kind] or 0)
		pending = pending + under
	end
	if INTENT.pending ~= nil and pending >= INTENT.pending then
		return false
	end
	local fusion = self.ai.tactictm:Input("fusions") > 0 --order 58: with a fusion of ours, only the solar
	local tide = self.DEFS.tide
	if
		not fusion
		and economytm:Tidal()
		and tide
		and self:builds(builder, tide)
		and self:tryPlace(builder, "tide", tide, "mix")
	then
		return true
	end
	if not fusion and self:advancedSolar(builder) and self:tryPlace(builder, "advsol", self.DEFS.advsol, "mix") then
		return true
	end
	local kind = fusion and "solar" or economytm:EnergyKind()
	local defID = self.DEFS[kind]
	if not defID or not self:builds(builder, defID) then
		return false
	end
	local x, _, z = spGetUnitPosition(builder.id)
	if x and self:limitOf(builder) == "expansion" and self:tryOutpost(builder, kind, x, z) then
		return true
	end
	return self:tryPlace(builder, kind, defID)
end

--an eco builder that makes it, the incomes over its costs in ADVSOL_SECONDS
function BuildersTM:advancedSolar(builder)
	local economytm, defID = self.ai.economytm, self.DEFS.advsol
	if not defID or self:limitOf(builder) ~= "eco" or not self:builds(builder, defID) then
		return false
	end
	local UNIT = self.ai.armygm.DEFS[defID] ---@type table
	return economytm:Now("energy", "income") >= UNIT.energyCost / ADVSOL_SECONDS
		and economytm:Now("metal", "income") >= UNIT.metalCost / ADVSOL_SECONDS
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

--the buildings of defID not finished are as many as the intent allows; not the ones of the front (order 44: the nano
--turrets of frontNano)
function BuildersTM:underWay(defID, INTENT)
	local _, pending = self.ai.buildingstm:CountOf(defID, "outpost")
	return INTENT.pending ~= nil and pending >= INTENT.pending
end

--more buildpower (order 58, pandaro: the lab first): a nano turret around the lab of NanoCentre (the highest; none
--without a lab), where it
--reaches it (its buildDistance): in the cell of the lab (LAB_NANOS), else in a cell of the role nano opened, else in a
--new one, the closest to the lab; else on the place kept for one in a cell of the energy (one for every cell that no
--other reaches), making room for it in a cell without (BuildingsTM:NanoRoom, a panel reclaimed if the cell is full),
--not in a square of 2 x 2 cells half full of them (NanoCrowded); else none. The builders of the lab are an intent of
--their own (TacticTM)
function BuildersTM:tryBuildpower(builder, INTENT)
	local defID = self.DEFS.nano
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	local placementtm = self.ai.placementtm
	local x, z, lab = placementtm:NanoCentre()
	if not x or not z then
		return false
	end
	local reach = self.ai.armygm.DEFS[defID].buildDistance or 0
	local where = "lab"
	local key, placeX, placeZ = nil, nil, nil ---@type integer?, number?, number?
	if lab then
		key, placeX, placeZ = placementtm:PlaceInLab(defID, builder.id, x, z, LAB_NANOS, reach)
	end
	if lab and not key then
		key, placeX, placeZ = placementtm:PlaceNear("nano", defID, builder.id, builder.UNIT, x, z, nil, reach)
	end
	if not key then
		where = "eco"
		key, placeX, placeZ = self:ecoNano(builder, defID, x, z)
		if key == true then
			return true
		end
	end
	if not key then
		return false
	end
	builder:Build("nano", key, defID, placeX, placeZ)
	if DebugGM.BLACKBOX then
		local distance = Toolbox.Distance(x, z, placeX, placeZ)
		local text = string.format(
			"unit=%d where=%s x=%d z=%d lab=%d reaches=%s",
			builder.id,
			where,
			placeX,
			placeZ,
			distance,
			tostring(distance <= reach)
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "nanoplace", text)
	end
	return true
end

--the place of a nano turret in a cell of the energy (PlacementTM:PlaceNano), the closest to x, z: its key and x, z. With
--none, room in the cell that a nano turret reaches the least (NanoGap): a free place of it, or a panel to reclaim, one
--at a time; true if the builder goes to reclaim it
function BuildersTM:ecoNano(builder, defID, x, z)
	local buildingstm = self.ai.buildingstm
	local key, placeX, placeZ = self.ai.placementtm:PlaceNano(defID, builder.id, x, z)
	if key then
		return key, placeX, placeZ
	end
	local i = buildingstm:NanoGap(defID)
	if not i or self:reclaiming() then
		return
	end
	local room, why, panel, nanoKey, panelX, panelZ = buildingstm:NanoRoom(i, defID, builder.id)
	self:reclaimLine(builder, i, room, why, panel)
	if room == "place" then
		return self.ai.placementtm:PlaceNano(defID, builder.id, x, z)
	elseif room == "reclaim" then
		builder:Reclaim(panel, nanoKey, defID, panelX, panelZ)
		return true
	end
end

function BuildersTM:reclaiming() --a builder of ours reclaims a panel
	for _, builder in ipairs(self.LIST) do
		if builder.job == "reclaim" then
			return true
		end
	end
	return false
end

--"[SGO reclaim] team=1 frame=9000 cell=34 room=reclaim why=covered when laid out panel=5012 builder=12": the room for a
--nano turret in a cell of the energy (DebugGM.LINES.reclaim)
function BuildersTM:reclaimLine(builder, i, room, why, panel)
	if not DebugGM.LINES.reclaim then
		return
	end
	Spring.Echo(
		string.format(
			"[SGO reclaim] team=%d frame=%d cell=%d room=%s why=%s panel=%s builder=%d",
			self.teamId,
			spGetGameFrame(),
			i,
			tostring(room),
			tostring(why),
			tostring(panel),
			builder.id
		)
	)
end

--a tower for the point of PlacementTM (Target), the one of CompositionTM against its layer (of the ground: in the cell of
--the best vote for the tower, BuildersTM:voteCell, order 44, if any): by the free builder
--closest to it, while fewer towers than pending are under way. In a cell of the role outpost, for the base of the role
--mix, on the free place closest to the point; if that is out of the range of the tower, the point is left out (PlacementTM:Failed)
function BuildersTM:tryDefence(builder, INTENT)
	local placementtm, compositiontm = self.ai.placementtm, self.ai.compositiontm
	local TARGET = placementtm:Target()
	if not TARGET or not compositiontm or self:towersUnderWay() >= (INTENT.pending or math.huge) then
		return false
	end
	local defID, RECORD = compositiontm:ChooseTower(builder.UNIT, TARGET.layer)
	local distance = defID
		and not self:bigBlocked(builder, defID)
		and self:closestFree(builder, defID, TARGET.x, TARGET.z)
	if not distance then
		return false
	end
	local role = TARGET.kind == "base" and "mix" or "outpost"
	local range = self.ai.armygm.DEFS[defID].RANGE[TARGET.layer]
	local atX, atZ = TARGET.x, TARGET.z
	local front = TARGET.layer == "G" and self:voteCell(builder, defID) --order 44: the cell of the best vote
	if front then
		atX, atZ, role = self.ai.gridgm.CELLS[front].POS.x, self.ai.gridgm.CELLS[front].POS.z, "outpost"
	end
	local key, x, z = placementtm:PlaceWithin(role, defID, builder, atX, atZ, range, TARGET.layer)
	if not key then
		placementtm:Failed(TARGET)
		return false
	end
	placementtm:Line(builder, defID, RECORD, TARGET, distance)
	builder:Build("defence", key, defID, x, z)
	placementtm:Taken()
	return true
end

function BuildersTM:towersUnderWay() --the towers of ours not finished, and the ones that builders go to make
	local count = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, UNFINISHED_KEY)) do
		count = count + (PlacementTM.IsTower(CARD.UNIT) and 1 or 0)
	end
	for _, builder in ipairs(self.LIST) do
		count = count + ((builder.job == "defence" and not builder.buildingID) and 1 or 0)
	end
	return count
end

--the distance of the builder to x, z if it is the free builder closest to it that makes defID and reaches it, nil if
--not: a free builder waits, helps, or is the one that looks for a job, not a static (its own jobs); the commander only in
--our area
function BuildersTM:closestFree(builder, defID, x, z)
	local least, best = math.huge, nil ---@type number, table?
	for _, other in ipairs(self.LIST) do
		local free = other == builder or other.ready and (other.waiting or other.helping)
		if free and self:limitOf(other) ~= "static" and self:mayDefend(other, defID, x, z) then
			local otherX, _, otherZ = spGetUnitPosition(other.id)
			local distance = otherX and (otherX - x) ^ 2 + (otherZ - z) ^ 2 or math.huge
			if distance < least or distance == least and best and other.id < best.id then
				least, best = distance, other
			end
		end
	end
	return best == builder and math.sqrt(least) or nil
end

--the builder may make the tower defID at x, z: it builds it and reaches it; the commander in its lane (order 43: the
--towers go with the line)
function BuildersTM:mayDefend(builder, defID, x, z)
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not builderX or not self:builds(builder, defID) then
		return false
	elseif builder.isCommander and not self.ai.buildingstm:InLane(x, z) then
		return false
	end
	return self.ai.mapgm:Reachable(builder.UNIT.mtype, builderX, builderZ, x, z)
end

--the light laser tower of the base (PlacementTM:BaseTower)
function BuildersTM:tryTower(builder)
	local defID = self.DEFS.llt
	local key, placeX, placeZ = self.ai.placementtm:BaseTower(defID, builder)
	if not key then
		return false
	end
	builder:Build("llt", key, defID, placeX, placeZ)
	return true
end

--the builder helps the lab: guarded while it is built, and in the opening while it makes something or not
function BuildersTM:tryLab(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local lab = x and self:closestLab(true, x, z)
	if lab then
		builder:Assist(lab, true)
		return true
	end
	lab = x and self:closestLab(false, x, z)
	if lab then
		builder:Assist(lab, false)
		return true
	end
	return false
end

function BuildersTM:closestLab(finished, x, z) --the lab of ours finished, or under way, closest to x, z; nil if none
	local best, least = nil, math.huge ---@type integer?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, LAB_KEY)) do
		if CARD.x and CARD.finished == finished then
			local distance = (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2
			if distance < least then
				best, least = CARD.id, distance
			end
		end
	end
	return best
end

--an extractor on the spot of PlacementTM:Mex: within reach of centreX, centreZ if given, else the next one (nextMex)
function BuildersTM:tryMex(builder, centreX, centreZ, reach)
	if not self:builds(builder, self.DEFS.mex or 0) then
		return false
	end
	local key, spotX, spotZ = self.ai.placementtm:Mex(builder, self.DEFS.mex, centreX, centreZ, reach)
	if not key then
		return false
	end
	builder:Build("mex", key, self.DEFS.mex, spotX, spotZ)
	return true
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
	local target, isLab = self:labWorking(builder, x, z), true
	if not target then
		target, isLab = self:constructionToHelp(builder, x, z), false
	end
	if not target then
		target = self:builderToHelp(builder, x, z)
	end
	if not target then
		return false
	end
	builder:Assist(target, isLab)
	builder.need, builder.helping, builder.checkFrame = "help", true, spGetGameFrame()
	return true
end

--the construction of ours that the builder may help, the closest by road of the closest ones in a straight line; nil
function BuildersTM:constructionToHelp(builder, x, z)
	local count = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, UNFINISHED_KEY)) do
		local helps = CARD.UNIT.isImmobile and CARD.x and self:sameRole(builder, self:builderOf(CARD.id))
		if helps and self:mayHelp(builder, x, z, CARD.x, CARD.z, CARD.UNIT) then
			count = self:roadChoice(count, CARD.id, (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2, CARD.x, CARD.z)
		end
	end
	return self:closestByRoadOf(builder, x, z, count)
end

--the other builder of ours with a building to make that the builder may help, the same way; nil. Order 57: one of
--level 2 helps only one of level 2 (pandaro: the T1 help the T2, not the other way)
function BuildersTM:builderToHelp(builder, x, z)
	local count = 0
	local advanced = TacticTM.IsAdvanced(builder.UNIT)
	for unitID, other in pairs(self.BUILDERS) do
		local level = not advanced or TacticTM.IsAdvanced(other.UNIT)
		if other ~= builder and other.defID ~= nil and level and self:sameRole(builder, other) then
			local targetX, _, targetZ = spGetUnitPosition(unitID)
			local UNIT = self.ai.armygm.DEFS[other.defID]
			if targetX and self:mayHelp(builder, x, z, targetX, targetZ, UNIT) then
				count = self:roadChoice(count, unitID, (targetX - x) ^ 2 + (targetZ - z) ^ 2, targetX, targetZ)
			end
		end
	end
	return self:closestByRoadOf(builder, x, z, count)
end

--order 39: a static or an expander of the row helps only a builder of its role (limitOf); the others anyone
function BuildersTM:sameRole(builder, other)
	local limit = self:limitOf(builder)
	if limit ~= "static" and limit ~= "expansion" then
		return true
	end
	return other ~= nil and self:limitOf(other) == limit
end

function BuildersTM:builderOf(unitID) --the builder of ours that builds the unit, nil if none
	for _, other in ipairs(self.LIST) do
		if other.buildingID == unitID then
			return other
		end
	end
	return nil
end

--the unit at distance (squared) among the ROAD_CHOICES closest in a straight line of HELP_IDS, with its place in
--ROAD_XS, ROAD_ZS: by insertion, of two as close the lower ID first (the units come in no order); the new count
function BuildersTM:roadChoice(count, unitID, distance, targetX, targetZ)
	local IDS, DISTANCES, XS, ZS = self.HELP_IDS, self.HELP_DISTANCES, self.ROAD_XS, self.ROAD_ZS
	local n = math.min(count, ROAD_CHOICES - 1) + 1
	while n > 1 and (DISTANCES[n - 1] > distance or DISTANCES[n - 1] == distance and IDS[n - 1] > unitID) do
		IDS[n], DISTANCES[n], XS[n], ZS[n] = IDS[n - 1], DISTANCES[n - 1], XS[n - 1], ZS[n - 1]
		n = n - 1
	end
	IDS[n], DISTANCES[n], XS[n], ZS[n] = unitID, distance, targetX, targetZ
	return math.min(count + 1, ROAD_CHOICES)
end

function BuildersTM:closestByRoadOf(builder, x, z, count) --of the count in HELP_IDS, the closest by road; nil if none
	if count <= 1 then
		return count == 1 and self.HELP_IDS[1] or nil
	end
	local XS, ZS = self.ROAD_XS, self.ROAD_ZS
	local best = self.ai.pathgm:ClosestByRoad(builder.UNIT.mtype, self.ai.allyId, x, z, XS, ZS, count) ---@type integer
	return self.HELP_IDS[math.max(best, 1)]
end

--the builder at x, z reaches the target at targetX, targetZ, a unit of UNIT; the commander only where it may work
--(BuildingsTM:MayWork); an eco
--builder only what is of ECO_HELP, wherever (order 14), one of the expansion or a static only out of the base, or the
--building of the urgent order, urgent (limitOf); they help only a builder of their role (sameRole, order 39)
function BuildersTM:mayHelp(builder, x, z, targetX, targetZ, UNIT, urgent)
	if builder.isCommander and not self.ai.buildingstm:MayWork(targetX, targetZ) then
		return false
	end
	local limit = self:limitOf(builder)
	if limit == "eco" and not (UNIT and ECO_HELP[UNIT.category]) then
		return false
	elseif limit == "expansion" and self:InBase(targetX, targetZ) then
		return false
	elseif limit == "static" and not urgent and self:InBase(targetX, targetZ) then
		return false
	elseif limit == "home" and not self:InBase(targetX, targetZ) then
		return false
	end
	return self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, targetX, targetZ)
end

--the lab of ours, finished, that makes something, closest to x, z, that the builder may help; nil if none
function BuildersTM:labWorking(builder, x, z)
	local best, least = nil, math.huge ---@type integer?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, LAB_KEY)) do
		if CARD.x and CARD.finished then
			local distance = (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2
			local working = spGetUnitIsBuilding(CARD.id) ~= nil
			if distance < least and working and self:mayHelp(builder, x, z, CARD.x, CARD.z, CARD.UNIT) then
				best, least = CARD.id, distance
			end
		end
	end
	return best
end

-- the turn: the orders that failed, the builders without a job or that help, the stats

function BuildersTM:Update()
	local frame = spGetGameFrame()
	self:flee(frame)
	self:postsTurn(frame)
	self:pushRepair()
	local commander = self:Commander()
	if commander then
		commander:Turn(frame) --CommanderB
	end
	self:lookLine(frame)
	local retries = 0
	local allowed = RETRIES * Schedule.Steps(self, "stepFrame", frame) --the retries owed since the last turn
	for _, builder in ipairs(self.LIST) do
		--one not ready waits for its OwnerBuilt, that the framework gives to a unit given or there before the AI too
		if builder.ready and builder.waiting then
			if retries < allowed then
				retries = retries + 1
				self:assign(builder)
			end
		elseif builder.ready and self:ecoDrop(builder) then
			retries = retries + 1
		elseif builder.ready then
			local recheck = builder.opening and OPENING_RECHECK or HELP_RECHECK
			local due = frame - builder.checkFrame > recheck and retries < allowed
			if builder.helping and due then
				retries = retries + 1
				self:recheck(builder, frame)
			elseif due and builder.job == "follow" and self:limitOf(builder) == "eco" then
				retries = retries + 1
				self:ecoRecheck(builder, frame)
			end
			if builder.job and frame - builder.orderFrame > ORDER_GRACE then
				self:check(builder)
			end
		end
	end
	if DebugGM.LINES.buildersStats and frame >= self.nextStats then
		self.nextStats = self.nextStats + STATS_FRAMES
		self:writeStats(frame)
	end
end

--a builder that became eco with a job of ECO_DROP, not of the opening, leaves it and takes another (order 14bis): true
--if so. A line ecodrop of the black box
function BuildersTM:ecoDrop(builder)
	local job = builder.job
	if not job or not ECO_DROP[job] or builder.opening or self:limitOf(builder) ~= "eco" then
		return false
	end
	self.counts.ecoDrop = self.counts.ecoDrop + 1
	if DebugGM.BLACKBOX then
		local text = string.format("unit=%d job=%s need=%s", builder.id, job, tostring(builder.need))
		DebugGM.BB(spGetGameFrame(), self.teamId, "ecodrop", text)
	end
	self:release(builder)
	self:assign(builder)
	return true
end

--ours over the enemy that may fire at x, z (balanceParts of the units of balanceUnits: the army and the towers, the
--commander not counted, order 51); nil with no enemy
function BuildersTM:fleeRatio(x, z)
	local foes, ours = self:balanceParts(x, z)
	if foes <= 0 then
		return nil
	end
	return ours / foes
end

--the builder with the part health of its health flees at x, z (see FLEE_SAFETY); and the ratio of fleeRatio
function BuildersTM:fleesAt(builder, x, z, health)
	local ratio = self:fleeRatio(x, z)
	return health < FLEE_LEAST or ratio ~= nil and ratio * FLEE_SAFETY + health < 1, ratio
end

--every builder, the commander too (order 50, pandaro), flees by fleesAt where it is: it leaves its job, given up
--(release: its place is free for another): to the closest turret of the alliance that it reaches, closer than the
--middle of the base, which it guards (Guard: it repairs it); else home, as the commander always: a job of the base or
--it helps there (limitOf), else it walks to the middle of the base. Its turret gone, it goes home. With its health full
--it is back, if fleesAt with its health full would not have it flee at the place it left; the turns give it a job
--again. A line bflee of the black box when it leaves, and when it is back or dies (FleeEnd), with the ratio (-1 with
--no enemy)
function BuildersTM:flee(frame)
	self:balanceUnits()
	for _, builder in ipairs(self.LIST) do
		local health, most = spGetUnitHealth(builder.id)
		if builder.ready and health and most > 0 then
			local part = health / most
			local x, _, z = spGetUnitPosition(builder.id)
			local flees, ratio = false, nil ---@type boolean, number?
			if not builder.home and x then
				flees, ratio = self:fleesAt(builder, x, z, part)
			end
			if flees then
				builder.fleeX, builder.fleeZ, builder.fleeRatio = x, z, ratio or -1
				self:leave(builder, part, frame)
			elseif
				builder.home
				and part >= 1
				and not (builder.fleeX and self:fleesAt(builder, builder.fleeX, builder.fleeZ, 1))
			then
				builder.fleeRatio = builder.fleeX and self:fleeRatio(builder.fleeX, builder.fleeZ) or -1
				self:FleeEnd(builder, "back", frame)
				self:release(builder)
				builder:Wait()
			elseif
				builder.turretID
				and frame - builder.orderFrame > ORDER_GRACE
				and not spGetUnitCurrentCommand(builder.id)
			then
				self:goHome(builder)
			end
		end
	end
end

function BuildersTM:leave(builder, part, frame)
	local job = builder.job
	if (job == "mex" or job == "geo") and builder.pairNext == "tower" then --its extractor, if begun: the tower after
		builder.pairID = builder.buildingID or false
	end
	builder.home, builder.fleeFrame, builder.fleeJob = true, frame, job
	self.counts.home = self.counts.home + 1
	self:release(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local TURRET ---@type table?
	if x and baseX and not builder.isCommander then
		local reach = Toolbox.Distance(x, z, baseX, baseZ)
		TURRET = self.ai.alliesam:TurretNear(builder.UNIT.mtype, x, z, reach)
	end
	if TURRET then
		builder.fleeTo = "turret"
		builder:Guard(TURRET.id)
	else
		builder.fleeTo = "home"
		self:goHome(builder)
	end
	self:posts(nil)
	if DebugGM.BLACKBOX then
		local text = string.format(
			"unit=%d def=%s event=leave health=%.2f to=%s job=%s ratio=%.2f",
			builder.id,
			builder.UNIT.name,
			part,
			builder.fleeTo,
			tostring(job),
			builder.fleeRatio or -1
		)
		DebugGM.BB(frame, self.teamId, "bflee", text)
	end
end

function BuildersTM:goHome(builder) --a job of the base, else to the middle of the base
	self:assign(builder)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if builder.waiting and baseX then
		builder:Move(baseX, baseZ)
	end
end

--the end of a flight, how (back, dead): a line bflee of the black box, ratio of fleeRatio (-1 with no enemy)
function BuildersTM:FleeEnd(builder, how, frame)
	builder.home = false
	if DebugGM.BLACKBOX then
		local text = string.format(
			"unit=%d def=%s event=%s to=%s job=%s seconds=%d ratio=%.2f",
			builder.id,
			builder.UNIT.name,
			how,
			tostring(builder.fleeTo),
			tostring(builder.fleeJob),
			math.floor((frame - builder.fleeFrame) / Toolbox.SECOND),
			builder.fleeRatio or -1
		)
		DebugGM.BB(frame, self.teamId, "bflee", text)
	end
end

--a builder that helps takes a job that it can do now, else it goes on helping: in the opening one of the jobs before its
--own, else a job of the opening or an intent
function BuildersTM:recheck(builder, frame)
	builder.checkFrame = frame
	local took ---@type boolean
	if builder.opening then
		took = self:openingJob(builder, builder.need)
	else
		took = self:openingJob(builder, nil) or self:roleJob(builder)
	end
	if took then
		self.counts.leftHelp = self.counts.leftHelp + 1
		self:pairStart(builder)
	end
end

--its command is not there: the order failed (the engine drops a build order on a blocked place without a word), or a
--construction it was bound to stopped; or a building of another team stands now where it goes to build (placeTaken)
function BuildersTM:check(builder)
	local cmdID = spGetUnitCurrentCommand(builder.id)
	local counts = self.counts
	if cmdID == CMD.MANUALFIRE or builder.job == "repair" then --the dgun in front of its order (CommanderB:dgun, order
		return --52): the order comes after; the commander repairs (CommanderB:repair), no order to check
	elseif builder.job == "assist" then
		local stays = builder.opening and builder.assistLab --the lab of the opening may wait, or be between batches
		local other = self.BUILDERS[builder.buildingID or 0] --order 57: a builder it helps, with nothing to build
		if cmdID == nil or other and other.defID == nil then
			self:Ready(builder)
		elseif not stays and builder.assistLab and spGetUnitIsBuilding(builder.buildingID) == nil then
			self:Ready(builder)
		end
	elseif builder.job == "follow" then
		if cmdID == nil then --the one it follows is gone
			self:Ready(builder)
		end
	elseif builder.job == "wrecks" then
		if cmdID ~= CMD.RECLAIM then --the area reclaimed: the next cell
			self:Ready(builder)
		end
	elseif builder.job == "reclaim" then
		if cmdID ~= CMD.RECLAIM and cmdID ~= CMD.MOVE then --the panel is there: the reclaim stopped
			counts.failed = counts.failed + 1
			self:Ready(builder)
		end
	elseif builder.buildingID then
		if cmdID == nil then --the building is there, not finished: go on with it
			counts.stalled = counts.stalled + 1
			builder:Assist(builder.buildingID, false)
		end
	elseif self:placeTaken(builder) then
		self:Ready(builder)
	elseif cmdID == CMD.RECLAIM then --the engine reclaims the wreck on the place before it builds (order 53): it waits
		return
	elseif cmdID ~= -builder.defID and cmdID ~= CMD.MOVE then
		counts.failed = counts.failed + 1
		self:EchoDebug("failed", builder.id, builder.job, builder.x, builder.z, cmdID)
		self.ai.buildingstm:Failed(builder.key)
		self:Ready(builder)
	elseif builder.defID and self:stuck(builder) then
		counts.stuck = counts.stuck + 1
		self.ai.buildingstm:Failed(builder.key)
		self:Ready(builder)
	end
end

--order 57: a builder with its build order still there that does not get to the place (the road of the engine: it turns
--on itself). Stuck if its arrival is past (BuildersB:order) and it moved less than its footprint between two looks
--HELP_RECHECK apart; the building not started and no reclaim on the place (check). A line stuck of the black box
function BuildersTM:stuck(builder)
	local frame = spGetGameFrame()
	if frame - builder.stuckFrame < HELP_RECHECK then
		return false
	end
	local x, _, z = spGetUnitPosition(builder.id)
	if not x then
		return false
	end
	local moved = Toolbox.Distance(x, z, builder.stuckX, builder.stuckZ)
	builder.stuckX, builder.stuckZ, builder.stuckFrame = x, z, frame
	if frame <= builder.arrivalFrame or moved >= (builder.UNIT.xsize or 2) * SQUARE then
		return false
	end
	if DebugGM.BLACKBOX then
		local text = string.format(
			"unit=%d def=%s job=%s place=%d,%d at=%d,%d frames=%d",
			builder.id,
			builder.UNIT.name,
			tostring(builder.job),
			builder.x or 0,
			builder.z or 0,
			x,
			z,
			frame - builder.orderFrame
		)
		DebugGM.BB(frame, self.teamId, "stuck", text)
	end
	return true
end

--a building of another team of the alliance, or of the enemy seen, stands now on the place where the builder goes to
--build (BuildingsTM:TakenBy): counted and written; its job is over
function BuildersTM:placeTaken(builder)
	local buildingstm = self.ai.buildingstm
	local name, whose = buildingstm:TakenBy(builder.x, builder.z, builder.defID, buildingstm:FacingOf(builder.key))
	if not name then
		return false
	end
	self.counts.taken = self.counts.taken + 1
	self:IdleLine(builder, string.format("job %s dropped, the place is taken by=%s team=%s", builder.job, name, whose))
	return true
end

-- the events: the buildings that the builders make or help, and the lab

function BuildersTM:UnitCreated(unit, unitDefId, teamId, builderId)
	if teamId ~= self.teamId then
		return
	end
	local unitID = unit:ID()
	local builder = builderId and self.BUILDERS[builderId]
	if builder and builder.key and not builder.buildingID and builder.defID == unitDefId then
		builder:Bind(unitID)
		self:bigStarted(builder, unitID)
		if builder.opening then
			self.ai.tactictm:OpeningBuilt(builder.need, unitID)
		elseif builder.job == "mex2" then
			self.ai.tactictm:T2MexStarted(builder)
		end
	end
end

--a building of ours finished, by its card in AlliesAM: made by us, or given unfinished or finished. A given one is there
--and is used (a lab is among the labs of the list), but it is no event of the opening
function BuildersTM:UnitBuilt(unit)
	local unitID = unit:ID()
	local CARD = self.ai.alliesam:Unit(unitID) ---@type table?
	if not CARD or CARD.team ~= self.teamId or not CARD.UNIT.isImmobile then
		return
	end
	if not CARD.given then
		self:labFinished(CARD.defId)
		self:openingEvent(CARD.defId)
	end
	self:bigOver(unitID, "done")
	self:freeBound(unitID)
end

--the events of the opening: the nano turret, the radar (order 75: its helpers go to the tower) and the light laser
--tower
function BuildersTM:openingEvent(defID)
	if defID == self.DEFS.nano then
		self.ai.tactictm:OpeningEvent("nano")
	elseif defID == self.DEFS.radar then
		self.ai.tactictm:OpeningEvent("radar")
	elseif defID == self.DEFS.llt then
		self.ai.tactictm:OpeningEvent("llt")
	end
end

--a building of ours that dies: the nano turret dead before it was finished is lost for the opening; its card is read
--until the next turn of AlliesAM
function BuildersTM:UnitDead(unit)
	local unitID = unit:ID()
	local CARD = self.ai.alliesam:Unit(unitID) ---@type table?
	if CARD and CARD.team == self.teamId and not CARD.finished and CARD.defId == self.DEFS.nano then
		self.ai.tactictm:NanoLost()
	end
	self:bigOver(unitID, "dead")
	self:freeBound(unitID)
end

--the builders that made or helped the building go on; one that reclaimed a panel builds the nano turret on its place
function BuildersTM:freeBound(unitID)
	for _, builder in ipairs(self.LIST) do
		if builder.buildingID == unitID and builder.job == "reclaim" and builder.nanoID then
			local key, defID, x, z = builder.key, builder.nanoID, builder.x, builder.z
			builder:Build("nano", key, defID, x, z)
			builder.need = "buildpower"
		elseif builder.buildingID == unitID then
			self:Ready(builder)
		end
	end
end

function BuildersTM:labFinished(defID) --the first lab of ours finished: an event of the opening
	if self:isLab(defID) and not self.labFrame then
		self.labFrame = spGetGameFrame()
		self.ai.tactictm:OpeningEvent("lab")
	end
end

-- the stats

--"mex=3,help=2": how many builders are on each intent (help, the jobs of the opening), in the order they come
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
	local working, waiting, helping, trapped, eco = 0, 0, 0, "", ""
	local baseX, baseZ = buildingstm:BaseCentre()
	for _, builder in ipairs(self.LIST) do
		working = working + (builder.job and 1 or 0)
		waiting = waiting + (builder.waiting and 1 or 0)
		helping = helping + (builder.helping and 1 or 0)
		local x, _, z = spGetUnitPosition(builder.id)
		if x and buildingstm:Trapped(x, z, builder.UNIT.defId) then
			trapped = trapped .. string.format(" %d:%d,%d", builder.id, x, z)
		end
		if x and baseX and builder.post == "eco" then --an eco builder and how far from the base
			eco = eco .. string.format(" %d:%d", builder.id, Toolbox.Distance(x, z, baseX, baseZ))
		end
	end
	local counts, TRAPS, ROADS = self.counts, buildingstm:Stats(), self.ai.placementtm.ROAD_COUNTS
	Spring.Echo(
		string.format(
			"[SGO builders] team=%d frame=%d side=%s lab=%s mex=%d+%d solar=%s wind=%s tide=%s storage=%s"
				.. " mstorage=%s converter=%s radar=%s nano=%s llt=%s"
				.. " builders=%d working=%d waiting=%d helping=%d on=%s idle_lines=%d left_help=%d"
				.. " idle=%d in_flight=%d failed=%d stalled=%d exits=%d floods=%d skipped=%d flood_ms=%.3f paths=%d"
				.. " path_ms=%.3f road_differs=%d trapped=%s eco=%s",
			self.teamId,
			frame,
			self.side,
			tostring(self.labFrame),
			mexes - mexPending,
			mexPending,
			self:countOf("solar"),
			self:countOf("wind"),
			self:countOf("tide"),
			self:countOf("storage"),
			self:countOf("mstorage"),
			self:countOf("converter"),
			self:countOf("radar"),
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
			ROADS.paths,
			ROADS.pathMs,
			ROADS.roadDiffers,
			trapped == "" and "none" or trapped,
			eco == "" and "none" or eco
		)
	)
end

shard_include("builders_static")
shard_include("builders_vote")
shard_include("builders_big")
shard_include("builders_posts")

--the builders at the front with no job (order 52: waiting, not fled, not expanders, in our lane out of the base; not
--the commander, CommanderB:repair; order 72: not of level 2) go with the push behind it by FIGHT (order 59; MilitaryTM:PushRepair), given again
--once the place moved, or when it stands still with work in its reach (MilitaryTM:WorkNear); with a job they leave it. After the push one still without a job goes back to the cell of its
--section of the line closest to it (BuildingsTM:ClosestFront). Order 53: the expander of the push too, wherever it is
--(pushExpander)
function BuildersTM:pushRepair()
	local militarytm = self.ai.militarytm
	local x, z, _, move = nil, nil, 0, 0 ---@type number?, number?, number, number
	if militarytm and militarytm.PushRepair then
		x, z, _, move = militarytm:PushRepair()
	end
	local builds = x ~= nil and militarytm:PushBuilds() --order 67: the expander only where the push builds
	self:pushExpander(builds and x or nil, z)
	local buildingstm = self.ai.buildingstm
	for _, builder in ipairs(self.LIST) do
		local unitX, _, unitZ = spGetUnitPosition(builder.id)
		local expander = builder.id == self.pushExpanderID
		local free = builder.ready
			and builder.waiting
			and not builder.home
			and not TacticTM.IsAdvanced(builder.UNIT) --order 72: a builder of level 2 waits where it is
			and (builder.post ~= "expansion" or expander)
		local front = free
			and unitX
			and (builder.pushX or expander or buildingstm:InLane(unitX, unitZ) and not self:InBase(unitX, unitZ))
		if x and front and not builder.isCommander then
			local moved = not builder.pushX or Toolbox.DistanceSquared(x, z, builder.pushX, builder.pushZ) > move * move
			if moved or militarytm:WorkNear(builder, unitX, unitZ) then
				builder.pushX, builder.pushZ = x, z
				builder:Fight(x, z)
			end
		elseif builder.pushX then
			builder.pushX = nil
			local frontX, frontZ = nil, nil ---@type number?, number?
			if free and unitX then
				frontX, frontZ = buildingstm:ClosestFront(unitX, unitZ)
			end
			if frontX then
				builder:Move(frontX, frontZ)
			end
		end
	end
end

--order 53 (pandaro): with the push (MilitaryTM:PushRepair, x not nil) goes the expander of level 1 closest to x, z (not
--the commander, not fled) with no building of its own (waiting, or it helps: it leaves that), kept until the push
--ends or it dies or flees; pushExpanderID, nil if none
function BuildersTM:pushExpander(x, z)
	local best, least = nil, math.huge ---@type table?, number
	for _, builder in ipairs(x and self.LIST or NO_LIST) do
		local fit = builder.ready and not builder.home and builder.post == "expansion" and not builder.isCommander
		if fit and builder.id == self.pushExpanderID then
			return
		end
		local unitX, _, unitZ = spGetUnitPosition(builder.id)
		local idle = builder.waiting or builder.helping or builder.job == "follow"
		local distance = fit and idle and unitX and (unitX - x) ^ 2 + (unitZ - z) ^ 2 or math.huge
		if distance < least then
			best, least = builder, distance
		end
	end
	self.pushExpanderID = best and best.id or nil
	if best and not best.waiting then
		self:release(best)
		best:Wait()
	end
end

--order 53: a builder of ours has still to make the tower of the pair of the extractor key (pairStart: the extractor
--made first, the tower next); the end of a push (MilitaryTM:pushDone)
function BuildersTM:PairPending(key)
	for _, builder in ipairs(self.LIST) do
		if builder.pairNext == "tower" and builder.pairKey == key then
			return true
		end
	end
	return false
end

--the job of the expander of the push (order 53): until the push arrives, and while an enemy tower known covers the spot
--(order 56: the group destroys it first; MilitaryTM:towerOn), it waits, and repairs with it (pushRepair);
--then the extractor of the spot of the push and its tower (pairStart). Order 67, what is still to build at the target
--(MilitaryTM:pushNeeds): its spot, else its geo (pushGeo) and its tower, else a tower that covers its breach or choke
--(pushTower). True if so; false once nothing is left to build (or promised to us): its jobs as before
function BuildersTM:pushJob(builder)
	local militarytm, buildingstm, defID = self.ai.militarytm, self.ai.buildingstm, self.DEFS.mex
	local arrived = militarytm.pushArrived and militarytm.PUSH
	local k = arrived and militarytm.pushSpot
	if not arrived or k and militarytm:towerOn(k) then
		builder:Wait()
		return true
	elseif not k and militarytm.pushGeo then
		return self:pushGeo(builder, militarytm.pushGeo)
	elseif not k and militarytm.pushTowerX then
		return self:pushTower(builder, militarytm.pushTowerX, militarytm.pushTowerZ)
	elseif not k or buildingstm.SPOT_STATE[k] ~= 0 or not defID or not self:builds(builder, defID) then
		return false
	end
	local key, x, z = buildingstm:TakeSpot(k, defID, builder.id)
	if not key then
		builder:Wait()
		return true
	end
	builder:Build("mex", key, defID, x, z)
	builder.need = "push"
	self:pairStart(builder)
	return true
end

--order 67: the geothermal of the geo g of the push and its tower (pairStart); it waits if the engine says no there;
--false if it cannot make one
function BuildersTM:pushGeo(builder, g)
	local defID = self.DEFS.geo
	if not defID or not self:builds(builder, defID) then
		return false
	end
	local key, x, z = self.ai.buildingstm:TakeGeo(g, defID, builder.id)
	if not key then
		builder:Wait()
		return true
	end
	builder:Build("geo", key, defID, x, z)
	builder.need = "push"
	self:pairStart(builder)
	return true
end

--order 67: a tower that covers the breach or the choke of the push at x, z (mexTower, as the tower of the push: ahead of
--the line); it waits with none
function BuildersTM:pushTower(builder, x, z)
	builder.pairPush = true
	if not self:mexTower(builder, x, z) then
		builder:Wait()
	end
	return true
end
