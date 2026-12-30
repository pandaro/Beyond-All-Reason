--the wounded and the hit of MilitaryTM (micro of level 1): a unit hit never leaves its squad alone (T78: 40% of the metal
--of the army died as wounded out of their squad). Who is hurt on the line is healed where it stands, by a rez (woundedFor,
--MilitaryTM:rezHeal); a unit of a line hit by who it cannot reach steps back out of its range (stepBack)

--TEMPORARY: the numbers of the healing
local RETREAT_HEALTH = 0.5 --@tune 0.25 0.75 share of its health under which a rez goes to a unit of the line (BARb behaviour.json, retreat)
local REPAIRED_HEALTH = 0.9 --@tune 0.6 1 share of its health over which it is healed

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local mathSqrt = math.sqrt
local FRONT_KEY, GUARD_KEY = Toolbox.FRONT_KEY, Toolbox.GUARD_KEY --the posts of the line: the last and the first of their keys, in a row
local BLOCK_KEY = Toolbox.BLOCK_KEY

--a unit of a squad, or a support, is hit (MilitaryB:OwnerDamaged; attacker: the unit of the framework, nil if unknown):
--the circle of the squad reaches the range of the attacker, and the squad is in contact (military_engage.lua). The unit
--stays in its squad, whatever its health. A hit of our own side does nothing
function MilitaryTM:Damaged(behaviour, attacker)
	if attacker and attacker:AllyTeam() == self.ai.allyId then
		return
	end
	local SQUAD, frame = behaviour.squad, spGetGameFrame()
	local attackerID = attacker and attacker:ID()
	local ATTACKER = attackerID and self.ai.armygm.DEFS[spGetUnitDefID(attackerID) or 0] ---@type table?
	if SQUAD then
		if ATTACKER then
			self:hitFrom(SQUAD, ATTACKER, attackerID)
		end
		SQUAD.hit, SQUAD.contact = true, true
	end
	behaviour.hitBy = DebugGM.BLACKBOX and ATTACKER and ATTACKER.name or behaviour.hitBy --who hit it last (leakdead)
	self:stepBack(behaviour, ATTACKER or nil, attackerID, frame)
end

--the army pushes under the towers of its target (underTowers), and a tower at x, z of the range reach is in the estimate
--there (ControlAM.InFight, the circle of the line): the estimate decides if the units stay (TacticTM:pushKeep)
function MilitaryTM:weighed(LINE, x, z, reach)
	local T = self:underTowers(LINE)
	if not T then
		return false
	end
	reach = reach + self:Circle(LINE)
	return Toolbox.DistanceSquared(x, z, T.x, T.z) <= reach * reach
end

--order 61 (pandaro): a unit of a line (post), in any state of the army, hit by who it cannot reach steps back out of
--its range. Who it cannot reach: the attacker known (its unit and where it is) with its range on the ground longer than
--the range of the unit: a building but in a push that weighed it (order 95, weighed), a mobile only while it is out of
--the range on the ground of the unit, and the unit is not called in a fight of the line (there the estimate decides);
--never a plane (order 136, pandaro). Where: on the way from the attacker to the unit, at its range + LINE_SPACING from
--it (nothing if the unit is there or farther), out of the known towers from there (clearOfTowers). The attacker unknown: only with
--the cell of the unit under the fire of known towers (EnemyAM:TowersAt), to the place of clearOfTowers;
--not close to the target of a push under towers (weighed). Never one of the group of raiders (order 124, pandaro: hit, they
--go on with what they do). Never on the march (order 142, pandaro: Marches): there they go back all together, or nobody.
--A MOVE, with its timeout (MilitaryB:TimeoutTo); until it arrives (stepArrived), its timeout (stepUntil) or a march, linePlace
--and arcPlaces give it no order and a new hit no step (Steps); then it is back as before (its place and its arc given again). A
--line stepback in the black box, place where the unit is (placeOf)
function MilitaryTM:stepBack(behaviour, ATTACKER, attackerID, frame)
	local LINE = behaviour.post and self.LINES[behaviour.post]
	if not LINE or behaviour.guard or self:Marches(behaviour) or self:Steps(behaviour, frame) then
		return
	end
	if ATTACKER and ATTACKER.mtype == "air" then
		return
	end
	local range, reach, kind = behaviour.UNIT.maxRange or 0, 0, "unknown"
	local attackerX, attackerZ, _ = nil, nil, nil ---@type number?, number?, number?
	if ATTACKER then
		attackerX, _, attackerZ = spGetUnitPosition(attackerID)
	end
	if attackerX then
		reach, kind = ATTACKER.RANGE.G, ATTACKER.isImmobile and "building" or "mobile"
		if reach <= range then
			return
		end
	end
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local toX, toZ, before = x, z, -1
	if attackerX then
		local far = reach + MilitaryTM.LINE_SPACING
		before = mathSqrt(Toolbox.DistanceSquared(attackerX, attackerZ, x, z))
		local called = LINE.fighting and behaviour.called == LINE.fightId
		local stays = kind == "mobile" and (called or before <= behaviour.UNIT.RANGE.G)
			or kind == "building" and self:weighed(LINE, attackerX, attackerZ, reach)
		if stays or before >= far or before <= 0 then
			return
		end
		toX, toZ = attackerX + (x - attackerX) * far / before, attackerZ + (z - attackerZ) * far / before
		toX, toZ = self:clearOfTowers(toX, toZ)
	else
		if self.ai.enemyam:TowersAt(x, z) <= 0 or self:weighed(LINE, x, z, 0) then
			return
		end
		toX, toZ = self:clearOfTowers(x, z)
	end
	toX, toZ = math.min(Game.mapSizeX - 8, math.max(8, toX)), math.min(Game.mapSizeZ - 8, math.max(8, toZ))
	local timeout = behaviour:TimeoutTo(x, z, toX, toZ)
	behaviour:Order(CMD.MOVE, toX, toZ, timeout, "step")
	behaviour.stepUntil, behaviour.lineX, behaviour.fightX = timeout, nil, nil
	if DebugGM.BLACKBOX then
		local after = attackerX and mathSqrt(Toolbox.DistanceSquared(attackerX, attackerZ, toX, toZ)) or -1
		local text = "def=%s by=%s kind=%s range=%d reach=%d before=%d after=%d moved=%d x=%d z=%d place=%s"
		local moved = mathSqrt(Toolbox.DistanceSquared(x, z, toX, toZ))
		local by = attackerX and ATTACKER.name or "unknown"
		local def, place = behaviour.UNIT.name, self:placeOf(behaviour)
		local line = string.format(text, def, by, kind, range, reach, before, after, moved, x, z, place)
		DebugGM.BB(frame, self.teamId, "stepback", line)
	end
end

--the unit is on the march: of the army from the start of a push till it arrives, or on its way back to the line, or of the
--block that goes to the army
function MilitaryTM:Marches(behaviour)
	local phase, post = self.ai.tactictm.phase, behaviour.post
	return post == BLOCK_KEY or post == FRONT_KEY and (phase == "advance" or phase == "retreat")
end

function MilitaryTM:Steps(behaviour, frame) --the unit is stepping back (stepBack): a march ends it
	return frame < (behaviour.stepUntil or 0) and not self:Marches(behaviour)
end

--idle within LINE_MOVE of the place of its last order: the step back is over. Idle elsewhere, it did not arrive
function MilitaryTM:stepArrived(behaviour)
	local x, z = behaviour:Position()
	local TO, far = behaviour.PARAMS, MilitaryTM.LINE_MOVE
	if x and Toolbox.DistanceSquared(x, z, TO[1], TO[3]) <= far * far then
		behaviour.stepUntil = 0
	end
end

-- the wounded of the line, healed where they stand by a rez (order 95)

--the wounded of the line, in LINE_WOUNDED, once a turn with a rez (turnSupports): the units on its posts, of the
--group of raiders too while it waits, not on a leak (nor of the block on its way to the army, BLOCK_KEY), under
--REPAIRED_HEALTH and not called to a fight
function MilitaryTM:lookLineWounded()
	local LIST, count = self.LINE_WOUNDED, 0
	local last = self.ai.tactictm:GuardWaits(GUARD_KEY) and GUARD_KEY or GUARD_KEY + 1
	for anchor = last, FRONT_KEY do
		local LINE = self.LINES[anchor]
		for n = 1, LINE and LINE.count or 0 do
			local behaviour = LINE.MEMBERS[n]
			local called = LINE.fighting and behaviour.called == LINE.fightId
			local health, most = behaviour:Health()
			if not called and health and health < REPAIRED_HEALTH * most then
				count = count + 1
				LIST[count] = behaviour
			end
		end
	end
	Toolbox.ClearTail(LIST, count)
end

--the wounded unit of the line that the rez (support) heals: its own until it is healed, else the closest under
--RETREAT_HEALTH that is not of another rez (healTaken); only where it may go (mayHeal); nil if none
function MilitaryTM:woundedFor(support)
	local x, z = support:Position()
	local best, least = nil, math.huge ---@type table?, number
	for n = 1, x and #self.LINE_WOUNDED or 0 do
		local behaviour = self.LINE_WOUNDED[n]
		local health, most = behaviour:Health()
		local toX, toZ = behaviour:Position()
		if health and toX then
			if support.heals == behaviour then
				if self:mayHeal(support, x, z, toX, toZ) then
					return behaviour
				end
			elseif health < RETREAT_HEALTH * most then
				local far = Toolbox.DistanceSquared(x, z, toX, toZ)
				local free = far < least and not self:healTaken(support, behaviour, toX, toZ, far)
				if free and self:mayHeal(support, x, z, toX, toZ) then
					best, least = behaviour, far
				end
			end
		end
	end
	return best
end

--the wounded unit at toX, toZ is of another rez: one heals it, or a free one of the same network is closer to it than
--far (squared), reaches it from where it is, and takes it at its turn. The rez that reclaims (Reclaimer) keeps no one
--away: it has its wrecks
function MilitaryTM:healTaken(support, behaviour, toX, toZ, far)
	local first = self:Reclaimer()
	for _, OTHER in ipairs(self.SUPPORTS) do
		if OTHER ~= support and OTHER.rez then
			if OTHER.heals == behaviour then
				return true
			elseif not OTHER.heals and OTHER ~= first and OTHER.UNIT.mtype == support.UNIT.mtype then
				local x, z = OTHER:Position()
				local closer = x and Toolbox.DistanceSquared(x, z, toX, toZ) < far
				if closer and self.ai.mapgm:Reachable(OTHER.UNIT.mtype, x, z, toX, toZ) then
					return true
				end
			end
		end
	end
	return false
end

--the rez at x, z may go to heal at toX, toZ: as for its wrecks (rezCellGood), no threat for it there, not beyond the
--line, reached
function MilitaryTM:mayHeal(support, x, z, toX, toZ)
	local i = self.ai.gridgm:RawPosToIndex(toX, toZ)
	if not i or self.ai.enemyam:ThreatFor(support.UNIT, i) > 0 or self.ai.tactictm:Beyond(toX, toZ) then
		return false
	end
	return self.ai.mapgm:Reachable(support.UNIT.mtype, x, z, toX, toZ)
end
