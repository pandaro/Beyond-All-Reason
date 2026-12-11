shard_include("faction_lists")

shard_include("openings")
shard_include("debug_gm")

--who builds and where each builder goes: the builders of the team, the job of each, the constructions they help. A free
--builder does the first job of the opening that it can do (TacticTM:OpeningJobs), else the first intent to build of
--TacticTM that it can do; with none, it helps the lab or a construction
BuildersTM = class(Module)

local LAB_NANOS = 1 --@tune 1 2 nano turrets in the cell of the lab, if there is room: the others in cells of the role nano
local LAB_TOWERS = 1 --@tune 1 2 light laser towers in the cell of the lab, if there is room: else in a cell of the role mix
--TEMPORARY: elmos from the middle of the base beyond which a builder leaves the intents of the base (energy, storage,
--buildpower) to a builder within them, if there is one: else the walk back takes minutes
local BASE_REACH = 1500 --@tune 750 3000
local FUSIONS_BEFORE_AFUS = 3 --@tune 2 4 fusions of ours finished before the advanced one, in the nuclei too (the user: 2 to 4)
--TEMPORARY, the user: after the opening the builders are split by number, this part of them eco (rounded down: with 3,
--1; with 6, 2), the others and the commander expansion. An eco builder works in the base; one of the expansion takes the
--spots where TacticTM expands (InExpansion), the first tower of NEXT and the towers of PlacementTM in our area. The
--commander works only in our area (TacticTM:InOurArea): if it dies the game is over
local ECO_SHARE = 1 / 3 --@tune 0.167 0.667
--TEMPORARY, the user (8 December 2026): the commander works also only where it is closer to our start than to the start
--of every living enemy (CommanderMay). On Death Valley one zone of ZonesGM holds nearly the whole map and the starts of
--the enemies, so our area did not keep the commander from the middle: it died at minute 5 to 8. Out when ZonesGM splits
--such maps well
local COMMANDER_HALF = true
local HELP_RECHECK = 300 --@tune 150 600 frames a builder that helps goes on before it looks at the intents again
local OPENING_RECHECK = 150 --@tune 75 300 and a builder that helps in the opening, before it looks at the jobs before its own
local ROAD_CHOICES = 3 --@tune 2 6 the closest spots in a straight line whose path is measured: the closest by road is taken
local ORDER_GRACE = 30 --@tune 15 60 frames for an order to reach a builder: later, without its command, the order failed
local RETRIES = 2 --@tune 1 4 builders without a job that look for one again in a turn
local SQUARE = Game.squareSize --elmos: the footprint of a unit def is in squares
local STATS_FRAMES = 1800 --frames between two lines [SGO builders] (DebugGM.LINES.buildersStats)
--the keys of the lists of AlliesAM: the labs (their category of ArmyGM), the units under way
local LAB_KEY = "factory"
local UNFINISHED_KEY = "UNFINISHED"

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetGameFrame = Spring.GetGameFrame
local spTestBuildOrder = Spring.TestBuildOrder
local spGetGroundHeight = Spring.GetGroundHeight
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetTeamInfo = Spring.GetTeamInfo
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitsInRectangle = Spring.GetUnitsInRectangle
local spGetFeaturesInRectangle = Spring.GetFeaturesInRectangle
local spGetFeatureDefID = Spring.GetFeatureDefID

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
	self.FACTION = nil ---@type FactionList? of the team: the side of its first builder
	self.side = "-" ---@type string
	self.DEFS = {} ---@type table<string, integer> what FACTION names -> unit def ID
	self.CAN_BUILD = {} ---@type table<integer, table<integer, boolean>> unit def ID -> the def IDs it builds
	self.HELP_IDS = {} ---@type integer[] the units to help closest in a straight line, and their places in ROAD_XS, ROAD_ZS
	self.HELP_DISTANCES = {} ---@type number[]
	self.SPOT_LIST = {} ---@type integer[] the spots that BuildingsTM gives
	self.ROAD_XS, self.ROAD_ZS = {}, {} ---@type number[], number[] the places whose road is measured (PathGM:ClosestByRoad)
	self.labFrame = nil ---@type integer? when the lab was finished
	self.nextStats = STATS_FRAMES ---@type integer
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
		idleLines = 0,
		leftHelp = 0,
		taken = 0,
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

function BuildersTM:Remove(builder) --dead, or no longer ours
	self:release(builder)
	self.BUILDERS[builder.id] = nil
	self.ai.controlam:TeamBuilder(self.teamId, builder.id, false)
	for n, other in ipairs(self.LIST) do
		if other == builder then
			table.remove(self.LIST, n)
			break
		end
	end
end

function BuildersTM:Ready(builder) --built, or its job is over: the next job. A builder of the labs out tells the opening
	local built = not builder.ready
	local tactictm = self.ai.tactictm ---@type table
	builder.ready = true
	if builder.job == "mex" and builder.need ~= "startMex" then --the tower of its group, at its next job (groupTower)
		builder.mexX, builder.mexZ = builder.x, builder.z
	end
	self:release(builder)
	local advanced = TacticTM.IsAdvanced(builder.UNIT)
	if built and advanced and tactictm:GiftOut(builder) then
		return
	end
	local event = built and not builder.isCommander and not advanced and tactictm:BuilderOut(builder)
	if built and advanced then
		tactictm:T2BuilderOut(builder)
	end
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

--the commander may work at x, z: in our area (TacticTM:InOurArea) and, with COMMANDER_HALF, closer to our start than to
--the start of every living enemy
function BuildersTM:CommanderMay(x, z)
	if not self.ai.tactictm:InOurArea(x, z) then
		return false
	end
	local startX, _, startZ = spGetTeamStartPosition(self.teamId)
	if not COMMANDER_HALF or not startX or not startZ then
		return true
	end
	local ours = (x - startX) ^ 2 + (z - startZ) ^ 2
	for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
		local enemyX, _, enemyZ = spGetTeamStartPosition(teamId)
		local _, _, isDead = spGetTeamInfo(teamId, false)
		if not isDead and enemyX and enemyZ and enemyX >= 0 and (x - enemyX) ^ 2 + (z - enemyZ) ^ 2 <= ours then
			return false
		end
	end
	return true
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
	local UNIT = self.ai.armygm.DEFS[defID]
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
	local x, _, z = spGetUnitPosition(builder.id)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local base = -1
	if x and baseX then
		base = math.sqrt((x - baseX) ^ 2 + (z - baseZ) ^ 2)
	end
	local gridgm = self.ai.gridgm
	local diagonal = math.sqrt(gridgm.elmoMapSizeX ^ 2 + gridgm.elmoMapSizeZ ^ 2)
	local text = string.format(
		"unit=%d def=%s job=%s need=%s role=%s base=%d part=%.3f",
		builder.id,
		builder.UNIT.name,
		tostring(builder.job),
		tostring(builder.need),
		self:RoleOf(builder),
		base,
		base < 0 and -1 or base / diagonal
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
--an urgent order stops the spending (EconomyTM:Blocked), it helps the building of the order, or takes the order. With
--nothing, it waits: written once, and the turns look for a job again
function BuildersTM:assign(builder)
	if self.FACTION and self.ai.economytm:Blocked() and (self:tryUrgent(builder) or self:intentJob(builder, false)) then
		return
	elseif self.FACTION and self:groupTower(builder) then
		return
	elseif self.FACTION and (self:openingJob(builder, nil) or self:roleJob(builder)) then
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

--eco or expansion (see ECO_SHARE): the commander is of the expansion; of the other builders of level 1, in the order
--they came, the first ECO_SHARE are eco. An advanced builder is advanced
function BuildersTM:RoleOf(builder)
	if builder.isCommander then
		return "expansion"
	elseif TacticTM.IsAdvanced(builder.UNIT) then
		return "advanced"
	end
	local count, place = 0, 0
	for _, other in ipairs(self.LIST) do
		if not other.isCommander and not TacticTM.IsAdvanced(other.UNIT) then
			count = count + 1
			place = other == builder and count or place
		end
	end
	return place <= math.floor(count * ECO_SHARE) and "eco" or "expansion"
end

--the job of the role, taken: true if so. A T1 lab to reclaim first (tryReclaimLab); an advanced builder its own jobs
--(advancedJob). In the opening, the first intent it can do; after it, an eco builder takes the intents but the
--extractors, and one of the expansion its own jobs (expansionJob)
function BuildersTM:roleJob(builder)
	if self:tryReclaimLab(builder) then
		return true
	elseif TacticTM.IsAdvanced(builder.UNIT) then
		return self:advancedJob(builder)
	elseif not self.ai.tactictm:OpeningOver() then
		return self:intentJob(builder, false)
	elseif self:RoleOf(builder) == "eco" then
		return self:intentJob(builder, true)
	end
	return self:expansionJob(builder)
end

--the first advanced builder upgrades our extractors first (TacticTM:FirstT2Mex); then the intents it can do: mex2,
--fusion, aconverter
function BuildersTM:advancedJob(builder)
	if self.ai.tactictm:FirstT2Mex(builder) and self:tryMex2(builder) then
		builder.need = "t2first"
		return true
	end
	return self:intentJob(builder, false)
end

--the builder helps the building of the urgent order (TacticTM:Urgent) once it is started, if it reaches it
function BuildersTM:tryUrgent(builder)
	local _, unitID = self.ai.tactictm:Urgent()
	local x, _, z = spGetUnitPosition(builder.id)
	local targetX, _, targetZ = spGetUnitPosition(unitID or 0)
	if not unitID or not x or not targetX or not self:mayHelp(builder, x, z, targetX, targetZ) then
		return false
	end
	builder:Assist(unitID, false)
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
	if not self:mayHelp(builder, x, z, labX, labZ) then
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

--the first tower of NEXT, else a spot where TacticTM expands, else a tower of PlacementTM in our area, else the intents but
--the extractors; those first while the energy is short
function BuildersTM:expansionJob(builder)
	if self.ai.economytm:EnergyShort() and self:intentJob(builder, true) then
		return true
	elseif self:tryFirstTower(builder) then
		return true
	elseif self:tryMex(builder, nil, nil, nil, true) then
		builder.need = "expansion"
		return true
	end
	return self:areaDefence(builder) or self:intentJob(builder, true)
end

--the first tower of NEXT (TacticTM:FirstTowerZone), if no other builder goes to make it: on the point of PlacementTM there
--(ZoneTarget), else by an extractor of ours there; in a cell of the role outpost, on the free place closest to it, if
--that place is of the zone (TacticTM:TowerOfZone)
function BuildersTM:tryFirstTower(builder)
	local tactictm, compositiontm = self.ai.tactictm, self.ai.compositiontm ---@type table, table?
	local zone = tactictm:FirstTowerZone()
	if not zone or not compositiontm then
		return false
	end
	for _, other in ipairs(self.LIST) do
		if other ~= builder and other.need == "firstTower" and other.job == "defence" and not other.buildingID then
			return false
		end
	end
	local x, z = self.ai.placementtm:ZoneTarget(zone)
	if not x then
		x, z = tactictm:ZoneMex(zone)
	end
	local defID = x and compositiontm:ChooseTower(builder.UNIT, "G")
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not defID or not builderX or not self:builds(builder, defID) then
		return false
	elseif not self.ai.mapgm:Reachable(builder.UNIT.mtype, builderX, builderZ, x, z) then
		return false
	elseif builder.isCommander and not self:CommanderMay(x, z) then
		return false
	end
	local buildingstm = self.ai.buildingstm
	local key, placeX, placeZ = self.ai.placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, x, z)
	if key and not tactictm:TowerOfZone(zone, placeX, placeZ, self.ai.armygm.DEFS[defID].RANGE.G) then
		buildingstm:Release(key, builder.id)
		key = nil
	end
	if not key then
		tactictm:FirstTowerFailed(zone)
		return false
	end
	builder:Build("defence", key, defID, placeX, placeZ)
	builder.need = "firstTower"
	return true
end

--the user (10 December 2026): "if the builder goes to make a mex, then it must make a tower". The builder that has
--just made an extractor (Ready) makes the tower of its group, if the group is worth one (PlacementTM:GroupTower): the
--tower that PlacementTM would choose (CompositionTM:ChooseTower), in a cell of the role outpost, on the free place closest
--to the middle of the group within the range of the tower. Once: the next job looks at the intents again. Not after
--the extractors of the start (the tower of the base comes after the lab, Openings)
function BuildersTM:groupTower(builder)
	local x, z = builder.mexX, builder.mexZ
	builder.mexX, builder.mexZ = nil, nil
	local compositiontm = self.ai.compositiontm ---@type table?
	local defID = x and compositiontm and compositiontm:ChooseTower(builder.UNIT, "G")
	if not defID or not self:builds(builder, defID) then
		return false
	end
	local range = self.ai.armygm.DEFS[defID].RANGE.G
	local middleX, middleZ = self.ai.placementtm:GroupTower(x, z, range)
	if not middleX or not self:mayDefend(builder, defID, middleX, middleZ) then
		return false
	end
	local buildingstm = self.ai.buildingstm
	local key, placeX, placeZ =
		self.ai.placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, middleX, middleZ)
	if key and (placeX - middleX) ^ 2 + (placeZ - middleZ) ^ 2 > range * range then
		buildingstm:Release(key, builder.id)
		key = nil
	end
	if not key then
		return false
	end
	builder:Build("defence", key, defID, placeX, placeZ)
	builder.need = "groupTower"
	self.ai.placementtm:Taken()
	return true
end

--the intent of the defence, if the point of PlacementTM is in our area (TacticTM:InOurArea): true if the builder takes it
function BuildersTM:areaDefence(builder)
	local TARGET = self.ai.placementtm:Target()
	if not TARGET or not self.ai.tactictm:InOurArea(TARGET.x, TARGET.z) then
		return false
	end
	local INTENTS, count = self.ai.tactictm:Intents()
	for n = 1, count do
		local INTENT = INTENTS[n]
		if INTENT.job == "defence" then
			local took = self:tryIntent(builder, INTENT)
			builder.need = took and INTENT.name or builder.need
			return took
		end
	end
	return false
end

--the build jobs of the opening, as intents of their own: what they build and how many may be under way
local OPENING_INTENTS = {
	energy = { job = "energy", pending = 2 },
	converter = { job = "converter", pending = 1 },
	mstorage = { job = "mstorage", pending = 1 },
	nano = { job = "buildpower", pending = 1 },
}
local ASSISTS = { assistLab = true, assistNano = true } ---@type table<string, boolean> the jobs that help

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

--the job of the opening (see Openings), if the builder can do it now: true if so
function BuildersTM:tryOpening(builder, job)
	local tactictm = self.ai.tactictm
	if job == "startMex" then
		local walk = self.ai.buildingstm:Count() < Openings.START_MEX_LEAST and Openings.MEX_WALK_LEAST
			or Openings.MEX_WALK
		local x, _, z = spGetUnitPosition(builder.id)
		return x ~= nil and self:tryMex(builder, x, z, walk * (builder.UNIT.speed or 0))
	elseif job == "startEnergy" or job == "energyUntilUp" or job == "energyShort" then
		return self:tryIntent(builder, OPENING_INTENTS.energy)
	elseif OPENING_INTENTS[job] then
		return self:tryIntent(builder, OPENING_INTENTS[job])
	elseif job == "lab" then
		return self:tryJob(builder, "lab")
	elseif job == "assistLab" then
		return self:tryLab(builder)
	elseif job == "assistNano" then
		return self:tryAssist(builder, self.DEFS.nano)
	elseif job == "expand" then
		return self:tryMex(builder, nil, nil, nil)
	elseif job == "llt" then
		return self:Doing("llt") == 0 and self:tryTower(builder)
	elseif job == "baseRadar" then
		local defID = self.DEFS.radar
		return defID ~= nil
			and self:Doing("baseRadar") == 0
			and self:builds(builder, defID)
			and self:tryNear(builder, "radar", "mix", defID)
	elseif job == "eco" then
		return self:intentJob(builder, true)
	end
	local x, z = tactictm:FrontPoint()
	if not x then
		return false
	elseif job == "frontMex" then
		return self:tryMex(builder, x, z, Openings.FRONT_REACH)
	end
	return self:tryOutpost(builder, job == "frontTower" and "llt" or "radar", x, z)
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

--the first intent to build of TacticTM that the builder can do, taken: true if so; but the extractors with noMex. Far
--from the base, the extractors and the radars only, if a builder is near the base
local FAR_JOBS = { mex = true, mex2 = true, radar = true, defence = true } ---@type table<string, boolean>
function BuildersTM:intentJob(builder, noMex)
	local INTENTS, count = self.ai.tactictm:Intents()
	local far = self:farFromBase(builder)
	for n = 1, count do
		local INTENT = INTENTS[n]
		local allowed = (not far or FAR_JOBS[INTENT.job]) and not (noMex and INTENT.job == "mex")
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

--an intent done by the builder, if it builds its building, fewer than its pending are under way, and there is a place
--for it: true if so. energy: a tidal generator in the water, else the solar or the wind generator of EconomyTM;
--storage, mstorage, converter: near the middle of the base; defence: a tower for the point of PlacementTM; radar: near the
--extractor or point out of radar closest to the builder
function BuildersTM:tryIntent(builder, INTENT)
	local job = INTENT.job
	if job == "mex" then
		return self:tryMex(builder, nil, nil, nil)
	elseif job == "buildpower" then
		return self:tryBuildpower(builder, INTENT)
	elseif job == "energy" then
		return self:tryEnergy(builder, INTENT)
	elseif job == "defence" then
		return self:tryDefence(builder, INTENT)
	elseif job == "lab" then
		return self:tryNewLab(builder, INTENT)
	elseif job == "rolelab" then
		return self:tryRoleLab(builder, INTENT)
	elseif job == "order" then
		return self:tryOrder(builder)
	elseif job == "t2lab" then
		return self:tryT2Lab(builder, INTENT)
	elseif job == "mex2" then
		return self:tryMex2(builder)
	elseif job == "fusion" then
		return self:tryFusion(builder, INTENT)
	elseif job == "anano" or job == "aconverter" then
		return self:tryNucleus(builder, INTENT)
	end
	local defID = self.DEFS[job]
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	elseif job == "radar" then
		return self:tryRadar(builder)
	end
	return self:tryNear(builder, job, "mix", defID)
end

--another lab, of the kind that TacticTM chooses (NewLab), while fewer than pending are under way
function BuildersTM:tryNewLab(builder, INTENT)
	local defID = self.ai.tactictm:NewLab()
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	local key, x, z = self.ai.placementtm:Place("lab", defID, builder.id, builder.UNIT)
	if not key then
		return false
	end
	builder:Build("lab", key, defID, x, z)
	return true
end

--the lab of a role of TacticTM (RoleLab: of planes, a shipyard, of the land), while fewer than pending are under way
function BuildersTM:tryRoleLab(builder, INTENT)
	local defID = self.ai.tactictm:RoleLab()
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	local key, x, z = self.ai.placementtm:Place("lab", defID, builder.id, builder.UNIT)
	if not key then
		return false
	end
	builder:Build("lab", key, defID, x, z)
	return true
end

--the first order of TacticTM that the builder may do (OrderJob), on the free place closest to where PlacementTM says, if
--the builder reaches it (the commander only where it may work); an order with no place is left for a while (OrderFailed)
function BuildersTM:tryOrder(builder)
	local tactictm = self.ai.tactictm
	local JOB, defID, x, z, role = tactictm:OrderJob(builder)
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not JOB or not builderX or not self:builds(builder, defID) then
		return false
	elseif not self.ai.mapgm:Reachable(builder.UNIT.mtype, builderX, builderZ, x, z) then
		return false
	elseif builder.isCommander and not self:CommanderMay(x, z) then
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

--the advanced lab of TacticTM (T2Lab), while fewer than pending are under way; in a cell of the role lab
function BuildersTM:tryT2Lab(builder, INTENT)
	local defID = self.ai.tactictm:T2Lab()
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	local key, x, z = self.ai.placementtm:Place("lab", defID, builder.id, builder.UNIT)
	if not key then
		return false
	end
	builder:Build("lab", key, defID, x, z)
	self.ai.tactictm:T2LabTaken(builder, defID, INTENT)
	return true
end

--an advanced extractor on the extractor of ours (BuildingsTM:Upgrades) closest by road of the closest ones in a straight
--line: the engine reclaims the one below when it is finished
function BuildersTM:tryMex2(builder)
	local defID = self.DEFS.mex2
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x or not self:builds(builder, defID) then
		return false
	end
	local buildingstm, SPOTS = self.ai.buildingstm, self.SPOT_LIST
	local count = buildingstm:Upgrades(defID, builder.UNIT, x, z, SPOTS)
	if count == 0 then
		return false
	end
	local first = self:closestByRoad(builder, x, z, math.min(count, ROAD_CHOICES))
	for attempt = 0, count - 1 do
		local n = attempt == 0 and first or attempt < first and attempt or attempt + 1
		if n <= count then
			local key, spotX, spotZ = buildingstm:TakeUpgrade(SPOTS[n], defID, builder.id)
			if key then
				builder:Build("mex2", key, defID, spotX, spotZ)
				return true
			end
		end
	end
	return false
end

--the fusion of the level 2, or the advanced one if the builder builds it, the energy is needed (TacticTM:EnergyNeeded),
--FUSIONS_BEFORE_AFUS fusions are finished and fewer than pending are under way: it takes long, and the fusions go on meanwhile (Comet, T57c); in the A cells of
--our advanced nuclei opened, in order (TacticTM:OpenNuclei), else in a cell of its own (tryPlace)
function BuildersTM:tryFusion(builder, INTENT)
	local tactictm = self.ai.tactictm
	local defID, advanced = self.DEFS.fusion, self.DEFS.afusion
	local wanted = advanced and self:builds(builder, advanced) and tactictm:EnergyNeeded()
	if wanted and defID then
		local fusions, pending = self.ai.buildingstm:CountOf(defID)
		wanted = fusions - pending >= FUSIONS_BEFORE_AFUS
	end
	if wanted and not self:underWay(advanced, INTENT) then
		defID = advanced
	end
	if not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	for _, NUCLEUS in ipairs(tactictm:OpenNuclei()) do
		if self:placeInNucleus(builder, NUCLEUS, "A", "fusion", defID) then
			return true
		end
	end
	return self:tryPlace(builder, "fusion", defID)
end

--the jobs in the advanced nucleus that TacticTM fills (CurrentNucleus): the letter of its cells, the role and the kind
--of FactionLists
local NUCLEUS_JOBS = {
	anano = { letter = "N", role = "nano", kind = "nano" },
	aconverter = { letter = "C", role = "aconverter", kind = "aconverter" },
}

function BuildersTM:tryNucleus(builder, INTENT)
	local JOB = NUCLEUS_JOBS[INTENT.job]
	local defID = self.DEFS[JOB.kind]
	local NUCLEUS = self.ai.tactictm:CurrentNucleus()
	if not NUCLEUS or not defID or not self:builds(builder, defID) or self:underWay(defID, INTENT) then
		return false
	end
	return self:placeInNucleus(builder, NUCLEUS, JOB.letter, JOB.role, defID)
end

function BuildersTM:placeInNucleus(builder, NUCLEUS, letter, role, defID)
	local key, x, z = self.ai.placementtm:PlaceInNucleus(NUCLEUS, letter, role, defID, builder.id, builder.UNIT)
	if not key then
		return false
	end
	builder:Build(role, key, defID, x, z)
	return true
end

--the building of the job in a cell of a role of its own (PlacementTM:Place: the nuclei of EcoAM first)
function BuildersTM:tryPlace(builder, job, defID)
	local key, x, z = self.ai.placementtm:Place(job, defID, builder.id, builder.UNIT)
	if not key then
		return false
	end
	builder:Build(job, key, defID, x, z)
	return true
end

--a tidal generator in a cell of the role mix if the tides are enough and the builder makes it, else the solar or the
--wind generator of EconomyTM; while fewer energy buildings than pending are under way
function BuildersTM:tryEnergy(builder, INTENT)
	local economytm = self.ai.economytm
	local pending = 0
	for _, kind in ipairs({ "solar", "wind", "tide" }) do
		local _, under = self.ai.buildingstm:CountOf(self.DEFS[kind] or 0)
		pending = pending + under
	end
	if INTENT.pending ~= nil and pending >= INTENT.pending then
		return false
	end
	local tide = self.DEFS.tide
	if economytm:Tidal() and tide and self:builds(builder, tide) and self:tryNear(builder, "tide", "mix", tide) then
		return true
	end
	local kind = economytm:EnergyKind()
	local defID = self.DEFS[kind]
	return defID ~= nil and self:builds(builder, defID) and self:tryJob(builder, kind)
end

--a radar near the extractor or point of ours out of radar closest to the builder (TacticTM:RadarGap)
function BuildersTM:tryRadar(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local gapX, gapZ = self.ai.tactictm:RadarGap(x or 0, z or 0)
	if x == nil or gapX == nil or builder.isCommander and not self:CommanderMay(gapX, gapZ) then
		return false
	end
	return self:tryOutpost(builder, "radar", gapX, gapZ)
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

--more buildpower: a nano turret in the cell of the lab; else on the place kept for one in a cell of the energy (one for
--every cell that no other reaches), making room for it in a cell without (BuildingsTM:NanoRoom, a panel reclaimed if
--the cell is full); else in a cell of the role nano, close to the lab. The builders of the lab are an intent of their
--own (TacticTM)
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
	local key, placeX, placeZ = self.ai.placementtm:PlaceInLab(defID, builder.id, x, z, LAB_NANOS)
	if not key then
		key, placeX, placeZ = self:ecoNano(builder, defID, x, z)
		if key == true then
			return true
		end
	end
	if not key then
		key, placeX, placeZ = self.ai.placementtm:PlaceNear("nano", defID, builder.id, builder.UNIT, x, z)
	end
	if key then
		builder:Build("nano", key, defID, placeX, placeZ)
		return true
	end
	return false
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
	local i = buildingstm:NanoGap()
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

--a tower for the point of PlacementTM (Target), the one of CompositionTM against its layer: by the free builder
--closest to it, while fewer towers than pending are under way. In a cell of the role outpost, for the base of the role
--mix, on the free place closest to the point; if that is out of the range of the tower, the point is left out (PlacementTM:Failed)
function BuildersTM:tryDefence(builder, INTENT)
	local placementtm, compositiontm = self.ai.placementtm, self.ai.compositiontm
	local TARGET = placementtm:Target()
	if not TARGET or not compositiontm or self:towersUnderWay() >= (INTENT.pending or math.huge) then
		return false
	end
	local defID, RECORD = compositiontm:ChooseTower(builder.UNIT, TARGET.layer)
	local distance = defID and self:closestFree(builder, defID, TARGET.x, TARGET.z)
	if not distance then
		return false
	end
	local buildingstm = self.ai.buildingstm
	local role = TARGET.kind == "base" and "mix" or "outpost"
	local key, x, z = placementtm:PlaceNear(role, defID, builder.id, builder.UNIT, TARGET.x, TARGET.z)
	local range = self.ai.armygm.DEFS[defID].RANGE[TARGET.layer]
	if key and (x - TARGET.x) ^ 2 + (z - TARGET.z) ^ 2 > range * range then
		buildingstm:Release(key, builder.id)
		key = nil
	end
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
--not: a free builder waits, helps, or is the one that looks for a job; the commander only in our area
function BuildersTM:closestFree(builder, defID, x, z)
	local least, best = math.huge, nil ---@type number, table?
	for _, other in ipairs(self.LIST) do
		local free = other == builder or other.ready and (other.waiting or other.helping)
		if free and self:mayDefend(other, defID, x, z) then
			local otherX, _, otherZ = spGetUnitPosition(other.id)
			local distance = otherX and (otherX - x) ^ 2 + (otherZ - z) ^ 2 or math.huge
			if distance < least or distance == least and best and other.id < best.id then
				least, best = distance, other
			end
		end
	end
	return best == builder and math.sqrt(least) or nil
end

function BuildersTM:mayDefend(builder, defID, x, z)
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not builderX or not self:builds(builder, defID) then
		return false
	elseif builder.isCommander and not self:CommanderMay(x, z) then
		return false
	end
	return self.ai.mapgm:Reachable(builder.UNIT.mtype, builderX, builderZ, x, z)
end

--x, z of a lab of ours: the first finished in the list of AlliesAM, else the first under way; nil if none
function BuildersTM:labPosition()
	local x, z = nil, nil ---@type number?, number?
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, LAB_KEY)) do
		if CARD.x and CARD.finished then
			return CARD.x, CARD.z
		elseif CARD.x and not x then
			x, z = CARD.x, CARD.z
		end
	end
	return x, z
end

--the building of kind in a cell of the role, on the free place closest to the middle of the base
function BuildersTM:tryNear(builder, kind, role, defID)
	local buildingstm = self.ai.buildingstm
	local x, z = buildingstm:BaseCentre()
	if not x then
		return false
	end
	local key, placeX, placeZ = self.ai.placementtm:PlaceNear(role, defID, builder.id, builder.UNIT, x, z)
	if not key then
		return false
	end
	builder:Build(kind, key, defID, placeX, placeZ)
	return true
end

--true if the builder has the job now: helpLab (it helps the lab), llt, or a building of the role named as its kind in
--FactionLists (lab, solar, wind)
function BuildersTM:tryJob(builder, job)
	if job == "helpLab" then
		return self:tryLab(builder)
	elseif job == "llt" then
		return self:tryTower(builder)
	end
	local defID = self.DEFS[job]
	local key, x, z = self.ai.placementtm:Place(job, defID, builder.id, builder.UNIT)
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
	local key, placeX, placeZ = self.ai.placementtm:PlaceInLab(defID, builder.id, x, z, LAB_TOWERS)
	if not key then
		return self:tryNear(builder, "llt", "mix", defID)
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

--the spots the builder may take, in SPOT_LIST, the closest first: within reach of centreX, centreZ if given; how many
function BuildersTM:spotsFor(builder, centreX, centreZ, reach)
	local x, _, z = spGetUnitPosition(builder.id)
	return self.ai.buildingstm:Spots(builder.UNIT, x, z, self.SPOT_LIST, centreX, centreZ, reach), x, z
end

--the spot closest by road of the closest ones in a straight line; within reach of centreX, centreZ if given; where
--TacticTM expands with expansion; where the commander may work (CommanderMay) for the commander
function BuildersTM:tryMex(builder, centreX, centreZ, reach, expansion)
	local buildingstm = self.ai.buildingstm
	local SPOTS = self.SPOT_LIST
	if not self:builds(builder, self.DEFS.mex or 0) then
		return false
	end
	local count, x, z = self:spotsFor(builder, centreX, centreZ, reach)
	if expansion or builder.isCommander then
		count = self:keepArea(SPOTS, count, expansion, builder.isCommander)
	end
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

--of the first count spots of the list, in order, the ones where TacticTM expands with expansion, else in our area; for
--the commander, also where it may work (CommanderMay)
function BuildersTM:keepArea(SPOTS, count, expansion, commander)
	local tactictm, kept = self.ai.tactictm, 0 ---@type table, integer
	for n = 1, count do
		local spotX, spotZ = self.ai.buildingstm:SpotAt(SPOTS[n])
		local area = expansion and tactictm:InExpansion(spotX, spotZ)
			or not expansion and tactictm:InOurArea(spotX, spotZ)
		if area and (not commander or self:CommanderMay(spotX, spotZ)) then
			kept = kept + 1
			SPOTS[kept] = SPOTS[n]
		end
	end
	for n = #SPOTS, kept + 1, -1 do
		SPOTS[n] = nil
	end
	return kept
end

function BuildersTM:closestByRoad(builder, x, z, count) --the place in SPOT_LIST of the closest by road of the first count
	if count == 1 then
		return 1
	end
	local start = DebugGM.LINES.buildersMeasure and Spring.GetTimerMicros() or nil
	local XS, ZS = self.ROAD_XS, self.ROAD_ZS
	for n = 1, count do
		XS[n], ZS[n] = self.ai.buildingstm:SpotAt(self.SPOT_LIST[n])
	end
	local best = self.ai.pathgm:ClosestByRoad(builder.UNIT.mtype, self.ai.allyId, x, z, XS, ZS, count)
	best = best > 0 and best or 1
	local counts = self.counts
	counts.paths = counts.paths + count
	counts.roadDiffers = counts.roadDiffers + (best == 1 and 0 or 1)
	if start then
		counts.pathMs = counts.pathMs + Spring.DiffTimers(Spring.GetTimerMicros(), start, true, true)
	end
	return best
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
		if CARD.UNIT.isImmobile and CARD.x and self:mayHelp(builder, x, z, CARD.x, CARD.z) then
			count = self:roadChoice(count, CARD.id, (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2, CARD.x, CARD.z)
		end
	end
	return self:closestByRoadOf(builder, x, z, count)
end

--the other builder of ours with a building to make that the builder may help, the same way; nil
function BuildersTM:builderToHelp(builder, x, z)
	local count = 0
	for unitID, other in pairs(self.BUILDERS) do
		if other ~= builder and other.defID ~= nil then
			local targetX, _, targetZ = spGetUnitPosition(unitID)
			if targetX and self:mayHelp(builder, x, z, targetX, targetZ) then
				count = self:roadChoice(count, unitID, (targetX - x) ^ 2 + (targetZ - z) ^ 2, targetX, targetZ)
			end
		end
	end
	return self:closestByRoadOf(builder, x, z, count)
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

--the builder at x, z reaches the target at targetX, targetZ; the commander only in our area
function BuildersTM:mayHelp(builder, x, z, targetX, targetZ)
	if builder.isCommander and not self:CommanderMay(targetX, targetZ) then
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
			if distance < least and working and self:mayHelp(builder, x, z, CARD.x, CARD.z) then
				best, least = CARD.id, distance
			end
		end
	end
	return best
end

-- the turn: the orders that failed, the builders without a job or that help, the stats

function BuildersTM:Update()
	local frame = spGetGameFrame()
	local retries = 0
	for _, builder in ipairs(self.LIST) do
		--one not ready waits for its OwnerBuilt, that the framework gives to a unit given or there before the AI too
		if builder.ready and builder.waiting then
			if retries < RETRIES then
				retries = retries + 1
				self:assign(builder)
			end
		elseif builder.ready then
			local recheck = builder.opening and OPENING_RECHECK or HELP_RECHECK
			if builder.helping and frame - builder.checkFrame > recheck and retries < RETRIES then
				retries = retries + 1
				self:recheck(builder, frame)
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
	end
end

--its command is not there: the order failed (the engine drops a build order on a blocked place without a word), or a
--construction it was bound to stopped; or a building of another team stands now where it goes to build (placeTaken)
function BuildersTM:check(builder)
	local cmdID = spGetUnitCurrentCommand(builder.id)
	local counts = self.counts
	if builder.job == "assist" then
		local stays = builder.opening and builder.assistLab --the lab of the opening may wait, or be between batches
		if cmdID == nil or not stays and builder.assistLab and spGetUnitIsBuilding(builder.buildingID) == nil then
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
	elseif cmdID ~= -builder.defID and cmdID ~= CMD.MOVE then
		counts.failed = counts.failed + 1
		self:EchoDebug("failed", builder.id, builder.job, builder.x, builder.z, cmdID)
		self.ai.buildingstm:Failed(builder.key)
		self:Ready(builder)
	end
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
		self:openingEvent(unitID, CARD.defId)
	end
	self:freeBound(unitID)
end

--the events of the opening: the nano turret, and the light laser tower in the base (not near the front)
function BuildersTM:openingEvent(unitID, defID)
	if defID == self.DEFS.nano then
		self.ai.tactictm:OpeningEvent("nano")
	elseif defID == self.DEFS.llt then
		for _, builder in ipairs(self.LIST) do
			if builder.buildingID == unitID and builder.need == "frontTower" then
				return
			end
		end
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
			"[SGO builders] team=%d frame=%d side=%s lab=%s mex=%d+%d solar=%s wind=%s tide=%s storage=%s"
				.. " mstorage=%s converter=%s radar=%s nano=%s llt=%s"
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
			counts.paths,
			counts.pathMs,
			counts.roadDiffers,
			trapped == "" and "none" or trapped
		)
	)
end
