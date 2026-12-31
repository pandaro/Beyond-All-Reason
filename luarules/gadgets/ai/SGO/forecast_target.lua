--which target the vote for a start would choose if it weighed the exchange expected there too (order 148, pandaro: three
--ways side by side), methods of ForecastTM: the black box only, no choice reads it. At every choice of a target for a start (gather, switch
--while it gathers, start; not on the march), of all the cells voted: the exchange that the army expects there
--(ForecastTM.Lanchester), ours as the start counts it and the enemy that it guesses there over the trust
--(TacticTM:targetWins, guessed). From it one more item of the vote, from 0 to 1 as the others:
--  net    what it gives less what it takes, 0 at least, over the most of the cells voted;
--  swap   the same, in place of the item armed;
--  ratio  what it gives over what it gives and takes; 1 with no enemy.
--The winner of each is the highest among the cells that the army wins and are not ours already, as today (mayTake)
--Then the same three with what is given and taken halfway (ForecastTM.Halfway; order 149, pandaro): halfnet, halfswap, halfratio

local spGetTimerMicros = Spring.GetTimerMicros
local spDiffTimers = Spring.DiffTimers

local WAYS = { "net", "swap", "ratio" } ---@type string[]

function ForecastTM:initTarget()
	--a record for each cell voted, used again: T, ours, theirs, gives, takes (then halfway), wins, votes
	self.VOTE_CELLS = {} ---@type table[]
	self.WAY_TARGET = {} ---@type table a cell as a target, for what it has (KindOf)
end

local function byBase(a, b) --the highest vote without the new item first
	if a.base ~= b.base then
		return a.base > b.base
	end
	return a.T.i < b.T.i
end

--the winner of the way among the first count of CELLS, nil if none, and how many cells have to be counted for it: from the
--highest vote without the new item, till none of the next ones may be over the best even with 1. For net and swap as if
--the most of the cells voted were known
local function winnerOf(way, CELLS, count)
	for n = 1, count do
		local CELL = CELLS[n]
		CELL.base = CELL.T.vote - (way == "swap" and CELL.T.ITEMS.armed or 0)
	end
	table.sort(CELLS, byBase)
	local BEST, best = nil, -math.huge ---@type table?, number
	for n = 1, count do
		local CELL = CELLS[n]
		if CELL.base + 1 <= best then
			return BEST, best, n - 1
		end
		local vote = CELL.base + (way == "ratio" and CELL.ratio or CELL.net)
		if CELL.wins and vote > best then
			BEST, best = CELL, vote
		end
	end
	return BEST, best, count
end

--what each way adds to the vote of the first count of CELLS by what is given and taken there: net, ratio; the most of what is
--given less what is taken
local function weigh(CELLS, count)
	local most = 0
	for n = 1, count do
		most = math.max(most, CELLS[n].gives - CELLS[n].takes)
	end
	for n = 1, count do
		local CELL = CELLS[n]
		CELL.net = most > 0 and math.max(0, CELL.gives - CELL.takes) / most or 0
		CELL.ratio = CELL.theirs > 0 and CELL.gives / math.max(CELL.gives + CELL.takes, 1) or 1
	end
	return most
end

--" netcell=812 netkind=mex+enemy netours=5000 nettheirs=3000 netgives=3000 nettakes=1000 netvote=8.21": of the way, the cell, what
--it has, the two forces, what the army gives and takes there and the vote with the new item; cell 0 with none
function ForecastTM:wayText(way, CELL, vote)
	local text = " %scell=%d %skind=%s %sours=%d %stheirs=%d %sgives=%d %stakes=%d %svote=%.2f"
	local kind = CELL and self.ai.tactictm:targetOf(CELL.T, self.WAY_TARGET).kind or "-"
	CELL = CELL or { T = { i = 0 }, ours = 0, theirs = 0, gives = 0, takes = 0 }
	return string.format(
		text,
		way,
		CELL.T.i,
		way,
		kind,
		way,
		CELL.ours,
		way,
		math.min(CELL.theirs, 999999),
		way,
		CELL.gives,
		way,
		CELL.takes,
		way,
		vote
	)
end

--the choice of now and the one of each way, by what is given and taken in CELLS; before: of the names in the line
function ForecastTM:waysText(before, CELLS, count, NOW)
	local text = self:wayText(before .. "now", NOW, NOW and NOW.T.vote or 0)
	for _, way in ipairs(WAYS) do
		local BEST, best, counted = winnerOf(way, CELLS, count)
		local name = before .. way
		text = text .. self:wayText(name, BEST, BEST and best or 0) .. string.format(" %scount=%d", name, counted)
	end
	return text
end

--"[SGO bb] <frame> <team> targetways event=gather cells=412 wins=35 most=2100 looked=2 ms=8.2 nowcell=... netcell=... netcount=12
--swapcell=... swapcount=14 ratiocell=... ratiocount=9 halfmost=1500 halfnowcell=... halfnetcell=... halfnetcount=12
--halfswapcell=... halfswapcount=14 halfratiocell=... halfratiocount=9": the cells voted, how many of them the army wins, the most of what is given less
--what is taken, how many cells the choice of now looked at, the milliseconds of this line; the choice of now and the one of each way
--(wayText), and how many cells each has to count (winnerOf); the same halfway. T: the target chosen now
function ForecastTM:TargetWays(event, LINE, T, frame)
	local tactictm = self.ai.tactictm
	local VOTED, count, CELLS = tactictm.VOTED, tactictm.votedCount, self.VOTE_CELLS
	if not DebugGM.BLACKBOX or not LINE or count == 0 then
		return
	end
	local start, looked, wins, NOW = spGetTimerMicros(), tactictm.checked, 0, nil ---@type any, integer, integer, table?
	Toolbox.ClearTail(CELLS, count)
	for n = 1, count do
		local CELL = CELLS[n] or {}
		CELLS[n], CELL.T = CELL, VOTED[n]
		CELL.wins = tactictm:mayTake(LINE, CELL.T, true)
		local guess, trust = CELL.T.guess, CELL.T.trust
		CELL.ours = tactictm.READS.target.ours
		CELL.theirs = guess > 0 and (trust > 0 and guess / trust or math.huge) or 0
		if CELL.theirs < math.huge then
			CELL.gives, CELL.takes = ForecastTM.Lanchester(CELL.ours, CELL.theirs)
		else
			CELL.gives, CELL.takes = 0, CELL.ours
		end
		wins = wins + (CELL.wins and 1 or 0)
		NOW = CELL.T.i == T.i and CELL or NOW
	end
	local most = weigh(CELLS, count)
	local text = self:waysText("", CELLS, count, NOW)
	for n = 1, count do
		local CELL = CELLS[n]
		if CELL.theirs < math.huge then
			CELL.gives, CELL.takes = ForecastTM.Halfway(CELL.ours, CELL.theirs)
		else
			CELL.gives, CELL.takes = CELL.ours / 2, CELL.ours
		end
	end
	text = text .. string.format(" halfmost=%d", weigh(CELLS, count)) .. self:waysText("half", CELLS, count, NOW)
	tactictm:targetWins(LINE, T, true) --READS.target is of the target chosen again
	local ms = spDiffTimers(spGetTimerMicros(), start, true, true)
	local head = "event=%s cells=%d wins=%d most=%d looked=%d ms=%.2f"
	DebugGM.BB(frame, self.teamId, "targetways", string.format(head, event, count, wins, most, looked, ms) .. text)
end
