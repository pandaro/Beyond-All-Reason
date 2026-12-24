shard_include("toolbox")
shard_include("faction_lists")
shard_include("utility")
shard_include("openings")
shard_include("debug_gm")

--the armed towers (order 91, pandaro: "everything that is an armed tower is decided in StaticTM: the point to defend,
--which tower"): whether to make one, which one and in what cell. Who builds says "I am here, for this" and has the
--answer: the key of the place promised, the tower and x, z; nil if none. LineTower: on the line (the statics, the
--commander as expander); OwedTower: of an extractor exposed; PushTower: of the push;
--AreaTower: of the commander with the army;
--RetreatTower: its one at a retreat; BaseTower: of the opening; Antiair: of the air (static_air.lua). The ones of the
--ground by a vote (static_vote.lua), one big at a time (static_big.lua). PlacementTM finds the exact place in the cell,
--and asks TowerRoom if it is far enough from the other towers; BuildersTM, BuildersB and CommanderB make the tower. It
--gives no order. Not here: the radars and the nano turrets of the front (not armed: builders_static.lua), when the
--commander and an expander go to a place
StaticTM = class(Module)

local LAB_TOWERS = 1 --@tune 1 2 light laser towers in the cell of the lab, if there is room: else in a cell of the role mix
--the plasma (order 44, pandaro: better not to make it than to make it badly): off, the towers of the ground of level 1
--with a range of PLASMA_RANGE or more (armguard, corpun, legcluster: 1,000) are not towers of a builder (towersOf)
local PLASMA_ON = false
local PLASMA_RANGE = 1000
--order 44 (pandaro): elmos between two towers of different types, the radius of their explosion (TowerRoom)
local TOWER_APART = 130 --@tune 60 260
--order 45 (pandaro): the part of its range between two towers of the same type on the ground (TowerRoom)
local SAME_APART = 0.5 --@tune 0.3 1
local TOWER_KEY = "turret" --the category of ArmyGM of a tower, and its key in the lists of AlliesAM

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition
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
	---@type table<integer, table<string, integer[]>> builder def ID -> layer -> the towers it makes that hit it
	self.TOWERS = {}
	---@type table<integer, table<string, integer[]>> builder def ID -> layer -> the towers it makes by metal cost (byCost)
	self.BY_COST = {}
	self.AA_DONE = {} ---@type table<integer, true?> unit ID -> its line aatower finished is written (order 63)
	self.AA_FAILED = {} ---@type table<integer, integer?> cell -> when a tower of the air had no place near its point
	self.BIG = {} ---@type table<integer, table?> level -> the big tower of ours started (static_big.lua): id, need, defID
	--the black box: why -> the extractors whose line towerno is written, since the last tower taken for them (OwedTower)
	self.OWED_WHY = { noplace = {}, unsafe = {} } ---@type table<string, table<integer, true?>>
	self.roomRefused = 0 ---@type integer places refused by TowerRoom, with the black box (line towertry)
	self:initVote() --static_vote.lua
end

-- the answers to who builds

--a tower of the ground on the line by the vote (order 44): the pairs from the best, only the urgent ones with urgent
--("breach": only the ones that cover the open breach); of
--a pair whose cell the builder may make (mayDefend) and is safe for it at its centre (ControlAM:SafeTo, order 43), the free
--place of the cell closest to its centre with room (PlacementTM:PlaceInCell), else the next pair: a cell that is not
--safe or that the builder may not make is left for the other towers too. The key of the place promised, the tower and
--x, z; nil if none. A line towervote. With the
--black box, the sums of the line towertry: reach and unsafe by cell (and why unsafe: SafeTo), room and noplace by
--pair (order 45), and the milliseconds of the vote, of the roads and of the places (lap)
function StaticTM:LineTower(builder, urgent)
	local start = DebugGM.BLACKBOX and spGetTimerMicros() or nil
	local count = self:Vote(builder)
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
		if not LEFT[i] and (not urgent or self:urgent(V, urgent)) then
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

--a pair urgent for the first tower of a static: it covers the open breach, or (not with urgent "breach") a cell of the
--section with no defence
function StaticTM:urgent(V, urgent)
	return V.breach > 0
		or urgent ~= "breach" and self.VOTE_D[V.i] == 0 and self.ai.alliesam:CellDefence(self.teamId, V.i) == 0
end

--the tower of the push at x, z, of its extractor or geothermal, or that closes its breach or choke (BuildersTM:mexTower;
--order 57, pandaro): only the LLT, from the cells that cover x, z, by the vote, ahead of the line too (pairPush). Of a pair
--allowed, as LineTower: the builder may make it, not under an enemy tower known (not SafeTo: a builder that waits for the
--balance, already weighed by the push, would hold it there; nor does a cell opened for it), a free place in the cell:
--promised, its key, the tower and x, z; nil if none; a line towervote
function StaticTM:PushTower(builder, x, z)
	local builderstm = self.ai.builderstm
	local defID = builderstm.DEFS.llt
	if not defID or not builderstm:builds(builder, defID) or self:bigBlocked(builder, defID) then
		return nil
	end
	self.voteMexX, self.voteMexZ = x, z
	local count = self:Vote(builder, defID)
	self.voteMexX, self.voteMexZ = nil, nil
	local placementtm, grid = self.ai.placementtm, self.ai.gridgm
	for n = 1, count do
		local i = self.VOTES[n].i
		local POS = grid.CELLS[i].POS
		local may = builderstm:mayDefend(builder, defID, POS.x, POS.z)
		if may and self.ai.enemyam:TowersAt(POS.x, POS.z, builderstm.BUILDER) <= 0 then
			local key, placeX, placeZ =
				placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, i, "G", true)
			if key then
				self:voteLine(n, count, false, builder)
				return key, defID, placeX, placeZ
			end
		end
	end
	return nil
end

--the light tower owed to an extractor or geothermal of ours exposed (StaticAM:Exposed), the most toward the enemy first:
--of the ones within the walk of an extractor (Openings.MEX_WALK_LEAST, by the speed of the builder), where it may make a
--tower (mayDefend) and take an extractor (not TacticTM:MexShut; the commander only before the middle, as
--PlacementTM:nextMex), the first with a place (owedPlace). One without is left for the next one, and asked again by who
--comes after: the debt lasts until the tower is there. Promised: its key, the tower and x, z; nil if none. With the black
--box, a line towerno for the ones without.
--Close enough is the range of the light tower less the one of a raider (ArmyGM.raidRange): there it still hits a raider
--that shoots at the extractor from the other side; farther, the extractor is in its range and dies all the same
function StaticTM:OwedTower(builder)
	local builderstm, tactictm = self.ai.builderstm, self.ai.tactictm
	local defID = builderstm.DEFS.llt
	local unitX, _, unitZ = spGetUnitPosition(builder.id)
	if not defID or not unitX or not builderstm:builds(builder, defID) then
		return nil
	end
	local walk = Openings.MEX_WALK_LEAST * (builder.UNIT.speed or 0)
	local armygm = self.ai.armygm
	local near = armygm.DEFS[defID].RANGE.G - armygm.raidRange
	local OWED = self.ai.staticam:Exposed(self.teamId, near)
	for n = 1, OWED.count do
		local x, z = OWED.X[n], OWED.Z[n]
		local ours = not builder.isCommander or OWED.PART[n] < 0.5
		local walks = ours and Toolbox.Distance(unitX, unitZ, x, z) <= walk
		if walks and not tactictm:MexShut(x, z) and builderstm:mayDefend(builder, defID, x, z) then
			local key, placeX, placeZ, why = self:owedPlace(builder, defID, x, z, near)
			self:owedLine(OWED.ID[n], x, z, why)
			if key then
				return key, defID, placeX, placeZ
			end
		end
	end
	return nil
end

--"[SGO bb] <frame> <team> towerno unit=1204 x=1376 z=5344 why=noplace" of an extractor whose tower owed has no place now,
--once for each why until one is taken for it; without a why it has one: they may be written again
function StaticTM:owedLine(unitID, x, z, why)
	local NOPLACE, UNSAFE = self.OWED_WHY.noplace, self.OWED_WHY.unsafe
	if not why then
		NOPLACE[unitID], UNSAFE[unitID] = nil, nil
	elseif DebugGM.BLACKBOX and not self.OWED_WHY[why][unitID] then
		self.OWED_WHY[why][unitID] = true
		local text = string.format("unit=%d x=%d z=%d why=%s", unitID, x, z, why)
		DebugGM.BB(spGetGameFrame(), self.teamId, "towerno", text)
	end
end

--the place of the tower owed to the extractor at x, z, within reach elmos of it: on the side of the enemy
--(ControlAM:EnemyWay), else around it. Not beyond the line, where it would call a push (TacticTM:Beyond), and safe at the
--middle of its cell (ControlAM:SafeTo, as LineTower). Promised: its key and x, z; if none nil and, the fourth, why:
--unsafe if a place was good but not safe, else noplace
function StaticTM:owedPlace(builder, defID, x, z, reach)
	local controlam, grid = self.ai.controlam, self.ai.gridgm
	local placementtm, tactictm = self.ai.placementtm, self.ai.tactictm
	local wayX, wayZ = controlam:EnemyWay()
	local why = "noplace"
	for try = wayX and 1 or 2, 2 do
		local askX, askZ, range = x, z, reach
		if try == 1 then
			askX, askZ, range = x + wayX * reach / 2, z + wayZ * reach / 2, reach / 2
		end
		local key, placeX, placeZ =
			placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, askX, askZ, "G", range)
		if key then
			local POS = grid.CELLS[grid:RawPosToIndex(placeX, placeZ)].POS
			if
				Toolbox.Distance(x, z, placeX, placeZ) <= reach --a cell just opened gives any place of its own
				and not tactictm:Beyond(placeX, placeZ)
			then
				if controlam:SafeTo(builder.UNIT, builder.id, POS.x, POS.z) then
					return key, placeX, placeZ
				end
				why = "unsafe"
			end
			self.ai.buildingstm:Release(key, builder.id)
		end
	end
	return nil, nil, nil, why
end

--an LLT by the vote in the area of the commander (order 59): the pairs from the best (Vote, only the LLT) of the cells
--whose middle is within radius of x, z (order 60: the others never voted, addCell); as LineTower, a cell it may make
--(mayDefend), safe (SafeTo), where it may work (CommanderTM:MayWork), with a free place (PlacementTM:PlaceInCell):
--promised, its key, the tower and x, z; nil if none; a line towervote
function StaticTM:AreaTower(builder, x, z, radius)
	local placementtm, grid = self.ai.placementtm, self.ai.gridgm
	local builderstm, commandertm = self.ai.builderstm, self.ai.commandertm
	local defID = builderstm.DEFS.llt
	if not defID or not builderstm:builds(builder, defID) then
		return nil
	end
	self.voteAreaX, self.voteAreaZ, self.voteAreaR = x, z, radius
	local count = self:Vote(builder, defID)
	self.voteAreaR = nil
	for n = 1, count do
		local i = self.VOTES[n].i
		local POS = grid.CELLS[i].POS
		local may = commandertm:MayWork(builder.id, POS.x, POS.z) and builderstm:mayDefend(builder, defID, POS.x, POS.z)
		if may and self.ai.controlam:SafeTo(builder.UNIT, builder.id, POS.x, POS.z) then
			local key, placeX, placeZ = placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, i, "G")
			if key then
				self:voteLine(n, count, false, builder)
				return key, defID, placeX, placeZ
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
	local defID = self.ai.builderstm.DEFS.llt
	if best == 0 or not defID or not self.ai.builderstm:builds(builder, defID) then
		return nil
	end
	local placementtm = self.ai.placementtm
	local key, placeX, placeZ = placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, XS[best], ZS[best])
	if not key then
		return nil
	end
	return key, defID, placeX, placeZ
end

--the light laser tower of the base: in the cell of the lab if there is room, else in a cell of the role mix; on the
--free place closest to the middle of the buildings of the base, promised to the builder: its key, the tower and x, z; nil
--if none
function StaticTM:BaseTower(builder)
	local defID = self.ai.builderstm.DEFS.llt
	local x, z = self.ai.buildingstm:BaseCentre()
	if not x then
		return nil
	end
	local placementtm = self.ai.placementtm
	local key, placeX, placeZ = placementtm:PlaceInLab(defID, builder.id, x, z, LAB_TOWERS)
	if not key then
		key, placeX, placeZ = placementtm:NearBase("mix", defID, builder)
	end
	return key, defID, placeX, placeZ
end

-- the towers there are, and the room between two

--pandaro (orders 34, 35, 44, 45): a tower defID of the layer goes at x, z only if no tower of ours, built, under way or
--that another builder of ours (not builderID) goes to make, is within the range of defID on the layer from there if of
--the same type (SAME_APART of it on the ground G), within TOWER_APART if of another type
function StaticTM:TowerRoom(defID, layer, x, z, builderID)
	local range = (self.ai.armygm.DEFS[defID].RANGE[layer] * (layer == "G" and SAME_APART or 1)) ^ 2
	local apart = TOWER_APART ^ 2
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TOWER_KEY)) do
		local reach = CARD.UNIT.defId == defID and range or apart
		if CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach then
			return false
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

--the towers of level 1 that a builder of type BUILDER makes and that hit the layer, made once for a builder and a layer
function StaticTM:towersOf(BUILDER, layer)
	local BY_LAYER = self.TOWERS[BUILDER.defId] or {}
	self.TOWERS[BUILDER.defId] = BY_LAYER
	local LIST = BY_LAYER[layer]
	if LIST then
		return LIST
	end
	LIST = {}
	local UNITS = self.ai.armygm.UNITS
	for _, name in ipairs(BUILDER.BUILDS) do
		local UNIT = UNITS[name] ---@type table?
		local tower = UNIT and UNIT.isImmobile and UNIT.category == TOWER_KEY and UNIT.techLevel < 2
		local plasma = tower and not PLASMA_ON and (UNIT.RANGE.G or 0) >= PLASMA_RANGE
		if UNIT and tower and not plasma and UNIT.DPS[layer] > 0 and UNIT.RANGE[layer] > 0 then
			LIST[#LIST + 1] = UNIT.defId
		end
	end
	BY_LAYER[layer] = LIST
	return LIST
end

--the towers of towersOf by their metal cost, the cheapest first (of two, the lowest def ID); once a builder and a layer,
--with a line [SGO tactic] towers. Of an advanced builder (order 48) the tower of level 2 of its side too
--(FactionLists.t2tower), if it builds it and hits the layer; on the layer of the air its flak (flakOf)
function StaticTM:byCost(BUILDER, layer)
	local BY_LAYER = self.BY_COST[BUILDER.defId] or {}
	self.BY_COST[BUILDER.defId] = BY_LAYER
	if BY_LAYER[layer] then
		return BY_LAYER[layer]
	end
	local DEFS, ALL, NAMES = self.ai.armygm.DEFS, {}, {}
	for n, defId in ipairs(self:towersOf(BUILDER, layer)) do
		ALL[n] = defId
	end
	local FACTION = FactionLists[BUILDER.side] ---@type FactionList?
	local T2 = FACTION and (BUILDER.techLevel or 1) >= 2 and self.ai.armygm.UNITS[FACTION.t2tower] ---@type table?
	local builds = false
	for _, name in ipairs(T2 and BUILDER.BUILDS or {}) do
		builds = builds or name == FACTION.t2tower
	end
	if builds and T2.DPS[layer] > 0 and T2.RANGE[layer] > 0 then
		ALL[#ALL + 1] = T2.defId
	end
	local flak = layer == "A" and self:flakOf(BUILDER)
	if flak then
		ALL[#ALL + 1] = flak.defId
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
	return BY_LAYER[layer]
end

shard_include("static_vote")
shard_include("static_big")
shard_include("static_air")
