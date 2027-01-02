--the stack of the targets of a push (order 141, pandaro: on trial, it may go), methods of TacticTM. At the bottom T1, the
--target of the vote (stackBase); on top the one where the army goes (PUSH). P0 (fromX, fromZ) is where the army was when it
--left for T1.
--On the march (stackMarch, from pushKeep) there is no vote: a cell of the race that comes in our sight, once each in a
--march (comeInSight), goes on top, and the army there, only if (stackRefuses)
--  it is a target that may be taken: not ours already nor out of this push before (isHeld), and the
--  army wins it by the enemy read (targetWins with no start);
--  it is better than every target of the stack: a higher estimate, read now for both (targetRatio, 99 at most: with nobody
--  known two are alike), closer to P0, closer to the army now.
--The closest to the army is looked at first: once it is in, no other of the same turn can be closer.
--Won, the one on top, with the proof of order 140 (victoryTurn): the one under it is the next (stackUnder), with no vote, if
--the army would start for it (targetWins with start), else the army waits for the tower; one that is a target no more
--(stackTarget) leaves the stack. With none under it, the vote: another T1, another P0. Lost on the march (targetLost): the first under it that
--the army wins by the read (stackLost), else the push ends (exit).
--An enemy commander in it (order 142, pandaro: tactic_commander.lua) is he, not his cell: looked at when he comes in sight
--himself, the distances from where he is now.
--What leaves the stack does not come back in the same push, by the vote either (STACK_OUT, isHeld), but a commander. The push over, it is
--empty (stackEnds)

local MOST = 99 --an estimate, at most: huge with no enemy known

function TacticTM:initStack()
	--T1 first: i the cell, x, z its centre, kind what it had (KindOf), fromD how far it is from P0, left the frame when
	--another came on top of it, estimate and lookFrame the last stackEstimate; com the commander, if the target is one: i, x,
	--z and fromD are where he was last known (comPlace: at every look)
	self.STACK = {} ---@type table[]
	self.ai.signalsam:StackIs(self.teamId, self.STACK)
	self.fromX, self.fromZ = 0, 0 ---@type number, number
	self.STACK_OUT = {} ---@type table<integer, boolean?> the cells that left the stack in this push
	self.STACK_NO = {} ---@type table<integer, boolean?> the cells of this push with a line no: the black box
end

local function byArmy(a, b)
	if a.armyD ~= b.armyD then
		return a.armyD < b.armyD
	end
	return a.i < b.i
end

function TacticTM:stackAdd(T, kind) --on top
	local STACK, x, z = self.STACK, T.centreX, T.centreZ
	STACK[#STACK + 1] = { i = T.i, x = x, z = z, kind = kind, com = T.com, centreX = x, centreZ = z }
	STACK[#STACK].fromD = Toolbox.Distance(self.fromX, self.fromZ, x, z)
end

function TacticTM:stackIs(T) --the one on top is the target T now: its commander, or the cell with none
	local TOP = self.STACK[#self.STACK]
	TOP.i, TOP.com, TOP.x, TOP.z, TOP.centreX, TOP.centreZ = T.i, T.com, T.centreX, T.centreZ, T.centreX, T.centreZ
	TOP.kind, TOP.fromD = self.PUSH.kind, Toolbox.Distance(self.fromX, self.fromZ, T.centreX, T.centreZ)
end

--the target of the push is a new T1, why: start, or vote after a place won
function TacticTM:stackBase(LINE, why, frame)
	local T = self.PUSH ---@type table
	self.fromX, self.fromZ = LINE.x, LINE.z
	self:stackAdd(T, T.kind)
	if DebugGM.BLACKBOX then
		local text = "event=base why=%s cell=%d kind=%s estimate=%.2f x=%d z=%d depth=%d"
		local estimate = math.min(T.targetRatio or 0, MOST)
		text = string.format(text, why, T.i, T.kind, estimate, self.fromX, self.fromZ, #self.STACK)
		DebugGM.BB(frame, self.teamId, "stack", text)
	end
end

--the n-th of the stack leaves it, why: won, lost, gone (a target no more), end (the push over: ends, its event)
function TacticTM:stackOut(n, why, frame, ends)
	local S = table.remove(self.STACK, n)
	if not S then
		return
	end
	if not S.com then --order 142: the place where he was is no less a target
		self.STACK_OUT[S.i] = true
	end
	if DebugGM.BLACKBOX then
		local text = string.format("event=out why=%s cell=%d kind=%s depth=%d", why, S.i, S.kind, #self.STACK)
		DebugGM.BB(frame, self.teamId, "stack", ends and text .. " end=" .. ends or text)
	end
end

function TacticTM:stackEnds(event, frame) --the push is over (pushEnd)
	for n = #self.STACK, 1, -1 do
		self:stackOut(n, "end", frame, event)
	end
	for i in pairs(self.STACK_OUT) do
		self.STACK_OUT[i] = nil
	end
	for i in pairs(self.STACK_NO) do
		self.STACK_NO[i] = nil
	end
end

-- on the march

function TacticTM:stackRead(LINE, S) --the estimate of now of S, of the stack; out of the race too
	local T = S.com and S or self.CELL_TARGETS[S.i]
	self:targetWins(LINE, T)
	return math.min(T.targetRatio, MOST)
end

function TacticTM:stackEstimate(LINE, S, frame) --stackRead, once a turn
	if S.lookFrame ~= frame then
		S.estimate, S.lookFrame = self:stackRead(LINE, S), frame
	end
	return S.estimate
end

--why the cell T does not go on top (see the top): start (as far from P0), army (as far from the army), held, loses,
--estimate; nil if it goes. The distances are looked at first: a cell that they keep out has no estimate, but for the one line
--of the black box of a cell in a push (stackLookLine)
function TacticTM:stackRefuses(LINE, T, frame)
	local STACK, start, army = self.STACK, false, false
	T.fromD = Toolbox.Distance(self.fromX, self.fromZ, T.centreX, T.centreZ)
	for _, S in ipairs(STACK) do
		start = start or T.fromD >= S.fromD
		army = army or T.armyD >= Toolbox.Distance(LINE.x, LINE.z, S.x, S.z)
	end
	local why = start and "start" or army and "army" or self:isHeld(T) and "held" or nil
	if not why and not self:targetWins(LINE, T) then
		why = "loses"
	elseif not why then
		local estimate, better = math.min(T.targetRatio, MOST), true
		for _, S in ipairs(STACK) do
			better = better and estimate > self:stackEstimate(LINE, S, frame)
		end
		why = not better and "estimate" or nil
	end
	local key = T.com and -T.com or T.i --a commander apart from the cell
	if DebugGM.BLACKBOX and not (why and self.STACK_NO[key]) then
		self.STACK_NO[key] = why ~= nil
		self:stackLookLine(LINE, T, why, frame)
	end
	return why
end

--the cells that come in sight now, the closest to the army first: the one that goes on top, nil if none
function TacticTM:stackMarch(LINE, frame)
	local MARCH, STACK, new = self.MARCH, self.STACK, nil ---@type table[], table[], table?
	local count = self:comeInSight()
	if count == 0 or #STACK == 0 then
		return nil
	end
	for n = 1, count do
		local T = MARCH[n]
		T.armyD = Toolbox.Distance(LINE.x, LINE.z, T.centreX, T.centreZ)
	end
	table.sort(MARCH, byArmy)
	for _, S in ipairs(STACK) do
		if S.com then
			self:comPlace(S)
		end
	end
	for n = 1, count do
		local T, inside = MARCH[n], false
		for _, S in ipairs(STACK) do
			inside = inside or TacticTM.SameTarget(S, T)
		end
		if not inside and not self:stackRefuses(LINE, T, frame) then
			STACK[#STACK].left, new = frame, T
			self:stackAdd(T, self:targetOf(T, self.LOOKED).kind)
		end
	end
	return new
end

-- back to the one under

--its record in the race if S, of the stack, still is a target: not ours, of a commander where he is now; else nil
function TacticTM:stackTarget(S)
	if S.com and not self:comPlace(S) then
		return nil
	end
	local T = self:raceAt(S.i)
	if T and S.com then
		self:comOn(T, S.com, S.x, S.z)
	end
	return T and not self:isHeld(T) and T or nil
end

--the one on top is won: the first under it that still is a target, nil if none, and if the army would start for it
function TacticTM:stackUnder(LINE, frame)
	local STACK = self.STACK
	self:raceCells()
	while #STACK > 1 do
		local T = self:stackTarget(STACK[#STACK - 1])
		if T then
			return T, self:targetWins(LINE, T, true)
		end
		self:stackOut(#STACK - 1, "gone", frame)
	end
	return nil, false
end

--the one on top is lost on the march: true if the army goes to the first under it that it wins by the read; the ones in
--between leave the stack too
function TacticTM:stackLost(LINE, frame)
	local STACK = self.STACK
	self:raceCells()
	for n = #STACK - 1, 1, -1 do
		local T = self:stackTarget(STACK[n])
		if T and self:targetWins(LINE, T) then
			for k = #STACK, n + 1, -1 do
				local lost = k == #STACK or self:stackTarget(STACK[k])
				self:stackOut(k, lost and "lost" or "gone", frame)
			end
			self:stackNext(LINE, T, frame)
			self:marchStart()
			return true
		end
	end
	self:targetLost(LINE, self.PUSH) --its count again, for the line of the end
	return false
end

--the army goes to T, that is on top again. "[SGO bb] <frame> <team> stack event=next from=845 to=812 estimate=1.60
--seconds=48 depth=1": the seconds since another came on top of it
function TacticTM:stackNext(LINE, T, frame)
	local STACK = self.STACK
	if DebugGM.BLACKBOX then
		local text = "event=next from=%d to=%d estimate=%.2f seconds=%d depth=%d"
		local estimate, left = math.min(T.targetRatio, MOST), STACK[#STACK].left
		text = string.format(text, self.PUSH.i, T.i, estimate, (frame - left) / Toolbox.SECOND, #STACK)
		DebugGM.BB(frame, self.teamId, "stack", text)
	end
	self:pushSwitch(LINE, T, frame, "next")
	self:stackIs(T)
end

--"[SGO bb] <frame> <team> stack event=in cell=845 kind=mex top=812 topkind=mex+enemy estimate=1.60 topestimate=1.20 p0=820
--topp0=1300 army=400 toparmy=900 depth=2": a cell goes on top of the one that was there (top): the estimates, how far they
--are from P0 and from the army, how many are in the stack then. event=no, with why (stackRefuses, but the first that fails of held, loses, estimate, start,
--army), the same of one that does not, once a cell in a push. The others: event=base cell=812 kind=mex estimate=1.20 x=900 z=700 depth=1 (x, z: P0), event=out why=won
--cell=845 kind=mex depth=1 (end=leave with why=end), event=next (stackNext)
function TacticTM:stackLookLine(LINE, T, why, frame)
	local STACK, SPEEDS = self.STACK, self.BLOB_SPEED
	local TOP = STACK[#STACK]
	self.BLOB_SPEED = {}
	local wins, better, topEstimate = self:targetWins(LINE, T), true, 0
	local estimate = math.min(T.targetRatio, MOST)
	for _, S in ipairs(STACK) do
		topEstimate = self:stackRead(LINE, S) --not kept: the turn has yet to ask for it
		better = better and estimate > topEstimate
	end
	self.BLOB_SPEED = SPEEDS
	why = why and (self:isHeld(T) and "held" or not wins and "loses" or not better and "estimate" or why)
	local text = "event=%s cell=%d kind=%s top=%d topkind=%s estimate=%.2f topestimate=%.2f"
		.. " p0=%d topp0=%d army=%d toparmy=%d depth=%d"
	text = string.format(
		text,
		why and "no why=" .. why or "in",
		T.i,
		self:targetOf(T, self.LOOKED).kind,
		TOP.i,
		TOP.kind,
		estimate,
		topEstimate,
		T.fromD,
		TOP.fromD,
		T.armyD,
		Toolbox.Distance(LINE.x, LINE.z, TOP.x, TOP.z),
		#STACK + (why and 0 or 1)
	)
	DebugGM.BB(frame, self.teamId, "stack", text)
end
