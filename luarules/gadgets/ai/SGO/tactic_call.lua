--a building beyond the line calls the push there (order 90, 5), methods of TacticTM. Pandaro: "a building order that
--crosses the line and goes past it calls a push to that point by itself. If a builder has the courage to go past it, then
--the line moves: it is a push made by an action of building, else that action had not to be".
--Who calls: every building order of a builder of ours, the commander too, with its place beyond the line when it is given
--(BuildersB.beyond, BuildingsTM:Beyond); not a help, a wreck, a way home; nobody without a line. The builder says it, it
--does not ask: its courage has decided, and it does not wait for the army. The place is the one of the building; of an
--extractor or a geothermal with its tower (BuildersTM:pairStart) the extractor, whichever of the two comes first.
--A push as the others, that starts in another way: its place is a candidate of the vote (callCandidates) that goes with no
--look at StartAt nor at ENTER under a tower (pushVote), before the ones that nobody called; of more calls the best by the
--vote. What stops every push stops it too (pushBlock; the reviewer): the builder goes alone. A push going is not left
--for it (the reviewer): the call waits for its end, and starts if the building is still to do; a gather is. No expander
--goes with it (PushBuilds): who builds is there. An order calls one push: ended before the building (its estimate under
--1 - the boldness, as every push), the same order does not call another.
--It ends (callOver) when the building is finished, with its tower as a push to a spot (done), or when the order is no more:
--the builder dead, fled, or with another job (nobuilder).
--The black box: a line pushcall at a change: call, with why it does not start (pushBlock, nofront; busy: a push or
--another call goes; line: the line moved over the place), again when that changes; taken, at the start of its push; drop,
--with end= (done, dead, fled, job); the field call of the line push has the builder

local SAME_PLACE = 16 --elmos, between the place of an order and the one of its building

function TacticTM:initCalls()
	--the building orders beyond the line, the first given first: { id: the builder, job, UNIT: the building, x, z, i: its
	--cell, depth: how far ahead of the line it was, pushed: it had its push, why: of the last line }
	self.BUILD_CALLS = {} ---@type table[]
end

--the builder has one of an extractor and its tower still to do, or makes the tower (BuildersTM:pairStart, pairJob)
local function inPair(builder)
	return builder.pairNext ~= nil or builder.need == "pairTower" and builder.pairID ~= false
end

local function isOf(CARD, CALL) --the building of the card of AlliesAM is the one of the call
	return CARD ~= nil
		and CARD.UNIT == CALL.UNIT
		and CARD.x ~= nil
		and math.abs(CARD.x - CALL.x) < SAME_PLACE
		and math.abs(CARD.z - CALL.z) < SAME_PLACE
end

--why the order of the call is no more, nil while it is: its builder makes it, or helps it if it stopped, or is on the
--other one of the pair; done: the building is finished; else dead, fled, job
function TacticTM:callOver(CALL)
	local alliesam = self.ai.alliesam
	local builder = self.ai.builderstm.BUILDERS[CALL.id]
	if builder and not builder.home then
		local own = builder.x == CALL.x and builder.z == CALL.z
		local pair = inPair(builder) and builder.pairX == CALL.x and builder.pairZ == CALL.z
		if own or pair or isOf(builder.buildingID and alliesam:Unit(builder.buildingID), CALL) then
			return nil
		end
	end
	for _, CARD in ipairs(alliesam:List(self.teamId, "BUILDING")) do
		if CARD.finished and isOf(CARD, CALL) then
			return "done"
		end
	end
	return not builder and "dead" or builder.home and "fled" or "job"
end

--the calls of now, at every turn of the army (armyTurn): out the ones whose order is no more, in the new ones
function TacticTM:turnCalls(frame)
	local CALLS = self.BUILD_CALLS
	for n = #CALLS, 1, -1 do
		local over = self:callOver(CALLS[n])
		if over then
			self:callLine(CALLS[n], "drop", frame, " end=" .. over)
			table.remove(CALLS, n)
		end
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		if builder.beyond then
			self:newCall(builder)
		end
	end
end

function TacticTM:newCall(builder) --the order of the builder, beyond the line, calls a push, if it has not yet
	local CALLS, buildingstm = self.BUILD_CALLS, self.ai.buildingstm
	for _, CALL in ipairs(CALLS) do
		if CALL.id == builder.id then
			return
		end
	end
	local x, z, defID, job = builder.x, builder.z, builder.defID, builder.job
	if inPair(builder) and buildingstm:Beyond(builder.pairX, builder.pairZ) then
		x, z, defID, job = builder.pairX, builder.pairZ, builder.pairDef, builder.pairJob
	end
	local i = buildingstm:Beyond(x, z) and self.ai.gridgm:RawPosToIndex(x, z)
	if i then
		local CALL =
			{ id = builder.id, job = job, UNIT = self.ai.armygm.DEFS[defID], x = x, z = z, i = i, pushed = false }
		CALL.depth = buildingstm:Ahead(x, z)
		CALLS[#CALLS + 1] = CALL
	end
end

--the calls with no push yet, their place still beyond the line, as candidates of a push (pushCandidates), one a cell, the
--first made; the point is the one of the building, and its material counts (power: of our builder)
function TacticTM:callCandidates(power)
	for _, CALL in ipairs(self.BUILD_CALLS) do
		if not CALL.pushed and self.ai.buildingstm:Beyond(CALL.x, CALL.z) then
			local T, UNIT = self:pushTargetAt(CALL.i), CALL.UNIT
			if not T.call then
				local worth = (UNIT.extractsMetal or 0) > 0 and self:spotWorth(CALL.x, CALL.z) or 0
				T.call, T.x, T.z = CALL, CALL.x, CALL.z
				T.material = T.material + TacticTM.BuildingValue(UNIT, worth, power)
			end
		end
	end
end

--the calls that wait, after the choices of the turn: a line pushcall event=call when why it does not start changes
function TacticTM:callLines(frame)
	if not DebugGM.BLACKBOX then
		return
	end
	for _, CALL in ipairs(self.BUILD_CALLS) do
		local why = self.waitReason --of gatherStart: why nothing starts
		if not self.ai.buildingstm:Beyond(CALL.x, CALL.z) then
			why = "line"
		elseif self.gatherX and self.GATHER.call == CALL then
			why = "-"
		elseif self.PUSH or self.gatherX then
			why = "busy"
		end
		if not CALL.pushed and why ~= CALL.why then
			CALL.why = why
			self:callLine(CALL, "call", frame, "")
		end
	end
end

--"[SGO bb] <frame> <team> pushcall event=drop unit=12 job=mex def=armmex x=3000 z=2500 depth=310 why=busy end=done" (see
--the top): why the last reason that kept it from its push (-: none)
function TacticTM:callLine(CALL, event, frame, extra)
	if DebugGM.BLACKBOX then
		local text = "event=%s unit=%d job=%s def=%s x=%d z=%d depth=%d why=%s%s"
		local job, name, why = CALL.job, CALL.UNIT.name, CALL.why or "-"
		local line = string.format(text, event, CALL.id, job, name, CALL.x, CALL.z, CALL.depth, why, extra)
		DebugGM.BB(frame, self.teamId, "pushcall", line)
	end
end
