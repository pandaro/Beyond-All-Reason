--what is still open to the enemy in the lane of a team of the alliance (ControlAM:LaneCode): the open breach (OpenBreach),
--the open chokes (OpenChokes).
--Methods of StaticAM (static_am.lua), asked by its AI (StaticTM, CommanderTM, TacticTM). Made again at a call only if what
--they are made from changed (kept), in the same table of the team: who keeps it sees the last one

function StaticAM:initOpen()
	self.OPEN_BREACH = {} ---@type table<integer, table?> team -> its open breach (OpenBreach)
	self.OPEN_CHOKES = {} ---@type table<integer, table?> team -> its open chokes (OpenChokes)
end

--OPEN is still what it would be made now: of the same paths (FREE, another table with other targets too), or of the same
--cells reached (from), with the towers, the promises of towers and the bases where they were, and the same lanes. The lanes are asked
--last, and only if they were asked when it was made: the question makes the territory again (ControlAM:territoryCheck).
--The ground under a torpedo launcher (Toolbox.Guards) is taken as it was: nothing tells when it changes
function StaticAM:kept(OPEN, from)
	local alliesam = self.ai.alliesam
	return OPEN.from == from
		and OPEN.towers == alliesam.towerVersion
		and OPEN.bases == alliesam:BaseVersion()
		and (not OPEN.asked or OPEN.lanes == self.ai.controlam:LaneVersion())
end

function StaticAM:keep(OPEN, from, asked) --made now; asked: it asked the lanes
	local alliesam = self.ai.alliesam
	OPEN.from, OPEN.asked = from, asked
	OPEN.towers, OPEN.bases = alliesam.towerVersion, alliesam:BaseVersion()
	OPEN.lanes = self.ai.controlam.laneVersion
	return OPEN
end

--the open breach of the team (order 54): the cells of the free paths (FreePath) to every base of the alliance, in their
--part out of the bases (InBases) and in the lane of the team, each cell once; a path with a cell of that part covered now
--(AlliesAM:Covered: a tower promised since) is closed, and gives none. X, Z the centres of the cells, count of
--them, free if there is a free path to a base, open or not
function StaticAM:OpenBreach(teamId)
	local OPEN = self.OPEN_BREACH[teamId] or { X = {}, Z = {}, SEEN = {} }
	self.OPEN_BREACH[teamId] = OPEN
	if self:kept(OPEN, self.FREE) then
		return OPEN
	end
	OPEN.count, OPEN.free = 0, false
	local SEEN = OPEN.SEEN
	for i in pairs(SEEN) do
		SEEN[i] = nil
	end
	local asked = false
	for _, TARGET in ipairs(self:Targets()) do
		local CELLS = TARGET.kind == "base" and self:FreePath(TARGET.INDEX)
		if CELLS then
			OPEN.free = true
			asked = self:breachPart(teamId, OPEN, CELLS) or asked
		end
	end
	return self:keep(OPEN, self.FREE, asked)
end

--the part of a free path out of the bases and in the lane of the team in OPEN; none if a cell of it is covered now. True
--if it asked the lane
function StaticAM:breachPart(teamId, OPEN, CELLS)
	local controlam, alliesam, GRID = self.ai.controlam, self.ai.alliesam, self.ai.gridgm.CELLS
	local XS, ZS, SEEN = OPEN.X, OPEN.Z, OPEN.SEEN
	local first, count, asked = OPEN.count, OPEN.count, false
	for _, i in ipairs(CELLS) do
		local POS = GRID[i].POS
		local out = not self:InBases(POS.x, POS.z)
		asked = asked or out
		if out and controlam:LaneCode(teamId, i) > 0 then
			if alliesam:Covered(teamId, "G", POS.x, POS.z, true) then
				for n = first + 1, count do
					SEEN[self.ai.gridgm:RawPosToIndex(XS[n], ZS[n])] = nil
				end
				return true
			end
			if not SEEN[i] then
				SEEN[i] = true
				count = count + 1
				XS[count], ZS[count] = POS.x, POS.z
			end
		end
	end
	OPEN.count = count
	return asked
end

--the open chokes of the team: the ones of the land (ZonesGM) with their neck in the lane of the team, reached (order 57:
--Reached of the cell of the neck) and not covered (AlliesAM:Covered). X, Z the necks, W their widths, 1 at least, count
--of them; inLane the ones of the lane, open or not. All 0 without ZonesGM
function StaticAM:OpenChokes(teamId)
	local OPEN = self.OPEN_CHOKES[teamId] or { X = {}, Z = {}, W = {} }
	self.OPEN_CHOKES[teamId] = OPEN
	if self:kept(OPEN, self.reachVersion) then
		return OPEN
	end
	OPEN.count, OPEN.inLane = 0, 0
	local zonesgm = self.ai.zonesgm ---@type table?
	if not zonesgm then
		return OPEN
	end
	local controlam, alliesam, grid, asked = self.ai.controlam, self.ai.alliesam, self.ai.gridgm, false
	for _, CHOKE in ipairs(zonesgm:Chokes()) do
		local ZONE, i = zonesgm:Zone(CHOKE.a), grid:RawPosToIndex(CHOKE.x, CHOKE.z)
		local land = ZONE and ZONE.kind == "land" and i ~= nil
		asked = asked or land
		if land and controlam:LaneCode(teamId, i) > 0 then
			OPEN.inLane = OPEN.inLane + 1
			if self:Reached(i) and not alliesam:Covered(teamId, "G", CHOKE.x, CHOKE.z, true) then
				local n = OPEN.count + 1
				OPEN.X[n], OPEN.Z[n], OPEN.W[n] = CHOKE.x, CHOKE.z, math.max(CHOKE.width, 1)
				OPEN.count = n
			end
		end
	end
	return self:keep(OPEN, self.reachVersion, asked)
end
