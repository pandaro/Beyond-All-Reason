shard_include("toolbox")
shard_include("faction_lists")
shard_include("utility")
shard_include("debug_gm")

--the armed towers (order 91, pandaro: "everything that is an armed tower is decided in StaticTM: the point to defend,
--which tower"): whether to make one, which one and in what cell. Who builds says "I am here, for this" and has the
--answer: the key of the place promised, the tower and x, z; nil if none. LineTower: on the line (the statics, the
--commander as expander); PushTower: of the place won by the army; PairTower, PairPlace: of the next extractor of who expands;
--AreaTower: of the commander with the army;
--RetreatTower: its one at a retreat; BaseTower: of the opening; Antiair: of the air (static_air.lua); GunPlace: only the
--place, of a gun of who has nothing to do. The ones of the
--ground by a vote (of a static static_post.lua; the light ones and the popup of who expands static_light.lua; the one of a
--place won static_vote.lua), one heavy at a time (static_big.lua). PlacementTM finds the exact place in the cell,
--and asks TowerRoom if it is far enough from the other towers; BuildersTM, BuildersB and CommanderB make the tower. It
--gives no order. Not here: the radars and the nano turrets of the front (not armed: builders_static.lua), when the
--commander and an expander go to a place
StaticTM = class(Module)

local LAB_TOWERS = 1 --@tune 1 2 light laser towers in the cell of the lab, if there is room: else in a cell of the role mix
--order 44 (pandaro): elmos between two towers, the radius of their explosion (TowerRoom); under it the item apart is 0
local TOWER_APART = 130 --@tune 60 260
StaticTM.TOWER_APART = TOWER_APART --for the vote (static_vote.lua)
local TOWER_KEY = "turret" --the category of ArmyGM of a tower, and its key in the lists of AlliesAM
local TOWER_KEYS = { TOWER_KEY, "gun" } ---@type string[] of all of ours: the guns of LongGuns have a key of their own
StaticTM.TOWER_KEYS = TOWER_KEYS --for BuildersTM:resumeTower

local spGetUnitPosition, spGetGameFrame = Spring.GetUnitPosition, Spring.GetGameFrame
local spGetTimerMicros, spDiffTimers = Spring.GetTimerMicros, Spring.DiffTimers

function StaticTM.IsTower(UNIT) --the towers are the buildings of the category TOWER_KEY of ArmyGM
	return UNIT.isImmobile and UNIT.category == TOWER_KEY
end

function StaticTM:Name()
	return "StaticTM"
end

function StaticTM:internalName()
	return "statictm"
end

function StaticTM:Scope()
	return "team"
end

function StaticTM:Init()
	self.teamId = self.ai.id ---@type integer
	---@type table<integer, table<string, integer[]>> builder def ID -> layer -> the towers it makes by metal cost (byCost)
	self.BY_COST = {}
	--cell -> a tower of the air had no place near its point, with which places given (BuildingsTM.choice), till pointsAgain
	self.AA_FAILED = {} ---@type table<integer, integer?>
	self.forgiven = 0 ---@type integer BuildingsTM.forgiven at the last look (airOpen)
	self.HEAVY = nil ---@type table? the heavy tower of ours started and not finished (static_big.lua): id, defID
	self.roomRefused = 0 ---@type integer places refused by TowerRoom, with the black box (line towertry)
	--of gunCells, reused: the cells the builder reaches, the ones for the gun, the enemy cells in range of each; cell -> its
	--value, its place in GUN_REACHED
	self.GUN_REACHED, self.GUN_CELLS, self.GUN_AREA = {}, {}, {} ---@type integer[], integer[], integer[]
	self.GUN_FOES = { [0] = 0 } ---@type table<integer, integer> cell -> the cells not held by us up to it, by index
	self.GUN_VALUE, self.GUN_RANK = {}, {} ---@type table<integer, number>, table<integer, integer>
	--gun -> builder ID -> the cell where it stood when no place was found for it, till gunMissing empties it
	self.GUN_MISSING = {} ---@type table<integer, table<integer, integer>?>
	self.gunChanges = 0 ---@type integer the changes at its last look (gunMissing)
	self.buildingChanges = 0 ---@type integer the buildings of buildingsChanged so far
	self:initVote() --static_vote.lua
end

-- the events of the buildings

function StaticTM:UnitBuilt(unit)
	self:buildingsChanged(unit)
	self:antiairDone(unit:ID())
end

function StaticTM:UnitDead(unit)
	self:buildingsChanged(unit)
	for _, BUILDERS in pairs(self.GUN_MISSING) do
		BUILDERS[unit:ID()] = nil
	end
end

--a building of ours, or one that makes the line (an extractor or an armed building of the alliance), finished or gone:
--the points with no place for a tower of the air are looked at again, and the places of the guns (gunMissing)
function StaticTM:buildingsChanged(unit)
	local CARD = self.ai.alliesam:Unit(unit:ID())
	if not CARD or not CARD.UNIT.isImmobile then
		return
	end
	local category = CARD.UNIT.category
	if CARD.team ~= self.teamId and category ~= "mex" and category ~= TOWER_KEY then
		return
	end
	self.buildingChanges = self.buildingChanges + 1
	self:pointsAgain()
end

function StaticTM:pointsAgain()
	for cell in pairs(self.AA_FAILED) do
		self.AA_FAILED[cell] = nil
	end
end

-- the answers to who builds

--a tower of the ground on the line by the vote (order 44), of the classes of a static (StaticVote; order 155), or with who expands now
--(BuildersTM:Expands) only its own (expanderTower; order 96) by its vote (OwnVote; order 154): the pairs from the best, only the ones that cover something
--not covered (covers; with none, no tower: an answer as another), only the urgent ones with urgent; of
--a pair whose cell the builder may make (mayDefend) and is safe for it at its centre (ControlAM:SafeTo, order 43), the free
--place of the cell closest to its centre with room (PlacementTM:PlaceInCell), else the next pair: a cell that is not
--safe or that the builder may not make is left for the other towers too. The key of the place promised, the tower and
--x, z; nil if none. A line towervote. With the
--black box, the sums of the line towertry: reach and unsafe by cell (and why unsafe: SafeTo), room and noplace by
--pair (order 45), and the milliseconds of the vote, of the roads and of the places (lap)
function StaticTM:LineTower(builder, urgent)
	local start = DebugGM.BLACKBOX and spGetTimerMicros() or nil
	local own = self.ai.builderstm:Expands(builder) and self:expanderTower(builder) or nil ---@type integer?
	local count = 0 ---@type integer
	if own then
		count = self:OwnVote(builder, own, urgent and "hole" or "line")
	else
		count = self.STATIC_VOTE and self:StaticVote(builder) or self:Vote(builder)
	end
	local mark = self:lap("voteMs", start)
	local placementtm, grid, LEFT, TRY = self.ai.placementtm, self.ai.gridgm, self.VOTE_LEFT, self.TOWER_TRY
	local builderstm = self.ai.builderstm
	local bb = DebugGM.BLACKBOX
	for i in pairs(LEFT) do
		LEFT[i] = nil
	end
	if bb then
		TRY.calls, TRY.strong = TRY.calls + 1, TRY.strong + self.voteStrong
	end
	for n = 1, count do
		local V = self.VOTES[n]
		local i, defID = V.i, V.defID
		local POS = grid.CELLS[i].POS
		if not LEFT[i] and self:covers(V) and (not urgent or self:urgent(V)) then
			mark = self:lap("voteMs", mark)
			local why, safe, cause = nil, nil, nil ---@type string?, boolean?, string?
			local may = builderstm:mayDefend(builder, defID, POS.x, POS.z)
			if may then
				safe, cause = self.ai.controlam:SafeTo(builder.UNIT, builder.id, POS.x, POS.z)
			end
			mark = self:lap("safeMs", mark)
			if not may then
				LEFT[i], why = true, "reach"
			elseif not safe then
				LEFT[i], why = true, "unsafe"
			else
				self.roomRefused = 0
				local key, x, z = placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, i, "G")
				mark = self:lap("placeMs", mark)
				if key then
					self:voteLine(n, count, urgent, builder)
					if bb then
						TRY.made = TRY.made + 1
						TRY.maxMs = math.max(TRY.maxMs, spDiffTimers(mark, start, true, true))
					end
					return key, defID, x, z
				end
				why = self.roomRefused > 0 and "room" or "noplace"
			end
			if bb then
				TRY[why] = TRY[why] + 1
				if cause then
					TRY[cause] = TRY[cause] + 1
				end
			end
		end
	end
	mark = self:lap("voteMs", mark)
	if bb then
		TRY.maxMs = math.max(TRY.maxMs, spDiffTimers(mark, start, true, true))
	end
	return nil
end

--the stopwatch of LineTower: the milliseconds since start summed in key of the line towertry, and the clock now; nil
--with no start (the black box off). Never read by a choice
function StaticTM:lap(key, start)
	if not start then
		return nil
	end
	local now, TRY = spGetTimerMicros(), self.TOWER_TRY
	TRY[key] = TRY[key] + spDiffTimers(now, start, true, true)
	return now
end

--a tower of the pair covers something not covered: the open breach, an open choke, a way of the enemy over the line or an
--extractor (order 122, pandaro: else no tower, and the builder does another job)
function StaticTM:covers(V)
	return V.breach > 0 or V.choke > 0 or V.tread > 0 or V.mex > 0
end

--a pair urgent for the first tower of a static: it covers the open breach, or a cell of the section with no
--defence
function StaticTM:urgent(V)
	return V.breach > 0 or self.VOTE_D[V.i] == 0 and self.ai.alliesam:CellDefence(self.teamId, V.i) == 0
end

--the tower of the place won by the army, x, z the point of its target (BuildersTM:mexTower; orders 57, 104, pandaro): only
--the LLT, from the cells that cover x, z, by the vote, ahead of the line and out of our lane too. Of a pair
--allowed: the builder reaches it, not under an enemy tower known (not SafeTo: a builder that waits for the
--balance, already weighed by the push, would hold it there; nor does a cell opened for it), a free place in the cell:
--promised, its key, the tower and x, z; nil if none; a line towervote
function StaticTM:PushTower(builder, x, z)
	local builderstm = self.ai.builderstm
	local defID = builderstm:DefOf(builder, "llt")
	if not defID then
		return nil
	end
	local unitX, _, unitZ = spGetUnitPosition(builder.id)
	if not unitX then
		return nil
	end
	self.voteMexX, self.voteMexZ = x, z
	local count = self:Vote(builder, defID)
	self.voteMexX, self.voteMexZ = nil, nil
	local placementtm, grid, mapgm = self.ai.placementtm, self.ai.gridgm, self.ai.mapgm
	for n = 1, count do
		local i = self.VOTES[n].i
		local POS = grid.CELLS[i].POS
		local may = mapgm:Reachable(builder.UNIT.mtype, unitX, unitZ, POS.x, POS.z)
		if may and self.ai.enemyam:TowersAt(POS.x, POS.z, builderstm.BUILDER) <= 0 then
			local madeID = self.VOTES[n].defID
			local key, placeX, placeZ =
				placementtm:PlaceInCell("outpost", madeID, builder.id, builder.UNIT, i, "G", true)
			if key then
				self:voteLine(n, count, false, builder)
				return key, madeID, placeX, placeZ
			end
		end
	end
	return nil
end

--the tower of the extractor or geothermal at x, z that who expands is going to make (BuildersTM:pairStart; order 96,
--pandaro: not one for every extractor): its own one (expanderTower), from the best vote of the cells that cover x, z,
--ahead of the line too, only of those from which it closes an open breach or choke of our lane; a cell allowed as in
--LineTower. The key of the place promised, the tower, x, z, why (breach, choke or both) and its cell; else nil, and as
--why, the last, none (it closes nothing), low (the best vote under LIGHT_LEAST) or noplace. A line towervote
function StaticTM:PairTower(builder, x, z)
	local staticam, defID = self.ai.staticam, self:expanderTower(builder)
	local breach, chokes = staticam:OpenBreach(self.teamId).count, staticam:OpenChokes(self.teamId).count
	if not defID or not self.LIGHT_VOTE and breach + chokes == 0 then
		return nil, defID, nil, nil, "none"
	end
	self.voteMexX, self.voteMexZ = x, z
	local count = self:OwnVote(builder, defID, "pair")
	self.voteMexX, self.voteMexZ = nil, nil
	local why = self.voteLight and count == 0 and self.voteCount > 0 and "low" or "none"
	for n = 1, count do
		local PAIR = self.VOTES[n]
		if PAIR.breach > 0 or PAIR.choke > 0 then
			why = "noplace"
			local key, placeX, placeZ = self:PairPlace(builder, PAIR.defID, PAIR.i)
			if key then
				self:voteLine(n, count, false, builder)
				why = PAIR.breach > 0 and (PAIR.choke > 0 and "both" or "breach") or "choke"
				return key, PAIR.defID, placeX, placeZ, why, PAIR.i
			end
		end
	end
	return nil, defID, nil, nil, why
end

--the free place for the tower defID in the cell i, that the builder may make and is safe for it: promised, its key and
--x, z; else nil, and why the last: reach, unsafe, noplace
function StaticTM:PairPlace(builder, defID, i)
	local POS = self.ai.gridgm.CELLS[i].POS
	if not self.ai.builderstm:mayDefend(builder, defID, POS.x, POS.z) then
		return nil, nil, nil, "reach"
	elseif not self.ai.controlam:SafeTo(builder.UNIT, builder.id, POS.x, POS.z) then
		return nil, nil, nil, "unsafe"
	end
	local key, x, z = self.ai.placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, i, "G")
	return key, x, z, "noplace"
end

--an LLT by the vote in the area of the commander (order 59): the pairs from the best (OwnVote, only the LLT) of the cells
--whose middle is within radius of x, z (order 60: the others never voted, addCell); as LineTower, only a pair that covers
--something not covered (covers), a cell it may make
--(mayDefend), safe (SafeTo), where it may work (CommanderTM:MayWork), with a free place (PlacementTM:PlaceInCell):
--promised, its key, the tower and x, z; nil if none; a line towervote
function StaticTM:AreaTower(builder, x, z, radius)
	local placementtm, grid = self.ai.placementtm, self.ai.gridgm
	local builderstm, commandertm = self.ai.builderstm, self.ai.commandertm
	local defID = builderstm:DefOf(builder, "llt")
	if not defID then
		return nil
	end
	self.voteAreaX, self.voteAreaZ, self.voteAreaR = x, z, radius
	local count = self:OwnVote(builder, defID, "area")
	self.voteAreaR = nil
	for n = 1, count do
		local V = self.VOTES[n]
		local i, madeID = V.i, V.defID
		local POS = grid.CELLS[i].POS
		local may = self:covers(V) and commandertm:MayWork(builder.id, POS.x, POS.z)
		may = may and builderstm:mayDefend(builder, madeID, POS.x, POS.z)
		if may and self.ai.controlam:SafeTo(builder.UNIT, builder.id, POS.x, POS.z) then
			local key, placeX, placeZ = placementtm:PlaceInCell("outpost", madeID, builder.id, builder.UNIT, i, "G")
			if key then
				self:voteLine(n, count, false, builder)
				return key, madeID, placeX, placeZ
			end
		end
	end
	return nil
end

--order 68 (pandaro): the LLT of the commander with the army back, at the point of the line back
--(MilitaryTM:backPoints) closest to it: on the free place of the role outpost closest to that, promised: its key, the
--tower and x, z; nil if none
function StaticTM:RetreatTower(builder)
	local x, _, z = spGetUnitPosition(builder.id)
	local XS, ZS, points = self.ai.militarytm:backPoints()
	local best, least = 0, math.huge
	for k = 1, points do
		local distance = Toolbox.DistanceSquared(XS[k], ZS[k], x, z)
		if distance < least then
			best, least = k, distance
		end
	end
	local defID = self.ai.builderstm:DefOf(builder, "llt", XS[best], ZS[best])
	if best == 0 or not defID then
		return nil
	end
	local placementtm = self.ai.placementtm
	local key, placeX, placeZ = placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, XS[best], ZS[best])
	if not key then
		return nil
	end
	return key, defID, placeX, placeZ
end

--the light laser tower defID of the base: in the cell of the lab if there is room, else in a cell of the role mix; on
--the free place closest to x, z within range, promised to the builder: its key and x, z; nil if none
function StaticTM:BaseTower(builder, defID, x, z, range)
	local placementtm = self.ai.placementtm
	local key, placeX, placeZ = placementtm:PlaceInLab(defID, builder.id, x, z, LAB_TOWERS, range)
	if not key then
		key, placeX, placeZ = placementtm:PlaceNear("mix", defID, builder.id, builder.UNIT, x, z, nil, range)
	end
	return key, placeX, placeZ
end

-- the place of a gun (order 131, pandaro)

--the builders that found no place for the gun defID, by the cell where they stood: nobody since the last change of what may
--give one: a known enemy tower new or gone, a building (buildingsChanged), the line, a place where an order failed as the
--others again, a place let go by a builder. Not the mobile enemies on the way: they change at every frame
function StaticTM:gunMissing(defID)
	local ai, MISSING = self.ai, self.GUN_MISSING
	local changes = ai.enemyam.towerChanges + ai.tactictm.lineChanges + ai.buildingstm.forgiven
	changes = changes + ai.builderstm.placesLeft + self.buildingChanges
	if changes ~= self.gunChanges then --each of them only grows
		self.gunChanges = changes
		for _, BUILDERS in pairs(MISSING) do
			for unitID in pairs(BUILDERS) do
				BUILDERS[unitID] = nil
			end
		end
	end
	local BUILDERS = MISSING[defID] or {}
	MISSING[defID] = BUILDERS
	return BUILDERS
end

--the place of the gun defID (LongGuns) of the builder (order 138, pandaro): of the cells of gunCells, the best first, the
--first where the builder may make it (mayDefend) in safety (ControlAM:SafeAt), with a free place (PlaceInCell) behind the
--line that still has a known enemy tower in range: promised, its key, x, z and the metal in range there; nil if none, and
--then from the same cell it is not looked for again till something changes (gunMissing). With the black box a line
--"[SGO bb] <frame> <team> gunmiss unit=12 def=corint reached=310 cells=24 ms=2.10" then: the cells that the builder
--reaches, the ones of gunCells, the milliseconds of the search
function StaticTM:GunPlace(builder, defID)
	local UNIT, unitID = builder.UNIT, builder.id
	local builderX, _, builderZ = spGetUnitPosition(unitID)
	if not builderX then
		return nil
	end
	local MISSING, cell = self:gunMissing(defID), self.ai.gridgm:RawPosToIndex(builderX, builderZ)
	if cell and MISSING[unitID] == cell then
		return nil
	end
	local start = DebugGM.BLACKBOX and spGetTimerMicros()
	local placementtm, controlam, builderstm = self.ai.placementtm, self.ai.controlam, self.ai.builderstm
	local range, CELLS, tactictm = self.ai.armygm.DEFS[defID].RANGE.G, self.GUN_CELLS, self.ai.tactictm
	local count, reached = self:gunCells(UNIT, unitID, range, builderX, builderZ)
	for n = 1, count do
		local i = CELLS[n]
		local POS = self.ai.gridgm.CELLS[i].POS
		local may = builderstm:mayDefend(builder, defID, POS.x, POS.z)
		if may and controlam:SafeAt(UNIT, POS.x, POS.z, unitID) then
			local key, x, z = placementtm:PlaceInCell("outpost", defID, unitID, UNIT, i, "G", true)
			local metal = key and tactictm:BehindLine(x, z) and self:gunTarget(x, z, range) or 0
			if metal > 0 then
				return key, x, z, metal
			elseif key then
				self.ai.buildingstm:Release(key, unitID)
			end
		end
	end
	MISSING[unitID] = cell
	if start then
		local text = "unit=%d def=%s reached=%d cells=%d ms=%.2f"
		local ms = spDiffTimers(spGetTimerMicros(), start, true, true)
		text = string.format(text, unitID, self.ai.armygm.DEFS[defID].name, reached, count, ms)
		DebugGM.BB(spGetGameFrame(), self.teamId, "gunmiss", text)
	end
	return nil
end

local sortValue, sortRank ---@type table<integer, number>, table<integer, integer> of gunCells, for betterGun

local function betterGun(a, b) --of two cells the one with the higher value, then the closest by road
	if sortValue[a] ~= sortValue[b] then
		return sortValue[a] > sortValue[b]
	end
	return sortRank[a] < sortRank[b]
end

--the cells for a gun of range (GunPlace) in GUN_CELLS, the best first; how many, and how many the builder unitID of type
--UNIT reaches in safety from x, z (ControlAM:SafeCells). Order 138 (pandaro): only the cells that it reaches, in the area
--of the team (TacticTM:InArea), behind the line by half the range at most, out of the fire of the known enemy towers,
--that may hold a tower, with one of these towers in range. The value: the metal of these towers in range over the most
--of a cell, what it hits, and the cells held by the enemy in range over the most of a cell, what it covers
function StaticTM:gunCells(UNIT, unitID, range, x, z)
	local ai, CELLS, VALUE, RANK, AREA = self.ai, self.GUN_CELLS, self.GUN_VALUE, self.GUN_RANK, self.GUN_AREA
	local grid, tactictm, REACHED = ai.gridgm, ai.tactictm, self.GUN_REACHED
	local reached, count, mostMetal, mostArea = ai.controlam:SafeCells(UNIT, unitID, x, z, REACHED), 0, 0, 0
	for k = 1, reached do
		local i = REACHED[k]
		local POS = grid.CELLS[i].POS
		local ahead = tactictm:Ahead(POS.x, POS.z)
		local fits = ahead and ahead < 0 and ahead >= -range / 2 and tactictm:InArea(POS.x, POS.z)
		if fits and ai.enemyam:TowersAt(POS.x, POS.z) <= 0 and ai.buildingstm:MayHold(i, "outpost") then
			local metal = self:gunTarget(POS.x, POS.z, range)
			if metal > 0 then
				count = count + 1
				CELLS[count], VALUE[i], RANK[i] = i, metal, k
				mostMetal = math.max(mostMetal, metal)
			end
		end
	end
	Toolbox.ClearTail(CELLS, count)
	local FOES, foes = self.GUN_FOES, 0
	for i = 1, count > 0 and grid.gridArea or 0 do
		foes = foes + (ai.controlam:Held(i) and 0 or 1)
		FOES[i] = foes
	end
	for n = 1, count do
		local area = self:gunArea(CELLS[n], range)
		AREA[n], mostArea = area, math.max(mostArea, area)
	end
	for n = 1, count do
		local i = CELLS[n]
		VALUE[i] = VALUE[i] / mostMetal + (mostArea > 0 and AREA[n] / mostArea or 0)
	end
	sortValue, sortRank = VALUE, RANK
	table.sort(CELLS, betterGun)
	return count, reached
end

function StaticTM:gunArea(from, range) --the cells of the enemy (FOES) whose centre is within range of the cell from: how many
	local grid, FOES, area = self.ai.gridgm, self.GUN_FOES, 0
	local X, Z = grid:IndexToGrid(from)
	local reach = range / grid.gridSize
	for cellX = math.max(1, math.ceil(X - reach)), math.min(grid.gridSideX, math.floor(X + reach)) do
		local half = math.sqrt(reach * reach - (cellX - X) ^ 2)
		local first, last = math.max(1, math.ceil(Z - half)), math.min(grid.gridSideZ, math.floor(Z + half))
		local start = grid:GridToIndex(cellX, first) --the cells of a column follow one another
		area = area + FOES[start + last - first] - FOES[start - 1]
	end
	return area
end

--the metal of the known enemy towers within range of x, z
function StaticTM:gunTarget(x, z, range)
	local metal = 0
	for _, BUILDING in pairs(self.ai.enemyam.STATICS) do
		local POS = BUILDING.POS
		if StaticTM.IsTower(BUILDING.UNIT) and Toolbox.DistanceSquared(POS.x, POS.z, x, z) <= range * range then
			metal = metal + BUILDING.UNIT.metalCost
		end
	end
	return metal
end

-- the towers there are, and the room between two

--pandaro (orders 34, 35, 44, 96): a tower defID of the layer goes at x, z only if no tower of ours, built, under way or
--that another builder of ours (not builderID) goes to make, is within TOWER_APART from there; one of the air of the same
--type, within its whole range. On the ground the same type is a matter of the vote (apartItem)
function StaticTM:TowerRoom(defID, layer, x, z, builderID)
	local range = (layer == "G" and TOWER_APART or self.ai.armygm.DEFS[defID].RANGE[layer]) ^ 2
	local apart = TOWER_APART ^ 2
	for _, towerKey in ipairs(TOWER_KEYS) do
		for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, towerKey)) do
			local reach = CARD.UNIT.defId == defID and range or apart
			if CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach then
				return false
			end
		end
	end
	for _, other in ipairs(self.ai.builderstm.LIST) do
		local planned = other.id ~= builderID and Toolbox.TowerPromised(other)
		local reach = other.defID == defID and range or apart
		if planned and (other.x - x) ^ 2 + (other.z - z) ^ 2 <= reach then
			return false
		end
	end
	return true
end

--PlacementTM left a place that TowerRoom refused: counted in roomRefused with the black box (order 45), that LineTower
--starts again from 0 before every cell
function StaticTM:CountRefused()
	if DebugGM.BLACKBOX then
		self.roomRefused = self.roomRefused + 1
	end
end

-- the towers of a builder

--the towers in the water (order 147, pandaro: as on land): a ship makes only the ones of the water, that are the twins of
--WaterTwins (byCost); who makes both, a land builder, chooses among the ones of the land, and where the place is in
--water deep enough makes the twin of the one chosen (BuildersTM:DefAt, in Vote and Antiair)

function StaticTM:classOf(defID) --the class of a tower (TowerClasses); nil if it is no tower that we make
	return TowerClasses[self.ai.armygm.DEFS[defID].name]
end

--the tower that an expander makes (order 96, pandaro): the light one, of a builder of level 2 the one that hides; the
--first of its class it makes, nil if none
function StaticTM:expanderTower(builder)
	local wanted = LotsGM.IsAdvanced(builder.UNIT) and not builder.isCommander and "popup" or "light"
	for _, defID in ipairs(self:byCost(builder.UNIT, "G")) do
		if self:classOf(defID) == wanted then
			return defID
		end
	end
end

--the towers with a class (TowerClasses) that a builder of type BUILDER makes and that hit the layer (on the ground: a
--range of Toolbox.GuardRange), of the water for a ship, of the land for the others, not forbidden by the game, by their metal
--cost, the cheapest first (of two, the lowest def ID); once a builder and a layer, with a line [SGO tactic] towers
function StaticTM:byCost(BUILDER, layer)
	local BY_LAYER = self.BY_COST[BUILDER.defId] or {}
	self.BY_COST[BUILDER.defId] = BY_LAYER
	if BY_LAYER[layer] then
		return BY_LAYER[layer]
	end
	local DEFS, UNITS, ALL, NAMES = self.ai.armygm.DEFS, self.ai.armygm.UNITS, {}, {}
	local ship = self.ai.mapgm:Swims(BUILDER.mtype)
	for _, name in ipairs(BUILDER.BUILDS) do
		local UNIT = TowerClasses[name] and UNITS[name] ---@type table?
		local hits = UNIT and UNIT.DPS[layer] > 0 and UNIT.RANGE[layer] > 0
		hits = hits or UNIT and layer == "G" and (UNIT.RANGE.G or 0) == 0 and Toolbox.GuardRange(UNIT) > 0
		hits = hits and (UNIT.needsWater == true) == ship
		if hits and not Toolbox.IsForbidden(self.teamId, UNIT.defId, BUILDER.defId) then
			ALL[#ALL + 1] = UNIT.defId
		end
	end
	table.sort(ALL, function(a, b)
		local costA, costB = DEFS[a].metalCost, DEFS[b].metalCost
		return costA < costB or costA == costB and a < b
	end)
	for n, defId in ipairs(ALL) do
		NAMES[n] = DEFS[defId].name
	end
	BY_LAYER[layer] = ALL
	if DebugGM.LINES.tactic then
		local text = "[SGO tactic] team=%d towers builder=%s layer=%s by_cost=%s"
		Spring.Echo(string.format(text, self.ai.id, BUILDER.name, layer, table.concat(NAMES, ",")))
	end
	return ALL
end

shard_include("static_vote")
shard_include("static_light")
shard_include("static_post")
shard_include("static_big")
shard_include("static_air")
