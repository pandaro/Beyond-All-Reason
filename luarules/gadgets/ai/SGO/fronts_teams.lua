--which front each team of the alliance has, methods of FrontsAM (order 156, pandaro): decided here alone, and read by the
--labs and by the line (OfTeam).
--  what a front is worth: the mean of its part of the cells and its part of the metal spots, over all the fronts;
--  its seats: the players of the alliance, of SGO or not, in proportion to it, by the largest remainder; it may have none;
--  who goes there: the vote of a player for a front is one over the distance from its start to the middle of the front,
--  the votes of a player one in all; the seats are given from the highest vote of all down

function FrontsAM:initTeams()
	self.TEAM_FRONT = {} ---@type table<integer, integer> team of the alliance -> its front (OfTeam)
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
	self.TEAM_FRONT = OF
	if DebugGM.BLACKBOX and not next(BEFORE) then
		self:seatLines(asking, LIST)
	end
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
