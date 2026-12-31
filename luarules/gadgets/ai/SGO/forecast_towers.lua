--which pair of a cell and a tower two smaller votes would take (order 149 bis, pandaro), methods of ForecastTM: the black box only, no
--choice reads it. What goes with the damage of a tower for its metal, in 150 games on Comet and 92 on as many maps:
--  small   the light ones above all: the two items middle (toward the middle of the way to the enemy, StaticTM.MiddleBold) and how close
--          the enemy is, the item away turned over (1 - away)
--  passed  the ones of level 2 above all: the metal of the enemy that has passed in the cells in range of the place, as StaticAM
--          counts it, halved every five minutes (TrafficMetal)

local CLASSES = { "light", "medium", "popup", "heavy" } ---@type string[]
local SMALL, PASSED = {}, {} ---@type table<string, table?>, table<string, table?> class -> the best pair of the vote, reused
local METAL = {} ---@type table<integer, number> pair of VOTES -> what has passed in its range, reused

local function small(V)
	return V.middle + 1 - V.away
end

--the metal that has passed in the cells whose centre is within range of the centre of the cell i
function ForecastTM:passedIn(i, range)
	local staticam, CELLS, metal = self.ai.staticam, self.ai.gridgm.CELLS, 0
	local POS = CELLS[i].POS
	for _, hot in ipairs(staticam.HOT) do
		local AT = CELLS[hot].POS
		if Toolbox.DistanceSquared(POS.x, POS.z, AT.x, AT.z) <= range * range then
			metal = metal + staticam:TrafficMetal(hot)
		end
	end
	return metal
end

function ForecastTM:placeText(k) --"def:x:z:range:vote:small:passed:balance" of the pair k of the vote, or - with none
	local V = k and self.ai.statictm.VOTES[k]
	if not V then
		return "-"
	end
	local POS, UNIT = self.ai.gridgm.CELLS[V.i].POS, self.ai.armygm.DEFS[V.defID]
	local text = "%s:%d:%d:%d:%.2f:%.2f:%d:%.2f"
	return string.format(text, UNIT.name, POS.x, POS.z, Toolbox.GuardRange(UNIT), V.vote, small(V), METAL[k], V.balance)
end

--after a tower is chosen, the pair n of the count of StaticTM.VOTES (voteLine): "[SGO bb] <frame> <team> towersmall post=static
--now=armllt:1200:900:430:6.10:1.20:300:0.00 light=- medium=... popup=... heavy=... plight=- pmedium=... ppopup=... pheavy=...
--pairs=120 covers=30": the pair taken; the best of the vote small of each class, and with a p the ones of the vote passed (- where nothing
--has passed), among the pairs that cover something as the vote wants (StaticTM:covers): the tower, the centre of its cell, its range, the three votes
--and the balance there; how many pairs, and how many of them cover something
function ForecastTM:SmallVote(n, count, post, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local statictm, DEFS, covers = self.ai.statictm, self.ai.armygm.DEFS, 0
	local VOTES = statictm.VOTES
	for _, class in ipairs(CLASSES) do
		SMALL[class], PASSED[class] = nil, nil
	end
	for k = 1, count do
		local V = VOTES[k]
		METAL[k] = 0
		if k == n or statictm:covers(V) then
			METAL[k] = self:passedIn(V.i, Toolbox.GuardRange(DEFS[V.defID]))
			local class = statictm:classOf(V.defID) or "-"
			local best, most = SMALL[class], PASSED[class]
			covers = covers + 1
			SMALL[class] = (not best or small(V) > small(VOTES[best])) and k or best
			PASSED[class] = METAL[k] > (most and METAL[most] or 0) and k or most
		end
	end
	local text =
		"post=%s now=%s light=%s medium=%s popup=%s heavy=%s plight=%s pmedium=%s ppopup=%s pheavy=%s pairs=%d covers=%d"
	text = string.format(
		text,
		post,
		self:placeText(n),
		self:placeText(SMALL.light),
		self:placeText(SMALL.medium),
		self:placeText(SMALL.popup),
		self:placeText(SMALL.heavy),
		self:placeText(PASSED.light),
		self:placeText(PASSED.medium),
		self:placeText(PASSED.popup),
		self:placeText(PASSED.heavy),
		count,
		covers
	)
	DebugGM.BB(frame, self.teamId, "towersmall", text)
end
