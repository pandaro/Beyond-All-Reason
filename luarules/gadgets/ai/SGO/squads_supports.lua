--the support of SquadsTM (squads_tm.lua). A support unit (radar, jammer, targeting, antiair, a shield: categories of
--ArmyGM, MilitaryTM.IsSupport; a rez, military_rez.lua) makes no squad: it guards a unit of the closest active squad that
--it reaches, and finds another when that one is gone. A rez goes to a cell of wrecks (rezArea, order 32); without one it
--follows only an active squad of its network, with a FIGHT behind it (rezFight) instead of the guard; with its squad no
--longer active it goes to the rally point (supportWaits). An antiair goes with a squad of a mission with aaWhenHit (the attack) only if
--EnemyAM knows of enemy planes and a plane has hit such a squad, AA_PER_ATTACK at most a squad; else with the other
--missions of the ground, but the unfollowed ones. A squad that planes hit (an attack while airOnAttacks, a defense
--with damage by planes within the range on the air of the antiair from its goal, DamageAM) comes first for an
--antiair, AA_PER_ATTACK at most a squad too, and calls the antiair of the quiet ones (T81)

--TEMPORARY: the numbers of the support
local AA_PER_ATTACK = 2 --@tune 1 2 antiair units at most with a squad of attack, or with a defense that planes hit

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitDefID = Spring.GetUnitDefID

function SquadsTM:addSupport(behaviour)
	behaviour.support = true
	behaviour.attached, behaviour.guarded, behaviour.waiting = false, false, false
	self.SUPPORTS[#self.SUPPORTS + 1] = behaviour
	self:attach(behaviour)
end

function SquadsTM:removeSupport(behaviour) --it is dead
	local SUPPORTS = self.SUPPORTS
	for n = 1, #SUPPORTS do
		if SUPPORTS[n] == behaviour then
			SUPPORTS[n] = SUPPORTS[#SUPPORTS]
			SUPPORTS[#SUPPORTS] = nil
			break
		end
	end
	behaviour.attached, behaviour.guarded = false, false
end

function SquadsTM:turnSupports() --every support that is not with a squad it may follow looks for one
	local SUPPORTS = self.SUPPORTS
	for n = 1, #SUPPORTS do
		local support = SUPPORTS[n]
		if support.rez and not support.wounded then
			if self:rezPush(support) then
				support.attached, support.guarded, support.waiting = false, false, false
			elseif self:rezArea(support) then
				support.attached, support.guarded, support.waiting = false, false, false
			elseif self:followsWell(support) and support.attached.state == "active" then
				self:rezFight(support, support.attached)
			else
				self:attach(support)
			end
		elseif not support.wounded then
			if not self:followsWell(support) then
				self:attach(support)
			elseif support.UNIT.category == "antiair" and not self:airHit(support.attached, support) then
				self:attach(support, true) --a squad that planes hit calls it
			end
		end
	end
end

--it guards a unit that is still in its squad, and the squad is one it may follow
function SquadsTM:followsWell(support)
	local SQUAD, guarded = support.attached, support.guarded
	return SQUAD ~= false and guarded ~= false and guarded.squad == SQUAD and self:mayFollow(support, SQUAD)
end

function SquadsTM:airOnAttacks() --EnemyAM knows of enemy planes, and a plane has hit a squad of attack
	return self.airHitFrame ~= nil and self.ai.enemyam:LastAir() > 0
end

--planes hit the squad, for the antiair support: an attack while airOnAttacks, a defense with damage by planes within
--the range on the air of support from its goal (DamageAM); once a frame for a range
function SquadsTM:airHit(SQUAD, support)
	local frame, range = spGetGameFrame(), support.UNIT.RANGE.A
	if SQUAD.airHitFrame == frame and SQUAD.airHitRange == range then
		return SQUAD.airHit
	end
	local MISSION, hit = SQUAD.MISSION or MilitaryTM.NO_MISSION, false ---@type table, boolean
	if MISSION.aaWhenHit then
		hit = self:airOnAttacks()
	elseif MISSION.defends then
		local damageam = self.ai.damageam ---@type table?
		hit = damageam ~= nil and damageam:AirDamage(SQUAD.GOAL.x, SQUAD.GOAL.z, range) > 0
	end
	SQUAD.airHit, SQUAD.airHitFrame, SQUAD.airHitRange = hit, frame, range
	return hit
end

--an active squad (or one that goes back with it) with units, of the ground; an antiair only with an attack while
--airOnAttacks, and AA_PER_ATTACK antiair at most with a squad that planes hit
function SquadsTM:mayFollow(support, SQUAD)
	if SQUAD.gone or SQUAD.state == "forming" or #SQUAD.MEMBERS == 0 then
		return false
	end
	local MISSION = SQUAD.MISSION or MilitaryTM.NO_MISSION
	if MISSION.unfollowed then --too slow for a raid, and planes
		return false
	end
	if support.rez then --an active squad of its network
		return SQUAD.state == "active" and SQUAD.mtype == support.UNIT.mtype
	elseif support.UNIT.category ~= "antiair" then
		return true
	elseif not self:airHit(SQUAD, support) then
		return not MISSION.aaWhenHit
	end
	local count = 0
	for _, OTHER in ipairs(self.SUPPORTS) do
		if OTHER ~= support and OTHER.attached == SQUAD and OTHER.UNIT.category == "antiair" then
			count = count + 1
		end
	end
	return count < AA_PER_ATTACK
end

--the closest active squad that it may follow and reaches: it guards its leader, or its first unit; with none, it goes
--to the rally point of its network, once. An antiair takes first the closest that planes hit (airHit); only those with
--hit, and with none it stays where it is
function SquadsTM:attach(support, hit)
	local x, z = support:Position()
	if not x then
		return
	end
	local mapgm, mtype = self.ai.mapgm, support.UNIT.mtype
	local antiair = support.UNIT.category == "antiair"
	local best, closest, bestHit = nil, math.huge, false ---@type table?, number, boolean
	for _, SQUAD in ipairs(self.SQUADS) do
		local squadHit = antiair and SQUAD.state == "active" and self:airHit(SQUAD, support)
		local wanted = SQUAD.state == "active" and (squadHit or not hit and not bestHit)
		if wanted and self:mayFollow(support, SQUAD) then
			local distance = Toolbox.DistanceSquared(x, z, SQUAD.centreX, SQUAD.centreZ)
			local better = squadHit and not bestHit or distance < closest
			if better and mapgm:Reachable(mtype, x, z, SQUAD.centreX, SQUAD.centreZ) then
				best, closest, bestHit = SQUAD, distance, squadHit
			end
		end
	end
	if hit and not best then
		return
	elseif not best then
		support.attached, support.guarded = false, false
		self:supportWaits(support, x, z)
		return
	end
	local guarded = best.leader or best.MEMBERS[1]
	support.attached, support.guarded, support.waiting = best, guarded, false
	if support.rez then
		self:rezFight(support, best)
	else
		support:Guard(guarded.id)
	end
	self.counts.attached = self.counts.attached + 1
	if antiair and best.MISSION.aaWhenHit then
		self.counts.aaAttack = self.counts.aaAttack + 1
	elseif bestHit then
		self.counts.aaGarrison = self.counts.aaGarrison + 1
	end
end

function SquadsTM:supportWaits(support, x, z) --to the rally point of its network, if it is far and not on its way
	local RALLY = self.RALLY[support.UNIT.mtype]
	if support.waiting or not RALLY then
		return
	end
	support.waiting, support.rezX = true, nil
	if Toolbox.DistanceSquared(x, z, RALLY.x, RALLY.z) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		support:Order(CMD.MOVE, RALLY.x, RALLY.z, self:unitTimeout(support, x, z, RALLY.x, RALLY.z))
	end
end

--the FIGHT of a rez behind its squad: from the centre of the squad toward the rally point of its network, its circle
--away (MilitaryTM:Circle; the rally point if closer), with ALT or not (MilitaryTM:RezAlt). Given again only when that
--point is REZ_MOVE cells away from the last one (order 31) or ALT changes; no timeout: the next one replaces it
function SquadsTM:rezFight(support, SQUAD)
	local militarytm = self.ai.militarytm
	local x, z = SQUAD.centreX, SQUAD.centreZ
	local RALLY = self.RALLY[SQUAD.mtype]
	if RALLY then
		local dx, dz = RALLY.x - x, RALLY.z - z
		local far = math.sqrt(dx * dx + dz * dz)
		if far > 0 then
			local back = math.min(far, militarytm:Circle(SQUAD)) / far
			x, z = x + dx * back, z + dz * back
		end
	end
	local alt, why = militarytm:RezAlt(support, x, z)
	local near = MilitaryTM.REZ_MOVE * self.ai.gridgm.gridSize
	local lastX = support.rezX
	support.rezWhy = why
	if lastX and alt == support.rezAlt and Toolbox.DistanceSquared(x, z, lastX, support.rezZ) <= near * near then
		return
	end
	support.rezX, support.rezZ, support.rezAlt = x, z, alt
	self:UnitOrder(support, CMD.FIGHT, x, z, nil, MilitaryTM.RezOptions(alt))
	self.counts.rezFights = self.counts.rezFights + 1
end

--the rez in its cell of wrecks (MilitaryTM:RezCell): one FIGHT to the middle of the cell, with ALT or not (RezAlt),
--given again only when the cell or ALT changes. False without a cell
function SquadsTM:rezArea(support)
	local militarytm = self.ai.militarytm
	local i = militarytm:RezCell(support)
	support.rezCell = i
	if not i then
		return false
	end
	local POS = self.ai.gridgm.CELLS[i].POS
	local alt, why = militarytm:RezAlt(support, POS.x, POS.z)
	support.rezWhy = why
	if support.rezX == POS.x and support.rezZ == POS.z and alt == support.rezAlt then
		return true
	end
	support.rezX, support.rezZ, support.rezAlt = POS.x, POS.z, alt
	self:UnitOrder(support, CMD.FIGHT, POS.x, POS.z, nil, MilitaryTM.RezOptions(alt))
	self.counts.rezFights = self.counts.rezFights + 1
	return true
end

--a rez idle in its cell of wrecks: what the engine found there is done, the cell is left (EcoAM sees it late)
function SquadsTM:rezIdle(support)
	if support.rezCell then
		support.rezLeft, support.rezCell = support.rezCell, nil
	end
end

--a unit of a squad of attack is hit (attacker: the unit of the framework, nil if unknown): by a plane, the antiair may
--go with the attacks (airOnAttacks)
function SquadsTM:hitBy(behaviour, attacker)
	local SQUAD = behaviour.squad
	if self.airHitFrame or not attacker or not (SQUAD and SQUAD.MISSION and SQUAD.MISSION.aaWhenHit) then
		return
	end
	local attackerDefID = spGetUnitDefID(attacker:ID())
	local ATTACKER = attackerDefID and self.ai.armygm.DEFS[attackerDefID] ---@type table?
	if ATTACKER and ATTACKER.mtype == "air" then
		self.airHitFrame = spGetGameFrame()
	end
end

--the rez in a push (order 52, MilitaryTM:PushRepair): behind the group, it repairs an area, given again once the place
--moved; true. Out of a push false, and one that was in it gives its FIGHT again (rezArea, rezFight)
function SquadsTM:rezPush(support)
	local x, z, radius, move = self.ai.militarytm:PushRepair()
	if not x then
		if support.pushX then
			support.pushX, support.rezX = nil, nil
		end
		return false
	end
	if not support.pushX or Toolbox.DistanceSquared(x, z, support.pushX, support.pushZ) > move * move then
		support.pushX, support.pushZ = x, z
		OrderQueue.RepairArea(support, x, z, radius, true)
		self.otherOrders = self.otherOrders + 1
	end
	return true
end
