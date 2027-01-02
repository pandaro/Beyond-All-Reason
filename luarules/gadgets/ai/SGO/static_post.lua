--the vote of the towers of a static, of level 1 and 2 (medium, popup, heavy), and of who expands without a tower of its own
--(orders 154 and 155, pandaro), in place of Vote: methods of StaticTM (static_tm.lua), for LineTower. The cells are the
--ones of Vote (candidates), by the longest range of these towers; every one of its classes but the light, the heavy ones
--not while another is under way (heavyBlocked). Neither the balance nor the income leaves one out, no vote is too low:
--only at 0 no tower, and the builder does another job.
--  vote     need * place * safe (safePart) * economy
--  need     1 - the product of (1 - how much it is needed * how much the tower covers it: the item of Vote) of four:
--    breach   1
--    choke    the open chokes over the ones of the lane (chokeNeed)
--    tread    the traffic of the enemy on the cells of our section not covered over the one on all of them
--    mex      our extractors and geothermals red and not covered over all the red ones
--  place    the mean of ahead (twice ControlAM:Advance) and apart; of a heavy one of fort and nano too
--  economy  of a heavy one the part of the income it asks (incomePart), 1 at most; 1 of the others
--A cell with no need or not safe is not voted, and nothing else of it is counted

local STATIC_VOTE = 1 --@tune 0 1 1: on; off the tower is the one of Vote, that covers something

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetTimerMicros, spDiffTimers = Spring.GetTimerMicros, Spring.DiffTimers

function StaticTM:initPost()
	self.STATIC_VOTE = STATIC_VOTE > 0 ---@type boolean
	self.voteStatic = false ---@type boolean the last vote is of StaticVote
	self.VOTE_ECONOMY = {} ---@type table<integer, number> by tower, of a StaticVote: its economy, 0 if not voted
	self.staticMs = 0 ---@type number the milliseconds of the last StaticVote, with the black box
end

local function needOf(self, V)
	local open = (1 - V.breach) * (1 - self:chokeNeed() * V.choke)
	return 1 - open * (1 - self.treadNeed * V.tread) * (1 - self.mexNeed * V.mex)
end

--the vote (see the top) in VOTES, the best first: how many, all over 0
function StaticTM:StaticVote(builder)
	local start = DebugGM.BLACKBOX and spGetTimerMicros()
	self.voteCount, self.voteStrong, self.voteLight, self.voteStatic = 0, 0, false, true
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not builderX then
		return 0
	end
	local ALL, ECONOMY, DEFS = self:byCost(builder.UNIT, "G"), self.VOTE_ECONOMY, self.ai.armygm.DEFS
	local longest, heavies, blocked = 0, false, self:heavyBlocked()
	for _, defID in ipairs(ALL) do
		local class = self:classOf(defID)
		local heavy = class == "heavy"
		ECONOMY[defID] = (class == "light" or heavy and blocked) and 0 or heavy and self:incomePart(DEFS[defID]) or 1
		if ECONOMY[defID] > 0 then
			longest, heavies = math.max(longest, Toolbox.GuardRange(DEFS[defID])), heavies or heavy
		end
	end
	if longest > 0 then
		self.BREACH = self.ai.staticam:OpenBreach(self.teamId)
		self.CHOKES = self.ai.staticam:OpenChokes(self.teamId)
		self:treadCells()
		self:redExtractors()
		if self.BREACH.count + self.CHOKES.count + self.treadCount + self.mexCount > 0 then
			self:ownTowers(builder.id)
			self:lookFree(builder)
			self:candidates(longest)
			self.voteCount = self:staticPairs(builder, ALL, heavies, builderX, builderZ)
			Utility.Sort(self.VOTES, self.voteCount, StaticTM.Better)
		end
	end
	if start then
		local TRY = self.TOWER_TRY
		self.staticMs = spDiffTimers(spGetTimerMicros(), start, true, true)
		TRY.staticCalls, TRY.staticMs = TRY.staticCalls + 1, TRY.staticMs + self.staticMs
	end
	return self.voteCount
end

function StaticTM:staticPairs(builder, ALL, heavies, builderX, builderZ) --the pairs over 0 in VOTES, not sorted: how many
	local ai, ECONOMY, VOTES, FORT = self.ai, self.VOTE_ECONOMY, self.VOTES, self.VOTE_FORT
	local grid, DEFS, fortMost, count = ai.gridgm, ai.armygm.DEFS, 0, 0
	for _, i in ipairs(heavies and self.VOTE_CELLS or {}) do
		FORT[i] = self:fortMetal(grid.CELLS[i].POS.x, grid.CELLS[i].POS.z)
		fortMost = math.max(fortMost, FORT[i])
	end
	for _, i in ipairs(self.VOTE_CELLS) do
		local x, z = grid.CELLS[i].POS.x, grid.CELLS[i].POS.z
		local inWater, safe, ahead, nano = spGetGroundHeight(x, z) < 0, nil, nil, nil ---@type boolean, number?, number?, number?
		for _, landID in ipairs(ALL) do
			if ECONOMY[landID] > 0 and safe ~= 0 then
				local defID = inWater and ai.builderstm:DefAt(builder, landID, x, z) or landID
				local UNIT = DEFS[defID]
				local range, wet = Toolbox.GuardRange(UNIT), (UNIT.RANGE.G or 0) <= 0
				local V = VOTES[count + 1] or {}
				VOTES[count + 1] = V
				V.breach, V.choke = self:breachItem(x, z, range, wet), self:chokeItem(x, z, range, wet)
				V.tread, V.mex = self:treadItem(x, z, range, wet), self:mexItem(x, z, range, wet)
				V.need = needOf(self, V)
				if V.need > 0 and not safe then
					safe, ahead = self:safePart(x, z), 2 * (ai.controlam:Advance(i) or 0)
					self.voteStrong = self.voteStrong + (safe > 0 and 0 or 1)
				end
				if V.need > 0 and safe > 0 then
					V.i, V.defID, V.cost = i, defID, UNIT.metalCost
					V.distance = (x - builderX) ^ 2 + (z - builderZ) ^ 2
					V.ahead, V.apart, V.safe, V.economy =
						ahead, self:apartItem(x, z, defID, range), safe, ECONOMY[landID]
					V.fort, V.nano, V.place = 0, 0, (V.ahead + V.apart) / 2
					if self:classOf(landID) == "heavy" then
						nano = nano or self:nanoItem(x, z)
						V.fort, V.nano = fortMost > 0 and FORT[i] / fortMost or 0, nano
						V.place = (V.ahead + V.apart + V.fort + V.nano) / 4
					end
					V.vote = V.need * V.place * V.safe * V.economy
					V.score = V.vote
					count = count + (V.vote > 0 and 1 or 0)
				end
			end
		end
	end
	return count
end

-- the black box

local ITEMS = "def=%s class=%s cell=%d vote=%.3f need=%.2f place=%.2f safe=%.2f economy=%.2f breach=%d choke=%.2f"
	.. " tread=%.2f mex=%d ahead=%.2f apart=%.2f fort=%.2f nano=%d"
local HEAVY_ITEMS = ITEMS:gsub("(%w+)=", "heavy_%1=")

local function itemsText(self, text, V)
	return string.format(
		text,
		self.ai.armygm.DEFS[V.defID].name,
		self:classOf(V.defID) or "-",
		V.i,
		V.vote,
		V.need,
		V.place,
		V.safe,
		V.economy,
		V.breach,
		V.choke,
		V.tread,
		V.mex,
		V.ahead,
		V.apart,
		V.fort,
		V.nano
	)
end

--the pair n of StaticVote chosen: the line towervote with the fields that this vote has (not line, middle, near, away, bold,
--tie, the metres; no line towersmall), and
--"[SGO bb] <frame> <team> staticvote unit=12 post=static urgent=no n=1 voted=40 need_choke=0.50 need_tread=0.60
--need_mex=0.25 ms=3.10 def=armbeamer class=medium cell=812 vote=0.310 need=1.00 place=0.55 safe=0.75 economy=1.00 breach=1
--choke=0.40 tread=0.50 mex=1 ahead=0.80 apart=1.00 fort=0.00 nano=0 heavy_def=armhlt ...": the tower chosen with its items
--(fort and nano are 0 but of a heavy one, that alone has them), its place in the votes, the three needs (the one of a breach
--is 1); and the best heavy one not chosen with the same items, whether it could be made there or not: heavy_def=- with none
--voted (one under way, or this builder makes none)
function StaticTM:staticChosen(n, count, urgent, builder)
	local DEFS, V = self.ai.armygm.DEFS, self.VOTES[n]
	local SECOND = count >= 2 and self.VOTES[n == 1 and 2 or 1] ---@type table|false
	local second = SECOND and string.format("%s:%d:%.2f", DEFS[SECOND.defID].name, SECOND.i, SECOND.vote) or "-"
	local text = "def=%s class=%s cell=%d breach=%d choke=%.2f fort=%.2f nano=%d tread=%.2f balance=%.2f mex=%d apart=%.2f"
		.. " post=%s vote=%.2f urgent=%s second=%s"
	text = string.format(
		text,
		DEFS[V.defID].name,
		self:classOf(V.defID) or "-",
		V.i,
		V.breach,
		V.choke,
		V.fort,
		V.nano,
		V.tread,
		1 - V.safe,
		V.mex,
		V.apart,
		StaticTM.PostOf(builder),
		V.vote,
		tostring(urgent),
		second
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "towervote", text)
	local HEAVY = nil ---@type table?
	for k = 1, count do
		if not HEAVY and k ~= n and self:classOf(self.VOTES[k].defID) == "heavy" then
			HEAVY = self.VOTES[k]
		end
	end
	text = "unit=%d post=%s urgent=%s n=%d voted=%d need_choke=%.2f need_tread=%.2f need_mex=%.2f ms=%.2f %s %s"
	text = string.format(
		text,
		builder.id,
		StaticTM.PostOf(builder),
		urgent and "yes" or "no",
		n,
		count,
		self:chokeNeed(),
		self.treadNeed,
		self.mexNeed,
		self.staticMs,
		itemsText(self, ITEMS, V),
		HEAVY and itemsText(self, HEAVY_ITEMS, HEAVY) or "heavy_def=-"
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "staticvote", text)
end
