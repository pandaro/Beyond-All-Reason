--who passes the line of the enemy toward us, and how it ends (order 150, pandaro), methods of ForecastTM: the black box only, no
--choice reads it: how long before our line the one of the enemy warns. Every mobile enemy of the ground that is seen, on the
--radar or remembered. It is out when it is ahead of their line (ControlAM:EnemyAhead) by more than MilitaryTM.LINE_MOVE; its
--trip ends when it is behind our line (in), behind theirs again (back) or dead. Once in, it starts again only from behind
--theirs. One team writes for the alliance, the first of SGO alive, with the line that it has

function ForecastTM:initCrossing()
	self.CROSSING = {} ---@type table<integer, table?> enemy ID -> behind, or out and since when, or over
end

function ForecastTM:crossWriter() --this team writes for the alliance
	local alliesam, ecoam = self.ai.alliesam, self.ai.ecoam
	for _, team in ipairs(alliesam.TEAMS) do
		if not alliesam.DEAD[team] and ecoam:isOurs(team) then
			return team == self.teamId
		end
	end
	return false
end

--at the end of the turn of the army (TacticTM:armyTurn)
function ForecastTM:CrossTurn(frame)
	if not DebugGM.BLACKBOX or not self:crossWriter() then
		return
	end
	local enemyam, controlam, tactictm, CROSSING = self.ai.enemyam, self.ai.controlam, self.ai.tactictm, self.CROSSING
	for id, TRIP in pairs(CROSSING) do
		if not enemyam:Alive(id) then
			self:crossEnd(id, TRIP, "dead", frame)
			CROSSING[id] = nil
		end
	end
	for _, ENEMY in ipairs(enemyam.LIST) do
		local UNIT, x, z = ENEMY.UNIT, ENEMY.x, ENEMY.z
		local moves = ENEMY.layer == "G" and not ENEMY.unknownPlace and not (UNIT and UNIT.isImmobile)
		local ahead = moves and ENEMY.INDEX and controlam:EnemyAhead(x, z)
		local TRIP = CROSSING[ENEMY.id]
		if ahead and ahead < 0 then
			if TRIP then
				self:crossEnd(ENEMY.id, TRIP, "back", frame)
			end
			CROSSING[ENEMY.id] = TRIP or {}
			CROSSING[ENEMY.id].state = "behind"
		elseif ahead and ahead > MilitaryTM.LINE_MOVE then
			if not TRIP or TRIP.state == "behind" then
				TRIP = self:crossStart(ENEMY, TRIP, ahead, frame)
			end
			if TRIP.state == "out" and (tactictm:AheadNow(x, z) or 0) < 0 then
				self:crossEnd(ENEMY.id, TRIP, "in", frame)
				TRIP.state = "over"
			end
		end
	end
end

--"[SGO bb] <frame> <team> crossing event=out unit=4021 def=armpw metal=54 from=behind x=3000 z=2500 ahead=210 blob=812 bmetal=540
--toours=1400": an enemy is past their line toward us (def - for a dot of the radar): from behind, or found there; how far past
--it, the group it is in and its metal (0: none), how far it is ahead of our line (-1: no line)
function ForecastTM:crossStart(ENEMY, TRIP, ahead, frame)
	local from = TRIP and "behind" or "found"
	TRIP = TRIP or {}
	TRIP.state, TRIP.frame, TRIP.from = "out", frame, from
	self.CROSSING[ENEMY.id] = TRIP
	local UNIT = ENEMY.UNIT
	local BLOB = self.ai.enemyam:BlobAt("G", ENEMY.INDEX)
	local text = "event=out unit=%d def=%s metal=%d from=%s x=%d z=%d ahead=%d blob=%d bmetal=%d toours=%d"
	text = string.format(
		text,
		ENEMY.id,
		UNIT and UNIT.name or "-",
		UNIT and UNIT.metalCost or 0,
		from,
		ENEMY.x,
		ENEMY.z,
		ahead,
		BLOB and BLOB.id or 0,
		BLOB and BLOB.metal or 0,
		self.ai.tactictm:AheadNow(ENEMY.x, ENEMY.z) or -1
	)
	DebugGM.BB(frame, self.teamId, "crossing", text)
	return TRIP
end

--"[SGO bb] <frame> <team> crossing event=end unit=4021 how=in secs=61.0 from=behind": how it ended (see the top), how many
--seconds after it was out
function ForecastTM:crossEnd(id, TRIP, how, frame)
	if TRIP.state ~= "out" then
		return
	end
	local seconds = (frame - TRIP.frame) / Toolbox.SECOND
	local text = string.format("event=end unit=%d how=%s secs=%.1f from=%s", id, how, seconds, TRIP.from)
	DebugGM.BB(frame, self.teamId, "crossing", text)
end
