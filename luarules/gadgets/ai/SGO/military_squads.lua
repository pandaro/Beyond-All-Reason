--the squads of MilitaryTM beyond forming and joining (military_tm.lua): the split of a squad that takes a mission with
--more force than it needs, and the support. A support unit (radar, jammer, targeting, antiair, a shield: categories of
--ArmyGM) makes no squad: it guards a unit of the closest active squad that it reaches, and finds another when that one
--is gone. An antiair goes with a squad of attack only if StrategyAM knows of enemy planes and a plane has hit a squad
--of attack, AA_PER_ATTACK at most a squad; else with the other missions

--TEMPORARY: the numbers of the squads
local SPLIT = 1.5 --@tune 1 3 force over the need of the mission (at least a raider of the enemy) beyond which units stay forming
local AA_PER_ATTACK = 2 --@tune 1 2 antiair units at most with a squad of attack
--the categories of ArmyGM of the support that moves; a unit with a shield is support too
---@type table<string, boolean>
local SUPPORT = { radar = true, jammer = true, targeting = true, antiair = true }

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitDefID = Spring.GetUnitDefID

function MilitaryTM.IsSupport(UNIT)
	return SUPPORT[UNIT.category] == true or (UNIT.shieldRadius or 0) > 0
end

-- the split

function MilitaryTM:splitLimit(need) --the force of a squad over which its units stay forming
	return SPLIT * math.max(need, self.ai.statictm:groundLeast())
end

function MilitaryTM:Full(force, need) --a squad of this force has what a mission that needs need asks, and more
	return force >= self:splitLimit(need)
end

local function dearerFirst(a, b)
	return a.UNIT.metalCost > b.UNIT.metalCost
end

--the squad takes a mission that needs need, where there is force already: its units beyond the split limit leave it,
--the cheapest first, while what is left is at the limit or more. They make a new squad that forms (placeRest), its
--return; nil if none leaves
function MilitaryTM:split(SQUAD, need, there)
	local keep = self:splitLimit(need) - there
	local MEMBERS = SQUAD.MEMBERS
	if #MEMBERS < 2 or SQUAD.force <= keep then
		return nil
	end
	table.sort(MEMBERS, dearerFirst)
	local REST = nil ---@type table?
	while #MEMBERS > 1 do
		local behaviour = MEMBERS[#MEMBERS]
		local cost = behaviour.UNIT.metalCost
		if SQUAD.force - cost < keep then
			break
		end
		MEMBERS[#MEMBERS] = nil
		SQUAD.force = SQUAD.force - cost
		REST = REST or self:newSquad(SQUAD.mtype, behaviour.UNIT)
		self:addMember(REST, behaviour)
	end
	if REST then
		SQUAD.dirty = true
		self.counts.split = self.counts.split + 1
	end
	return REST
end

--the units that a split left: the squad that forms at the rally point if the squad that split was that one and there
--is none now; else back to the rally point, where they join the one that forms
function MilitaryTM:placeRest(REST, wasForming)
	if not REST then
		return
	end
	if wasForming and not self.FORMING[REST.mtype] then
		self.FORMING[REST.mtype] = REST
	elseif self:centre(REST) then
		self:goBack(REST)
	end
end

-- the support

function MilitaryTM:addSupport(behaviour)
	behaviour.support = true
	behaviour.attached, behaviour.guarded, behaviour.waiting = false, false, false
	self.SUPPORTS[#self.SUPPORTS + 1] = behaviour
	self:attach(behaviour)
end

function MilitaryTM:removeSupport(behaviour) --it is dead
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

function MilitaryTM:turnSupports() --every support that is not with a squad it may follow looks for one
	local SUPPORTS = self.SUPPORTS
	for n = 1, #SUPPORTS do
		local support = SUPPORTS[n]
		if not support.wounded and not self:followsWell(support) then
			self:attach(support)
		end
	end
end

--it guards a unit that is still in its squad, and the squad is one it may follow
function MilitaryTM:followsWell(support)
	local SQUAD, guarded = support.attached, support.guarded
	return SQUAD ~= false and guarded ~= false and guarded.squad == SQUAD and self:mayFollow(support, SQUAD)
end

function MilitaryTM:airOnAttacks() --StrategyAM knows of enemy planes, and a plane has hit a squad of attack
	local strategyam = self.ai.strategyam ---@type table?
	return self.airHitFrame ~= nil and strategyam ~= nil and strategyam:LastAir() ~= nil
end

--an active squad (or one that goes back with it) with units; an antiair only with an attack while airOnAttacks, and
--AA_PER_ATTACK antiair at most there
function MilitaryTM:mayFollow(support, SQUAD)
	if SQUAD.gone or SQUAD.state == "forming" or #SQUAD.MEMBERS == 0 then
		return false
	end
	local attack = SQUAD.MISSION and SQUAD.MISSION.name == "attack"
	if support.UNIT.category ~= "antiair" or not attack then
		return true
	elseif not self:airOnAttacks() then
		return false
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
--to the rally point of its network, once
function MilitaryTM:attach(support)
	local x, z = support:Position()
	if not x then
		return
	end
	local mapgm, mtype = self.ai.mapgm, support.UNIT.mtype
	local best, closest = nil, math.huge ---@type table?, number
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.state == "active" and self:mayFollow(support, SQUAD) then
			local distance = self:distanceSquared(x, z, SQUAD.centreX, SQUAD.centreZ)
			if distance < closest and mapgm:Reachable(mtype, x, z, SQUAD.centreX, SQUAD.centreZ) then
				best, closest = SQUAD, distance
			end
		end
	end
	if not best then
		support.attached, support.guarded = false, false
		self:supportWaits(support, x, z)
		return
	end
	local guarded = best.leader or best.MEMBERS[1]
	support.attached, support.guarded, support.waiting = best, guarded, false
	support:Guard(guarded.id)
	self.counts.attached = self.counts.attached + 1
	if support.UNIT.category == "antiair" and best.MISSION.name == "attack" then
		self.counts.aaAttack = self.counts.aaAttack + 1
	end
end

function MilitaryTM:supportWaits(support, x, z) --to the rally point of its network, if it is far and not on its way
	local RALLY = self.RALLY[support.UNIT.mtype]
	if support.waiting or not RALLY then
		return
	end
	support.waiting = true
	if self:distanceSquared(x, z, RALLY.x, RALLY.z) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		support:Order(CMD.MOVE, RALLY.x, RALLY.z, self:unitTimeout(support, x, z, RALLY.x, RALLY.z))
	end
end

--a unit of a squad of attack is hit (attacker: the unit of the framework, nil if unknown): by a plane, the antiair may
--go with the attacks (airOnAttacks)
function MilitaryTM:hitBy(behaviour, attacker)
	local SQUAD = behaviour.squad
	if self.airHitFrame or not attacker or not (SQUAD and SQUAD.MISSION and SQUAD.MISSION.name == "attack") then
		return
	end
	local attackerDefID = spGetUnitDefID(attacker:ID())
	local ATTACKER = attackerDefID and self.ai.armygm.DEFS[attackerDefID] ---@type table?
	if ATTACKER and ATTACKER.mtype == "air" then
		self.airHitFrame = spGetGameFrame()
	end
end
