--the vote of the light tower of who expands and of the commander with the army, and of the popup of who expands of level 2
--(order 154, pandaro), in place of Vote: methods of StaticTM (static_tm.lua), for LineTower with the tower of who expands
--(expanderTower), PairTower and AreaTower. Not for the tower of the place won (PushTower) nor for a static: static_vote.lua.
--The cells are the ones of Vote (candidates), one tower each, or its twin in the water.
--  vote   need * place * safe; under LIGHT_LEAST no tower, and the builder does another job
--  need   1 - (1 - breach) * (1 - choke * the open chokes over the ones of the lane); breach and choke are the items of Vote
--  place  the mean of ahead, twice ControlAM:Advance (0 at our base, 1 half way, 2 at theirs), near the builder, over the
--         farthest candidate, and apart (apartItem)
--  safe   1 - the metal of the enemies known that may fire there over ours (balanceAt), 0 at least
--A cell with no need is not voted, and nothing else of it is counted

local LIGHT_VOTE = 1 --@tune 0 1 1: on; off the tower is the one of Vote, that covers something
local LIGHT_LEAST = 0.2 --@tune 0.05 0.5 the vote under which no tower is made

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight

function StaticTM:initLight()
	self.LIGHT_VOTE, self.LIGHT_LEAST = LIGHT_VOTE > 0, LIGHT_LEAST ---@type boolean, number
	self.voteLight = false ---@type boolean the last vote is of LightVote
	self.lightAsk = "-" ---@type string who asked it, for its line
end

function StaticTM:chokeNeed() --the part of the chokes of our lane that is open, by the last look (CHOKES)
	local CHOKES = self.CHOKES
	return CHOKES.inLane > 0 and CHOKES.count / CHOKES.inLane or 0
end

function StaticTM:safePart(x, z) --1 with no enemy that may fire at x, z, 0 with as much metal as ours or more
	return math.max(0, 1 - self:balanceAt(x, z))
end

--the vote of who expands for its own tower defID: LightVote, or Vote with LIGHT_VOTE off. How many pairs of VOTES may be
--made, the best first. ask, for the black box: line, hole (LineTower, urgent), pair, area
function StaticTM:OwnVote(builder, defID, ask)
	if self.LIGHT_VOTE then
		return self:LightVote(builder, defID, ask)
	end
	return self:Vote(builder, defID)
end

--the vote (see the top) in VOTES, the best first: how many of the voteCount voted are not under LIGHT_LEAST
function StaticTM:LightVote(builder, defID, ask)
	self.voteCount, self.voteStrong, self.voteLight, self.lightAsk, self.nearFar = 0, 0, true, ask, 0
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	local here = builderX and self.ai.gridgm:RawPosToIndex(builderX, builderZ)
	if not here then
		return 0
	end
	self.BREACH = self.ai.staticam:OpenBreach(self.teamId)
	self.CHOKES = self.ai.staticam:OpenChokes(self.teamId)
	local made = 0
	if self.BREACH.count + self.CHOKES.count > 0 then
		self:ownTowers(builder.id)
		self:lookFree(builder)
		self:candidates(Toolbox.GuardRange(self.ai.armygm.DEFS[defID]))
		self:lightPairs(builder, defID, builderX, builderZ, here)
		Utility.Sort(self.VOTES, self.voteCount, StaticTM.Better)
		while made < self.voteCount and self.VOTES[made + 1].vote >= self.LIGHT_LEAST do
			made = made + 1
		end
	end
	if made == 0 then
		self:lightLine("low", self.voteCount > 0 and self.VOTES[1] or nil, builder, defID)
	end
	return made
end

function StaticTM:lightPairs(builder, landID, builderX, builderZ, here) --the candidates with a need in VOTES, not sorted
	local grid, DEFS, controlam = self.ai.gridgm, self.ai.armygm.DEFS, self.ai.controlam
	local VOTES, count, nearFar, chokeNeed = self.VOTES, 0, 0, self:chokeNeed()
	local BX, BZ = grid:IndexToGrid(here)
	for _, i in ipairs(self.VOTE_CELLS) do
		local x, z = grid.CELLS[i].POS.x, grid.CELLS[i].POS.z
		local X, Z = grid:IndexToGrid(i)
		local fromBuilder = math.sqrt((X - BX) ^ 2 + (Z - BZ) ^ 2) * grid.gridSize
		nearFar = math.max(nearFar, fromBuilder)
		local defID = spGetGroundHeight(x, z) < 0 and self.ai.builderstm:DefAt(builder, landID, x, z) or landID
		local UNIT = DEFS[defID]
		local range, wet = Toolbox.GuardRange(UNIT), (UNIT.RANGE.G or 0) <= 0
		local breach, choke = self:breachItem(x, z, range, wet), self:chokeItem(x, z, range, wet)
		local need = 1 - (1 - breach) * (1 - choke * chokeNeed)
		if need > 0 then
			count = count + 1
			local V = VOTES[count] or {}
			VOTES[count] = V
			V.i, V.defID, V.cost = i, defID, UNIT.metalCost
			V.distance, V.fromBuilder = (x - builderX) ^ 2 + (z - builderZ) ^ 2, fromBuilder
			V.breach, V.choke, V.need = breach, choke, need
			V.ahead, V.apart = 2 * (controlam:Advance(i) or 0), self:apartItem(x, z, defID, range)
			V.safe = self:safePart(x, z)
			self.voteStrong = self.voteStrong + (V.safe > 0 and 0 or 1)
		end
	end
	for n = 1, count do
		local V = VOTES[n]
		V.near = StaticTM.NearItem(V.fromBuilder, nearFar)
		V.place = (V.ahead + V.near + V.apart) / 3
		V.vote = V.need * V.place * V.safe
		V.score = V.vote
	end
	self.voteCount, self.nearFar = count, nearFar
end

-- the black box

--"[SGO bb] <frame> <team> lightvote event=made ask=pair unit=20 post=expansion def=armllt cell=812 vote=0.412 need=1.00
--place=0.55 safe=0.75 breach=1 choke=0.40 choke_need=0.50 ahead=0.80 near=0.60 apart=1.00 open=2 lane=4 breach_cells=3
--near_far=900 voted=24": a tower of LightVote chosen (made), or its best vote under LIGHT_LEAST (low; cell 0 with no cell
--voted: nothing open, or no candidate that covers it). ask: see OwnVote; open and lane, the chokes; voted, the cells with a
--need
function StaticTM:lightLine(event, V, builder, defID)
	if not DebugGM.BLACKBOX then
		return
	end
	local text = "event=%s ask=%s unit=%d post=%s def=%s cell=%d vote=%.3f need=%.2f place=%.2f safe=%.2f breach=%d"
		.. " choke=%.2f choke_need=%.2f ahead=%.2f near=%.2f apart=%.2f open=%d lane=%d breach_cells=%d near_far=%d voted=%d"
	text = string.format(
		text,
		event,
		self.lightAsk,
		builder.id,
		StaticTM.PostOf(builder),
		self.ai.armygm.DEFS[V and V.defID or defID].name,
		V and V.i or 0,
		V and V.vote or 0,
		V and V.need or 0,
		V and V.place or 0,
		V and V.safe or 0,
		V and V.breach or 0,
		V and V.choke or 0,
		self:chokeNeed(),
		V and V.ahead or 0,
		V and V.near or 0,
		V and V.apart or 0,
		self.CHOKES.count,
		self.CHOKES.inLane,
		self.BREACH.count,
		self.nearFar,
		self.voteCount
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "lightvote", text)
end

--the pair n of LightVote chosen: the line towervote with the fields that this vote has (not line, middle, fort, nano,
--tread, mex, away, bold, tie, line_far, away_far; no line towersmall, that is made of those), and the line lightvote
function StaticTM:lightChosen(n, count, urgent, builder)
	local DEFS, V = self.ai.armygm.DEFS, self.VOTES[n]
	local SECOND = count >= 2 and self.VOTES[n == 1 and 2 or 1] ---@type table|false
	local second = SECOND and string.format("%s:%d:%.2f", DEFS[SECOND.defID].name, SECOND.i, SECOND.vote) or "-"
	local text = "def=%s class=%s cell=%d breach=%d choke=%.2f near=%.2f balance=%.2f apart=%.2f post=%s vote=%.2f"
		.. " urgent=%s second=%s near_far=%d"
	text = string.format(
		text,
		DEFS[V.defID].name,
		self:classOf(V.defID) or "-",
		V.i,
		V.breach,
		V.choke,
		V.near,
		1 - V.safe,
		V.apart,
		StaticTM.PostOf(builder),
		V.vote,
		tostring(urgent),
		second,
		self.nearFar
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "towervote", text)
	self:lightLine("made", V, builder, V.defID)
end
