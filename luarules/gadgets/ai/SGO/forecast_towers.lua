--which pair of a cell and a tower a smaller vote would take (order 149 bis, pandaro), methods of ForecastTM: the black box only, no
--choice reads it. The small vote is the two items that, in 423 games, go with what a tower does for its metal: middle (toward the
--middle of the way to the enemy, StaticTM.MiddleBold) and how close the enemy is, the item away turned over (1 - away)

local CLASSES = { "light", "medium", "popup", "heavy" } ---@type string[]
local BEST = {} ---@type table<string, table?> class -> the best pair of the small vote, reused

local function small(V)
	return V.middle + 1 - V.away
end

local function placeText(DEFS, grid, V) --"def:x:z:range:vote:small:balance", or - with none
	if not V then
		return "-"
	end
	local POS, UNIT = grid.CELLS[V.i].POS, DEFS[V.defID]
	local text = "%s:%d:%d:%d:%.2f:%.2f:%.2f"
	return string.format(text, UNIT.name, POS.x, POS.z, Toolbox.GuardRange(UNIT), V.vote, small(V), V.balance)
end

--after a tower is chosen, the pair n of the count of StaticTM.VOTES (voteLine): "[SGO bb] <frame> <team> towersmall post=static
--now=armllt:1200:900:430:6.10:1.20:0.00 small=armllt:... light=- medium=... popup=... heavy=... pairs=120 covers=30": the pair
--taken and the best of the small vote, of all and of each class, of the pairs that cover something as the vote wants (StaticTM:covers): the tower,
--the centre of its cell, its range, the two votes and the balance there; how many pairs, and how many of them cover something
function ForecastTM:SmallVote(n, count, post, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local statictm, DEFS, grid = self.ai.statictm, self.ai.armygm.DEFS, self.ai.gridgm
	local VOTES, FIRST, covers = statictm.VOTES, nil, 0 ---@type table[], table?, integer
	for _, class in ipairs(CLASSES) do
		BEST[class] = nil
	end
	for k = 1, count do
		local V = VOTES[k]
		if statictm:covers(V) then
			local vote, class = small(V), statictm:classOf(V.defID) or "-"
			covers = covers + 1
			FIRST = (not FIRST or vote > small(FIRST)) and V or FIRST
			BEST[class] = (not BEST[class] or vote > small(BEST[class])) and V or BEST[class]
		end
	end
	local text = "post=%s now=%s small=%s light=%s medium=%s popup=%s heavy=%s pairs=%d covers=%d"
	text = string.format(
		text,
		post,
		placeText(DEFS, grid, VOTES[n]),
		placeText(DEFS, grid, FIRST),
		placeText(DEFS, grid, BEST.light),
		placeText(DEFS, grid, BEST.medium),
		placeText(DEFS, grid, BEST.popup),
		placeText(DEFS, grid, BEST.heavy),
		count,
		covers
	)
	DebugGM.BB(frame, self.teamId, "towersmall", text)
end
