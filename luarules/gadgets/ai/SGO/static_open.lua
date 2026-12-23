--what is still open to the enemy in the lane of a team of the alliance (ControlAM:LaneCode): the open breach (OpenBreach).
--Methods of StaticAM (static_am.lua), asked by its AI (StaticTM, CommanderTM, TacticTM). Made again at every call, in
--the same table of the team: who keeps it sees the last one

function StaticAM:initOpen()
	self.OPEN_BREACH = {} ---@type table<integer, table?> team -> its open breach (OpenBreach)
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
