shard_include("toolbox")
shard_include("faction_lists")
shard_include("utility")
shard_include("debug_gm")

--the armed towers (order 91, pandaro: "everything that is an armed tower is decided in StaticTM: the point to defend,
--which tower"): whether to make one, which one and in what cell. Who builds says "I am here, for this" and has the
--answer: the key of the place promised, the tower and x, z; nil if none. LineTower: on the line (the statics, the
--commander as expander); ExtractorTower: of an extractor, or of the push; AreaTower: of the commander with the army;
--RetreatTower: its one at a retreat; BaseTower: of the opening; Antiair: of the air (static_air.lua). The ones of the
--ground by a vote (static_vote.lua), one big at a time (static_big.lua). PlacementTM finds the exact place in the cell;
--BuildersTM, BuildersB and CommanderB make the tower. It gives no order. Not here: the radars and the nano turrets of
--the front (not armed: builders_static.lua), when the commander and an expander go to a place
StaticTM = class(Module)

local LAB_TOWERS = 1 --@tune 1 2 light laser towers in the cell of the lab, if there is room: else in a cell of the role mix
--the plasma (order 44, pandaro: better not to make it than to make it badly): off, the towers of the ground of level 1
--with a range of PLASMA_RANGE or more (armguard, corpun, legcluster: 1,000) are not towers of a builder (towersOf)
local PLASMA_ON = false
local PLASMA_RANGE = 1000

local spGetUnitPosition = Spring.GetUnitPosition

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
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("StaticTM START")
	self.teamId = self.ai.id ---@type integer
	---@type table<integer, table<string, integer[]>> builder def ID -> layer -> the towers it makes that hit it
	self.TOWERS = {}
	---@type table<integer, table<string, table>> builder def ID -> layer -> ALL, the towers by metal cost, and LIGHT
	self.BY_COST = {}
	self.AA_DONE = {} ---@type table<integer, true?> unit ID -> its line aatower finished is written (order 63)
	self.BIG = {} ---@type table<integer, table?> level -> the big tower of ours started (static_big.lua): id, need, defID
	self:initVote() --static_vote.lua
	self:EchoDebug("StaticTM STOP")
end

-- the answers to who builds

--a tower of the ground on the line by the vote (order 44): the pairs from the best, only the urgent ones with urgent; of
--a pair whose cell the builder may make (mayDefend) and is safe for it at its centre (safeTower, order 43), the free
--place of the cell closest to its centre with room (PlacementTM:PlaceInCell), else the next pair: a cell that is not
--safe or that the builder may not make is left for the other towers too. The key of the place promised, the tower and
--x, z; nil if none. A line towervote. With the
--black box, the sums of the line towertry: reach and unsafe by cell, room and noplace by pair (order 45)
function StaticTM:LineTower(builder, urgent)
	local count = self:Vote(builder)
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
		if not LEFT[i] and (not urgent or self:urgent(V)) then
			local why = nil ---@type string?
			if not builderstm:mayDefend(builder, defID, POS.x, POS.z) then
				LEFT[i], why = true, "reach"
			elseif not builderstm:safeTower(builder, POS.x, POS.z) then
				LEFT[i], why = true, "unsafe"
			else
				placementtm.roomRefused = 0
				local key, x, z = placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, i, "G")
				if key then
					placementtm:Taken()
					self:voteLine(n, count, urgent, builder)
					if bb then
						TRY.made = TRY.made + 1
					end
					return key, defID, x, z
				end
				why = placementtm.roomRefused > 0 and "room" or "noplace"
			end
			if bb then
				TRY[why] = TRY[why] + 1
			end
		end
	end
	return nil
end

--a pair urgent for the first tower of a static: it covers the open breach, or a cell of the section with no defence
function StaticTM:urgent(V)
	return V.breach > 0 or self.VOTE_D[V.i] == 0 and self:CellDefence(V.i) == 0
end

--the tower of the extractor or geothermal at x, z of the pair (BuildersTM:pairStart; order 57, pandaro, in place of the
--group tower): only the LLT, from the cells that cover x, z, by the vote; only if the extractor is red and not covered, or the tower closes an open way
--(breach or choke over 0); the push (pairPush, ahead of the line) always. Of a pair allowed, as LineTower: the builder
--may make it, safe, a free place in the cell: promised, its key, the tower and x, z; nil if none; a line towervote
function StaticTM:ExtractorTower(builder, x, z)
	local builderstm = self.ai.builderstm
	local defID = builderstm.DEFS.llt
	if not defID or not builderstm:builds(builder, defID) or self:bigBlocked(builder, defID) then
		return nil
	end
	self.voteMexX, self.voteMexZ = x, z
	local count = self:Vote(builder, defID)
	self.voteMexX, self.voteMexZ = nil, nil
	local red = self:isRed(x, z) and not self.ai.placementtm:groundCovered(x, z)
	local free = builder.pairPush or red
	local placementtm, grid = self.ai.placementtm, self.ai.gridgm
	for n = 1, count do
		local V = self.VOTES[n]
		local POS = grid.CELLS[V.i].POS
		local allowed = free or V.breach > 0 or V.choke > 0
		if
			allowed
			and builderstm:mayDefend(builder, defID, POS.x, POS.z)
			and builderstm:safeTower(builder, POS.x, POS.z)
		then
			local key, placeX, placeZ = placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, V.i, "G")
			if key then
				placementtm:Taken()
				self:voteLine(n, count, false, builder)
				return key, defID, placeX, placeZ
			end
		end
	end
	return nil
end

--an LLT by the vote in the area of the commander (order 59): the pairs from the best (Vote, only the LLT) of the cells
--whose middle is within radius of x, z (order 60: the others never voted, addCell); as LineTower, a cell it may make
--(mayDefend), safe (safeTower), where it may work (CommanderB:mayWork), with a free place (PlacementTM:PlaceInCell):
--promised, its key, the tower and x, z; nil if none; a line towervote
function StaticTM:AreaTower(builder, x, z, radius)
	local placementtm, grid = self.ai.placementtm, self.ai.gridgm
	local builderstm = self.ai.builderstm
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
		local may = builder:mayWork(POS.x, POS.z) and builderstm:mayDefend(builder, defID, POS.x, POS.z)
		if may and builderstm:safeTower(builder, POS.x, POS.z) then
			local key, placeX, placeZ = placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, i, "G")
			if key then
				placementtm:Taken()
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
		local tower = UNIT and UNIT.isImmobile and UNIT.category == "turret" and UNIT.techLevel < 2
		local plasma = tower and not PLASMA_ON and (UNIT.RANGE.G or 0) >= PLASMA_RANGE
		if UNIT and tower and not plasma and UNIT.DPS[layer] > 0 and UNIT.RANGE[layer] > 0 then
			LIST[#LIST + 1] = UNIT.defId
		end
	end
	BY_LAYER[layer] = LIST
	return LIST
end

--order 25: the tower of level 1 of a kind that a builder of type BUILDER makes on the layer, for the jobs of the static
--(BuildersTM:staticJob, the role support of STAI); of its towers on the layer by their metal cost (byCost): cheapest the
--first, middle the second, heavy the one before the last, dearest the last; light the best of CompositionTM:bestTower among all but
--the two dearest (all with three or fewer). nil if none
function StaticTM:TowerOf(BUILDER, layer, kind)
	local BY = self:byCost(BUILDER, layer)
	local ALL, n = BY.ALL, #BY.ALL
	if n == 0 then
		return nil
	elseif kind == "light" then
		return (self.ai.compositiontm:bestTower(BY.LIGHT, layer))
	elseif kind == "cheapest" then
		return ALL[1]
	elseif kind == "middle" then
		return ALL[math.min(2, n)]
	elseif kind == "heavy" then
		return ALL[math.max(n - 1, 1)]
	end
	return ALL[n]
end

--the towers of towersOf by their metal cost, the cheapest first (of two, the lowest def ID), and the light ones; once a
--builder and a layer, with a line [SGO tactic] towers. Of an advanced builder (order 48) the tower of level 2 of its
--side too (FactionLists.t2tower), if it builds it and hits the layer: only here, so that towersOf and ChooseTower, of the
--orders and of the defence of the points, stay of level 1
function StaticTM:byCost(BUILDER, layer)
	local BY_LAYER = self.BY_COST[BUILDER.defId] or {}
	self.BY_COST[BUILDER.defId] = BY_LAYER
	if BY_LAYER[layer] then
		return BY_LAYER[layer]
	end
	local DEFS, ALL, LIGHT, NAMES = self.ai.armygm.DEFS, {}, {}, {}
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
	table.sort(ALL, function(a, b)
		local costA, costB = DEFS[a].metalCost, DEFS[b].metalCost
		return costA < costB or costA == costB and a < b
	end)
	for n, defId in ipairs(ALL) do
		LIGHT[n] = (#ALL <= 3 or n <= #ALL - 2) and defId or nil
		NAMES[n] = DEFS[defId].name
	end
	BY_LAYER[layer] = { ALL = ALL, LIGHT = LIGHT }
	if DebugGM.LINES.tactic then
		local text = "[SGO tactic] team=%d towers builder=%s layer=%s by_cost=%s light=%d"
		Spring.Echo(string.format(text, self.ai.id, BUILDER.name, layer, table.concat(NAMES, ","), #LIGHT))
	end
	return BY_LAYER[layer]
end

shard_include("static_vote")
shard_include("static_big")
shard_include("static_air")
