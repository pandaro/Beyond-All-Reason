shard_include("toolbox")
shard_include("faction_lists")

shard_include("openings")
shard_include("debug_gm")
shard_include("schedule")
shard_include("air_switch")

--who builds and where each builder goes: the builders of the team, the job of each, the constructions they help. A free
--builder does the first job of the opening that it can do (ManagementTM:OpeningJobs), else the first intent to build of
--ManagementTM and LabsTM (toBuild) that it can do; with none, it helps the lab or a construction
BuildersTM = class(Module)

local LAB_NANOS = 2 --@tune 1 2 nano turrets in the cell of the lab, if there is room: the others in cells of the role nano

--TEMPORARY: elmos from the middle of the base beyond which a builder leaves the intents of the base (energy, storage,
--buildpower) to a builder within them, if there is one: else the walk back takes minutes. Within it is in the base
--(AlliesAM:InBase): one of the expansion does not work there (decision 66). An eco builder has no limit of distance
--(order 14)
local BASE_REACH = Toolbox.BASE_REACH
--the intents to build that an eco builder takes (BuilderRole), by their kind, wherever (order 14): energy,
--storages, converters, nano turrets, labs. Never an extractor, a tower or a radar but near its lab (homeJob). The ones of the base that a
--builder of the expansion leaves are BASE_JOBS
---@type table<string, boolean>
local ECO_JOBS = {
	energy = true,
	storage = true,
	mstorage = true,
	converter = true,
	buildpower = true,
	lab = true,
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
---@type table<string, boolean>
local ECO_DROP = {
	mex = true,
	mex2 = true,
	seemex = true,
	reclaimmex = true,
	defence = true,
	llt = true,
	radar = true,
}
---@type table<string, boolean>
local BASE_JOBS = {
	storage = true,
	mstorage = true,
	converter = true,
	buildpower = true,
	lab = true,
	t2lab = true,
}

--order 95: the jobs whose place asks if it is safe before it is taken (ControlAM:SafeAt): one on its way there leaves
--them once it is lost (dropLost). The others would be taken again at once
---@type table<string, boolean>
local SAFE_JOBS = { mex = true, mex2 = true, seemex = true, geo = true, frontnano = true, defence = true }
--order 95: elmos from the middle of the base within which a builder does not flee: it is already where it would go
local FLEE_HOME = 500 --@tune 250 1000
local HELP_RECHECK = 150 --@tune 150 600 frames a builder that helps goes on before it looks at the intents again
BuildersTM.HELP_RECHECK = HELP_RECHECK --the commander asks again for its LLT after it (CommanderTM)
local OPENING_RECHECK = 150 --@tune 75 300 and a builder that helps in the opening, before it looks at the jobs before its own
local ROAD_CHOICES = PlacementTM.ROAD_CHOICES --the closest units in a straight line whose path is measured
local ORDER_GRACE = 30 --@tune 15 60 frames before a builder is looked at after an order: a build order fails only if dropped
BuildersTM.ORDER_GRACE = ORDER_GRACE --read by the dgun (CommanderB:Shooting)
local RETRIES = 2 --@tune 1 4 builders without a job that look for one again in a step (every Schedule.STEP frames)
local SQUARE = Game.squareSize --elmos: the footprint of a unit def is in squares
local ROLE_ENERGY = { job = "energy" } --the energy of the role of a builder (roleJob): no cap
--the advanced solar of STAI (buildersbst.lua, specialFilter of _solar_; pandaro, order 15): an eco builder makes it
--instead of the solar or the wind generator, in a cell of the role mix near the base (advancedSolar). Pandaro (order 19):
--with the incomes able to pay it in ADVSOL_SECONDS (order 34: nothing on the stores); tied to its own cost, so to every
--faction and map. Not the wind: the solar is steady. Not while an advanced lab is under way (block 2, 22 December 2026)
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
local PAIR_JOBS = { mex = true, mex2 = true, geo = true } ---@type table<string, boolean> an extractor with its tower (pairStart)
local ENERGY_KINDS = { "solar", "advsol", "wind", "tide" } ---@type string[] the buildings of the energy under way
--the keys of the lists of AlliesAM: the labs (their category of ArmyGM), the units under way
local LAB_KEY = "factory"
local UNFINISHED_KEY = "UNFINISHED"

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
local spGetTimerMicros, spDiffTimers = Spring.GetTimerMicros, Spring.DiffTimers

--the command that the builder carries out, nil if none: a WAIT is only the marker of BuildersB:Mark
local function commandOf(unitID)
	local cmdID = spGetUnitCurrentCommand(unitID)
	return cmdID ~= CMD.WAIT and cmdID or nil
end
BuildersTM.CommandOf = commandOf --read by the flight (CommanderB:stopped)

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
	self.teamId = self.ai.id ---@type integer
	self.BUILDERS = {} ---@type table<integer, table?> unit ID -> its BuildersB
	self.LIST = {} ---@type table[] the same in a row, in the order they came
	self.placesLeft = 0 ---@type integer the places that a builder let go with no building there, so far (release)
	self.noPlace = false ---@type boolean the last search of a place (tryPlace, tryBuildpower, tryTower) found none
	self.retryLast = 0 ---@type integer the place in LIST of the last builder that looked for a job again (Update)
	self.FACTION = nil ---@type FactionList? of the team: the side of its first builder
	self.BUILDER = nil ---@type table? the type (ArmyGM) of the builder of FACTION
	self.side = "-" ---@type string
	self.DEFS = {} ---@type table<string, integer> what FACTION names -> unit def ID
	self.TWINS = {} ---@type table<integer, integer?> unit def ID of a building of the land -> its twin of WaterTwins
	self.IS_TWIN = {} ---@type table<integer, boolean?> unit def ID of a twin
	for name, twin in pairs(WaterTwins) do
		local UNIT, TWIN = self.ai.armygm.UNITS[name], self.ai.armygm.UNITS[twin] ---@type table?, table?
		if UNIT and TWIN then
			self.TWINS[UNIT.defId], self.IS_TWIN[TWIN.defId] = TWIN.defId, true
		end
	end
	self.CAN_BUILD = {} ---@type table<integer, table<integer, boolean>> unit def ID -> the def IDs it builds
	self.HELP_IDS = {} ---@type integer[] the units to help closest in a straight line, and their places in ROAD_XS, ROAD_ZS
	self.HELP_DISTANCES = {} ---@type number[]
	self.ROAD_XS, self.ROAD_ZS = {}, {} ---@type number[], number[] the places whose road is measured (PathGM:ClosestByRoad)
	self.labFrame = nil ---@type integer? when the lab was finished
	self.STATIC_HOLE = {} ---@type table<integer, boolean?> unit ID of a static -> its last job was an urgent tower
	self.TO_BUILD = {} ---@type table[] what toBuild gives
	self.homeX, self.homeZ = nil, nil ---@type number?, number? the middle of our base at the last turn (fleesAt)
	self:initPosts() --builders_posts.lua
	self:initVictory() --builders_victory.lua
	self.exits = 0 ---@type integer the builders that came out (Ready, built): the place in the row of the last one
	self.nextStats = Toolbox.MINUTE ---@type integer the next lines [SGO builders]
	self.turnFrame = 0 ---@type integer the frame of the last line buildms
	--the sums of the turns since then, with the black box (turnLine): how many, the retries; the rest in milliseconds
	self.TURN_MS = { turns = 0, tries = 0, turn = 0, max = 0 } ---@type table<string, number>
	self.TURN_MS.flee, self.TURN_MS.posts, self.TURN_MS.push, self.TURN_MS.commander, self.TURN_MS.loop = 0, 0, 0, 0, 0
	self.TURN_MS.assign, self.TURN_MS.mex, self.TURN_MS.pair, self.TURN_MS.resume, self.TURN_MS.nano = 0, 0, 0, 0, 0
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
end

--what the builder makes for a kind of FactionLists: the building of its own side, whatever the side of the team (a builder
--given by an ally), if it is among its build options; its unit def ID, nil if not. Order 147 (pandaro): a builder that
--makes only the twin of the water (the ships) makes that; one that makes both, the twin where x, z (the place or near it,
--if the caller knows it) is in water deep enough (DefAt)
function BuildersTM:DefOf(builder, kind, x, z)
	local FACTION = FactionLists[builder.UNIT.side]
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION[kind]] ---@type table?
	if not UNIT then
		return nil
	elseif self:builds(builder, UNIT.defId) then
		return x and self:DefAt(builder, UNIT.defId, x, z) or UNIT.defId
	end
	local twinID = self.TWINS[UNIT.defId]
	return twinID and self:builds(builder, twinID) and twinID or nil
end

--the building defID of the land for x, z: its twin (WaterTwins) if the builder makes it and the water there is as deep as
--the twin asks, else defID
function BuildersTM:DefAt(builder, defID, x, z)
	local twinID = self.TWINS[defID]
	if twinID and self:builds(builder, twinID) then
		local depth = -Spring.GetGroundHeight(x, z)
		return depth > 0 and depth >= self.ai.armygm.DEFS[twinID].minWaterDepth and twinID or defID
	end
	return defID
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
	self.ai.signalsam:TeamBuilder(self.teamId, builder.id, true)
	local FACTION = FactionLists[builder.UNIT.side]
	if not self.FACTION and FACTION then
		self:setFaction(FACTION, builder.UNIT.side)
	end
end

--the units of the team: the ones of FactionLists for the side, but the lab and the builder (setLab). For the labs, and to
--count (BuildingsTM:CountOf, of every side): what a builder makes is of its own side (DefOf)
function BuildersTM:setFaction(FACTION, side)
	local armygm = self.ai.armygm
	---@diagnostic disable-next-line: missing-fields
	local TEAM = {} ---@type FactionList
	for kind, name in pairs(FACTION) do
		TEAM[kind] = name
		self.DEFS[kind] = armygm.UNITS[name] and armygm.UNITS[name].defId
	end
	self.FACTION, self.side = TEAM, side
	self:setLab(self.ai.labstm:FirstLab(side, false))
end

--the lab of the team, that LabsTM chooses (FirstLab; nil: the one of FactionLists), and the cheapest builder that it makes,
--together: for the time being when the side is known, for good when the lab is ordered (JOBS.lab)
function BuildersTM:setLab(labId)
	local armygm, TEAM, FACTION = self.ai.armygm, self.FACTION, FactionLists[self.side]
	local BUILDERS = labId and self.ai.lotsgm:Candidates(labId, "builder")
	TEAM.lab = labId and armygm.DEFS[labId].name or FACTION.lab
	TEAM.builder = BUILDERS and BUILDERS[1] and armygm.DEFS[BUILDERS[1]].name or FACTION.builder
	self.BUILDER = armygm.UNITS[TEAM.builder]
	self.DEFS.lab = armygm.UNITS[TEAM.lab] and armygm.UNITS[TEAM.lab].defId
	self.DEFS.builder = self.BUILDER and self.BUILDER.defId
end

function BuildersTM:isLab(defID) --a lab, of any kind
	local UNIT = defID and self.ai.armygm.DEFS[defID] ---@type table?
	return UNIT ~= nil and UNIT.isFactory == true
end

function BuildersTM:Remove(builder) --dead, or no longer ours: its flight is over, its post left (builders_posts.lua)
	self.ai.alliesam:FledOver(builder.id)
	if builder.post then
		self:leavePost(builder, "dead")
	end
	self:release(builder)
	self.ai.buildingstm:Forgive(builder.id)
	self.BUILDERS[builder.id] = nil
	self.STATIC_HOLE[builder.id] = nil
	self.ai.signalsam:TeamBuilder(self.teamId, builder.id, false)
	for n, other in ipairs(self.LIST) do
		if other == builder then
			table.remove(self.LIST, n)
			break
		end
	end
	self:posts(nil)
end

--built, or its job is over: the posts again (builders_posts.lua), then the next job; an advanced one just out may be a gift
--for an ally (LabsTM:GiftOut): given, no job. The helpers of
--an expander of level 1 that made an extractor choose again. A building of its own finished: the places where its orders
--failed are as the others again
function BuildersTM:Ready(builder)
	local built = not builder.ready
	builder.ready = true
	if built then
		self.exits = self.exits + 1
		builder.exit = builder.exit or self.exits
	end
	local extractor = builder.job == "mex" or builder.job == "geo"
	if PAIR_JOBS[builder.job] and builder.key == builder.pairKey then --the extractor made, or not: its tower (pairJob), its radar next
		builder.pairID = builder.buildingID or false
	end
	if extractor and builder.post == "expansion" then
		self:extractorDone(builder)
	end
	self:airJobDone(builder)
	if self:builtByItself(builder) then
		self.ai.buildingstm:Forgive(builder.id)
	end
	self:release(builder)
	local advanced = LotsGM.IsAdvanced(builder.UNIT)
	local team = built and advanced and self.ai.labstm:GiftOut(builder)
	if team then --0 is a team too
		builder:GiveTo(team)
		return
	end
	if built and advanced and not builder.engineer then
		self:T2BuilderOut(builder)
	end
	self:posts(builder)
	self:assign(builder)
end

function BuildersTM:Commander() --the BuildersB of the commander, nil if none
	for _, builder in ipairs(self.LIST) do
		if builder.isCommander then
			return builder
		end
	end
end

--the opening changed (ManagementTM:LookOpening): the builders that help or wait take their next job, the others when their
--building is done; the ones that follow too if it is open again (order 95): in the opening nobody follows
function BuildersTM:OpeningChanged()
	local open = not self.ai.managementtm:OpeningOver()
	for _, builder in ipairs(self.LIST) do
		local free = builder.waiting or builder.job == "assist" or open and builder.job == "follow"
		if builder.ready and free then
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
		return builder.waiting and "no job" or self.ai.alliesam:Fled(builder.id) and "fled" or "not built"
	elseif builder.defID and not builder.buildingID then
		local x, z = builder.x, builder.z
		if spTestBuildOrder(builder.defID, x, spGetGroundHeight(x, z), z, 0) == 0 then
			return "job " .. builder.job .. " stopped, the place is blocked " .. self:blockedCause(builder.defID, x, z)
		end
	end
	return "job " .. builder.job .. " stopped"
end

--what blocks the footprint of defID at x, z (facing 0, as the test of Idle), for the line: "cause=fixed by=<name>
--whose=<whose>" for a building (ours, ally or enemy) or a wreck (feature), "cause=mobile by=<name> whose=<whose>" for a
--unit that stands there, else what BuildGM says of the place now: "cause=terrain fits=false" if the ground does not take
--the building, "cause=none" if it does (fits=true) or without a class (fits=none). Only a measure: nothing acts on it
function BuildersTM:blockedCause(defID, x, z)
	local UNIT = self.ai.armygm.DEFS[defID] ---@type table
	local halfX, halfZ = UNIT.xsize * SQUARE / 2, UNIT.zsize * SQUARE / 2
	local x1, z1, x2, z2 = x - halfX, z - halfZ, x + halfX, z + halfZ
	for _, featureID in ipairs(spGetFeaturesInRectangle(x1, z1, x2, z2)) do
		local FEATURE = self.ai.armygm.FEATURES[FeatureDefs[spGetFeatureDefID(featureID)].name]
		if FEATURE.blocking then
			return "cause=fixed by=" .. FEATURE.name .. " whose=feature"
		end
	end
	local mobile
	for _, unitID in ipairs(spGetUnitsInRectangle(x1, z1, x2, z2)) do
		local OTHER = self.ai.armygm.DEFS[spGetUnitDefID(unitID)]
		if OTHER and OTHER.isImmobile then
			return "cause=fixed by=" .. OTHER.name .. " whose=" .. self:whose(unitID)
		end
		mobile = mobile or unitID
	end
	if mobile then
		local OTHER = self.ai.armygm.DEFS[spGetUnitDefID(mobile)]
		return "cause=mobile by=" .. (OTHER and OTHER.name or "?") .. " whose=" .. self:whose(mobile)
	end
	local fits = self.ai.buildgm:ClassOf(defID) and tostring(self.ai.buildgm:Fits(defID, x, z, 0)) or "none"
	return "cause=" .. (fits == "false" and "terrain" or "none") .. " fits=" .. fits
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
--from the base centre, in elmos and in parts of the diagonal of the map (-1 without a base centre), and if it fled
function BuildersTM:BBDead(builder)
	local fled = self.ai.alliesam:Fled(builder.id) --till Remove, that takes the flight away
	if fled then
		self:fleeEndLine(builder, "dead", spGetGameFrame())
	end
	local x, _, z = spGetUnitPosition(builder.id)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local base = -1
	if x and baseX then
		base = Toolbox.Distance(x, z, baseX, baseZ)
	end
	local gridgm = self.ai.gridgm
	local diagonal = math.sqrt(gridgm.elmoMapSizeX ^ 2 + gridgm.elmoMapSizeZ ^ 2)
	local text = string.format(
		"unit=%d def=%s job=%s need=%s role=%s base=%d part=%.3f step=%d fled=%s",
		builder.id,
		builder.UNIT.name,
		tostring(builder.job),
		tostring(builder.need),
		self:BuilderRole(builder),
		base,
		base < 0 and -1 or base / diagonal,
		self.ai.commandertm:Step(builder.id) or 0, --of the commander
		fled and "yes" or "no"
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "bdead", text)
end

function BuildersTM:NeedStats() --"12:mex,13:help": the intent of every builder, for the line [SGO economy] (ManagementTM)
	local parts = {}
	for n, builder in ipairs(self.LIST) do
		parts[n] = builder.id .. ":" .. (builder.waiting and "idle" or builder.need or "-")
	end
	return #parts > 0 and table.concat(parts, ",") or "none"
end

-- the jobs

--the place it has, if no building is there yet (of a reclaim, the panel keeps its place); it has no job
function BuildersTM:release(builder)
	if builder.job == "reclaim" then
		self.ai.buildingstm:ReclaimFailed(builder.key, builder.id, builder.buildingID)
	elseif builder.key and not builder.buildingID then
		self.ai.buildingstm:Release(builder.key, builder.id)
		self.placesLeft = self.placesLeft + 1
	end
	builder:Clear()
end

--the job of a free builder (giveJob); with none, once more with the places where an order failed: the last choice. First
--the ones where its own did not (TRIED), then all, and TRIED from the start: so it tries them all in turn, not the
--closest for ever. An order on one of them is a line buildlast of the black box
function BuildersTM:assign(builder)
	local buildingstm, TRIED = self.ai.buildingstm, builder.TRIED
	buildingstm:LastChoice(0) --an error may have left it on
	self:giveJob(builder)
	if not builder.waiting or builder.engineer or not buildingstm:HasFailed() then
		return
	end
	if next(TRIED) then
		buildingstm:LastChoice(1, TRIED)
		self:giveJob(builder)
	end
	if builder.waiting then
		for key in pairs(TRIED) do
			TRIED[key] = nil
		end
		buildingstm:LastChoice(2)
		self:giveJob(builder)
	end
	buildingstm:LastChoice(0)
	if DebugGM.BLACKBOX and builder.defID and buildingstm.FAILED[builder.key] then
		local what = self.ai.armygm.DEFS[builder.defID].name
		local text = "unit=%d def=%s job=%s what=%s place=%d,%d key=%d"
		text = string.format(text, builder.id, builder.UNIT.name, builder.job, what, builder.x, builder.z, builder.key)
		DebugGM.BB(spGetGameFrame(), self.teamId, "buildlast", text)
	end
end

--the first job of the opening it can do, else the first intent it can do, else help.
--Block 2: who has just made an extractor first its radar there (expanderRadar), the commander too.
--Order 64: the commander after the opening, out of home, only its own jobs (CommanderTM:Job). Order 72 (pandaro): a
--builder of level 2 only the jobs of its post (roleJob: t2Job), no help, no job of the opening. With nothing, it waits: written once, and the turns look for
--a job again. Order 104: the one that comes to the place won by the army first that (victoryJob). Order 131 (pandaro): a
--static with nobody to help either, not fled, a plasma in place of the wait (gunJob)
function BuildersTM:giveJob(builder)
	if self:victoryJob(builder) then
		return
	elseif builder.engineer then --order 60: it only reclaims; order 72: it does not help
		if not self:engineerJob(builder) then
			builder:Wait()
		end
		return
	elseif LotsGM.IsAdvanced(builder.UNIT) and not builder.isCommander and self:resumeYard(builder) then
		return --order 89: the big yard that nobody works on, before any other job
	elseif self:resumeLab(builder) then
		return --order 95: then the lab that nobody works on
	elseif self:makeLab(builder) then
		return --S8: with no lab at all, the lab
	elseif self.FACTION and (self:pairJob(builder) or self:expanderRadar(builder)) then
		return
	elseif
		self.FACTION
		and builder.isCommander
		and not self.ai.alliesam:Fled(builder.id)
		and self.ai.managementtm:OpeningOver()
	then
		builder:Job() --order 64: the commander only by CommanderTM, no intent of others
		self:pairStart(builder)
		return
	elseif self.FACTION and LotsGM.IsAdvanced(builder.UNIT) and not builder.isCommander then
		if self:roleJob(builder) then
			self:pairStart(builder)
		else
			builder:Wait()
		end
		return
	elseif self.FACTION and (self:openingJob(builder, nil) or self:roleJob(builder)) then
		self:pairStart(builder)
		return
	elseif self.FACTION and self:tryHelp(builder) then
		return
	end
	local static = self:BuilderRole(builder) == "static" and not self.ai.alliesam:Fled(builder.id)
	if static and self:lastLook() and self:gunJob(builder, "plasma") then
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

--the job of the post (builders_posts.lua), taken: true if so. An advanced builder its own jobs
--(advancedJob). In the opening, the first intent it can do; after it, a static its own jobs
--(staticJob); before, energy if its role wants it (energyJob); then an eco builder another T1 lab or the nano
--turret if one is wanted (order 14, pandaro: no energy, no nano), before the storages, else the intents but the
--extractors; an expander its own jobs (expansionJob); a helper helps (helpJob)
function BuildersTM:roleJob(builder)
	local managementtm = self.ai.managementtm
	if LotsGM.IsAdvanced(builder.UNIT) then
		return self:advancedJob(builder)
	elseif not managementtm:OpeningOver() then
		return self:intentJob(builder, false)
	end
	if self.ai.alliesam:Fled(builder.id) then --fled home: the jobs of the base (limitOf)
		return self:intentJob(builder, true)
	elseif builder.isCommander then
		return builder:Job() --CommanderB
	end
	local role = self:BuilderRole(builder)
	if self:energyJob(builder, role) then
		return true
	elseif role == "static" then
		return self:staticJob(builder)
	elseif role == "eco" then --order 58: with no job of its own it helps as a helper (helpJob)
		return self:ecoJob(builder) or self:helpJob(builder)
	elseif role == "expansion" then
		return self:expansionJob(builder)
	end
	return self:helpJob(builder)
end

--the energy of who has the role, before its other jobs, if its role wants it (ManagementTM:RoleEnergy): true if taken
function BuildersTM:energyJob(builder, role)
	local managementtm = self.ai.managementtm
	local wanted, rule = managementtm:RoleEnergy(role)
	if not wanted or not self:tryEnergy(builder, ROLE_ENERGY, managementtm.ENERGY_LEVELS and role or nil) then
		return false
	end
	builder.need = "energy:" .. role
	managementtm:EnergyLine(builder, role, rule)
	return true
end

--the jobs of its own of an eco builder of level 1 after the opening (roleJob): the advanced lab when it is due (order
--60, pandaro: the T2 first; t2First), the lab or the nano turret (nanoFirst), then the intents but the extractors; true
--if taken. Order 60: while it follows, again every HELP_RECHECK (ecoRecheck). Order 108: after one, an antiair tower.
--Order 114: the tower and the radar near its lab again, if they are gone
function BuildersTM:ecoJob(builder)
	return self:AntiairJob(builder)
		or self:homeJob(builder)
		or self:t2First(builder)
		or self:tryT1Again(builder)
		or self:nanoFirst(builder)
		or self:intentJob(builder, true)
end

--the T1 lab made again (order 60, LabsTM:T1Again), in a cell of the labs: true if taken, a line t1lab of the black box.
--By the eco of level 1 (ecoJob: after the T2, before the nano turrets), or the commander without an eco (CommanderTM:Job).
--noLab: true only with no lab of ours at all (makeLab), false only with one; nil: either
function BuildersTM:tryT1Again(builder, noLab)
	local defID, why = self.ai.labstm:T1Again()
	if
		not defID
		or noLab ~= nil and noLab ~= (why == "nolab")
		or not self:builds(builder, defID)
		or not self:tryPlace(builder, "lab", defID)
	then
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

--S8 (pandaro: «any builder makes it again as soon as it can», 22 December 2026): a builder of ours can make the lab of the
--team: one that goes for it (counted: not the commander, nor an engineer, nor one in flight) and builds it, and we have
--a nano turret finished, or our first builders were all out once (ManagementTM:CrewOut)
function BuildersTM:MakesLab()
	local defID = self.DEFS.lab
	local crew = self.ai.managementtm:CrewOut()
	if not defID or not crew and not self.ai.alliesam:HasFinished(self.teamId, "nano") then
		return false
	end
	for _, builder in ipairs(self.LIST) do
		if self:counted(builder) and self:builds(builder, defID) then
			return true
		end
	end
	return false
end

--S8: with no lab of ours at all, the lab, by the builder, of any post and level, before its other jobs: true if taken. Not
--in the opening while no builder can make it (MakesLab): there it is of the commander (Openings.OPTIONS)
function BuildersTM:makeLab(builder)
	local may = self:counted(builder) and (self.ai.managementtm:OpeningOver() or self:MakesLab())
	return may and self:tryT1Again(builder, true)
end

--at every turn with no lab at all (ManagementTM:LookOpening): the first builder that waits, helps or follows and can make
--it goes now; the others when their building is done (assign)
function BuildersTM:LabGone()
	for _, builder in ipairs(self.LIST) do
		local free = builder.waiting or builder.job == "assist" or builder.job == "follow"
		if builder.ready and free and self:makeLab(builder) then
			return
		end
	end
end

function BuildersTM:EcoAlive() --a builder of the post eco, of level 1 or 2
	return self:holder(1, "eco") ~= nil or self:holder(2, "eco") ~= nil
end

--the intent lab:t2 of LabsTM with a score over 0 (due, none of ours yet), taken: true
function BuildersTM:t2First(builder)
	local INTENTS, count = self:toBuild()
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
	if not self:resumeLab(builder) and not self:ecoJob(builder) then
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
--why=nowrecks, and the turns look at the wrecks again. In flight none, as every builder of level 2 (advancedJob). True if
--it has a job
function BuildersTM:engineerJob(builder)
	if self.ai.alliesam:Fled(builder.id) then
		return false
	end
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
	builder:ReclaimArea(i, POS.x, POS.z, grid.gridSize * Toolbox.CELL_COVER)
	builder.need = "engineer:wrecks"
	return true
end

--the intent lab (LabsTM) or buildpower (ManagementTM), the higher first, if there is one (its rule true): taken, true. The lab too
--(order 15): a lab spends at most what its units take to come out, and more nanos by it do not make them come out faster
function BuildersTM:nanoFirst(builder)
	local INTENTS, count = self:toBuild()
	for n = 1, count do
		local INTENT = INTENTS[n]
		if (INTENT.job == "buildpower" or INTENT.job == "lab") and self:tryIntent(builder, INTENT) then
			builder.need = INTENT.name
			return true
		end
	end
	return false
end

--the first advanced builder upgrades our extractors first (FirstT2Mex); then the job of its post
--(builders_posts.lua). Order 108: after one, an antiair tower. In flight none of them (order 135, pandaro: it goes home
--and takes no job)
function BuildersTM:advancedJob(builder)
	if self.ai.alliesam:Fled(builder.id) then
		return false
	elseif self:AntiairJob(builder) then
		return true
	elseif self:FirstT2Mex(builder) and self:tryMex2(builder) then
		builder.need = "t2first"
		return true
	end
	return self:t2Job(builder)
end

--an expander (order 49): a geothermal or an extractor, else it keeps its post and helps (helpJob). The tower and
--the radar of its last extractor come before (assign), then its antiair tower (order 108)
function BuildersTM:expansionJob(builder)
	if self:AntiairJob(builder) or self:tryGeo(builder) or self:expanderMex(builder) then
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
--its geothermal, by the closest builder in expansion to it (closestExpansion)
function BuildersTM:tryGeo(builder)
	local defID = self:DefOf(builder, "geo")
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x then
		return false
	end
	local buildingstm = self.ai.buildingstm
	local g, geoX, geoZ = buildingstm:FreeGeo(builder.UNIT, x, z, builder.id)
	if not g or not self:closestExpansion(builder, "geo", geoX, geoZ) then
		return false
	end
	defID = self:DefAt(builder, defID, geoX, geoZ)
	local key, placeX, placeZ = buildingstm:TakeGeo(g, defID, builder.id)
	if not key then
		return false
	end
	builder:Build("geo", key, defID, placeX, placeZ)
	builder.need = "geo"
	self.ai.managementtm:EnergyLine(builder, "expansion", "spot")
	return true
end

--the builder is the closest to x, z (in a straight line) of the builders in expansion that make a building of the kind
--and reach it
function BuildersTM:closestExpansion(builder, kind, x, z)
	local least, best = math.huge, nil ---@type number, table?
	for _, other in ipairs(self.LIST) do
		local expanding = other == builder
			or other.ready and not self.ai.alliesam:Fled(other.id) and self:BuilderRole(other) == "expansion"
		local defID = expanding and self:DefOf(other, kind, x, z)
		if defID and self:mayDefend(other, defID, x, z) then
			local otherX, _, otherZ = spGetUnitPosition(other.id)
			local distance = (otherX - x) ^ 2 + (otherZ - z) ^ 2
			if distance < least or distance == least and best and other.id < best.id then
				least, best = distance, other
			end
		end
	end
	return best == builder
end

--the builder took an extractor or a geothermal (not of the start, not an eco builder): its place, for its radar
--(expanderRadar) and its tower, that it makes with it before another job (order 53, pandaro: «you are there for that, you
--do not leave without the mex and the tower»): of level 1 or 2 or the commander, in the opening too, only one that closes an
--open breach or choke (order 96, pandaro: StaticTM:PairTower), and the two places are decided together, but the one of
--what comes after is not promised: another builder may take it (expanderPair). The metal stored says only which comes
--first: if it pays the tower the tower, else the extractor; with mexFirst (mexFree) always the extractor. One try: with
--no place for the tower the extractor alone. Fled, it finishes what is left when it is back (pairJob)
function BuildersTM:pairStart(builder, mexFirst)
	local kind = builder.job
	if not PAIR_JOBS[kind] or builder.need == "startMex" or self:limitOf(builder) == "eco" then
		return
	end
	builder.pairNext, builder.pairX, builder.pairZ, builder.pairKey = nil, builder.x, builder.z, builder.key
	builder.pairDef, builder.pairJob, builder.pairID = builder.defID, kind, false
	if builder.post ~= "eco" then
		self:expanderPair(builder, mexFirst)
	end
end

function BuildersTM:paysTower(defID) --the metal stored pays the tower: it comes before its extractor (order 96)
	return self.ai.economytm:Now("metal", "level") >= self.ai.armygm.DEFS[defID].metalCost
end

--the tower of the extractor of who expands (pairStart), if it closes something: first, or after in the same cell. The
--place of what comes after is let go: taken again then (pairJob)
function BuildersTM:expanderPair(builder, mexFirst)
	local start = self:clock()
	local statictm, buildingstm, mexKey = self.ai.statictm, self.ai.buildingstm, builder.key
	local key, defID, x, z, why, cell = statictm:PairTower(builder, builder.x, builder.z)
	self:lap("pair", start)
	local first = key and not mexFirst and self:paysTower(defID)
	self:pairLine(builder, key ~= nil, why, key and (first and "tower" or "mex") or "-", defID)
	if not key then
		return
	end
	builder.pairTower, builder.pairCell = defID, cell
	if first then
		self:buildPairTower(builder, key, defID, x, z)
		buildingstm:Release(mexKey, builder.id)
		builder.pairNext = "mex"
	else
		buildingstm:Release(key, builder.id)
		builder.pairNext = "tower"
	end
end

function BuildersTM:buildPairTower(builder, key, defID, x, z) --the order of the tower of the pair
	builder:Build("defence", key, defID, x, z)
	builder.need = "pairTower"
end

--the other one of the pair (pairStart) after one is done, out of home: true if it took it. The tower if the extractor
--made first is alive; the extractor if its place is free, not past the line with the army back (TacticTM:MexShut), and
--safe (SafeTo); of the commander only while it still expands
function BuildersTM:pairJob(builder)
	local next = builder.pairNext
	if not next or self.ai.alliesam:Fled(builder.id) then
		return false
	end
	builder.pairNext = nil
	if builder.isCommander and not self:Expands(builder) then
		return false
	elseif next == "tower" then
		local CARD = builder.pairID and self.ai.alliesam:Unit(builder.pairID) ---@type table?
		if not CARD or CARD.dead then
			return false
		end
		return self:expanderTowerAfter(builder)
	elseif builder.pairJob == "mex" and self.ai.tactictm:MexShut(builder.pairX, builder.pairZ) then
		return false
	elseif not self.ai.controlam:SafeTo(builder.UNIT, builder.id, builder.pairX, builder.pairZ) then
		return false
	end
	local key, x, z = self.ai.buildingstm:Retake(builder.pairKey, builder.pairDef, builder.id)
	if not key then
		return false
	end
	builder:Build(builder.pairJob, key, builder.pairDef, x, z)
	builder.need = "pair"
	return true
end

--the tower of who expands after its extractor, in the cell decided with it (expanderPair): true if taken. Else a line
--"[SGO bb] <frame> <team> mextower event=lost unit=20 why=unsafe" (reach, unsafe, noplace)
function BuildersTM:expanderTowerAfter(builder)
	local defID = builder.pairTower
	local key, x, z, why = self.ai.statictm:PairPlace(builder, defID, builder.pairCell)
	if key then
		self:buildPairTower(builder, key, defID, x, z)
		return true
	end
	if DebugGM.BLACKBOX then
		local text = string.format("event=lost unit=%d why=%s", builder.id, why)
		DebugGM.BB(spGetGameFrame(), self.teamId, "mextower", text)
	end
	return false
end

--"[SGO bb] <frame> <team> mextower event=taken unit=20 who=expander level=1 job=mex mex=armmex x=1500 z=2300 tower=yes
--why=breach first=mex def=armllt metal=40 cost=85": an extractor or a geothermal taken by who expands (expanderPair): if
--with a tower, what it closes (breach, choke, both; none; low, its best vote is under LIGHT_LEAST; or noplace: it would
--close something, in no place it may make), which of the two comes first (- with none), the metal stored and the cost of the tower
function BuildersTM:pairLine(builder, tower, why, first, defID)
	if not DebugGM.BLACKBOX then
		return
	end
	local DEFS = self.ai.armygm.DEFS
	local TOWER = DEFS[defID or 0] ---@type table?
	local text =
		"event=taken unit=%d who=%s level=%d job=%s mex=%s x=%d z=%d tower=%s why=%s first=%s def=%s metal=%d cost=%d"
	text = string.format(
		text,
		builder.id,
		builder.isCommander and "commander" or "expander",
		LotsGM.IsAdvanced(builder.UNIT) and not builder.isCommander and 2 or 1,
		builder.job,
		DEFS[builder.defID].name,
		builder.x,
		builder.z,
		tower and "yes" or "no",
		why,
		first,
		TOWER and TOWER.name or "-",
		self.ai.economytm:Now("metal", "level"),
		TOWER and TOWER.metalCost or 0
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "mextower", text)
end

--the build jobs of the opening, as intents of their own: what they build and how many may be under way
local ENERGY_INTENT = { job = "energy", pending = 2 }
local OPENING_INTENTS = {
	startEnergy = ENERGY_INTENT,
	thirdEnergy = ENERGY_INTENT,
	energyShort = ENERGY_INTENT,
	energyStall = ENERGY_INTENT,
}
local HOME_KINDS = { "llt", "radar" } ---@type string[] what an eco keeps near its lab (homeJob), in the order
---@type table<string, boolean> the jobs that help
local ASSISTS = { assistLab = true, assistEnergy = true }
--the kinds of BuildingKinds of what they help (ToAssist)
local ASSIST_KINDS = {
	energy = { solar = true, advsol = true, wind = true, tide = true },
} ---@type table<string, table<string, boolean>>

--the first job of the opening for the builder that it can do, taken: true if so. Of the ones before the job before,
--if given. D95-46 (pandaro): a job not taken has no place (OpeningRefused) only if its search found none, not for another
--reason: the builder is not in flight, and no cell was left for a threat, that passes (BuildingsTM:canOpen)
function BuildersTM:openingJob(builder, before)
	local managementtm, buildingstm = self.ai.managementtm, self.ai.buildingstm
	local JOBS, count = managementtm:OpeningJobs(builder)
	local fled = self.ai.alliesam:Fled(builder.id)
	for n = 1, count do
		local job = JOBS[n] --[[@as string]]
		local threatened = buildingstm.threatened
		self.noPlace = false
		if job == before then
			return false
		elseif self:tryOpening(builder, job) then
			builder.need, builder.opening = builder.need or job, true
			if ASSISTS[job] then
				builder.helping, builder.checkFrame = true, spGetGameFrame()
			elseif OPENING_INTENTS[job] then
				managementtm:EnergyLine(builder, "opening", job)
			end
			managementtm:OpeningLine(builder, builder.need)
			return true
		elseif self.noPlace and not fled and buildingstm.threatened == threatened then
			managementtm:OpeningRefused(job)
		end
	end
	return false
end

--what a builder does for a job: of an intent to build (INTENT its record) or of the opening (see Openings; INTENT
--nil, but for the build jobs of OPENING_INTENTS). True if it took it. A job that is not here builds near the middle of
--the base (nearBase)
local JOBS = {} ---@type table<string, fun(self: table, builder: table, INTENT: table?): boolean>

--the building of FactionLists named as the job near the middle of the base, in a cell of the role mix, while fewer than
--pending are under way: storage, mstorage, converter
local function nearBase(self, builder, INTENT)
	local job = INTENT.job
	local defID = self:DefOf(builder, job, self.ai.alliesam:Base(self.teamId))
	if not defID or self:underWay(defID, INTENT) then
		return false
	end
	return self:tryPlace(builder, job, defID, "mix")
end

function JOBS.mex(self, builder)
	return self:tryMex(builder)
end

function JOBS.expand(self, builder) --the job of the opening, of the commander only (Openings.OPTIONS)
	return self:tryMex(builder)
end

function JOBS.buildpower(self, builder, INTENT)
	return self:tryBuildpower(builder, INTENT)
end

function JOBS.energy(self, builder, INTENT)
	return self:tryEnergy(builder, INTENT)
end

--another lab of the kind of LabsTM (NewLab, its intent); in the opening the lab of the team, in a cell of its own. Order 156
--(pandaro): while no lab of ours was ever begun it is chosen here, at every try, by what is known now (FirstLab)
function JOBS.lab(self, builder, INTENT)
	if INTENT then
		return self:tryLabOf(builder, INTENT, "NewLab")
	end
	local labstm = self.ai.labstm
	local first = not labstm.labBegun
	if first then
		self:setLab(labstm:FirstLab(self.side, true))
	end
	local defID = self.DEFS.lab
	if not defID or not self:builds(builder, defID) or not self:tryPlace(builder, "lab", defID) then
		return false
	end
	if first then
		labstm:FirstOrdered()
	end
	return true
end

function JOBS.t2lab(self, builder, INTENT)
	return self:tryLabOf(builder, INTENT, "T2Lab")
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

function JOBS.llt(self, builder)
	return self:tryHome(builder, "llt")
end

function JOBS.assistEnergy(self, builder)
	return self:tryAssist(builder, "energy")
end

--order 114 (pandaro): where an eco makes its light tower and its radar: x, z of the lab it came out of (one not out of a
--lab of ours: the lab that the nano turrets go to, else the base) and the range of the tower; x nil if none
function BuildersTM:homeArea(builder)
	local x, z = builder.labX, builder.labZ
	if not x then
		local alliesam = self.ai.alliesam
		x, z = alliesam:NanoCentre(self.teamId, alliesam:Base(self.teamId))
	end
	local defID = self:DefOf(builder, "llt", x, z)
	return x, z, defID and Toolbox.GuardRange(self.ai.armygm.DEFS[defID]) or 0
end

--a tower of the ground (llt) is there, or promised, in homeArea; of a radar (order 153, pandaro), one of the alliance too
--close to its middle for another (PlacementTM:RadarGap): it covers the home
function BuildersTM:HomeHas(builder, kind)
	local x, z, range = self:homeArea(builder)
	if not x then
		return false
	elseif kind == "radar" then
		local defID = self:DefOf(builder, kind, x, z)
		return defID ~= nil and not self.ai.placementtm:RadarGap(defID, x, z)
	end
	return self.ai.alliesam:TowerDistance(x, z) <= range
end

--the light tower (llt) or the radar of the eco, in homeArea, the radar not on a place too close to another (RadarGap):
--true if taken
function BuildersTM:tryHome(builder, kind)
	local x, z, range = self:homeArea(builder)
	local defID = self:DefOf(builder, kind, x, z)
	if not defID or not x then
		return false
	end
	local key, placeX, placeZ ---@type integer?, number?, number?
	if kind == "llt" then
		key, placeX, placeZ = self.ai.statictm:BaseTower(builder, defID, x, z, range)
	else
		key, placeX, placeZ = self.ai.placementtm:PlaceNear("mix", defID, builder.id, builder.UNIT, x, z, nil, range)
	end
	self.noPlace = not key
	if not key or self:dropUnsafe(builder, key, placeX, placeZ) then
		return false
	elseif kind == "radar" and not self.ai.placementtm:RadarGap(defID, placeX, placeZ) then
		self.ai.buildingstm:Release(key, builder.id)
		return false
	end
	builder:Build(kind, key, defID, placeX, placeZ)
	builder.atHome = true
	if kind == "radar" then
		self:radarLine(builder, "eco", "base", 0)
	end
	return true
end

function BuildersTM:homeJob(builder) --after the opening: the one of the two that is gone; true if taken
	for _, kind in ipairs(HOME_KINDS) do
		if not self:HomeHas(builder, kind) and self:tryHome(builder, kind) then
			builder.need = "home:" .. kind
			return true
		end
	end
	return false
end

--the job of the opening (see Openings), if the builder can do it now: true if so
function BuildersTM:tryOpening(builder, job)
	local INTENT = OPENING_INTENTS[job]
	if INTENT then
		return self:tryIntent(builder, INTENT)
	end
	return JOBS[job](self, builder, nil)
end

--the construction of ours of the kind (ASSIST_KINDS), of any side, closest to the builder, else another builder of ours
--that goes to build one: its unit ID, nil if none
function BuildersTM:ToAssist(builder, kind)
	local x, _, z = spGetUnitPosition(builder.id)
	if not x then
		return nil
	end
	local KINDS = ASSIST_KINDS[kind]
	local best, least = nil, math.huge ---@type integer?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, UNFINISHED_KEY)) do
		local distance = CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 or math.huge
		if KINDS[BuildingKinds[CARD.UNIT.name]] and distance < least then
			best, least = CARD.id, distance
		end
	end
	for unitID, other in pairs(self.BUILDERS) do
		local UNIT = other.defID and not other.buildingID and self.ai.armygm.DEFS[other.defID] ---@type table?
		if not best and other ~= builder and UNIT and KINDS[BuildingKinds[UNIT.name]] then
			best = unitID
		end
	end
	return best
end

function BuildersTM:tryAssist(builder, kind) --the builder helps it (ToAssist): true if there is one
	local best = self:ToAssist(builder, kind)
	if not best then
		return false
	end
	builder:Assist(best, false)
	return true
end

--the building of kind (llt, radar) in a cell of the role outpost, on the free place closest to x, z; a radar only
--where it is safe for the builder (ControlAM: SafeAt x, z first, so no cell is opened nor road looked at for nothing;
--then SafeTo the place), the others not where it would flee (dropUnsafe). A radar never
--beyond the line as it is now, with the army back too (pandaro, block 2: «if it is fixed it is made behind the line»;
--TacticTM:Beyond): there it would call a push; nor too close to another (PlacementTM:RadarGap). True
--if taken; else false and, of a radar, why not: builds (it does not make it), cell (no place, and the cell of x, z does
--not open: hostile, or its middle not safe for it), place (no place free), line (beyond the line), near (too close to
--another), or what ControlAM:SafeTo says (tower, mobile, road)
function BuildersTM:tryOutpost(builder, kind, x, z)
	local defID = self:DefOf(builder, kind, x, z)
	if not defID then
		return false, "builds"
	end
	local controlam = self.ai.controlam
	if kind == "radar" then
		local safe, why = controlam:SafeAt(builder.UNIT, x, z, builder.id)
		if not safe then
			return false, why
		end
	end
	local key, placeX, placeZ = self.ai.placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, x, z)
	if not key and kind == "radar" then
		local i = self.ai.gridgm:RawPosToIndex(x, z)
		local POS = i and self.ai.gridgm.CELLS[i].POS
		local opens = POS and not controlam:IsHostile("G", i)
		opens = opens and controlam:SafeAt(builder.UNIT, POS.x, POS.z, builder.id)
		return false, opens and "place" or "cell"
	elseif not key then
		return false
	elseif kind == "radar" then
		local safe, why = not self.ai.tactictm:Beyond(placeX, placeZ), "line" ---@type boolean, string?
		if safe and not self.ai.placementtm:RadarGap(defID, placeX, placeZ) then
			safe, why = false, "near"
		elseif safe then
			safe, why = controlam:SafeTo(builder.UNIT, builder.id, placeX, placeZ)
		end
		if not safe then
			self.ai.buildingstm:Release(key, builder.id)
			return false, why
		end
	elseif self:dropUnsafe(builder, key, placeX, placeZ) then
		return false
	end
	builder:Build(kind, key, defID, placeX, placeZ)
	return true
end

--the intents to build with a score over 0 of ManagementTM and LabsTM together (order 89), the highest first, of two as
--high the one of ManagementTM: their records, and how many. The list is used again at every call
function BuildersTM:toBuild()
	local LIST, total = self.TO_BUILD, 0
	local ECO, ecoCount = self.ai.managementtm:Intents()
	local OTHERS, otherCount = self.ai.labstm:Intents()
	local e, o = 1, 1
	while e <= ecoCount or o <= otherCount do
		local A, C = e <= ecoCount and ECO[e] or nil, o <= otherCount and OTHERS[o] or nil ---@type table?, table?
		local NEXT = A --[[@as table]]
		if not A or C and C.score > A.score then
			NEXT, o =
				C, --[[@as table]]
				o + 1
		else
			e = e + 1
		end
		if NEXT.family == "build" then
			total = total + 1
			LIST[total] = NEXT
		end
	end
	Toolbox.ClearTail(LIST, total)
	return LIST, total
end

--the first intent to build (toBuild) that the builder can do, taken: true if so; but the extractors with noMex. Far
--from the base, the extractors only, if a builder is near the base (but an eco builder, that goes back). An eco builder
--only ECO_JOBS, one of the expansion none of BASE_JOBS, a static none (limitOf: its jobs are of staticJob). The
--buildings of level 2 are not intents (order 89): the advanced builders have their own jobs (t2Job)
function BuildersTM:intentJob(builder, noMex)
	local INTENTS, count = self:toBuild()
	local limit = self:limitOf(builder)
	local far = limit ~= "eco" and self:FarFromBase(builder)
	--after the opening a builder of level 1 makes energy by its role (roleJob), not for the option
	local noEnergy = self.ai.managementtm:OpeningOver() and not LotsGM.IsAdvanced(builder.UNIT)
	for n = 1, count do
		local INTENT = INTENTS[n]
		local job = INTENT.job
		local allowed = (not far or job == "mex")
			and not (noMex and job == "mex")
			and not (noEnergy and job == "energy")
			and (limit ~= "eco" and limit ~= "home" or ECO_JOBS[job])
			and not (limit == "expansion" and BASE_JOBS[job])
			and limit ~= "static"
		if allowed and self:tryIntent(builder, INTENT) then
			builder.need = INTENT.name
			if job == "energy" then
				self.ai.managementtm:EnergyLine(builder, self:BuilderRole(builder), "intent")
			end
			return true
		end
	end
	return false
end

function BuildersTM:buildIntents() --how many intents to build have a score over 0
	local _, count = self:toBuild()
	return count
end

--the builder is beyond BASE_REACH from the middle of the base, and another builder is within it
function BuildersTM:FarFromBase(builder)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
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

--the role of the builder that limits what it does (decision 66): eco (ECO_JOBS, ECO_HELP), expansion (not back to the
--base for its jobs) or static (the defences, order 25), of a builder of level 1 after the opening
--(BuilderRole); nil for the commander (home at its step home, order 64), an advanced builder and in the opening. A
--builder fled home (flee): home, the jobs of eco in the base
function BuildersTM:limitOf(builder)
	if self.ai.alliesam:Fled(builder.id) then
		return "home"
	elseif builder.isCommander then
		return self.ai.commandertm:Step(builder.id) == 4 and "home" or nil --order 64: home
	end
	local role = self:BuilderRole(builder)
	return (role == "eco" or role == "expansion" or role == "static") and role or nil
end

--an intent done by the builder, if it builds its building, fewer than its pending are under way, and there is a place
--for it: true if so. energy: a tidal generator in the water, else the solar or the wind generator (ManagementTM:EnergyKind);
--storage, mstorage, converter: near the middle of the base
function BuildersTM:tryIntent(builder, INTENT)
	return (JOBS[INTENT.job] or nearBase)(self, builder, INTENT)
end

--the lab that LabsTM chooses with choose (NewLab: another lab; T2Lab: the advanced lab, told to it when taken), in a
--cell of its own, while fewer than pending are under way
function BuildersTM:tryLabOf(builder, INTENT, choose)
	local labstm = self.ai.labstm
	local defID = labstm[choose](labstm)
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	elseif not self:tryPlace(builder, "lab", defID) then
		return false
	end
	if choose == "T2Lab" then
		labstm:T2LabTaken(builder, defID, INTENT)
	end
	return true
end

--an advanced extractor on the spot of PlacementTM:Mex2: on an extractor of ours, that the engine reclaims when it is
--finished, or on an empty spot (order 58: a line emptymex of the black box)
function BuildersTM:tryMex2(builder)
	local defID = self:DefOf(builder, "mex2")
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x then
		return false
	end
	local start = self:clock()
	local key, spotX, spotZ, empty = self.ai.placementtm:Mex2(builder, defID, x, z)
	self:lap("mex", start)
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

--the fusion of the level 2, or the advanced one if the builder builds it and ManagementTM wants it (AdvancedFusion); with
--an advanced one of ours alive never the normal one (order 89), but in the water, where there is no advanced one: a fusion after the
--other (order 148, pandaro). In a cell of its own, with the big yard free (tryPlace)
function BuildersTM:tryFusion(builder)
	local defID, advanced = self:DefOf(builder, "fusion"), self:DefOf(builder, "afusion")
	if advanced and self.ai.managementtm:AdvancedFusion() then
		defID = advanced
	elseif not self.IS_TWIN[defID or 0] and self.ai.alliesam:FusionAlive(self.teamId, "afusion") then
		return false
	end
	return defID ~= nil and self:tryPlace(builder, "fusion", defID)
end

--the advanced converter, while fewer than pending are under way, in a cell of its own (tryPlace)
function BuildersTM:tryAconverter(builder, INTENT)
	local defID = self:DefOf(builder, "aconverter")
	if not defID or self:underWay(defID, INTENT) then
		return false
	end
	return self:tryPlace(builder, "aconverter", defID)
end

--the advanced geothermal (order 72, the eco of level 2: BuildersTM:t2EcoJob) on the closest free geo spot that the
--builder reaches (BuildingsTM:FreeGeo): true if taken
function BuildersTM:tryAgeo(builder)
	local defID = self:DefOf(builder, "ageo")
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x then
		return false
	end
	local buildingstm = self.ai.buildingstm
	local g, geoX, geoZ = buildingstm:FreeGeo(builder.UNIT, x, z)
	local key, placeX, placeZ = nil, nil, nil ---@type integer?, number?, number?
	if g then
		defID = self:DefAt(builder, defID, geoX, geoZ)
		key, placeX, placeZ = buildingstm:TakeGeo(g, defID, builder.id)
	end
	if not key then
		return false
	end
	builder:Build("geo", key, defID, placeX, placeZ)
	return true
end

--the building defID for the job kind: in a cell of a role of its own (PlacementTM:Place: next to the base, decision 78);
--with role, on the free place of a cell of the role closest to the middle of the base (PlacementTM:NearBase); a lab,
--of any level, where a nano turret reaches it (S8, PlacementTM:LabPlace), or its builder makes it almost alone. A big one
--only with the big yard free (order 89, ManagementTM:YardFree)
function BuildersTM:tryPlace(builder, kind, defID, role)
	if not self.ai.managementtm:YardFree(defID, builder) then
		return false
	end
	local placementtm = self.ai.placementtm
	local key, x, z ---@type integer?, number?, number?
	local eco = ECO_PLACED[kind]
	if ASSIST_KINDS.energy[kind] then --order 153 (pandaro): in the opening the place with the shortest road
		key, x, z = placementtm:RoadPlace(role or kind, defID, builder, role == nil)
	end
	if not key and eco then --order 73 (pandaro): the economy on the place closest to a nano turret finished, if there is one
		key, x, z = placementtm:EcoPlace(role or kind, defID, builder.id, builder.UNIT, role == nil)
	elseif not key and kind == "lab" then
		key, x, z = placementtm:LabPlace(defID, builder)
	end
	if not key and role then
		key, x, z = placementtm:NearBase(role, defID, builder)
	elseif not key and kind ~= "lab" then
		key, x, z = placementtm:Place(kind, defID, builder.id, builder.UNIT)
	end
	self.noPlace = not key
	if not key or self:dropUnsafe(builder, key, x, z) then
		return false
	end
	if eco and DebugGM.BLACKBOX then
		local text = string.format(
			"def=%s cell=%d nano=%d",
			self.ai.armygm.DEFS[defID].name,
			math.floor(key / BuildingsTM.KEY_STEP),
			self.ai.alliesam:NanoDistance(self.teamId, x, z)
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "ecoplace", text)
	end
	builder:Build(kind, key, defID, x, z)
	return true
end

--a place promised to the builder, for a job that does not ask ControlAM:SafeTo, where it would flee (fleesAt), or past the
--line if it flies (TacticTM:FlyerMay),
--is let go: true if so (order 95: it would flee, come back and be sent there again)
function BuildersTM:dropUnsafe(builder, key, x, z)
	if not self:fleesAt(builder, x, z) and self.ai.tactictm:FlyerMay(builder.UNIT, x, z) then
		return false
	end
	self.ai.buildingstm:Release(key, builder.id)
	return true
end

--a tidal generator in a cell of the role mix if the tides are enough and the builder makes it, else the solar or the
--wind generator (ManagementTM:EnergyKind), the advanced solar instead of them if due (advancedSolar: on Isidis the wind falls to 4
--a generator for minutes, order 15); while fewer energy buildings than pending are under way. A builder of the expansion makes it where it is, in a cell of the role outpost
--(order 15; STAI: the role expansion builds it by itself), else in the base. With a fusion of ours finished (order 58)
--only the solar, wherever the wind. Order 155 (pandaro): role, of roleJob with the levels of the energy: but the eco only the
--solar; a static (the commander at the front) only where it is, it does not walk back to the base for it
function BuildersTM:tryEnergy(builder, INTENT, role)
	local managementtm = self.ai.managementtm
	local pending = 0
	for _, kind in ipairs(ENERGY_KINDS) do
		local _, under = self.ai.buildingstm:CountOf(self.DEFS[kind] or 0)
		pending = pending + under
	end
	if INTENT.pending ~= nil and pending >= INTENT.pending then
		return false
	end
	local fusion = managementtm:Input("fusions") > 0 --order 58: with a fusion of ours, only the solar
	local plain = fusion or role ~= nil and role ~= "eco" --only the solar
	local tide = self:DefOf(builder, "tide")
	if not plain and self.ai.economytm:Tidal() and tide and self:tryPlace(builder, "tide", tide, "mix") then
		return true
	end
	local advsol = not plain and self:advancedSolar(builder)
	if advsol and self:tryPlace(builder, "advsol", advsol, "mix") then
		return true
	end
	local kind = plain and "solar" or managementtm:EnergyKind()
	local defID = self:DefOf(builder, kind)
	if not defID then
		return false
	end
	local x, _, z = spGetUnitPosition(builder.id)
	local there = role == "expansion" or role == "static" or self:limitOf(builder) == "expansion"
	if x and there and self:tryOutpost(builder, kind, x, z) then
		return true
	end
	return role ~= "static" and self:tryPlace(builder, kind, defID)
end

--the advanced solar of an eco builder that makes it, the incomes over its costs in ADVSOL_SECONDS, no advanced lab under
--way: its unit def ID, nil if not
function BuildersTM:advancedSolar(builder)
	local economytm, defID = self.ai.economytm, self:DefOf(builder, "advsol")
	if not defID or self:limitOf(builder) ~= "eco" or self.ai.labstm:Input("t2Building") > 0 then
		return nil
	end
	local UNIT = self.ai.armygm.DEFS[defID] ---@type table
	local pays = economytm:Now("energy", "income") >= UNIT.energyCost / ADVSOL_SECONDS
		and economytm:Now("metal", "income") >= UNIT.metalCost / ADVSOL_SECONDS
	return pays and defID or nil
end

--the builder has defID in its build options, and the game does not forbid it (Toolbox.IsForbidden, order 145: for SGO it
--is not there). The one place where a building refused everywhere is known; one refused where it was ordered is of the
--place (buildFailed)
function BuildersTM:builds(builder, defID)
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
	return CAN[defID] == true and not Toolbox.IsForbidden(self.teamId, defID, UNIT.defId)
end

--the buildings of the kind of defID, of any side, not finished are as many as the intent allows; not the ones of the
--front (order 44: the nano turrets of frontNano)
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
--their own (LabsTM)
function BuildersTM:tryBuildpower(builder, INTENT)
	local x, z, lab = self.ai.alliesam:NanoCentre(self.teamId, self.ai.alliesam:Base(self.teamId))
	local defID = self:DefOf(builder, "nano", x, z)
	if not defID or self:underWay(defID, INTENT) then
		return false
	end
	local placementtm = self.ai.placementtm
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
	self.noPlace = not key and not self:reclaiming() --a panel reclaimed makes room for it (ecoNano)
	if not key or self:dropUnsafe(builder, key, placeX, placeZ) then
		return false
	end
	builder:Build("nano", key, defID, placeX, placeZ)
	if DebugGM.BLACKBOX then
		local distance = Toolbox.Distance(x, z, placeX, placeZ)
		local text = string.format(
			"unit=%d where=%s x=%d z=%d lab=%d reaches=%s why=%s",
			builder.id,
			where,
			placeX,
			placeZ,
			distance,
			tostring(distance <= reach),
			self.ai.managementtm:NanoWhy()
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "nanoplace", text)
	end
	return true
end

--the place of a nano turret in a cell of the energy (PlacementTM:PlaceNano), the closest to x, z: its key and x, z. With
--none, room in the cell that a nano turret reaches the least (NanoGap): a free place of it, or a panel to reclaim, one
--at a time; true if the builder goes to reclaim it. None for the twin of the water: those cells are on land (order 147)
function BuildersTM:ecoNano(builder, defID, x, z)
	if self.ai.armygm.DEFS[defID].needsWater then
		return
	end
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

--the builder may make the tower defID at x, z: it builds it and reaches it; the commander in its lane (order 43: the
--towers go with the line), one that flies behind the line
function BuildersTM:mayDefend(builder, defID, x, z)
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not builderX or not self:builds(builder, defID) then
		return false
	elseif builder.isCommander and not self.ai.tactictm:InLane(x, z) then
		return false
	elseif not self.ai.tactictm:FlyerMay(builder.UNIT, x, z) then
		return false
	end
	return self.ai.mapgm:Reachable(builder.UNIT.mtype, builderX, builderZ, x, z)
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

--an extractor on the spot of PlacementTM:Mex: within reach of centreX, centreZ if given, else the next one (nextMex). On one
--that the engine refuses it goes to see (lookMex)
function BuildersTM:tryMex(builder, centreX, centreZ, reach)
	local defID = self:DefOf(builder, "mex")
	if not defID then
		return false
	end
	local start = self:clock()
	local key, spotX, spotZ, refused = self.ai.placementtm:Mex(builder, defID, centreX, centreZ, reach)
	self:lap("mex", start)
	if not key then
		return false
	elseif refused then
		builder:SeeMex(key, defID, spotX, spotZ)
		return true
	end
	builder:Build("mex", key, defID, spotX, spotZ)
	return true
end

--order 135 (pandaro: «if there is an extractor of an enemy, I reclaim it»): the builder that goes to a spot refused by the
--engine (BuildersB:SeeMex), once there: an extractor of the enemy seen on it is reclaimed, and ours comes when it is gone
--(freeBound); nothing on it any more, ours at once; still refused with no extractor of the enemy, or its reclaim stopped,
--the place failed (buildFailed). On its way it leaves it as every builder: stuck, or the place taken (placeTaken)
function BuildersTM:lookMex(builder, cmdID)
	local reclaims = builder.job == "reclaimmex"
	local x, _, z = spGetUnitPosition(builder.id)
	local there = x and Toolbox.Distance(x, z, builder.x, builder.z) <= (builder.UNIT.buildDistance or 0)
	local halfX, halfZ = self.ai.placesgm:HalfOf(builder.defID, self.ai.buildingstm:FacingOf(builder.key))
	local BUILDING = self.ai.enemyam:BuildingOn(builder.x, builder.z, halfX, halfZ) ---@type table?
	local foe = BUILDING and BUILDING.UNIT.category == "mex" and BUILDING or nil
	if reclaims then
		if cmdID == CMD.RECLAIM or cmdID == CMD.MOVE or not self:dropped(builder) then
			return
		end
	elseif not there then
		if not foe and self:placeTaken(builder) then
			self:Ready(builder)
			return
		elseif cmdID == CMD.MOVE and self:stuck(builder) then
			self:buildFailed(builder, "stuck")
			return
		elseif cmdID == CMD.MOVE or not self:dropped(builder) then
			return
		end
	end
	if foe and not reclaims then
		builder:ReclaimMex(foe.id)
	elseif spTestBuildOrder(builder.defID, builder.x, spGetGroundHeight(builder.x, builder.z), builder.z, 0) ~= 0 then
		self:mexFree(builder, "free")
	else
		builder:MexEnd("nothing")
		self:buildFailed(builder, "refused")
	end
end

--the spot where the builder went to see is free, how (BuildersB:MexEnd): its extractor there at once, or the enemy would
--have the spot again; its tower, if it has one, after (pairStart)
function BuildersTM:mexFree(builder, how)
	local need, opening = builder.need, builder.opening
	builder:MexEnd(how)
	builder:Build("mex", builder.key, builder.defID, builder.x, builder.z)
	builder.need, builder.opening = need, opening
	self:pairStart(builder, true)
end

--with no intent it can do: the lab of ours that makes something, else the construction of ours closest by road, else the
--builder of ours closest by road that goes to build something (it helps when the building starts); that it reaches.
--Guarded, so that the order does not end with the building (the next job comes from its events). It looks at the intents
--again every HELP_RECHECK frames. One that flees home guards no builder: it would leave the base with it (order 147,
--pandaro: a flight home goes home)
function BuildersTM:tryHelp(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	if not x then
		return false
	end
	local target, isLab = self:labWorking(builder, x, z), true
	if not target then
		target, isLab = self:constructionToHelp(builder, x, z), false
	end
	if not target and not self.ai.alliesam:Fled(builder.id) then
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
	local advanced = LotsGM.IsAdvanced(builder.UNIT)
	for unitID, other in pairs(self.BUILDERS) do
		local level = not advanced or LotsGM.IsAdvanced(other.UNIT)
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

function BuildersTM:builderOf(unitID, skip) --the builder of ours, but skip, that builds the unit, nil if none
	for _, other in ipairs(self.LIST) do
		if other.buildingID == unitID and other ~= skip then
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
	local best = self.ai.pathgm:ClosestByRoad(builder.UNIT.mtype, self.ai.alliesam.LAB_LIST, x, z, XS, ZS, count) ---@type integer
	return self.HELP_IDS[math.max(best, 1)]
end

--the builder at x, z reaches the target at targetX, targetZ, a unit of UNIT; the commander only where it may work
--(TacticTM:MayWork), one that flies behind the line (FlyerMay); an eco
--builder only what is of ECO_HELP, wherever (order 14), one of the expansion or a static only out of the base
--(limitOf); they help only a builder of their role (sameRole, order 39). Not where it would flee (fleesAt, order 95)
function BuildersTM:mayHelp(builder, x, z, targetX, targetZ, UNIT)
	if builder.isCommander and not self.ai.tactictm:MayWork(targetX, targetZ) then
		return false
	elseif not self.ai.tactictm:FlyerMay(builder.UNIT, targetX, targetZ) then
		return false
	end
	local limit = self:limitOf(builder)
	if limit == "eco" and not (UNIT and ECO_HELP[UNIT.category]) then
		return false
	elseif limit == "expansion" and self.ai.alliesam:InBase(self.teamId, targetX, targetZ) then
		return false
	elseif limit == "static" and self.ai.alliesam:InBase(self.teamId, targetX, targetZ) then
		return false
	elseif limit == "home" and not self.ai.alliesam:InBase(self.teamId, targetX, targetZ) then
		return false
	end
	return self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, targetX, targetZ)
		and not self:fleesAt(builder, targetX, targetZ)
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
	local frame, start = spGetGameFrame(), self:clock()
	self.ai.buildingstm:deadlyTurn()
	self:flee(frame)
	local mark = self:lap("flee", start)
	self:postsTurn(frame)
	self:victoryTurn(frame)
	mark = self:lap("posts", mark)
	self:pushRepair()
	mark = self:lap("push", mark)
	local commander = self:Commander()
	if commander then
		commander:Turn(frame) --CommanderB
	end
	self:lap("commander", mark)
	self.ai.statictm:lookLine(frame)
	mark = self:clock()
	local retries = 0
	local allowed = RETRIES * Schedule.Steps(self, "stepFrame", frame) --the retries owed since the last turn
	local LIST, last = self.LIST, self.retryLast
	local count = #LIST
	for n = 1, count do --order 95: from the one after the last tried, or two that find nothing would stop the others
		local place = (last + n - 1) % count + 1
		local builder = LIST[place] ---@type table
		--one not ready waits for its OwnerBuilt, that the framework gives to a unit given or there before the AI too
		if builder.ready and builder.waiting then
			if retries < allowed then
				retries, self.retryLast = retries + 1, place
				local try = self:clock()
				self:assign(builder)
				self:tried(try)
			end
		elseif builder.ready and self:ecoDrop(builder) then
			retries = retries + 1
		elseif builder.ready then
			local recheck = builder.opening and OPENING_RECHECK or HELP_RECHECK
			local due = frame - builder.checkFrame > recheck and retries < allowed
			if builder.helping and due then
				retries, self.retryLast = retries + 1, place
				local try = self:clock()
				self:recheck(builder, frame)
				self:tried(try)
			elseif due and builder.job == "follow" and self:limitOf(builder) == "eco" then
				retries, self.retryLast = retries + 1, place
				local try = self:clock()
				self:ecoRecheck(builder, frame)
				self:tried(try)
			end
			if builder.job and frame - builder.orderFrame > ORDER_GRACE then
				self:check(builder)
			end
		end
	end
	self:lap("loop", mark)
	if DebugGM.LINES.buildersStats and frame >= self.nextStats then
		self.nextStats = self.nextStats + Toolbox.MINUTE
		self:writeStats(frame)
	end
	self:turnLine(frame, start)
end

--the stopwatch of the turn: the clock now, nil with the black box off. Never read by a choice
function BuildersTM:clock()
	return DebugGM.BLACKBOX and spGetTimerMicros() or nil
end

--the milliseconds since start summed in key of the line buildms, and the clock now; nil with no start
function BuildersTM:lap(key, start)
	if not start then
		return nil
	end
	local now, SUM = spGetTimerMicros(), self.TURN_MS
	SUM[key] = SUM[key] + spDiffTimers(now, start, true, true)
	return now
end

function BuildersTM:tried(start) --a builder looked for a job in the turn, since start
	if self:lap("assign", start) then
		self.TURN_MS.tries = self.TURN_MS.tries + 1
	end
end

--every minute with no lab of ours: "[SGO bb] <frame> <team> nolab over=yes missing=lab noplace=lab why=nolab makes=no
--builders=0 job=tide badplaces=3 cells=1": what the opening says, if a lab is to be made (LabsTM:T1Again) and a builder can
--(MakesLab), the job of the commander (none: dead), the places where an order failed, the cells opened for a lab
function BuildersTM:noLabLine(frame)
	if next(self.ai.labstm:Labs()) then
		return
	end
	local managementtm, buildingstm = self.ai.managementtm, self.ai.buildingstm
	local failed, cells = 0, 0
	for _ in pairs(buildingstm.FAILED) do
		failed = failed + 1
	end
	for _, i in ipairs(buildingstm.OPEN.LIST) do
		cells = cells + (buildingstm.OPEN:Get(i).role == "lab" and 1 or 0)
	end
	local _, why = self.ai.labstm:T1Again()
	local _, alive = self:LegalBuilders()
	local B = self:Commander()
	local text = string.format(
		"over=%s missing=%s noplace=%s why=%s makes=%s builders=%d job=%s badplaces=%d cells=%d",
		managementtm:OpeningOver() and "yes" or "no",
		managementtm:missingText(),
		managementtm:NoPlaceText(),
		why or "none",
		self:MakesLab() and "yes" or "no",
		alive,
		B and (B.job or "idle") or "none",
		failed,
		cells
	)
	DebugGM.BB(frame, self.teamId, "nolab", text)
end

--the end of a turn begun at start. Once a minute "[SGO bb] <frame> <team> buildms turns=32 tries=41 turn=90.2 max=11.2
--flee=3.1 posts=0.4 push=0.6 commander=5.0 loop=60.2 assign=55.0 mex=20.1 pair=1.0 resume=0.5 nano=2.0", the sums of
--the minute, then zero: the turns, the retries, the milliseconds of the turns and of the longest. flee, posts, push,
--commander and loop are parts of turn, one after the other; assign, the retries, is inside loop (not ecoDrop). The others
--are of a function whoever asks it, also out of the loop and out of the turn (the events): mex PlacementTM:Mex and Mex2,
--pair StaticTM:PushTower, resume resumeTower, nano frontNano for a static (not for the commander). As the
--ms of the line towertry (LineTower), they are not to be taken from assign: what is missing is looked for on the whole of the
--engine, the line Shard timer summary; that less turn is the events
function BuildersTM:turnLine(frame, start)
	if not start then
		return
	end
	local SUM = self.TURN_MS
	local before = SUM.turn
	self:lap("turn", start)
	SUM.turns, SUM.max = SUM.turns + 1, math.max(SUM.max, SUM.turn - before)
	if frame < self.turnFrame + Toolbox.MINUTE then
		return
	end
	self.turnFrame = frame
	local text = string.format(
		"turns=%d tries=%d turn=%.1f max=%.1f flee=%.1f posts=%.1f push=%.1f commander=%.1f loop=%.1f assign=%.1f"
			.. " mex=%.1f pair=%.1f resume=%.1f nano=%.1f",
		SUM.turns,
		SUM.tries,
		SUM.turn,
		SUM.max,
		SUM.flee,
		SUM.posts,
		SUM.push,
		SUM.commander,
		SUM.loop,
		SUM.assign,
		SUM.mex,
		SUM.pair,
		SUM.resume,
		SUM.nano
	)
	DebugGM.BB(frame, self.teamId, "buildms", text)
	self:noLabLine(frame)
	for key in pairs(SUM) do
		SUM[key] = 0
	end
end

--a builder that became eco with a job of ECO_DROP, not of the opening, near its lab nor an antiair tower, leaves it and takes another
--(order 14bis): true if so; not the job at the place won by the army. A line ecodrop of the black box
function BuildersTM:ecoDrop(builder)
	local job = builder.job
	local keeps = builder.antiair or builder.atHome or builder.opening
	if not job or not ECO_DROP[job] or keeps or self:limitOf(builder) ~= "eco" then
		return false
	elseif builder == self.wonBuilder then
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

--the builder flees at x, z (order 95): ours over the enemies there (ControlAM:StayRatio) is under 1, whatever its health;
--never within FLEE_HOME of the middle of the base. Of the commander CommanderTM:FleesAt says it. And the ratio, ours and
--theirs
function BuildersTM:fleesAt(builder, x, z)
	if builder.isCommander then
		return self.ai.commandertm:FleesAt(builder.id, x, z)
	end
	local homeX, homeZ = self.homeX, self.homeZ
	if homeX and Toolbox.DistanceSquared(x, z, homeX, homeZ) <= FLEE_HOME * FLEE_HOME then
		return false, nil
	end
	local ratio, ours, foes = self.ai.controlam:StayRatio(builder.UNIT, x, z, self.teamId, builder.id)
	return ratio ~= nil and ratio < 1, ratio, ours, foes
end

--every builder, the commander too (order 50, pandaro), flees by fleesAt where it is, before the hits: it leaves its job, given up
--(release: its place is free for another): to the closest nano turret of ours, closer than the middle of the base and
--safe (shelter; order 95: not to a tower, that draws the fire), which it guards (Guard); else home: a job of the base or
--it helps there (limitOf), else it walks to the middle of the base; by the road with the least threat (BuildersB:order).
--Its nano turret gone, it goes home. The commander
--(order 87, pandaro): when, CommanderTM:Flees; to the army, or home, CommanderTM:Flee.
--With its health full it is back (order 87, pandaro: only where we are at least as strong; order 95), if both hold, or no enemy may fire
--there: where it is, StayRatio, the count of its flight, is SAFE_ENTER of ControlAM or more; so are, at the place it
--left, ours over the mobile enemies seen. The turns give it a job again. The enemy towers and the enemies remembered at
--that place do not keep it away: a tower does not go away, and it would never come back. They do count for where its
--next job is (ControlAM:SafeAt), so it is not sent there. The building it had begun first (takeUp), then the posts: it may
--have lost its own.
--The flight, and from where, is on its card (AlliesAM:SetFled in leave, FledOver in FleeEnd and Remove): who asks if a builder
--fled asks AlliesAM:Fled.
--One that does not flee, on its way to a place that is lost, leaves the job (dropLost).
--A line bflee of the black box when it leaves, and when it is back or dies (fleeEndLine), with the ratio (-1 with no enemy);
--when it leaves with what fires there (danger: tower, mobile or none; - if not known) and how far it goes: to its
--nano turret or to the middle of the base, -1 to the army; of the commander also its strength (ours) and the metal of the
--enemy (foes), its step (order 114) and why (CommanderTM:Flees)
function BuildersTM:flee(frame)
	local alliesam, controlam, enter = self.ai.alliesam, self.ai.controlam, ControlAM.SAFE_ENTER
	self.homeX, self.homeZ = self.ai.alliesam:Base(self.teamId)
	controlam:LookHome(self.teamId, self.BUILDER)
	for _, builder in ipairs(self.LIST) do
		local health, most = spGetUnitHealth(builder.id)
		if builder.ready and health and most > 0 then
			local part = health / most
			local x, _, z = spGetUnitPosition(builder.id)
			local fled = alliesam:Fled(builder.id)
			local back = false ---@type boolean
			local ratio, ours, foes ---@type number?, number?, number?
			local why ---@type string? of the flight
			if not fled and x and builder.isCommander then
				why, ratio, ours, foes = self.ai.commandertm:Flees(builder.id, x, z, part)
			elseif not fled and x then
				local flees ---@type boolean
				flees, ratio, ours, foes = self:fleesAt(builder, x, z)
				why = flees and "enemy" or nil
			elseif fled and part >= 1 and x then
				local here = controlam:StayRatio(builder.UNIT, x, z, self.teamId, builder.id)
				local fledX, fledZ = alliesam:FledFrom(builder.id)
				local strength = controlam:Strength(builder.UNIT, builder.id)
				local air = AirSwitch.Flies(builder.UNIT)
				ratio = fledX and controlam:RatioAt(fledX, fledZ, "mobile", nil, strength, air) or nil
				back = (not here or here >= enter) and (not ratio or ratio >= enter)
			end
			if why then
				builder.fleeRatio = ratio or -1
				self:leave(builder, part, frame, ours, foes, why)
			elseif back then
				builder.fleeRatio = ratio or -1
				self:FleeEnd(builder, "back", frame)
				if builder.isCommander then
					builder:FleeOver(frame)
				end
				self:release(builder)
				if not self:takeUp(builder, x, z) then
					builder:Wait()
				end
				self:posts(nil)
			elseif builder.shelterID and frame - builder.orderFrame > ORDER_GRACE and not commandOf(builder.id) then
				self:goHome(builder)
			elseif not fled and x and not self:dropPast(builder) then
				self:dropLost(builder, x, z, frame)
			end
		end
	end
end

--the builder back at x, z from a flight goes on with the building of its own that it left (SITE), if it is there, not
--finished, the place is safe and so is the shortest road (it goes by a guard, straight): true if so
function BuildersTM:takeUp(builder, x, z)
	local SITE, controlam = builder.SITE, self.ai.controlam
	local CARD = SITE and self.ai.alliesam:Unit(SITE.buildingID) ---@type table?
	local left = CARD and CARD.team == self.teamId and CARD.defId == SITE.defID and not CARD.finished and not CARD.dead
	if
		left
		and self.ai.tactictm:FlyerMay(builder.UNIT, CARD.x, CARD.z)
		and controlam:SafeAt(builder.UNIT, CARD.x, CARD.z, builder.id)
		and controlam:SafeRoad(builder.UNIT, x, z, CARD.x, CARD.z, builder.id) == 0
	then
		builder:TakeUpSite()
		return true
	end
	return false
end

--a builder that flies, whose job is past the line now, or that follows one that has its own there, leaves it and goes home
--(order 148, pandaro: it works only behind our line); true if so
function BuildersTM:dropPast(builder)
	local WHO = builder.job == "follow" and self.BUILDERS[builder.leaderID] or builder
	if not builder.job or not WHO.x or self.ai.tactictm:FlyerMay(builder.UNIT, WHO.x, WHO.z) then
		return false
	end
	self:release(builder)
	self:goHome(builder)
	return true
end

--a builder at x, z on its way to a place of SAFE_JOBS, nothing begun there, leaves the job if ours over the enemies known
--that may fire at that place, the remembered ones too, is under 1 (order 95; of the commander its
--strength, 1 or less, order 116; it was SAFE_ENTER by SafeAt when it took
--it, and it is now not taken again; a tower was asked at the middle of its cell, StaticTM, and is here too): its place
--is free, and it takes another job, or stops where it is. Not the antiair, that does not ask, nor the builder of the place
--won while the push goes on, nor for its tower after it (builders_victory.lua). The road is not looked at again: who meets the enemy on it
--flees. "[SGO bb] <frame> <team> bdrop unit=20 job=mex ratio=0.40", of the commander then ours and foes, as bflee
function BuildersTM:dropLost(builder, x, z, frame)
	local job = builder.job
	if not SAFE_JOBS[job] or not builder.key or builder.buildingID or builder.antiair then
		return
	elseif builder == self.wonBuilder and (self.WON.held or self.WON.onward and job == "defence") then
		return
	end
	local askX, askZ, gridgm = builder.x, builder.z, self.ai.gridgm
	if job == "defence" then
		local POS = gridgm.CELLS[gridgm:RawPosToIndex(askX, askZ)].POS
		askX, askZ = POS.x, POS.z
	end
	local controlam = self.ai.controlam
	local strength = controlam:Strength(builder.UNIT, builder.id)
	local ratio, ours, foes = controlam:RatioAt(askX, askZ, nil, nil, strength, AirSwitch.Flies(builder.UNIT))
	if not ratio or ratio > 1 or ratio == 1 and not strength then
		return
	end
	self:release(builder)
	if DebugGM.BLACKBOX then
		local text = string.format("unit=%d job=%s ratio=%.2f", builder.id, job, ratio)
		if strength then
			text = text .. string.format(" ours=%d foes=%d", ours, foes)
		end
		DebugGM.BB(frame, self.teamId, "bdrop", text)
	end
	self:assign(builder)
	if builder.waiting and builder.orderFrame ~= frame then
		builder:Move(x, z, "flee") --its old order is still in the engine
	end
end

function BuildersTM:leave(builder, part, frame, ours, foes, why)
	local job = builder.job
	local step = builder.isCommander and self.ai.commandertm:Step(builder.id)
	if PAIR_JOBS[job] and builder.pairNext == "tower" then --its extractor, if begun: the tower after
		builder.pairID = builder.buildingID or false
	end
	local x, _, z = spGetUnitPosition(builder.id)
	builder.fleeJob, builder.SITE = job, nil
	if builder.buildingID and job ~= "assist" and job ~= "reclaim" then
		builder:KeepSite()
	end
	self.ai.alliesam:SetFled(self.teamId, builder.id, builder.UNIT.defId, x, z, frame) --before the posts, that ask it
	self.counts.home = self.counts.home + 1
	self:release(builder)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local NANO ---@type table?
	if builder.isCommander then
		builder.fleeTo = builder:Flee()
	elseif x and baseX then
		NANO = self:shelter(builder, x, z, Toolbox.Distance(x, z, baseX, baseZ))
	end
	if NANO then
		builder.fleeTo = "nano"
		builder:Guard(NANO.id)
	elseif not builder.isCommander then
		builder.fleeTo = "home"
		self:goHome(builder)
	end
	self:posts(nil)
	if DebugGM.BLACKBOX then
		local cell = x and self.ai.gridgm:RawPosToIndex(x, z)
		local danger, far = "-", -1
		if cell then
			local static, mobile = self.ai.enemyam:ThreatParts(builder.UNIT, cell)
			danger = static > 0 and "tower" or mobile > 0 and "mobile" or "none"
		end
		if NANO then
			far = Toolbox.Distance(x, z, NANO.x, NANO.z)
		elseif x and baseX and builder.fleeTo ~= "army" then
			far = Toolbox.Distance(x, z, baseX, baseZ)
		end
		local text = string.format(
			"unit=%d def=%s event=leave health=%.2f to=%s job=%s ratio=%.2f danger=%s far=%d",
			builder.id,
			builder.UNIT.name,
			part,
			builder.fleeTo,
			tostring(job),
			builder.fleeRatio or -1,
			danger,
			far
		)
		if step then
			text = text .. string.format(" ours=%d foes=%d step=%d why=%s", ours or 0, foes or 0, step, why)
		end
		DebugGM.BB(frame, self.teamId, "bflee", text)
	end
end

function BuildersTM:goHome(builder) --a job of the base (of level 2 none: advancedJob), else to the middle of the base
	self:assign(builder)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if builder.waiting and baseX then
		builder:Move(baseX, baseZ, "flee")
	end
end

function BuildersTM:FleeEnd(builder, how, frame) --the end of a flight of a builder alive (back), with its line
	self:fleeEndLine(builder, how, frame) --before FledOver, that takes away since when
	self.ai.alliesam:FledOver(builder.id)
end

--the end of a flight, how (back, dead): a line bflee of the black box, ratio of RatioAt (-1 with no enemy)
function BuildersTM:fleeEndLine(builder, how, frame)
	if DebugGM.BLACKBOX then
		local _, _, fledFrame = self.ai.alliesam:FledFrom(builder.id)
		local text = string.format(
			"unit=%d def=%s event=%s to=%s job=%s seconds=%d ratio=%.2f",
			builder.id,
			builder.UNIT.name,
			how,
			tostring(builder.fleeTo),
			tostring(builder.fleeJob),
			math.floor((frame - fledFrame) / Toolbox.SECOND),
			builder.fleeRatio or -1
		)
		DebugGM.BB(frame, self.teamId, "bflee", text)
	end
end

--a builder that helps takes a job that it can do now, else it goes on helping: one of level 2 a big yard that nobody
--works on (resumeYard), as in assign; a lab that nobody works on (resumeLab), in the opening one of
--the jobs before its own, else a job of the opening or an intent
function BuildersTM:recheck(builder, frame)
	builder.checkFrame = frame
	local took ---@type boolean
	local level2 = LotsGM.IsAdvanced(builder.UNIT) and not builder.isCommander
	if level2 and self:resumeYard(builder) or self:resumeLab(builder) then
		took = true
	elseif builder.opening then
		took = self:openingJob(builder, builder.need)
	else
		took = self:openingJob(builder, nil) or self:roleJob(builder)
	end
	if took and not builder.helping then --still helping: the T2 that goes on after another one (t2Job, t2EcoJob)
		self.counts.leftHelp = self.counts.leftHelp + 1
		self:pairStart(builder)
	end
end

--its command is not there: the order failed (the engine drops a build order on a blocked place without a word, and one
--still on its way looks the same: dropped tells them apart), or a construction it was bound to stopped; or another team
--has the place where it goes to build, or gets there first (placeTaken)
function BuildersTM:check(builder)
	local cmdID = commandOf(builder.id)
	local counts = self.counts
	if cmdID == CMD.MANUALFIRE then --the dgun in front of its order (CommanderB:Shoot, order 52): the order comes after
		return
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
	elseif builder.job == "seemex" or builder.job == "reclaimmex" then
		self:lookMex(builder, cmdID)
	elseif builder.buildingID then
		if cmdID == nil then --the building is there, not finished: go on with it
			counts.stalled = counts.stalled + 1
			builder:GoOn()
		end
	elseif self:placeTaken(builder) then
		self:Ready(builder)
	elseif cmdID == CMD.RECLAIM then --the engine reclaims the wreck on the place before it builds (order 53): it waits
		return
	elseif cmdID ~= -builder.defID and cmdID ~= CMD.MOVE then
		if self:dropped(builder) then
			self:buildFailed(builder, "dropped")
		end
	elseif builder.defID and self:stuck(builder) then
		self:buildFailed(builder, "stuck")
	end
end

--the engine dropped the build order: its marker (BuildersB:Mark) is the last command, and the build is not before it. The
--orders of a team arrive in the order they are given, so with no marker yet the build may still be on its way: false, and
--the marker is sent, once an order. Not while a rest of its queue waits for the end of the part before
function BuildersTM:dropped(builder)
	local lastID, _, _, orderFrame = spGetUnitCurrentCommand(builder.id, -1)
	if lastID == CMD.WAIT and orderFrame == builder.orderFrame then
		return spGetUnitCurrentCommand(builder.id, -2) ~= -builder.defID
	elseif builder.markFrame ~= builder.orderFrame and not OrderQueue.Waits(builder) then
		builder:Mark()
	end
	return false
end

--a build order failed on its place, why (dropped by the engine, stuck, refused: lookMex): counted, the place
--marked, the next job; a line buildfail of the black box, with what blocks the place (blockedCause) and last, 1 if an
--order had failed there before and the place was given as the last choice
function BuildersTM:buildFailed(builder, why)
	local count = why == "stuck" and "stuck" or "failed"
	self.counts[count] = self.counts[count] + 1
	if DebugGM.BLACKBOX then
		local text = string.format(
			"unit=%d def=%s job=%s what=%s place=%d,%d key=%s why=%s %s last=%d",
			builder.id,
			builder.UNIT.name,
			tostring(builder.job),
			self.ai.armygm.DEFS[builder.defID].name,
			builder.x,
			builder.z,
			tostring(builder.key),
			why,
			self:blockedCause(builder.defID, builder.x, builder.z),
			self.ai.buildingstm.FAILED[builder.key] and 1 or 0
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "buildfail", text)
	end
	self.ai.buildingstm:Failed(builder.key, builder.id)
	builder.TRIED[builder.key] = true
	self:Ready(builder)
end

--order 57: a builder with its build order still there that does not get to the place (the road of the engine: it turns
--on itself). Stuck if its arrival is past (BuildersB:order) and it moved less than its footprint between two looks
--HELP_RECHECK apart (the window the movement is measured in, not a rule of the game); the building not started and no
--reclaim on the place (check). A line stuck of the black box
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
--build (EcoAM:TakenBy), or it goes to a metal spot and a builder of an ally is there before it, from where it is now
--(by=promise; not of the commander): counted and written; its job is over. As early as the other it stays, or both would
--leave; and if the other is late, not there at the frame it was to arrive
function BuildersTM:placeTaken(builder)
	local buildingstm, ecoam = self.ai.buildingstm, self.ai.ecoam
	local facing = buildingstm:FacingOf(builder.key)
	local name, whose = ecoam:TakenBy(self.teamId, builder.x, builder.z, builder.defID, facing)
	local spot = not name and not builder.isCommander and buildingstm.SPOTS[-builder.key]
	local x, _, z = spGetUnitPosition(builder.id)
	local before = spGetGameFrame() - 1
	if spot and x and ecoam:PromisedFirst(self.teamId, builder.UNIT, x, z, spot, before) then
		local late = self.ai.alliesam:PromiseOn(spot.x, spot.z, 0, 0, self.teamId, before)
		name, whose = not late and "promise" or nil, "ally"
	end
	if not name then
		return false
	end
	self.counts.taken = self.counts.taken + 1
	self:IdleLine(builder, string.format("job %s dropped, the place is taken by=%s team=%s", builder.job, name, whose))
	return true
end

-- the events: the buildings that the builders make or help, and the lab

--the building that the builder began is the one of its job: its middle is on the footprint of its place. An order given
--for failed may still begin its building when the next one, of the same type, is on its way to another place (order 145):
--bound to it, that place would stay promised for ever
local function onItsPlace(self, builder, unitID)
	local x, _, z = spGetUnitPosition(unitID)
	local halfX, halfZ = self.ai.placesgm:HalfOf(builder.defID, self.ai.buildingstm:FacingOf(builder.key))
	return x ~= nil and math.abs(x - builder.x) < halfX and math.abs(z - builder.z) < halfZ
end

function BuildersTM:UnitCreated(unit, unitDefId, teamId, builderId)
	if teamId ~= self.teamId then
		return
	end
	local unitID = unit:ID()
	local builder = builderId and self.BUILDERS[builderId]
	local its = builder and builder.key and not builder.buildingID and builder.defID == unitDefId
	if its and onItsPlace(self, builder, unitID) then
		builder:Bind(unitID)
		self.ai.statictm:bigStarted(builder, unitID)
		if builder.job == "mex2" then
			self:T2MexStarted(builder)
		end
	end
end

--a building of ours finished, by its card in AlliesAM: made by us, or given unfinished or finished. A given one is there
--and is used (a lab is among the labs of the list). The opening looks at its factors before the builder takes its next job
function BuildersTM:UnitBuilt(unit)
	local unitID = unit:ID()
	local CARD = self.ai.alliesam:Unit(unitID) ---@type table?
	if not CARD or CARD.team ~= self.teamId or not CARD.UNIT.isImmobile then
		return
	end
	if not CARD.given then
		self:labFinished(CARD.defId)
	end
	self.ai.managementtm:LookOpening()
	self.ai.statictm:bigOver(unitID, "done")
	self:freeBound(unitID)
end

--a building or a builder of ours that dies: who made it, helped it, takes its next job. A builder leaves the lists first,
--with its place and its post: its own OwnerDead comes after the modules, and it could be helped again
function BuildersTM:UnitDead(unit)
	local unitID = unit:ID()
	local builder = self.BUILDERS[unitID]
	if builder then
		BuildersB.OwnerDead(builder)
	end
	self.ai.statictm:bigOver(unitID, "dead")
	self:freeBound(unitID)
end

--the builders that made or helped the building go on; one that reclaimed a panel builds the nano turret on its place, one
--that reclaimed an extractor of the enemy (the deaths of every unit come here) ours
function BuildersTM:freeBound(unitID)
	for _, builder in ipairs(self.LIST) do
		if builder.buildingID == unitID and builder.job == "reclaim" then
			local key, defID, x, z = builder.key, builder.nanoID, builder.x, builder.z
			builder:Build("nano", key, defID, x, z)
			builder.need = "buildpower"
		elseif builder.foeMexID == unitID then
			self:mexFree(builder, "reclaimed")
		elseif builder.buildingID == unitID then
			self:Ready(builder)
		end
	end
end

function BuildersTM:labFinished(defID) --the first lab of ours finished
	if self:isLab(defID) and not self.labFrame then
		self.labFrame = spGetGameFrame()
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

function BuildersTM:countOf(kind) --"built+pending" of the buildings of kind, of any side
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
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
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
				.. " idle=%d in_flight=%d badplaces=%d stalled=%d exits=%d floods=%d skipped=%d flood_ms=%.3f paths=%d"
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
shard_include("builders_posts")
shard_include("builders_victory")

--the builders at the front with no job (order 52: waiting, not fled, not expanders, in our lane out of the base; not
--the commander; order 72: not of level 2; order 148: none that flies) go with the push behind it by FIGHT (order 59; MilitaryTM:PushRepair), given again
--once the place moved, or when it stands still with work in its reach (EcoAM:WorkNear); with a job they leave it. After the push one still without a job goes back to the cell of its
--section of the line closest to it (TacticTM:ClosestFront). Order 95: not to a place where it would flee (fleesAt), or it goes back and forth: it waits
function BuildersTM:pushRepair()
	local militarytm = self.ai.militarytm
	local x, z, _, move = nil, nil, 0, 0 ---@type number?, number?, number, number
	if militarytm and militarytm.PushRepair then
		x, z, _, move = militarytm:PushRepair()
	end
	local tactictm = self.ai.tactictm
	for _, builder in ipairs(self.LIST) do
		local unitX, _, unitZ = spGetUnitPosition(builder.id)
		local free = builder.ready
			and builder.waiting
			and not self.ai.alliesam:Fled(builder.id)
			and not LotsGM.IsAdvanced(builder.UNIT) --order 72: a builder of level 2 waits where it is
			and builder.post ~= "expansion"
			and not AirSwitch.Flies(builder.UNIT) --only behind the line (order 148, pandaro)
		local front = free
			and unitX
			and (
				builder.pushX
				or tactictm:InLane(unitX, unitZ) and not self.ai.alliesam:InBase(self.teamId, unitX, unitZ)
			)
		if x and front and not builder.isCommander then
			local moved = not builder.pushX or Toolbox.DistanceSquared(x, z, builder.pushX, builder.pushZ) > move * move
			local work = moved or self.ai.ecoam:WorkNear(self.teamId, builder.id, builder.UNIT, unitX, unitZ)
			if work and not self:fleesAt(builder, x, z) then
				builder.pushX, builder.pushZ = x, z
				builder:Fight(x, z, tactictm:armyWhy())
			end
		elseif builder.pushX then
			builder.pushX = nil
			local frontX, frontZ = nil, nil ---@type number?, number?
			if free and unitX then
				frontX, frontZ = tactictm:ClosestFront(unitX, unitZ)
			end
			if frontX then
				builder:Move(frontX, frontZ, "return")
			end
		end
	end
end
