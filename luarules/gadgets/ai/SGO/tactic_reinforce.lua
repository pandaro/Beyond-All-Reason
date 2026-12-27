--the reinforcement of the army that is out (order 118, pandaro), methods of TacticTM: at every turn of the army, on its way
--or arrived, if who waits on the line (JOIN_KEY) goes to it, and who.
--Two places, and in both the same count: a force of ours wins there with ControlAM:LocalRatio over twice holdRatio
--(needAt). There, where the army is (readHere): the force is the army and the block. The line, its cell with the most enemy
--on it (linePressed), without the place that the army has won (HomeLine): the force is who stays. The enemy, in both: the known that may fire there, and the one that may be
--there before the block, in the seconds of its way: from the middle of who waits to the middle of the army, at the speed of
--the slowest.
--  free  who the line can do without and still win, the closest to the army first, all of them with no enemy there: if with
--        them the army wins, all the free go;
--  all   the free are not enough, but the whole line is: all of it goes.
--Nobody goes if they are less than half of the metal that is there: the line is not emptied for a thing already won. All or
--nothing (pandaro): no margin, no smallest number that is enough.
--At once, with no wait for the army to be in trouble. One block at a time, and it never turns back on its way because the
--count changed. It is apart from the army, that does not count it nor waits for it, until GATHER_SHARE of it is near the
--middle of the army (gathered): then it is of the army (MilitaryTM:BlockArrives). The push over first, its units go back to
--the line with the others

local FRONT_KEY, JOIN_KEY, BLOCK_KEY = Toolbox.FRONT_KEY, Toolbox.JOIN_KEY, Toolbox.BLOCK_KEY

local HUGE = math.huge

function TacticTM:initReinforce()
	self.BLOCK = nil ---@type table? the block on its way: frame, when it left
	self.BLOCK_UNITS = {} ---@type table[] the MilitaryB of the next block, used again
end

--the metal over which a force of ours wins at x, z against who may fire there within ahead seconds: under 0 with our
--towers and allies enough alone, less than any with no enemy; and the metal of that enemy
function TacticTM:needAt(x, z, ahead)
	local _, others, theirs = self.ai.controlam:LocalRatio(x, z, self.teamId, 0, ahead)
	return theirs > 0 and 2 * self:holdAt(x, z) * theirs - others or -HUGE, theirs
end

--in UNITS the units of LINE that may go with the others still over need, in their order; how many, and their metal
local function freeOf(LINE, need, UNITS)
	local rest, free, metal = MilitaryTM.LineMetal(LINE), 0, 0
	for n = 1, LINE.count do
		local own = MilitaryTM.FightMetal(LINE.MEMBERS[n].UNIT)
		if rest - own > need then
			free, metal, rest = free + 1, metal + own, rest - own
			UNITS[free] = LINE.MEMBERS[n]
		end
	end
	Toolbox.ClearTail(UNITS, free)
	return free, metal
end

function TacticTM:reinforceTurn(frame)
	local militarytm = self.ai.militarytm
	local ARMY, WAITING, LINE = militarytm.LINES[FRONT_KEY], militarytm.LINES[JOIN_KEY], militarytm.LINES[BLOCK_KEY]
	if not self:Out() or not ARMY then
		return
	elseif not self.BLOCK then
		if WAITING then
			self:blockStart(ARMY, WAITING, frame)
		end
	elseif not LINE then
		self:blockEnds("dead", frame)
	elseif self:gathered(LINE, ARMY.x, ARMY.z, true) then
		self:blockEnds("arrive", frame)
		militarytm:BlockArrives()
	end
end

function TacticTM:blockStart(ARMY, WAITING, frame) --who goes, if anybody (see the top)
	local militarytm, UNITS = self.ai.militarytm, self.BLOCK_UNITS
	local speed = militarytm:slowestSpeed(WAITING)
	local seconds = speed > 0 and Toolbox.Distance(WAITING.x, WAITING.z, ARMY.x, ARMY.z) / speed or 0
	local lineX, lineZ = self:linePressed(seconds, self:HomeLine())
	if speed <= 0 or not lineX then
		return
	end
	local HERE = self:readHere(ARMY)
	local army, line = MilitaryTM.LineMetal(ARMY), MilitaryTM.LineMetal(WAITING)
	local need, foes = self:needAt(HERE.x, HERE.z, seconds)
	local lineNeed, lineFoes = self:needAt(lineX, lineZ, seconds)
	militarytm:ClosestFirst(WAITING, ARMY.x, ARMY.z)
	local count, metal = freeOf(WAITING, lineNeed, UNITS)
	local why = "free"
	if army + metal <= need then
		why, count, metal = "all", freeOf(WAITING, -HUGE, UNITS)
	end
	if count == 0 or army + metal <= need or 2 * metal < army then
		return
	end
	self.BLOCK = { frame = frame }
	militarytm:BlockGoes(UNITS, frame)
	if DebugGM.BLACKBOX then
		local text = "event=go why=%s units=%d metal=%d army=%d foes=%d line=%d linefoes=%d secs=%.1f"
		text = string.format(text, why, count, metal, army, foes, line - metal, lineFoes, seconds)
		DebugGM.BB(frame, self.teamId, "reinforce", text)
	end
end

--"[SGO bb] <frame> <team> reinforce event=go why=free units=6 metal=900 army=1200 foes=1500 line=400 linefoes=300
--secs=34.0": a block leaves: its units and their metal, the metal of the army there, of the enemy counted there, of who
--stays on the line, of the enemy counted on the line, the seconds of its way (the metal is FightMetal). event=arrive
--units=6 metal=900 frames=1100: it is of the army; late: the push was over first; dead: no unit left
function TacticTM:blockEnds(event, frame)
	local BLOCK, LINE = self.BLOCK, self.ai.militarytm.LINES[BLOCK_KEY]
	self.BLOCK = nil
	if BLOCK and DebugGM.BLACKBOX then
		local text = "event=%s units=%d metal=%d frames=%d"
		text = string.format(
			text,
			event,
			LINE and LINE.count or 0,
			LINE and MilitaryTM.LineMetal(LINE) or 0,
			frame - BLOCK.frame
		)
		DebugGM.BB(frame, self.teamId, "reinforce", text)
	end
end
