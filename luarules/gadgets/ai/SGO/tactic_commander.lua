--an enemy commander as the target of the army (order 142, pandaro: the game is over with the last one, and he moves),
--methods of TacticTM. In the race is every one whose place is known (EnemyAM:CommanderAt: seen, or remembered and not
--found gone), past our line and where our builder gets to; with no place known he is no target, nobody guesses one.
--In the vote his cell has the item commander (comWeight).
--The target is the unit, not the cell (com, its unit ID, in the record of the cell where he is, in the target and in the stack).
--A cell with one in it is he: the vote is of the cell, the look and the goal are where he stands now (raceCommanders,
--targetOf), and nor a place won or left before nor a tower of ours keep him out (isHeld). While he is the target the army
--follows him (chase, at every turn of the army, from pushKeep): another cell is no other target, so no switch, no vote and
--no gather; arrived, and he out of that cell, the army is on its way again. On the march he is looked at when he comes in
--sight himself, his cell looked at already or not (comeInSight).
--For him the army risks more, the more the fewer they are left: holdRatio (tactic_push.lua) times comRisk, for the start, the
--stack and the look at him on the march (barOf), and where the army is while he is the target (leave); not for the line, the
--answers to an attack or the fight.
--Lost (his last place seen empty, or not known) he is a target no more, and the army goes on (chaseOn): to the one under him
--in the stack if it would start for it, else to the vote, else the push ends (gone). Dead, what is left in his cell is the
--target, a place to win as every other (tactic_victory.lua); with nothing there, or ours already, the army goes on as
--above at once, with no tower to wait for, and with no other target the push ends (done)

local MOST = 99 --an estimate, at most, for the black box

function TacticTM:initCommander()
	self.COM_X, self.COM_Z = {}, {} ---@type table<integer, number>, table<integer, number> commander -> where he is, in this race
	self.COM_IN = {} ---@type table<integer, integer?> cell -> the commander in it, in this race: of two the lowest ID
	self.COM_MARCH = {} ---@type table<integer, integer?> commander -> the last march he came in sight in (comeInSight)
	self.CHASE = nil ---@type table? the black box: com, team, from, frame, x, z, way (chaseStarts)
	self.chaseDead = nil ---@type integer? the black box: the last commander dead while he was the target
	self.fallen = 0 ---@type integer the black box: the lines of the dead ones (EnemyAM.FALLEN) so far
end

-- the race

--the commanders known that can be reached by UNIT from roadX, roadZ, in COM_IN and COM_X, COM_Z: before the cells are looked at
function TacticTM:raceCommanders(UNIT, roadX, roadZ)
	local enemyam, IN = self.ai.enemyam, self.COM_IN
	for i in pairs(IN) do
		IN[i] = nil
	end
	for com in pairs(enemyam.COMMANDERS) do
		local x, z = enemyam:CommanderAt(com)
		local i = x and self.ai.gridgm:RawPosToIndex(x, z)
		if i and self.ai.mapgm:Reachable(UNIT.mtype, roadX, roadZ, x, z) then
			self.COM_X[com], self.COM_Z[com] = x, z
			IN[i] = math.min(IN[i] or com, com)
		end
	end
end

--the item commander of the vote of a cell with one in it, from 0 to 1: the ones dead, and one, over the ones at the start
function TacticTM:comWeight()
	local alive, start = self.ai.enemyam.commandersAlive, self.ai.enemyam.commandersStart
	return start > 0 and math.min(1, math.max(0, (start - alive + 1) / start)) or 0
end

--how much of holdRatio the army asks for a commander (pandaro): 1 - the boldness, from 0 to 1, * (1 - the ones alive over the
--ones at the start). 1 with all of them alive
function TacticTM:comRisk()
	local alive, start = self.ai.enemyam.commandersAlive, self.ai.enemyam.commandersStart
	local bold = math.min(1, math.max(0, self.ai.controlam:BoldNow(self.teamId)))
	return start > 0 and 1 - bold * (1 - math.min(1, alive / start)) or 1
end

--holdRatio of the count READ with T for target: less for a commander (comRisk, kept in READ.risk for the black box)
function TacticTM:barOf(READ, T)
	READ.risk = T.com and self:comRisk() or 1
	return READ.holdRatio * READ.risk
end

--the metal of the commander if he is only remembered, else nil: nothing counts him there (ControlAM), and he would fire
function TacticTM:comHidden(com)
	local GONE = self.ai.enemyam.COMMANDERS_GONE[com]
	return GONE and GONE.UNIT.metalCost or nil
end

--T, of the race, is the commander com, at x, z, or with none the cell again
function TacticTM:comOn(T, com, x, z)
	T.com, T.centreX, T.centreZ = com, x or T.x, z or T.z
end

--the count of the army at the target T (readAt), with the commander that is only remembered as if he were seen there
function TacticTM:readTarget(LINE, T, whole)
	local hidden = T.com and self:comHidden(T.com)
	local READ = self:readAt("target", LINE, T.centreX, T.centreZ, whole or hidden ~= nil)
	if hidden then
		READ.theirs = READ.theirs + hidden
		READ.localRatio = READ.ours / READ.theirs
	end
	return READ
end

function TacticTM.SameTarget(A, B) --the same commander, or the same cell with no commander for target
	return A.com == B.com and (A.com ~= nil or A.i == B.i)
end

-- the stack

--where the commander of S, of the stack, is now: true; false, and nothing changed, if it is not known
function TacticTM:comPlace(S)
	local x, z = self.ai.enemyam:CommanderAt(S.com)
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	if not i then
		return false
	end
	S.i, S.x, S.z, S.centreX, S.centreZ = i, x, z, x, z
	S.fromD = Toolbox.Distance(self.fromX, self.fromZ, x, z)
	return true
end

-- the chase

--a turn of the army with a commander for target (pushKeep). True if the push goes on
function TacticTM:chase(LINE, frame)
	local T, enemyam = self.PUSH, self.ai.enemyam ---@type table, table
	local dead = not enemyam.COMMANDERS[T.com]
	local x, z = enemyam:CommanderAt(T.com)
	local i = not dead and x and self.ai.gridgm:RawPosToIndex(x, z)
	if i then
		self:comMoves(LINE, T, i, x, z, frame)
		return true
	end
	self.chaseDead = dead and T.com or self.chaseDead
	self:chaseEnds(dead and "dead" or "lost", frame)
	if dead and self:comLeaves(T, frame) then
		return true
	end
	return self:chaseOn(LINE, dead, frame)
end

function TacticTM:comMoves(LINE, T, i, x, z, frame) --the target is where he is now
	if self.CHASE then
		local CHASE = self.CHASE
		CHASE.way, CHASE.x, CHASE.z = CHASE.way + Toolbox.Distance(CHASE.x, CHASE.z, x, z), x, z
	end
	if i ~= T.i then
		if self.phase == "arrive" then
			self:newPhase("advance", LINE, frame)
		end
		Toolbox.ClearTail(T.SPOTS, 0) --what the cell has counts once he is dead (comLeaves)
		Toolbox.ClearTail(T.GEOS, 0)
		T.i, T.spotCount, T.geoCount, T.breach, T.choke, T.kind = i, 0, 0, 0, 0, "enemy"
	end
	T.x, T.z, T.centreX, T.centreZ, T.goX, T.goZ = x, z, x, z, x, z
	self:comPlace(self.STACK[#self.STACK])
end

--he is dead: true if there is something in his cell that is not ours, and it is the target
function TacticTM:comLeaves(T, frame)
	self:raceCells()
	local FROM = self:raceAt(T.i)
	if not FROM or self:isHeld(FROM) or self:targetOf(FROM, self.LOOKED).kind == "empty" then
		return false
	end
	local vote, trust, ratio = T.vote, T.trust, T.targetRatio
	self:targetOf(FROM, T)
	T.vote, T.trust, T.targetRatio = vote, trust, ratio
	self:stackIs(FROM)
	self:chaseStarts("next", frame) --another one is there
	return true
end

--the commander is no target any more, and no place is left there: the army goes on to another one from where it is. dead:
--what it found is learnt, as at a place won
function TacticTM:chaseOn(LINE, dead, frame)
	self:lookKnown()
	local best, wins = self:stackUnder(LINE, frame)
	local under = wins
	if not wins then
		local _
		_, best = self:pushVote(LINE)
	end
	if not best then
		self:pushEnd(LINE, dead and "done" or "gone", frame, 0)
		return false
	end
	if dead then
		self:pushLearns()
		self.FOUND.most = 0
	end
	self:newPhase("advance", LINE, frame)
	self:stackOut(#self.STACK, dead and "won" or "gone", frame)
	if under then
		self:stackNext(LINE, best, frame)
	else
		for n = #self.STACK, 1, -1 do --the army would start for none of them
			self:stackOut(n, "lost", frame)
		end
		self:pushSwitch(LINE, best, frame, "onward")
		self:stackBase(LINE, "vote", frame)
	end
	self:marchStart()
	return true
end

-- the black box

--the target of the push is a commander, from: start, stack, next, onward. "[SGO bb] <frame> <team> comtarget event=chase
--step=start com=123 team=3 from=start cell=812"; at its end step=end, with " why=dead seconds=48 way=900": dead, lost, exit,
--leave, switch (another target), end (the push over by something else), how long, and the road he made meanwhile
function TacticTM:chaseStarts(from, frame)
	local T = self.PUSH
	if not DebugGM.BLACKBOX or not T or not T.com or self.CHASE then
		return
	end
	local team = self.ai.enemyam.COMMANDERS[T.com] or -1
	self.CHASE = { com = T.com, team = team, from = from, frame = frame, x = T.x, z = T.z, way = 0 }
	self:chaseLine("start", frame, "")
end

function TacticTM:chaseLine(step, frame, text)
	local CHASE, T = self.CHASE, self.PUSH ---@type table, table
	local line = "event=chase step=%s com=%d team=%d from=%s cell=%d%s"
	line = string.format(line, step, CHASE.com, CHASE.team, CHASE.from, T.i, text)
	DebugGM.BB(frame, self.teamId, "comtarget", line)
end

function TacticTM:chaseEnds(why, frame)
	local CHASE = self.CHASE
	if CHASE then
		local text = " why=%s seconds=%d way=%d"
		self:chaseLine("end", frame, string.format(text, why, (frame - CHASE.frame) / Toolbox.SECOND, CHASE.way))
		self.CHASE = nil
	end
end

--"[SGO bb] <frame> <team> comtarget event=dead com=123 team=3 target=yes alive=2": an enemy commander died, the target of the
--army of the team or not; alive, the ones left. The frame is the one of his death
function TacticTM:fallenLines()
	local enemyam = self.ai.enemyam
	while DebugGM.BLACKBOX and self.fallen < #enemyam.FALLEN do
		self.fallen = self.fallen + 1
		local DEAD = enemyam.FALLEN[self.fallen]
		local target = self.chaseDead == DEAD.id and "yes" or "no"
		local left = enemyam.commandersAlive + #enemyam.FALLEN - self.fallen
		local text = string.format("event=dead com=%d team=%d target=%s alive=%d", DEAD.id, DEAD.team, target, left)
		DebugGM.BB(DEAD.frame, self.teamId, "comtarget", text)
	end
end

--at every vote (event: gather, start, onward), for every enemy commander alive: "[SGO bb] <frame> <team> comtarget
--event=gather com=123 team=3 known=yes seen=no cell=812 cells=212 place=3 alive=2 start=3 boldness=0.45 vote=8.21 estimate=1.20
--bar=1.40 fullbar=2.10 near=0.80 ..." the cell where he is (0: not known), the cells voted, the place of his in the vote (0: not in the race, and then
--nothing after boldness), the look of a start there (targetWins), the bar it has to be over and
--the one of every other target (comRisk)
function TacticTM:comVoteLines(event, frame)
	local LINE, enemyam = self.ai.militarytm.LINES[Toolbox.FRONT_KEY], self.ai.enemyam
	if not DebugGM.BLACKBOX or not LINE then
		return
	end
	local PLACES = {} ---@type table<integer, integer?> cell -> its place in the vote
	for n = 1, self.votedCount do
		PLACES[self.VOTED[n].i] = n
	end
	for com, team in pairs(enemyam.COMMANDERS) do
		local x, z, gone = enemyam:CommanderAt(com)
		local i = x and self.ai.gridgm:RawPosToIndex(x, z) or 0
		local place = PLACES[i] or 0
		local text =
			"event=%s com=%d team=%d known=%s seen=%s cell=%d cells=%d place=%d alive=%d start=%d boldness=%.2f"
		text = string.format(
			text,
			event,
			com,
			team,
			x and "yes" or "no",
			x and not gone and "yes" or "no",
			i,
			self.votedCount,
			place,
			enemyam.commandersAlive,
			enemyam.commandersStart,
			self.ai.controlam:BoldNow(self.teamId)
		)
		if place > 0 then
			text = text .. self:comLookText(LINE, self.VOTED[place])
		end
		DebugGM.BB(frame, self.teamId, "comtarget", text)
	end
end

function TacticTM:comLookText(LINE, T) --the vote and the look of his cell
	self:targetWins(LINE, T, true)
	local READ = self.READS.target
	local text = " vote=%.2f estimate=%.2f bar=%.2f fullbar=%.2f"
	local estimate = math.min(T.targetRatio, MOST)
	text = string.format(text, T.vote, estimate, 2 * self:barOf(READ, T), 2 * READ.holdRatio)
	for _, item in ipairs(TacticTM.TARGET_ITEMS) do
		text = text .. string.format(" %s=%.2f", item, T.ITEMS[item])
	end
	return text
end
