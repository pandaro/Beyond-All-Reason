shard_include("toolbox")
shard_include("utility")
shard_include("debug_gm")

--the expansion by the zones of ZonesGM, of the land only (the user, 7-8 December 2026): first the free metal spots of the
--zones that are ours (phase 1), then NEXT, the zone next to ours by a choke with the best utility (phase 2). Ours: the
--zone of our start and the land zones with an extractor of ours finished; NEXT becomes ours with an extractor and a tower
--of ours finished in it or on one of its chokes, and then another one is chosen. Looked at again on events only: an
--extractor or a tower of ours started, finished or lost, the territory (ControlAM.pointsVersion). TacticTM decides,
--PlacementTM knows whether a zone is closed, BuildersTM does it
--the considerations of a zone next to ours (see scoreZone): spots, its free metal spots that our builder reaches; chokes,
--its chokes to zones not ours without cover of the land (PlacementTM:OpenChokes); distance, from the middle of the base to
--its widest point, over the diagonal of the map; traffic, of StaticAM in its cells over the most of the zones looked at;
--enemy, the part of its cells in the territory of the enemy; threat, the most for our builder in its cells over the
--force of our strongest network of movement (MilitaryTM:Force). TEMPORARY, all the numbers
local ZONE_CONSIDERATIONS = {
	{ input = "spots", curve = "linear", from = 0, to = 4 }, --no free spot, a veto
	{ input = "chokes", curve = "inverse", from = 0, to = 4, floor = 0.3 },
	{ input = "distance", curve = "inverse", from = 0, to = 1, floor = 0.2 },
	{ input = "traffic", curve = "inverse", from = 0, to = 1, floor = 0.4 },
	{ input = "enemy", curve = "inverse", from = 0.1, to = 0.3 }, --a veto from 0.3 on
	{ input = "threat", curve = "inverse", from = 1, to = 1.5 }, --a veto from 1.5 on, as the retreat of MilitaryTM
}
TacticTM.ZONE_CONSIDERATIONS = ZONE_CONSIDERATIONS

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetUnitPosition = Spring.GetUnitPosition

function TacticTM:initZones()
	self.zonesKnown = nil ---@type boolean? the zones of ZonesGM were read: false if there are none of the land
	self.OURS = {} ---@type table<integer, boolean?> zone -> it is ours
	self.OUR_LIST = {} ---@type integer[] the same, by id
	self.nextZone = nil ---@type integer? NEXT
	self.phase = 1 ---@type integer
	self.zonesDirty = true ---@type boolean an event since the last look
	self.zonesPointsVersion = -1 ---@type integer of ControlAM at the last look
	self.zoneLooks = 0 ---@type integer
	self.phase2Frame = nil ---@type integer? when the phase 2 first started
	self.MEXES = {} ---@type table<integer, integer?> unit ID of an extractor of ours, finished -> its zone
	self.ZONE_MEXES = {} ---@type table<integer, integer?> zone -> our extractors finished in it
	self.TOWER_ZONES = {} ---@type table<integer, integer[]?> unit ID of a tower of ours, finished -> its zones
	self.ZONE_TOWERS = {} ---@type table<integer, integer?> zone -> our towers finished in it or on its chokes
	self.FIRST_FAILED = {} ---@type table<integer, boolean?> zone where no first tower could be placed, until the next look
	self.SPOT_ZONE = {} ---@type table<integer, integer?> metal spot of MapGM -> its zone
	self.ZONE_CELLS = {} ---@type table<integer, integer[]> zone -> its cells of the grid
	self.startZone = 0 ---@type integer
	self.ZONE_VALUES = {} ---@type number[] the considerations of the zone scored, by their place
	self.NEXT_VALUES = {} ---@type number[] and of NEXT, when it was chosen
	self.ZONE_RECORD = { VALUES = self.ZONE_VALUES, RESULTS = {} } ---@type table the zone scored, for Utility.Score
	---@type table NEXT as a record of Utility, for its line: its values and results when it was chosen
	self.NEXT_RECORD = { VALUES = self.NEXT_VALUES, RESULTS = {}, score = 0 }
	self.nextScore = 0 ---@type number
end

--ZonesGM with zones of the land, read the first time; nil without
function TacticTM:zonesReady()
	local zonesgm = self.ai.zonesgm ---@type table?
	if self.zonesKnown == nil then
		self.zonesKnown = zonesgm ~= nil and #zonesgm:Zones("land") > 0
		if self.zonesKnown then
			self:readZones(zonesgm --[[@as table]])
		end
	end
	return self.zonesKnown and zonesgm or nil
end

function TacticTM:readZones(zonesgm) --the zones of the spots and of the cells, and the zone of our start
	for _, ZONE in ipairs(zonesgm:Zones()) do
		for _, k in ipairs(ZONE.METALS) do
			self.SPOT_ZONE[k] = ZONE.id
		end
		self.ZONE_CELLS[ZONE.id] = {}
	end
	for i = 1, self.ai.gridgm.gridArea do
		local CELLS = self.ZONE_CELLS[zonesgm:CellZone(i)]
		if CELLS then
			CELLS[#CELLS + 1] = i
		end
	end
	local x, _, z = spGetTeamStartPosition(self.teamId)
	self.startZone = x and self:ZoneOf(x, z) or 0
	self.ai.controlam:TeamStart(self.teamId, self.startZone)
end

-- what the others ask

function TacticTM:ZoneOf(x, z) --the zone at x, z, of its cell on an obstacle; 0 if none (ZonesGM:ZoneOf)
	local zonesgm = self.ai.zonesgm
	return zonesgm and zonesgm:ZoneOf(x, z) or 0
end

--the zones that are ours (zone -> true) and their ids in order, at the last look. Do not change them
function TacticTM:OurZones()
	return self.OURS, self.OUR_LIST
end

function TacticTM:NextZone() --NEXT, nil if none
	self:lookZones()
	return self.nextZone
end

function TacticTM:Phase() --1 while our zones have free spots, else 2
	self:lookZones()
	return self.phase
end

--x, z is in a zone of ours or in NEXT: the commander works only there. Everywhere without zones
function TacticTM:InOurArea(x, z)
	if not self:zonesReady() then
		return true
	end
	self:lookZones()
	local zone = self:ZoneOf(x, z)
	return self.OURS[zone] == true or zone == self.nextZone
end

--x, z is where the builders of the expansion take the spots: our zones in phase 1, NEXT in phase 2. Everywhere without
--zones
function TacticTM:InExpansion(x, z)
	if not self:zonesReady() then
		return true
	end
	self:lookZones()
	local zone = self:ZoneOf(x, z)
	if self.phase == 1 then
		return self.OURS[zone] == true
	end
	return zone ~= 0 and zone == self.nextZone
end

--a tower at x, z with that range on the ground is of the zone: in it, or reaching the neck of one of its chokes
function TacticTM:TowerOfZone(zone, x, z, range)
	local zonesgm = self.ai.zonesgm
	if not zonesgm then
		return false
	elseif self:ZoneOf(x, z) == zone then
		return true
	end
	local CHOKES = zonesgm:Chokes()
	for _, NEIGHBOUR in ipairs(zonesgm:Neighbours(zone)) do
		local CHOKE = CHOKES[NEIGHBOUR.choke] ---@type table
		if range > 0 and (CHOKE.x - x) ^ 2 + (CHOKE.z - z) ^ 2 <= range * range then
			return true
		end
	end
	return false
end

--NEXT, if it has an extractor of ours and no tower of ours, finished or under way: the first tower is wanted there. nil
--else
function TacticTM:FirstTowerZone()
	local zone = self:NextZone()
	if not zone or (self.ZONE_MEXES[zone] or 0) == 0 or self.FIRST_FAILED[zone] then
		return nil
	end
	for _, TOWER in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		if TOWER.x and self:TowerOfZone(zone, TOWER.x, TOWER.z, TOWER.UNIT.RANGE.G) then
			return nil
		end
	end
	return zone
end

function TacticTM:FirstTowerFailed(zone) --no place for the first tower there: not asked again until the next look
	self.FIRST_FAILED[zone] = true
end

function TacticTM:ZoneMex(zone) --x, z of an extractor of ours finished in the zone, nil if none
	for unitID, mexZone in pairs(self.MEXES) do
		if mexZone == zone then
			local x, _, z = spGetUnitPosition(unitID)
			if x then
				return x, z
			end
		end
	end
end

-- the look: on events only

function TacticTM:lookZones()
	local control = self.ai.controlam
	if not self.zonesDirty and control.pointsVersion == self.zonesPointsVersion then
		return
	end
	local zonesgm = self:zonesReady()
	if not zonesgm then
		return
	end
	self.zonesDirty, self.zonesPointsVersion, self.zoneLooks = false, control.pointsVersion, self.zoneLooks + 1
	for zone in pairs(self.FIRST_FAILED) do
		self.FIRST_FAILED[zone] = nil
	end
	local OURS, before = self.OURS, self.nextZone
	for zone in pairs(OURS) do
		OURS[zone] = nil
	end
	if self.startZone > 0 then
		OURS[self.startZone] = true
	end
	for zone, count in pairs(self.ZONE_MEXES) do
		local ZONE = zonesgm:Zone(zone)
		if count > 0 and ZONE and ZONE.kind == "land" then
			OURS[zone] = true
		end
	end
	local passed = false
	if before and OURS[before] then
		passed = (self.ZONE_TOWERS[before] or 0) > 0
		if passed then
			self.nextZone = nil
		else
			OURS[before] = nil --with an extractor, not ours before the first tower
		end
	end
	local LIST = self.OUR_LIST
	for n = #LIST, 1, -1 do
		LIST[n] = nil
	end
	for _, ZONE in ipairs(zonesgm:Zones("land")) do
		if OURS[ZONE.id] then
			LIST[#LIST + 1] = ZONE.id
		end
	end
	self.ai.controlam:TeamZones(self.teamId, OURS)
	local phase = self:freeInOurs(zonesgm) > 0 and 1 or 2
	if phase == 2 and not self.phase2Frame then
		self.phase2Frame = spGetGameFrame()
	end
	local committed = self.nextZone and (self.ZONE_MEXES[self.nextZone] or 0) > 0
	if not committed then
		self.nextZone = phase == 2 and self:chooseNext(zonesgm, self.nextZone) or nil
	end
	if self.nextZone ~= before or phase ~= self.phase then
		self.ai.placementtm:Dropped() --its points of NEXT
		self:zonesLine(passed and before or nil, phase)
	end
	self.phase = phase
end

function TacticTM:freeInOurs(zonesgm) --the spots of our zones free, without threat, that our builder reaches
	local FACTION = self.ai.builderstm.FACTION
	local BUILDER = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if not BUILDER or not baseX then
		return 0
	end
	local count = 0
	for _, zone in ipairs(self.OUR_LIST) do
		count = count + self:zoneSpots(zonesgm:Zone(zone), BUILDER, baseX, baseZ, true)
	end
	return count
end

--of the land zones next to ours by a choke, the one with the best score over 0; current while its score is over 0, so
--that NEXT does not change before it is taken. nil if none
function TacticTM:chooseNext(zonesgm, current)
	local FACTION = self.ai.builderstm.FACTION
	local BUILDER = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if not BUILDER or not baseX then
		return nil
	end
	local best, bestScore, mostTraffic = nil, 0, 0 ---@type integer?, number, number
	for _, zone in ipairs(self.OUR_LIST) do --the most traffic first: the traffic is over it
		for _, NEIGHBOUR in ipairs(zonesgm:Neighbours(zone)) do
			if not self.OURS[NEIGHBOUR.zone] then
				mostTraffic = math.max(mostTraffic, self:zoneTraffic(NEIGHBOUR.zone))
			end
		end
	end
	for _, zone in ipairs(self.OUR_LIST) do
		for _, NEIGHBOUR in ipairs(zonesgm:Neighbours(zone)) do
			local id = NEIGHBOUR.zone
			if not self.OURS[id] then
				local score = self:scoreZone(zonesgm:Zone(id), BUILDER, baseX, baseZ, mostTraffic)
				local kept = best == current and bestScore > 0
				if
					not kept
					and (
						id == current and score > 0
						or score > bestScore
						or score == bestScore and score > 0 and best and id < best
					)
				then
					best, bestScore = id, score
					for n = 1, #ZONE_CONSIDERATIONS do
						self.NEXT_VALUES[n] = self.ZONE_VALUES[n]
						self.NEXT_RECORD.RESULTS[n] = self.ZONE_RECORD.RESULTS[n]
					end
				end
			end
		end
	end
	self.nextScore = bestScore
	return best
end

function TacticTM:zoneTraffic(zone) --of StaticAM in the cells of the zone
	local staticam, traffic = self.ai.staticam, 0
	for _, i in ipairs(self.ZONE_CELLS[zone] or {}) do
		traffic = traffic + staticam:Traffic(i)
	end
	return traffic
end

--the product of the considerations of the zone (ZONE_CONSIDERATIONS), their values in ZONE_VALUES
function TacticTM:scoreZone(ZONE, BUILDER, baseX, baseZ, mostTraffic)
	local VALUES, grid = self.ZONE_VALUES, self.ai.gridgm ---@type number[], table
	local CELLS = self.ZONE_CELLS[ZONE.id] or {}
	local controlam, threatam = self.ai.controlam, self.ai.threatam ---@type table, table
	local enemy, threat = 0, 0
	for _, i in ipairs(CELLS) do
		enemy = enemy + (controlam:TerritoryAt("G", i) == "enemy" and 1 or 0)
		threat = math.max(threat, threatam:ThreatFor(BUILDER, i))
	end
	local diagonal = math.sqrt(grid.elmoMapSizeX ^ 2 + grid.elmoMapSizeZ ^ 2)
	VALUES[1] = self:zoneSpots(ZONE, BUILDER, baseX, baseZ)
	VALUES[2] = self.ai.placementtm:OpenChokes(ZONE.id)
	VALUES[3] = math.sqrt((ZONE.x - baseX) ^ 2 + (ZONE.z - baseZ) ^ 2) / diagonal
	VALUES[4] = mostTraffic > 0 and self:zoneTraffic(ZONE.id) / mostTraffic or 0
	VALUES[5] = #CELLS > 0 and enemy / #CELLS or 0
	VALUES[6] = threat > 0 and threat / math.max(self.ai.militarytm:Force(nil), 1) or 0
	return Utility.Score(self.ZONE_RECORD, ZONE_CONSIDERATIONS, 1)
end

--the metal spots of the zone free for us and for EcoAM that our builder reaches from the base; without threat for it
--with safe
function TacticTM:zoneSpots(ZONE, BUILDER, baseX, baseZ, safe)
	local buildingstm, ecoam, mapgm = self.ai.buildingstm, self.ai.ecoam, self.ai.mapgm ---@type table, table, table
	local threatam, grid = self.ai.threatam, self.ai.gridgm ---@type table, table
	local count = 0
	for _, k in ipairs(ZONE.METALS) do
		local spot = mapgm.METALS[k] ---@type table
		local free = k <= buildingstm:SpotCount() and buildingstm.SPOT_STATE[k] == 0
		if free and safe then
			local i = grid:RawPosToIndex(spot.x, spot.z)
			free = i ~= nil and threatam:ThreatFor(BUILDER, i) <= 0
		end
		if
			free
			and ecoam:SpotState(spot) == "free"
			and mapgm:Reachable(BUILDER.mtype, baseX, baseZ, spot.x, spot.z)
		then
			count = count + 1
		end
	end
	return count
end

-- the events: our extractors and towers

local function addTo(COUNTS, zone, step)
	COUNTS[zone] = (COUNTS[zone] or 0) + step
end

function TacticTM:zoneCreated(UNIT) --an extractor or a tower of ours started
	if UNIT.category == "mex" or PlacementTM.IsTower(UNIT) then
		self.zonesDirty = true
	end
end

function TacticTM:zoneBuilt(unitID, UNIT) --an extractor or a tower of ours finished
	local x, _, z = spGetUnitPosition(unitID)
	if not x or not self:zonesReady() then
		return
	end
	if UNIT.category == "mex" then
		local zone = self:ZoneOf(x, z)
		self.MEXES[unitID] = zone
		addTo(self.ZONE_MEXES, zone, 1)
		self.zonesDirty = true
	elseif PlacementTM.IsTower(UNIT) then
		local ZONES = {}
		for _, ZONE in ipairs(self.ai.zonesgm:Zones("land")) do
			if self:TowerOfZone(ZONE.id, x, z, UNIT.RANGE.G) then
				ZONES[#ZONES + 1] = ZONE.id
				addTo(self.ZONE_TOWERS, ZONE.id, 1)
			end
		end
		self.TOWER_ZONES[unitID] = ZONES
		self.zonesDirty = true
	end
end

function TacticTM:zoneDead(unitID) --an extractor or a tower of ours lost
	local zone = self.MEXES[unitID]
	if zone then
		self.MEXES[unitID] = nil
		addTo(self.ZONE_MEXES, zone, -1)
		self.zonesDirty = true
	end
	local ZONES = self.TOWER_ZONES[unitID]
	if ZONES then
		self.TOWER_ZONES[unitID] = nil
		for _, id in ipairs(ZONES) do
			addTo(self.ZONE_TOWERS, id, -1)
		end
		self.zonesDirty = true
	end
end

-- debug drawing and stats

local COLOURS = Toolbox.COLOURS
local CHANNEL = DebugGM.CHANNELS.tactictm ---@type integer of the drawings
local ZONE_RADIUS = 300 --elmos of the circle of a zone

--our zones (green closed, yellow open) and NEXT (purple), each at its widest point; their chokes to zones not ours, red
--without cover, green with it
function TacticTM:drawZones(POS)
	local zonesgm = self:zonesReady()
	if not zonesgm then
		return
	end
	local placementtm = self.ai.placementtm ---@type table
	for _, id in ipairs(self.OUR_LIST) do
		self:drawZone(zonesgm, id, placementtm:Closed(id) and COLOURS.green or COLOURS.yellow, "ours", POS)
	end
	if self.nextZone then
		self:drawZone(zonesgm, self.nextZone, COLOURS.purple, "next", POS)
	end
end

function TacticTM:drawZone(zonesgm, id, colour, what, POS)
	local ZONE = zonesgm:Zone(id)
	local closed = self.ai.placementtm:Closed(id)
	POS.x, POS.z = ZONE.x, ZONE.z
	local label = string.format("%s %d %s phase %d", what, id, closed and "closed" or "open", self.phase)
	self.map:DrawCircle(POS, ZONE_RADIUS, colour, label, false, CHANNEL)
	local COVER, CHOKES = self.ai.coveram.COVER.G, zonesgm:Chokes() ---@type table, table
	for _, NEIGHBOUR in ipairs(zonesgm:Neighbours(id)) do
		if not self.OURS[NEIGHBOUR.zone] and NEIGHBOUR.zone ~= self.nextZone then
			local CHOKE = CHOKES[NEIGHBOUR.choke] ---@type table
			local i = self.ai.gridgm:RawPosToIndex(CHOKE.x, CHOKE.z)
			POS.x, POS.z = CHOKE.x, CHOKE.z
			local covered = i ~= nil and COVER:Get(i) > 0
			self.map:DrawPoint(POS, covered and COLOURS.green or COLOURS.red, "choke " .. CHOKE.id, CHANNEL)
		end
	end
end

--"[SGO zones] team=1 frame=9000 who=team chose=7 score=0.42 top= why=spots:3.00>0.75,chokes:1.00>0.82,... phase=2
--ours=1,4 passed=3 mex=5": the line of the choice (Utility.ChoiceLine), when the phase or NEXT changed
function TacticTM:zonesLine(passed, phase)
	if not DebugGM.LINES.zoneStats then
		return
	end
	local NEXT = self.NEXT_RECORD
	NEXT.score = self.nextZone and self.nextScore or 0
	local more = string.format(
		"phase=%d ours=%s passed=%s mex=%d",
		phase,
		table.concat(self.OUR_LIST, ","),
		tostring(passed),
		self.ai.buildingstm:Count()
	)
	local frame, chose = spGetGameFrame(), tostring(self.nextZone)
	Spring.Echo(
		Utility.ChoiceLine("zones", self.teamId, frame, "team", chose, NEXT, ZONE_CONSIDERATIONS, {}, 0, nil, nil, more)
	)
end
