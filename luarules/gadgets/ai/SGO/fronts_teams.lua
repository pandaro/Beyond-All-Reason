--which front each team of the alliance has, methods of FrontsAM (order 156, pandaro): decided here alone, and read by the
--labs and by the line (OfTeam).
--  what a front is worth: the mean of its part of the cells and its part of the metal spots, over all the fronts;
--  its seats: the players of the alliance, of SGO or not, in proportion to it, by the largest remainder; it may have none;
--  who goes there: the vote of a player for a front is one over the distance from its start to the middle of the front,
--  the votes of a player one in all; the seats are given from the highest vote of all down.
--A team of SGO tells the fronts where a lab of its own gets (TeamReaches, LabsTM:labFronts). One whose front is not among
--them takes the closest to it that is, seat or not; the seat that it leaves goes to the first by vote that gets there and
--has not ordered its lab yet, else nobody has it. One that has ordered it (Settles) stays where it is, and the seat that the
--votes give it now is left as the others. What a player not of SGO reaches is not known: it stays where it is, and is called to no seat

function FrontsAM:initTeams()
	self.TEAM_FRONT = {} ---@type table<integer, integer> team of the alliance -> its front (OfTeam)
	self.TEAM_REACHES = {} ---@type table<integer, table<integer, boolean>?> team of SGO -> the fronts where it gets
	self.SETTLED = {} ---@type table<integer, integer?> team of SGO that has ordered its lab -> its front from then on
	self.frontVersion = 0 ---@type integer one more when a team has another front than before
end

function FrontsAM:frontWorth() --the value of every front
	local FRONTS, cells, metals = self.FRONTS, 0, 0
	for _, FRONT in ipairs(FRONTS) do
		cells, metals = cells + FRONT.cells, metals + FRONT.metals
	end
	for _, FRONT in ipairs(FRONTS) do
		local ground = FRONT.cells / cells
		FRONT.value = metals > 0 and (ground + FRONT.metals / metals) / 2 or ground
	end
end

function FrontsAM:frontSeats(players) --the seats of every front
	local ORDER, left = {}, players
	for front, FRONT in ipairs(self.FRONTS) do
		FRONT.seats = math.floor(FRONT.value * players)
		left = left - FRONT.seats
		ORDER[front] = { front = front, rest = FRONT.value * players - FRONT.seats }
	end
	table.sort(ORDER, function(a, b)
		return a.rest > b.rest or a.rest == b.rest and a.front < b.front
	end)
	for n = 1, left do
		local FRONT = self.FRONTS[ORDER[n].front]
		FRONT.seats = FRONT.seats + 1
	end
end

--the votes (team, front, vote) of the teams whose start is known, the highest first; and how many teams they are
function FrontsAM:frontVotes()
	local LIST, count = {}, 0
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		local x, z = self.ai.alliesam:Start(team)
		if x then
			local before, sum = #LIST, 0
			count = count + 1
			for front, FRONT in ipairs(self.FRONTS) do
				local vote = 1 / math.max(1, Toolbox.Distance(x, z, FRONT.x, FRONT.z)) --1 elmo: a start on the middle
				LIST[#LIST + 1], sum = { team = team, front = front, vote = vote }, sum + vote
			end
			for n = before + 1, #LIST do
				LIST[n].vote = LIST[n].vote / sum
			end
		end
	end
	table.sort(LIST, function(a, b)
		if a.vote ~= b.vote then
			return a.vote > b.vote
		end
		return a.team < b.team or a.team == b.team and a.front < b.front
	end)
	return LIST, count
end

--the teams that do not get to their front (see the top), after the seats are given: OF, team -> front, and LEFT, front ->
--seats nobody has, change. Why each one moved: reach, its front is out of reach, or seat, called to the one left
function FrontsAM:moveTeams(LIST, OF, LEFT)
	local REACHES, MOVED, EMPTY = self.TEAM_REACHES, {}, {} ---@type table, table<integer, string>, integer[]
	local function move(team, front, why)
		OF[team], LEFT[front], MOVED[team] = front, LEFT[front] - 1, why
	end
	local function leave(team) --its seat
		EMPTY[#EMPTY + 1] = OF[team]
		LEFT[OF[team]] = LEFT[OF[team]] + 1
	end
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		local front = self.SETTLED[team]
		if front and OF[team] and OF[team] ~= front then
			leave(team)
			move(team, front, "ordered")
		end
	end
	for _, VOTE in ipairs(LIST) do --of a team, its fronts from the closest
		local team, REACH = VOTE.team, REACHES[VOTE.team]
		if REACH and not REACH[OF[team]] and REACH[VOTE.front] and not self.SETTLED[team] then
			leave(team)
			move(team, VOTE.front, "reach")
		end
	end
	for _, front in ipairs(EMPTY) do
		for _, VOTE in ipairs(LIST) do
			local team, REACH = VOTE.team, REACHES[VOTE.team]
			local comes = VOTE.front == front and OF[team] ~= front and REACH and REACH[front]
			if comes and LEFT[front] > 0 and not MOVED[team] and not self.SETTLED[team] then
				move(team, front, "seat")
			end
		end
	end
	return MOVED
end

function FrontsAM:dealFronts(asking) --the front of every team whose start is known, again from nothing
	local LIST, players = self:frontVotes()
	self:frontSeats(players)
	local BEFORE, OF, LEFT = self.TEAM_FRONT, {}, {} ---@type table<integer, integer>, table<integer, integer>, integer[]
	for front, FRONT in ipairs(self.FRONTS) do
		LEFT[front] = FRONT.seats
	end
	for _, VOTE in ipairs(LIST) do
		if not OF[VOTE.team] and LEFT[VOTE.front] > 0 then
			OF[VOTE.team], LEFT[VOTE.front] = VOTE.front, LEFT[VOTE.front] - 1
		end
	end
	local MOVED = self:moveTeams(LIST, OF, LEFT)
	self.TEAM_FRONT = OF
	for team, front in pairs(BEFORE) do
		self.frontVersion = self.frontVersion + (OF[team] ~= front and 1 or 0)
	end
	if not DebugGM.BLACKBOX then
		return
	elseif next(BEFORE) then
		self:moveLines(LIST, BEFORE, MOVED)
	else
		self:seatLines(asking, LIST)
	end
end

--the fronts where a lab of the team gets, front -> true (LabsTM:labFronts); with others than before the fronts are dealt again
function FrontsAM:TeamReaches(team, REACHES)
	local BEFORE, same = self.TEAM_REACHES[team], true
	for front in ipairs(self.FRONTS) do
		same = same and BEFORE ~= nil and BEFORE[front] == REACHES[front]
	end
	self.TEAM_REACHES[team] = REACHES
	if not same then
		self:dealFronts(team)
	end
end

function FrontsAM:Settles(team) --its first lab is ordered, for the front that it has now
	self.SETTLED[team] = self.TEAM_FRONT[team]
end

--who goes as mtype gets from x, z to the front: to most of the points of its stretches, or, if it only swims, to water
--within range (elmos) of them (MapGM:InReach). Most, and not one: who walks gets to the shallows of a sea too. Looked at
--once for each water or ground that it may start from
function FrontsAM:Arrives(front, mtype, x, z, range)
	local mapgm, FRONT = self.ai.mapgm, self.FRONTS[front]
	local component, swims = mapgm:ComponentAt(mtype, x, z), mapgm:Swims(mtype)
	if component == 0 then
		return false
	end
	local KNOWN, LINE = FRONT.ARRIVES or {}, FRONT.LINE
	FRONT.ARRIVES = KNOWN
	local key = mtype .. " " .. component .. (swims and " " .. range or "")
	if KNOWN[key] == nil then
		local perCell = swims and 4 or math.huge --the points looked at: four a cell, InReach is slow; all for who walks
		local step = 2 * math.max(1, math.floor(self.ai.gridgm.gridSize / Game.squareSize / perCell))
		local points, reached = 0, 0
		for n = 1, #LINE, step do
			points = points + 1
			reached = reached + (mapgm:InReach(mtype, x, z, LINE[n], LINE[n + 1], range) and 1 or 0)
		end
		KNOWN[key] = reached * 2 > points
	end
	return KNOWN[key]
end

--the front of a team of the alliance (see the top), for a line for each front: nil with one front or none, with MULTILINE
--off, or while no start of it is known
function FrontsAM:OfTeam(team)
	local front = self.TEAM_FRONT[team]
	if front or not self.MULTILINE then
		return front
	end
	local FRONTS = self:Fronts(team, Spring.GetGameFrame())
	if not FRONTS or #FRONTS < 2 or not self.ai.alliesam:Start(team) then
		return nil
	end
	self:frontWorth()
	self:dealFronts(team)
	return self.TEAM_FRONT[team]
end

--"[SGO bb] <frame> <team> frontseat front=3 fronts=3 kind=sea value=0.19 seats=1 teams=2:0.37": one for every front the
--first time that they are dealt: what it is worth, its seats, who goes there, each with its vote, the highest first
function FrontsAM:seatLines(asking, LIST)
	local GO = {} ---@type table<integer, string?>
	for _, VOTE in ipairs(LIST) do
		if self.TEAM_FRONT[VOTE.team] == VOTE.front then
			local text = string.format("%d:%.2f", VOTE.team, VOTE.vote)
			GO[VOTE.front] = GO[VOTE.front] and GO[VOTE.front] .. "," .. text or text
		end
	end
	for front, FRONT in ipairs(self.FRONTS) do
		local text = "front=%d fronts=%d kind=%s value=%.2f seats=%d teams=%s"
		text = string.format(text, front, #self.FRONTS, FRONT.kind, FRONT.value, FRONT.seats, GO[front] or "none")
		DebugGM.BB(Spring.GetGameFrame(), asking, "frontseat", text)
	end
end

--"[SGO bb] <frame> <team> frontmove from=3 to=2 why=reach vote=0.33": the team has another front than before, and its vote
--for it. why: as moveTeams; back, neither: what moved it before is no more
function FrontsAM:moveLines(LIST, BEFORE, MOVED)
	for _, VOTE in ipairs(LIST) do
		local team, front = VOTE.team, VOTE.front
		if self.TEAM_FRONT[team] == front and (BEFORE[team] or front) ~= front then
			local text = "from=%d to=%d why=%s vote=%.2f"
			text = string.format(text, BEFORE[team], front, MOVED[team] or "back", VOTE.vote)
			DebugGM.BB(Spring.GetGameFrame(), team, "frontmove", text)
		end
	end
end
