--what the vote of order 154 (static_light.lua) would take for a static, beside the tower that Vote gave it: the black box
--only, no choice reads it (order 154, pandaro). Methods of StaticTM (static_tm.lua).
--Every tower of the classes of a static but the heavy ones while another is under way (heavyBlocked), in the candidates of
--Vote by the longest range of these; neither the balance nor the income leaves one out.
--  vote     need * place * safe (safePart) * economy
--  need     1 - the product of (1 - how much it is needed * how much the tower covers it: the item of Vote) of four:
--    breach   1
--    choke    the open chokes over the ones of the lane (chokeNeed)
--    tread    the traffic of the enemy on the cells of our section not covered over the one on all of them
--    mex      our extractors and geothermals red and not covered over all the red ones
--  place    the mean of ahead (twice ControlAM:Advance) and apart; of a heavy one of fort and nano too
--  economy  of a heavy one the part of the income it asks (incomePart), 1 at most; 1 of the others

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetTimerMicros, spDiffTimers = Spring.GetTimerMicros, Spring.DiffTimers

function StaticTM:initShadow()
	self.SHADOW = {} ---@type table[] the pairs of the last shadowVote, the best first, reused
	self.SHADOW_ECONOMY = {} ---@type table<integer, number> by tower, of a shadowVote: its economy, 0 if not voted
end

local function needOf(self, V)
	local open = (1 - V.breach) * (1 - self:chokeNeed() * V.choke)
	return 1 - open * (1 - self.treadNeed * V.tread) * (1 - self.mexNeed * V.mex)
end

--the pairs in SHADOW, not sorted: how many; and the one of the tower defID in the cell of NOW
function StaticTM:shadowPairs(builder, NOW)
	local ai, ALL, ECONOMY, SHADOW = self.ai, self:byCost(builder.UNIT, "G"), self.SHADOW_ECONOMY, self.SHADOW
	local grid, DEFS, FORT = ai.gridgm, ai.armygm.DEFS, self.VOTE_FORT
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	local longest, blocked = 0, self:heavyBlocked()
	for _, defID in ipairs(ALL) do
		local class = self:classOf(defID)
		local out = class == "light" or class == "heavy" and blocked
		ECONOMY[defID] = out and 0 or class == "heavy" and self:incomePart(DEFS[defID]) or 1
		longest = out and longest or math.max(longest, Toolbox.GuardRange(DEFS[defID]))
	end
	self:candidates(longest)
	local fortMost, count, TODAY = 0, 0, nil ---@type number, integer, table?
	for _, i in ipairs(self.VOTE_CELLS) do
		FORT[i] = self:fortMetal(grid.CELLS[i].POS.x, grid.CELLS[i].POS.z)
		fortMost = math.max(fortMost, FORT[i])
	end
	for _, i in ipairs(self.VOTE_CELLS) do
		local x, z = grid.CELLS[i].POS.x, grid.CELLS[i].POS.z
		local p, safe, nano = ai.controlam:Advance(i) or 0, self:safePart(x, z), self:nanoItem(x, z)
		local fort, inWater = fortMost > 0 and FORT[i] / fortMost or 0, spGetGroundHeight(x, z) < 0
		for _, landID in ipairs(ALL) do
			if ECONOMY[landID] > 0 then
				local defID = inWater and ai.builderstm:DefAt(builder, landID, x, z) or landID
				local UNIT = DEFS[defID]
				local range, wet = Toolbox.GuardRange(UNIT), (UNIT.RANGE.G or 0) <= 0
				count = count + 1
				local V = SHADOW[count] or {}
				SHADOW[count] = V
				V.i, V.defID, V.cost, V.distance = i, defID, UNIT.metalCost, (x - builderX) ^ 2 + (z - builderZ) ^ 2
				V.p, V.safe, V.economy, V.fort = p, safe, ECONOMY[landID], fort
				V.breach, V.choke = self:breachItem(x, z, range, wet), self:chokeItem(x, z, range, wet)
				V.tread, V.mex = self:treadItem(x, z, range, wet), self:mexItem(x, z, range, wet)
				local place = 2 * p + self:apartItem(x, z, defID, range)
				place = self:classOf(landID) == "heavy" and (place + fort + nano) / 4 or place / 2
				V.score = needOf(self, V) * place * safe * V.economy
				TODAY = i == NOW.i and defID == NOW.defID and V or TODAY
			end
		end
	end
	return count, TODAY
end

--after LineTower gave the static NOW, a pair of VOTES: the best pair of the new vote in a cell that the builder may make and
--safe for it, as LineTower asks; if it has a free place is not asked, that would promise it.
--"[SGO bb] <frame> <team> staticvote unit=12 post=static now=armbeamer class=medium cell=812 vote=0.310 new=armhlt
--new_class=heavy new_cell=813 new_vote=0.420 line=1.00 breach=1 choke=0.40 middle=0.85 fort=0.00 near=1.00 nano=1 tread=0.50
--mex=1 apart=1.00 away=0.80 need_breach=1 need_choke=0.50 need_tread=0.60 need_mex=0.25 p=0.43 safe=0.70 economy=1.00
--new_economy=0.90 pairs=120 ms=3.10": the two towers with their new votes (new=- if none is over 0); of the one of now the eleven
--items of Vote (fort over the candidates of here), the four needs, the part of the way to the enemy (ControlAM:Advance)
function StaticTM:shadowVote(builder, NOW)
	local start, DEFS, LEFT = spGetTimerMicros(), self.ai.armygm.DEFS, self.VOTE_LEFT
	local count, TODAY = self:shadowPairs(builder, NOW)
	Utility.Sort(self.SHADOW, count, StaticTM.Better)
	local NEW = nil ---@type table?
	for n = 1, count do
		local V = self.SHADOW[n]
		local POS = self.ai.gridgm.CELLS[V.i].POS
		if NEW or V.score <= 0 then
			break
		elseif not LEFT[V.i] then
			local may = self.ai.builderstm:mayDefend(builder, V.defID, POS.x, POS.z)
			if may and self.ai.controlam:SafeTo(builder.UNIT, builder.id, POS.x, POS.z) then
				NEW = V
			else
				LEFT[V.i] = true
			end
		end
	end
	local text = "unit=%d post=%s now=%s class=%s cell=%d vote=%.3f new=%s new_class=%s new_cell=%d new_vote=%.3f"
		.. " line=%.2f breach=%d choke=%.2f middle=%.2f fort=%.2f near=%.2f nano=%d tread=%.2f mex=%d apart=%.2f away=%.2f"
		.. " need_breach=1 need_choke=%.2f need_tread=%.2f need_mex=%.2f p=%.2f safe=%.2f economy=%.2f new_economy=%.2f"
		.. " pairs=%d ms=%.2f"
	text = string.format(
		text,
		builder.id,
		StaticTM.PostOf(builder),
		DEFS[NOW.defID].name,
		self:classOf(NOW.defID) or "-",
		NOW.i,
		TODAY and TODAY.score or 0,
		NEW and DEFS[NEW.defID].name or "-",
		NEW and self:classOf(NEW.defID) or "-",
		NEW and NEW.i or 0,
		NEW and NEW.score or 0,
		NOW.line,
		NOW.breach,
		NOW.choke,
		NOW.middle,
		TODAY and TODAY.fort or NOW.fort,
		NOW.near,
		NOW.nano,
		NOW.tread,
		NOW.mex,
		NOW.apart,
		NOW.away,
		self:chokeNeed(),
		self.treadNeed,
		self.mexNeed,
		TODAY and TODAY.p or 0,
		TODAY and TODAY.safe or 0,
		TODAY and TODAY.economy or 0,
		NEW and NEW.economy or 0,
		count,
		spDiffTimers(spGetTimerMicros(), start, true, true)
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "staticvote", text)
end
