shard_include("faction_lists")

--the wounded of MilitaryTM (micro of level 1): a unit hit under RETREAT_HEALTH never leaves its squad alone (T78: 40%
--of the metal of the army died as wounded out of their squad); it goes to be repaired when the squad that forms stands
--still at its rally point with a nano turret of ours within REPAIR_REACH of it (WoundedAtRally). It goes, as MOVE with a
--timeout, near the closest nano turret of ours, which repairs it on its patrol (NanosB); with none, to the rally point of
--its network. A wounded unit that dies on its way is counted (woundedDead, a line wounded_dead in the black box). The
--short list of the wounded is looked at every turn: over REPAIRED_HEALTH the unit is back in the squad that forms in its
--network; till then it stays as long as its nano turret is alive and reaches it, a busy one too. Its turret gone, on the
--way too, or idle at the rally point, it goes to another one, or is back unrepaired with none; idle out of the reach of
--its turret, it is back unrepaired. Who is hurt on the line and has no nano turret near its rally point is healed where
--it stands, by a rez (woundedFor, MilitaryTM:rezHeal)

--TEMPORARY: the numbers of the repair
local RETREAT_HEALTH = 0.5 --@tune 0.25 0.75 share of its health under which a unit goes to be repaired (BARb behaviour.json, retreat)
local REPAIRED_HEALTH = 0.9 --@tune 0.6 1 share of its health over which it is back
local NANO_NEAR = 0.5 --@tune 0.25 1 share of the build distance of a nano turret, from it, where the unit waits
local REPAIR_REACH = 1500 --@tune 750 3000 elmos from the rally point within which a nano turret of ours makes a wounded unit go

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local mathSqrt = math.sqrt
local NANO_KEY = "nano" --the category of ArmyGM of a nano turret, and its key in the lists of AlliesAM
local FRONT_KEY, GUARD_KEY = Toolbox.FRONT_KEY, Toolbox.GUARD_KEY --the posts of the line: the last and the first of their keys, in a row

-- the nano turrets of ours that repair: the cards of AlliesAM (x, z, UNIT), finished, of a nano turret of FactionLists,
-- that NanosB makes patrol (behaviours.lua): one with no orders does not repair (nanos_b.lua)

local function repairs(CARD)
	local FACTION = FactionLists[CARD.UNIT.side] ---@type table?
	return CARD.finished and CARD.x ~= nil and FACTION ~= nil and FACTION.nano == CARD.UNIT.name
end

--the card of the nano turret of ours that repairs closest to x, z; nil if none
function MilitaryTM:closestNano(x, z)
	local best, closest = nil, math.huge ---@type table?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, NANO_KEY)) do
		if repairs(CARD) then
			local distance = Toolbox.DistanceSquared(x, z, CARD.x, CARD.z)
			if distance < closest then
				best, closest = CARD, distance
			end
		end
	end
	return best
end

function MilitaryTM:hasNano() --a nano turret of ours that repairs
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, NANO_KEY)) do
		if repairs(CARD) then
			return true
		end
	end
	return false
end

-- the wounded

--a unit of a squad, or a support, is hit (MilitaryB:OwnerDamaged; attacker: the unit of the framework, nil if unknown):
--the circle of the squad reaches the range of the attacker, and the squad is in contact (military_engage.lua). The unit
--stays in its squad, whatever its health: WoundedAtRally sends it to be repaired
function MilitaryTM:Damaged(behaviour, attacker)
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
	behaviour.unrepaired = false --back unrepaired, it may go again once hit again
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
--the range of the unit: a building but in a push that weighed it (order 95, weighed), a mobile only while the unit is not called in a fight of the line (there
--the estimate decides). Where: on the way from the attacker to the unit, at its range + LINE_SPACING from it (nothing
--if the unit is there or farther), out of the known towers from there (clearOfTowers). The attacker unknown: only with
--the cell of the unit under the fire of known towers (EnemyAM:TowersAt), to the place of clearOfTowers;
--not close to the target of a push under towers (weighed). Never one of the group of raiders (order 124, pandaro: hit, they
--go on with what they do).
--A MOVE, with its timeout (MilitaryB:TimeoutTo); until then (stepUntil) linePlace and arcPlaces give it no order and a
--new hit no step; then it is back as before (its place and its arc given again). A line stepback in the black box
function MilitaryTM:stepBack(behaviour, ATTACKER, attackerID, frame)
	local LINE = behaviour.post and self.LINES[behaviour.post]
	if not LINE or behaviour.guard or behaviour.wounded or frame < (behaviour.stepUntil or 0) then
		return
	end
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local range, reach, kind = behaviour.UNIT.maxRange or 0, 0, "unknown"
	local attackerX, attackerZ, _ = nil, nil, nil ---@type number?, number?, number?
	if ATTACKER then
		attackerX, _, attackerZ = spGetUnitPosition(attackerID)
	end
	local toX, toZ, before = x, z, -1
	if attackerX then
		reach, kind = ATTACKER.RANGE.G, ATTACKER.isImmobile and "building" or "mobile"
		local far = reach + MilitaryTM.LINE_SPACING
		before = mathSqrt(Toolbox.DistanceSquared(attackerX, attackerZ, x, z))
		local called = LINE.fighting and behaviour.called == LINE.fightId
		local stays = kind == "mobile" and called
			or kind == "building" and self:weighed(LINE, attackerX, attackerZ, reach)
		if reach <= range or stays or before >= far or before <= 0 then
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
		local text = "def=%s by=%s kind=%s range=%d reach=%d before=%d after=%d moved=%d x=%d z=%d"
		local moved = mathSqrt(Toolbox.DistanceSquared(x, z, toX, toZ))
		local by = attackerX and ATTACKER.name or "unknown"
		local line = string.format(text, behaviour.UNIT.name, by, kind, range, reach, before, after, moved, x, z)
		DebugGM.BB(frame, self.teamId, "stepback", line)
	end
end

--its health under RETREAT_HEALTH: the health then, false if not (and for a unit back unrepaired, not hit since)
function MilitaryTM:hurt(behaviour)
	if behaviour.unrepaired then
		return false
	end
	local health, maxHealth = behaviour:Health()
	return health ~= nil and health < RETREAT_HEALTH * maxHealth and health
end

function MilitaryTM:wound(behaviour) --the unit leaves its squad and goes to be repaired
	self:leave(behaviour)
	behaviour.wounded, behaviour.idleThere, behaviour.woundFrame = true, false, spGetGameFrame()
	self.WOUNDED[#self.WOUNDED + 1] = behaviour
	self.counts.wounded = self.counts.wounded + 1
	self:toRepair(behaviour)
end

function MilitaryTM:nanoNear(x, z) --a nano turret of ours within REPAIR_REACH of x, z
	local nano = self:closestNano(x, z)
	return nano ~= nil and Toolbox.DistanceSquared(x, z, nano.x, nano.z) <= REPAIR_REACH * REPAIR_REACH
end

--where the squad stands still: the place where it forms, once there and out of contact (inContact); nil if it does
--not stand still
function MilitaryTM:standsAt(SQUAD)
	local x, z = SQUAD.rallyX, SQUAD.rallyZ
	if self:inContact(SQUAD) then
		return nil, nil
	elseif Toolbox.DistanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		return nil, nil
	end
	return x, z
end

--the squad stands still where it forms (standsAt) with a nano turret of ours within REPAIR_REACH of it: its units under
--RETREAT_HEALTH go to be repaired; true if the squad is gone after this
function MilitaryTM:WoundedAtRally(SQUAD)
	local x, z = self:standsAt(SQUAD)
	if not x or not self:nanoNear(x, z) then
		return false
	end
	local MEMBERS = SQUAD.MEMBERS
	for n = #MEMBERS, 1, -1 do
		local behaviour = MEMBERS[n]
		if behaviour and self:hurt(behaviour) then
			self:wound(behaviour)
		end
	end
	return SQUAD.gone
end

--a wounded unit is dead: counted, and its line
function MilitaryTM:woundedDead(behaviour)
	self.counts.woundedDead = self.counts.woundedDead + 1
	if DebugGM.BLACKBOX then
		local frame, x, z = spGetGameFrame(), behaviour:Position()
		local far = x and mathSqrt(Toolbox.DistanceSquared(x, z, behaviour.repairX, behaviour.repairZ)) or -1
		DebugGM.BB(
			frame,
			self.teamId,
			"wounded_dead",
			string.format(
				"def=%s at=%s frames=%d far=%d x=%d z=%d",
				behaviour.UNIT.name,
				behaviour.repairAt,
				frame - behaviour.woundFrame,
				far,
				x or -1,
				z or -1
			)
		)
	end
end

--MOVE near the closest nano turret of ours, at NANO_NEAR of its build distance (or where it is, if closer); with none,
--to the rally point of its network
function MilitaryTM:toRepair(behaviour)
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local nano = self:closestNano(x, z)
	local toX, toZ = nil, nil ---@type number?, number?
	if nano then
		local far = mathSqrt(Toolbox.DistanceSquared(x, z, nano.x, nano.z))
		local near = (nano.UNIT.buildDistance or 0) * NANO_NEAR
		if far <= near then
			toX, toZ = x, z
		else
			toX, toZ = nano.x + (x - nano.x) * near / far, nano.z + (z - nano.z) * near / far
		end
	else
		local RALLY = self.RALLY[behaviour.UNIT.mtype]
		toX, toZ = RALLY and RALLY.x or x, RALLY and RALLY.z or z
	end
	behaviour.repairAt, behaviour.repairNano, behaviour.idleThere = nano and "nano" or "rally", nano and nano.id, false
	behaviour.repairX, behaviour.repairZ = toX, toZ
	behaviour:Order(CMD.MOVE, toX, toZ, behaviour:TimeoutTo(x, z, toX, toZ), "repair")
end

function MilitaryTM:repairIdle(behaviour) --a wounded unit is where it is repaired (or its order was dropped)
	behaviour.idleThere = true
end

--the card of the nano turret where the wounded unit goes, or waits; nil if it is gone
function MilitaryTM:repairTurret(behaviour)
	local CARD = behaviour.repairNano and self.ai.alliesam:Unit(behaviour.repairNano)
	return CARD and not CARD.dead and CARD.team == self.teamId and repairs(CARD) and CARD or nil
end

local function inReach(behaviour, NANO) --the nano turret reaches the unit from where it is
	local x, z = behaviour:Position()
	local reach = NANO.UNIT.buildDistance or 0
	return x ~= nil and Toolbox.DistanceSquared(x, z, NANO.x, NANO.z) <= reach * reach
end

function MilitaryTM:repairElsewhere(behaviour) --to a nano turret of ours; with none, back unrepaired
	if self:hasNano() then
		self:toRepair(behaviour)
	else
		self:healed(behaviour, false, "noturret")
	end
end

--every wounded unit: back over REPAIRED_HEALTH; its nano turret gone, or idle at the rally point, elsewhere; idle out of
--the reach of its turret (its order was dropped, or the road is closed), back unrepaired
function MilitaryTM:turnWounded()
	local WOUNDED = self.WOUNDED
	for n = #WOUNDED, 1, -1 do
		local behaviour = WOUNDED[n]
		local health, maxHealth = behaviour:Health()
		if health then
			if health >= REPAIRED_HEALTH * maxHealth then
				self:healed(behaviour, true, "repaired")
			elseif behaviour.repairAt == "nano" then
				local NANO = self:repairTurret(behaviour)
				if not NANO then
					self:repairElsewhere(behaviour)
				elseif behaviour.idleThere and not inReach(behaviour, NANO) then
					self:healed(behaviour, false, "far")
				end
			elseif behaviour.idleThere then
				self:repairElsewhere(behaviour)
			end
		end
	end
end

function MilitaryTM:unwound(behaviour) --out of the list of the wounded
	behaviour.wounded = false
	local WOUNDED = self.WOUNDED
	for n = 1, #WOUNDED do
		if WOUNDED[n] == behaviour then
			table.remove(WOUNDED, n)
			return
		end
	end
end

--back from the repair: it joins the squad that forms; how: why it is back (repaired, noturret, far), for its line
--wounded_back in the black box
function MilitaryTM:healed(behaviour, repaired, how)
	self:unwound(behaviour)
	if repaired then
		self.counts.repaired = self.counts.repaired + 1
	else
		self.counts.unrepaired = self.counts.unrepaired + 1
	end
	behaviour.unrepaired = not repaired
	if DebugGM.BLACKBOX then
		local frame = spGetGameFrame()
		local text = "def=%s how=%s frames=%d"
		local line = string.format(text, behaviour.UNIT.name, how, frame - behaviour.woundFrame)
		DebugGM.BB(frame, self.teamId, "wounded_back", line)
	end
	self:toSquad(behaviour)
end

-- the wounded of the line, healed where they stand by a rez (order 95)

--the wounded of the line, in LINE_WOUNDED, once a turn (turnSupports): the units on its posts, of the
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
