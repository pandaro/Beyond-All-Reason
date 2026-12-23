--what is still open to the enemy in the lane of a team of the alliance (ControlAM:LaneCode): the open breach (OpenBreach),
--the open chokes (OpenChokes); and its extractors with no tower close enough (Exposed).
--Methods of StaticAM (static_am.lua), asked by its AI (StaticTM, CommanderTM, TacticTM). Made again at every call, in
--the same table of the team: who keeps it sees the last one

local MTYPE = "bot" --the ground of the paths, as static_am.lua
local EXPOSED_KEYS = { "mex", "geo" } ---@type string[] the lists of AlliesAM of Exposed
--elmos from an extractor within which a light tower (range 430) still hits a raider that shoots at it from the other
--side (its range about 215 to 230): beyond, the extractor is in the range of the tower and dies all the same
local TOWER_NEAR = 200 --@tune 170 250
StaticAM.TOWER_NEAR = TOWER_NEAR --StaticTM puts the tower within it

function StaticAM:initOpen()
	self.OPEN_BREACH = {} ---@type table<integer, table?> team -> its open breach (OpenBreach)
	self.OPEN_CHOKES = {} ---@type table<integer, table?> team -> its open chokes (OpenChokes)
	self.EXPOSED = {} ---@type table<integer, table?> team -> its extractors exposed (Exposed)
end

--the open breach of the team (order 54): the cells of the free paths (FreePath) to every base of the alliance, in their
--part out of the bases (InBases) and in the lane of the team, each cell once; a path with a cell of that part covered now
--(AlliesAM:Covered: a tower promised since) is closed, and gives none. X, Z the centres of the cells, PATH the number of
--the open path of each, count of the cells, paths open, free if there is a free path to a base, open or not
function StaticAM:OpenBreach(teamId)
	local OPEN = self.OPEN_BREACH[teamId] or { X = {}, Z = {}, PATH = {}, SEEN = {} }
	self.OPEN_BREACH[teamId] = OPEN
	OPEN.count, OPEN.paths, OPEN.free = 0, 0, false
	local SEEN = OPEN.SEEN
	for i in pairs(SEEN) do
		SEEN[i] = nil
	end
	for _, TARGET in ipairs(self:Targets()) do
		local CELLS = TARGET.kind == "base" and self:FreePath(TARGET.INDEX)
		if CELLS then
			OPEN.free = true
			self:breachPart(teamId, OPEN, CELLS)
		end
	end
	return OPEN
end

--the part of a free path out of the bases and in the lane of the team in OPEN; none if a cell of it is covered now
function StaticAM:breachPart(teamId, OPEN, CELLS)
	local controlam, alliesam, GRID = self.ai.controlam, self.ai.alliesam, self.ai.gridgm.CELLS
	local XS, ZS, PATH, SEEN = OPEN.X, OPEN.Z, OPEN.PATH, OPEN.SEEN
	local first, count, path = OPEN.count, OPEN.count, OPEN.paths + 1
	for _, i in ipairs(CELLS) do
		local POS = GRID[i].POS
		if not self:InBases(POS.x, POS.z) and controlam:LaneCode(teamId, i) > 0 then
			if alliesam:Covered(teamId, "G", POS.x, POS.z, true) then
				for n = first + 1, count do
					SEEN[self.ai.gridgm:RawPosToIndex(XS[n], ZS[n])] = nil
				end
				return
			end
			if not SEEN[i] then
				SEEN[i] = true
				count = count + 1
				XS[count], ZS[count], PATH[count] = POS.x, POS.z, path
			end
		end
	end
	OPEN.paths = count > first and path or OPEN.paths
	OPEN.count = count
end

--the open chokes of the team: the ones of the land (ZonesGM) with their neck in the lane of the team, reached (order 57:
--Reached of the cell of the neck) and not covered (AlliesAM:Covered). X, Z the necks, W their widths, 1 at least, count
--of them; inLane the ones of the lane, open or not. All 0 without ZonesGM
function StaticAM:OpenChokes(teamId)
	local OPEN = self.OPEN_CHOKES[teamId] or { X = {}, Z = {}, W = {} }
	self.OPEN_CHOKES[teamId] = OPEN
	OPEN.count, OPEN.inLane = 0, 0
	local zonesgm = self.ai.zonesgm ---@type table?
	if not zonesgm then
		return OPEN
	end
	local controlam, alliesam, grid = self.ai.controlam, self.ai.alliesam, self.ai.gridgm
	for _, CHOKE in ipairs(zonesgm:Chokes()) do
		local ZONE, i = zonesgm:Zone(CHOKE.a), grid:RawPosToIndex(CHOKE.x, CHOKE.z)
		if ZONE and ZONE.kind == "land" and i and controlam:LaneCode(teamId, i) > 0 then
			OPEN.inLane = OPEN.inLane + 1
			if self:Reached(i) and not alliesam:Covered(teamId, "G", CHOKE.x, CHOKE.z, true) then
				local n = OPEN.count + 1
				OPEN.X[n], OPEN.Z[n], OPEN.W[n] = CHOKE.x, CHOKE.z, math.max(CHOKE.width, 1)
				OPEN.count = n
			end
		end
	end
	return OPEN
end

--the extractors and geothermals of the team finished, that the enemy reaches on foot, with no tower of the ground of the
--alliance, there or promised, within TOWER_NEAR (AlliesAM:TowerDistance). X, Z, PART how far each is toward the enemy
--(ControlAM:FootPart), the most toward it first, ID their unit IDs, count of them; none while the ground is not ready
function StaticAM:Exposed(teamId)
	local OPEN = self.EXPOSED[teamId] or { X = {}, Z = {}, PART = {}, ID = {} }
	self.EXPOSED[teamId] = OPEN
	OPEN.count = 0
	local controlam, alliesam, grid = self.ai.controlam, self.ai.alliesam, self.ai.gridgm
	local GROUND = controlam.GROUNDS[MTYPE] ---@type table?
	if not GROUND or not GROUND.ready then
		return OPEN
	end
	for _, key in ipairs(EXPOSED_KEYS) do
		for _, CARD in ipairs(alliesam:List(teamId, key)) do
			local i = CARD.finished and CARD.x and grid:RawPosToIndex(CARD.x, CARD.z)
			if i and self:onFoot(GROUND, i) and alliesam:TowerDistance(CARD.x, CARD.z) > TOWER_NEAR then
				self:addExposed(OPEN, CARD, controlam:FootPart(i) or 0)
			end
		end
	end
	return OPEN
end

function StaticAM:addExposed(OPEN, CARD, part) --in its place by part; of two as far, the first that came
	local XS, ZS, PARTS, IDS, n = OPEN.X, OPEN.Z, OPEN.PART, OPEN.ID, OPEN.count + 1
	while n > 1 and PARTS[n - 1] < part do
		XS[n], ZS[n], PARTS[n], IDS[n] = XS[n - 1], ZS[n - 1], PARTS[n - 1], IDS[n - 1]
		n = n - 1
	end
	XS[n], ZS[n], PARTS[n], IDS[n] = CARD.x, CARD.z, part, CARD.id
	OPEN.count = OPEN.count + 1
end

--a bot walks to the cell i from an enemy start, whatever our towers (Reached stops at the cells they hit: it would leave
--out an extractor in the range of a tower too far to save it); a cell out of the networks as the closest one in them
function StaticAM:onFoot(GROUND, i)
	local NETWORKS = GROUND.NETWORKS
	local cell = NETWORKS:Get(i) > 0 and i or self.ai.controlam:NearNetwork(GROUND, i)
	if not cell then
		return false
	end
	for _, start in ipairs(self.REACH_FROM) do
		if NETWORKS:Get(start) == NETWORKS:Get(cell) then
			return true
		end
	end
	return false
end
