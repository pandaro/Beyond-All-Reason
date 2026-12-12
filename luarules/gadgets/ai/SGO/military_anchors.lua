--the anchors of the defense beyond the base and the points held by a tower (military_defense.lua): the holes of the
--defence (breach: a cell of the cheapest paths of StaticAM from the entries to a thing of ours in our zones, with a
--share of the traffic of ANCHOR_TRAFFIC or more and no tower of ours covering it, within BREACH_REACH of the thing; the
--busiest, BREACH_ANCHORS at most, apart), the zones of our expansion (zone: its choke to a zone not ours with the most
--traffic, else its widest point), and, while no hole has traffic, RADIAL_ANCHORS around the base toward the enemy
--(radial: the lane of StrategyAM, else the starts of the enemies). They are looked at again every EXTRA_FRAMES, or when
--the paths of StaticAM change. The squads form at the anchor that lacks the most garrison (lackingAnchor) instead of
--the rally point of the lab: the units that come go there, and the squad leaves once it has the need of a mission.
--With no such anchor they form under a turret of the team near the door of the lab (coveredRally, decision 19).
--The rule of the diagnosis of T77 (half of the engagements started under EXIT were garrisons of 1 or 2 units): a
--garrison needs at least the force with which a squad estimates EXIT against the mean blob of the enemy seen in our
--zones (MinForce, as good for its metal as the squad, with the courage: the metal of the blob times the root of EXIT
--times the courage), and the anchors of this file are at most as many as our army fills with that force, beyond the
--base and the points held

--TEMPORARY: the numbers of the anchors
local ANCHOR_TRAFFIC = 0.3 --@tune 0.1 0.6 share of the traffic (StaticAM) from which a cell of a path is a hole
local BREACH_ANCHORS = 3 --@tune 1 6 the most anchors of the holes, for a team
local BREACH_REACH = 8 --@tune 4 16 cells from the thing of ours within which the hole of its path is looked for
local ANCHOR_SPACING = 3 --@tune 1.5 6 cells between two anchors
local RADIAL_ANCHORS = 3 --@tune 2 5 anchors around the base while no hole has traffic
local RADIAL_DISTANCE = 4.5 --@tune 2.5 9 cells from the base centre
local RADIAL_SPREAD = 0.6 --@tune 0.3 1 radians between two radial anchors
local EXTRA_FRAMES = 150 --@tune 60 300 frames between two looks at the anchors of this file, and at the blobs in our zones
local MTYPE = "bot" --the ground of the paths of StaticAM
--the radial anchors in the order they enter: the middle one (toward the enemy) first, then the sides, the closer first
--(SGO 3, task 2: in the order of their angles the middle one was never apart from the first)
local RADIAL_ORDER = {} ---@type integer[]
for k = 1, RADIAL_ANCHORS do
	RADIAL_ORDER[k] = k
end
table.sort(RADIAL_ORDER, function(a, b)
	local middle = (RADIAL_ANCHORS + 1) / 2
	local offA, offB = math.abs(a - middle), math.abs(b - middle)
	if offA ~= offB then
		return offA < offB
	end
	return a < b
end)

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt

-- the anchors of this file, in EXTRA (x, z, threat, kind), made again at their events

function MilitaryTM:initAnchors()
	self.EXTRA, self.extraCount = {}, 0 ---@type table[], integer
	self.extraFrame, self.extraVersion = -1, -1 ---@type integer, integer the next look, and the version of StaticAM
	self.BREACH_CANDIDATES, self.CANDIDATE_TRAFFIC = {}, {} ---@type integer[], table<integer, number?>
	self.RADIAL_SHARES = { 1, 0.5 } ---@type number[] of RADIAL_DISTANCE, in order
	self.ANCHOR_KEYS, self.anchorLineFrame = {}, 0 ---@type table<string, boolean>, integer of the black box
	self.ANCHOR_X, self.ANCHOR_Z = {}, {} ---@type table<string, number>, table<string, number> the place of a key
	--the blobs of the ground of the enemy seen in our zones at the looks: their metal in all, and how many
	self.blobMetal, self.blobCount = 0, 0 ---@type number, integer
	local TRAFFIC = self.CANDIDATE_TRAFFIC
	self.busierCell = function(a, b) --of two cells of CANDIDATE_TRAFFIC, the busiest; of two as busy, the lowest
		if TRAFFIC[a] ~= TRAFFIC[b] then
			return TRAFFIC[a] > TRAFFIC[b]
		end
		return a < b
	end
end

function MilitaryTM:extraAnchors(baseX, baseZ)
	local frame, staticam = spGetGameFrame(), self.ai.staticam ---@type integer, table?
	local version = staticam and staticam.version or 0
	if frame < self.extraFrame and version == self.extraVersion then
		return self.EXTRA, self.extraCount
	end
	self.extraFrame, self.extraVersion, self.extraCount = frame + EXTRA_FRAMES, version, 0
	self:lookBlobs()
	if staticam then
		self:breachAnchors(staticam)
	end
	local breaches = self.extraCount
	self:zoneAnchors()
	if breaches == 0 then
		self:radialAnchors(baseX, baseZ)
	end
	return self.EXTRA, self.extraCount
end

--the blobs of the ground of the enemy in our zones (ControlAM:WhereFor) at this look, for their mean
function MilitaryTM:lookBlobs()
	local blobsam = self.ai.blobsam ---@type table?
	if not blobsam then
		return
	end
	for _, BLOB in ipairs(blobsam:Blobs("G")) do
		if BLOB.metal > 0 and self.ai.controlam:WhereFor(self.teamId, BLOB.POS.x, BLOB.POS.z, false) then
			self.blobMetal, self.blobCount = self.blobMetal + BLOB.metal, self.blobCount + 1
		end
	end
end

--the least force of a garrison: what estimates EXIT against the mean blob seen in our zones, if as good for its metal
--as the squad: the metal of the blob times the root of EXIT times the courage; 0 before a blob was seen there
function MilitaryTM:MinForce()
	if self.blobCount == 0 then
		return 0
	end
	return self.blobMetal / self.blobCount * math.sqrt(MilitaryTM.EXIT * self:Courage())
end

--how many anchors of this file our army fills with MinForce each, beyond the fixed ones (count): huge before MinForce
function MilitaryTM:extraRoom(fixed)
	local least = math.max(self:MinForce(), self.ai.placementtm:groundLeast())
	if least <= 0 then
		return math.huge
	end
	local army = 0 ---@type number
	for _, SQUAD in ipairs(self.SQUADS) do
		army = army + SQUAD.force
	end
	return math.max(math.floor(army / least) - fixed, 0)
end

function MilitaryTM:addExtra(x, z, threat, kind)
	local n = self.extraCount + 1
	local EXTRA = self.EXTRA[n] or {}
	self.EXTRA[n], self.extraCount = EXTRA, n
	EXTRA.x, EXTRA.z, EXTRA.threat, EXTRA.kind = x, z, threat, kind
end

--x, z is farther than ANCHOR_SPACING from the anchors of EXTRA so far
function MilitaryTM:apartFromExtra(x, z)
	local spacing = (ANCHOR_SPACING * self.ai.gridgm.gridSize) ^ 2
	for n = 1, self.extraCount do
		local EXTRA = self.EXTRA[n] --[[@as table]]
		if Toolbox.DistanceSquared(x, z, EXTRA.x, EXTRA.z) < spacing then
			return false
		end
	end
	return true
end

function MilitaryTM:cellThreat(i) --what a builder of ours risks in the cell i (as PlacementTM:Held)
	local BUILDER = self.ai.placementtm.BUILDER ---@type table?
	return BUILDER and self.ai.threatam:ThreatFor(BUILDER, i) or 0
end

--the holes: for every target of StaticAM in our zones, the busiest cell of its path within BREACH_REACH of it with a
--share of ANCHOR_TRAFFIC or more and no cover of our towers; the busiest of them, apart, BREACH_ANCHORS at most
function MilitaryTM:breachAnchors(staticam)
	local CANDIDATES, grid = self.BREACH_CANDIDATES, self.ai.gridgm
	local COVER = self.ai.coveram.COVER.G ---@type table
	Toolbox.ClearTail(CANDIDATES, 0)
	local reach = (BREACH_REACH * grid.gridSize) ^ 2
	for _, TARGET in ipairs(staticam:Targets()) do
		local TARGET_POS = grid.CELLS[TARGET.INDEX].POS
		local _, CELLS = staticam:Breach(TARGET.INDEX)
		if CELLS and self.ai.controlam:WhereFor(self.teamId, TARGET_POS.x, TARGET_POS.z, false) then
			local best, most = nil, 0 ---@type integer?, number
			for n = #CELLS, 1, -1 do
				local i = CELLS[n]
				local POS = grid.CELLS[i].POS
				if Toolbox.DistanceSquared(POS.x, POS.z, TARGET_POS.x, TARGET_POS.z) > reach then
					break
				end
				local traffic = staticam:Traffic(i)
				if traffic >= ANCHOR_TRAFFIC and traffic > most and COVER:Get(i) <= 0 then
					best, most = i, traffic
				end
			end
			if best then
				CANDIDATES[#CANDIDATES + 1] = best
				self.CANDIDATE_TRAFFIC[best] = most
			end
		end
	end
	local TRAFFIC = self.CANDIDATE_TRAFFIC
	table.sort(CANDIDATES, self.busierCell)
	for _, i in ipairs(CANDIDATES) do
		local POS = grid.CELLS[i].POS
		if self.extraCount < BREACH_ANCHORS and self:apartFromExtra(POS.x, POS.z) then
			self:addExtra(POS.x, POS.z, self:cellThreat(i), "breach")
		end
		TRAFFIC[i] = nil
	end
end

--every zone of ours but the one of the base: its choke to a zone not ours with the most traffic, else its widest point
function MilitaryTM:zoneAnchors()
	local tactictm, zonesgm, staticam = self.ai.tactictm, self.ai.zonesgm, self.ai.staticam ---@type table, table?, table?
	if not zonesgm then
		return
	end
	local OURS, LIST = tactictm:OurZones()
	local CHOKES, grid = zonesgm:Chokes(), self.ai.gridgm
	for _, zone in ipairs(LIST) do
		local ZONE = zone ~= self.baseZone and zonesgm:Zone(zone)
		if ZONE then
			local x, z, most = ZONE.x, ZONE.z, 0 ---@type number, number, number
			for _, NEIGHBOUR in ipairs(zonesgm:Neighbours(zone)) do
				local CHOKE = CHOKES[NEIGHBOUR.choke]
				local i = CHOKE and not OURS[NEIGHBOUR.zone] and grid:RawPosToIndex(CHOKE.x, CHOKE.z)
				local traffic = (i and staticam) and staticam:Traffic(i) or 0
				if traffic > most then
					x, z, most = CHOKE.x, CHOKE.z, traffic
				end
			end
			if self:apartFromExtra(x, z) then
				local i = grid:RawPosToIndex(x, z)
				self:addExtra(x, z, i and self:cellThreat(i) or 0, "zone")
			end
		end
	end
end

--the direction from the base to the enemy: the start of the team that its lane faces, else the middle of the starts
--of the enemies; nil if none
function MilitaryTM:enemyDirection(baseX, baseZ)
	local strategyam = self.ai.strategyam ---@type table?
	local _, x, z = nil, nil, nil
	if strategyam then
		_, x, z = strategyam:Facing(self.teamId)
	end
	if not x then
		local zonesgm, sumX, sumZ, count = self.ai.zonesgm, 0, 0, 0 ---@type table?, number, number, integer
		for _, START in ipairs(zonesgm and zonesgm.TEAM_STARTS or {}) do
			if self.ai.enemyam.ENEMY_TEAMS[START.team] then
				sumX, sumZ, count = sumX + START.x, sumZ + START.z, count + 1
			end
		end
		if count == 0 then
			return nil
		end
		x, z = sumX / count, sumZ / count
	end
	local dx, dz = x - baseX, (z or baseZ) - baseZ
	local length = mathSqrt(dx * dx + dz * dz)
	if length <= 0 then
		return nil
	end
	return dx / length, dz / length
end

--RADIAL_ANCHORS at RADIAL_DISTANCE from the base centre, RADIAL_SPREAD apart around the direction of the enemy, where
--the ground reaches them from the base (else half as far)
function MilitaryTM:radialAnchors(baseX, baseZ)
	if not baseX then
		return
	end
	local dirX, dirZ = self:enemyDirection(baseX, baseZ)
	if not dirX then
		return
	end
	local grid, mapgm = self.ai.gridgm, self.ai.mapgm ---@type table, table
	local angle, distance = math.atan2(dirZ, dirX), RADIAL_DISTANCE * grid.gridSize
	for _, k in ipairs(RADIAL_ORDER) do
		local offset = (k - (RADIAL_ANCHORS + 1) / 2) * RADIAL_SPREAD
		local cos, sin = math.cos(angle + offset), math.sin(angle + offset)
		for _, share in ipairs(self.RADIAL_SHARES) do
			local x = math.max(0, math.min(grid.elmoMapSizeX - 1, baseX + cos * distance * share))
			local z = math.max(0, math.min(grid.elmoMapSizeZ - 1, baseZ + sin * distance * share))
			if mapgm:Reachable(MTYPE, baseX, baseZ, x, z) then
				if self:apartFromExtra(x, z) then
					local i = grid:RawPosToIndex(x, z)
					self:addExtra(x, z, i and self:cellThreat(i) or 0, "radial")
				end
				break
			end
		end
	end
end

-- the squads form at an anchor

--of the anchors that the network reaches from x, z, the one whose garrison (but the squad EXCEPT, nil: none) lacks the
--most of its need (DEFENSE.Need); of two that lack as much, the closest. With covered (coveredAnchors of EXCEPT), only
--the sheltered ones lack. nil if none lacks any
function MilitaryTM:lackingAnchor(mtype, x, z, EXCEPT, covered)
	local least, mapgm = self.ai.placementtm:groundLeast(), self.ai.mapgm
	local best, most, closest = nil, 0, math.huge ---@type table?, number, number
	for k = 1, self:Anchors() do
		local ANCHOR = self.ANCHORS[k] --[[@as table]]
		local lack = self:anchorNeed(ANCHOR, least) - self:garrisonOf(mtype, ANCHOR.x, ANCHOR.z, EXCEPT)
		if covered and not self:sheltered(EXCEPT, ANCHOR, covered) then
			lack = 0
		end
		local distance = Toolbox.DistanceSquared(x, z, ANCHOR.x, ANCHOR.z)
		if lack > most or lack > 0 and lack == most and distance < closest then
			if mapgm:Reachable(mtype, x, z, ANCHOR.x, ANCHOR.z) then
				best, most, closest = ANCHOR, lack, distance
			end
		end
	end
	return best
end

--the rally point of a squad that forms now: the anchor that lacks the most garrison, else the rally point of its lab
function MilitaryTM:formingRally(SQUAD)
	local RALLY = self.RALLY[SQUAD.mtype]
	local fromX, fromZ = RALLY and RALLY.x or SQUAD.rallyX, RALLY and RALLY.z or SQUAD.rallyZ
	local ANCHOR = self:lackingAnchor(SQUAD.mtype, fromX, fromZ, nil, false)
	SQUAD.formAnchor = ANCHOR ~= nil
	if ANCHOR then
		SQUAD.rallyX, SQUAD.rallyZ = ANCHOR.x, ANCHOR.z
	elseif RALLY then
		SQUAD.rallyX, SQUAD.rallyZ = self:coveredRally(SQUAD, RALLY.x, RALLY.z)
	end
end

local function onLab(LABS, x, z) --x, z is on the footprint of one of the labs
	for _, LAB in ipairs(LABS) do
		if math.abs(x - LAB.x) < LAB.halfX and math.abs(z - LAB.z) < LAB.halfZ then
			return true
		end
	end
	return false
end

--where a squad forms with no anchor that lacks garrison (decision 19): of the turrets of the team that shoot at its
--layer, the closest place to the door of the lab at doorX, doorZ within WALL_COVER of the range of one, out of the
--footprint of every lab of the alliance (else that turret itself), that it reaches; the door if none
function MilitaryTM:coveredRally(SQUAD, doorX, doorZ)
	local alliesam, mapgm = self.ai.alliesam, self.ai.mapgm
	local layer, cover = self:layerAt(SQUAD, doorX, doorZ), MilitaryTM.WALL_COVER
	local bestX, bestZ, closest = doorX, doorZ, math.huge ---@type number, number, number
	for _, TURRET in ipairs(alliesam.TURRET_LIST) do
		local reach = TURRET.team == self.teamId and TURRET.UNIT.RANGE[layer] * cover or 0
		if reach > 0 then
			local turretX, turretZ = TURRET.x, TURRET.z
			local distance = mathSqrt(Toolbox.DistanceSquared(doorX, doorZ, turretX, turretZ))
			local share = distance > reach and reach / distance or 1
			local x, z = turretX + (doorX - turretX) * share, turretZ + (doorZ - turretZ) * share
			if onLab(alliesam.LAB_LIST, x, z) then
				x, z = turretX, turretZ
			end
			local away = Toolbox.DistanceSquared(doorX, doorZ, x, z)
			if away < closest and mapgm:Reachable(SQUAD.mtype, doorX, doorZ, x, z) then
				bestX, bestZ, closest = x, z, away
			end
		end
	end
	return bestX, bestZ
end

-- the black box: a line anchor when an anchor comes (new) or goes (gone), at most every EXTRA_FRAMES

--the force of the garrisons of every network at the anchor x, z
function MilitaryTM:garrisonAll(x, z)
	local near, force = MilitaryTM.REACHED * MilitaryTM.REACHED, 0
	for _, SQUAD in ipairs(self.SQUADS) do
		if MilitaryTM.Defends(SQUAD) and SQUAD.GOAL.hold then
			if Toolbox.DistanceSquared(SQUAD.GOAL.x, SQUAD.GOAL.z, x, z) <= near then
				force = force + SQUAD.force
			end
		end
	end
	return force
end

function MilitaryTM:AnchorLines(frame)
	if frame < self.anchorLineFrame then
		return
	end
	self.anchorLineFrame = frame + EXTRA_FRAMES
	local KEYS, least = self.ANCHOR_KEYS, self.ai.placementtm:groundLeast()
	for key in pairs(KEYS) do
		KEYS[key] = false
	end
	for k = 1, self:Anchors() do
		local ANCHOR = self.ANCHORS[k] --[[@as table]]
		local key = string.format("%s:%d:%d", ANCHOR.kind, ANCHOR.x / 64, ANCHOR.z / 64)
		if KEYS[key] == nil then
			self:anchorLine(frame, ANCHOR.kind, ANCHOR.x, ANCHOR.z, self:anchorNeed(ANCHOR, least), "new")
			self.ANCHOR_X[key], self.ANCHOR_Z[key] = ANCHOR.x, ANCHOR.z
		end
		KEYS[key] = true
	end
	for key, alive in pairs(KEYS) do
		if not alive then
			KEYS[key] = nil
			local kind = string.match(key, "^(%a+):")
			self:anchorLine(frame, kind, self.ANCHOR_X[key], self.ANCHOR_Z[key], 0, "gone")
			self.ANCHOR_X[key], self.ANCHOR_Z[key] = nil, nil
		end
	end
end

function MilitaryTM:anchorLine(frame, kind, x, z, need, event)
	local text =
		string.format("kind=%s x=%d z=%d need=%d garrison=%d event=%s", kind, x, z, need, self:garrisonAll(x, z), event)
	DebugGM.BB(frame, self.teamId, "anchor", text)
end
