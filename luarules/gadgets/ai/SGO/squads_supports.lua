--the support of SquadsTM (squads_tm.lua). A support unit (radar, jammer, targeting, a shield: categories of
--ArmyGM, MilitaryTM.IsSupport; a rez, military_rez.lua) makes no squad: it guards a unit of the closest active squad that
--it reaches, and finds another when that one is gone. A rez (order 59, pandaro: only FIGHT, never REPAIR): the first
--of the team only reclaims (rezReclaim: RECLAIM on its cell of wrecks); the others, with the army pushing, behind it
--(rezBehind); else to a cell of wrecks (rezArea, order 32); else behind the army on the line; with no army it follows
--only an active squad of its network, with a FIGHT behind it (rezFight) instead of the guard; with its squad no longer
--active it goes to the rally point (supportWaits). Order 88 (pandaro: behind the units): out of a push a rez has no place
--beyond the line (BuildingsTM:BeyondWork), and one found there leaves its work and comes back (rezRecall). The mobile antiair is no support since order 63 (pandaro: never in
--the base, it is army as the others)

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
			local placed = self:rezRecall(support)
				or self:rezReclaim(support)
				or self:rezBehind(support, true)
				or self:rezArea(support)
				or self:rezBehind(support, false)
			if placed then
				support.attached, support.guarded, support.waiting = false, false, false
			elseif self:followsWell(support) and support.attached.state == "active" then
				self:rezFight(support, support.attached)
			else
				self:attach(support)
			end
		elseif not support.wounded and not self:followsWell(support) then
			self:attach(support)
		end
	end
end

--it guards a unit that is still in its squad, and the squad is one it may follow
function SquadsTM:followsWell(support)
	local SQUAD, guarded = support.attached, support.guarded
	return SQUAD ~= false and guarded ~= false and guarded.squad == SQUAD and self:mayFollow(support, SQUAD)
end

--an active squad (or one that goes back with it) with units, of the ground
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
	end
	return true
end

--the closest active squad that it may follow and reaches: it guards its leader, or its first unit; with none, it goes
--to the rally point of its network, once
function SquadsTM:attach(support)
	local x, z = support:Position()
	if not x then
		return
	end
	local mapgm, mtype = self.ai.mapgm, support.UNIT.mtype
	local best, closest = nil, math.huge ---@type table?, number
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.state == "active" and self:mayFollow(support, SQUAD) then
			local distance = Toolbox.DistanceSquared(x, z, SQUAD.centreX, SQUAD.centreZ)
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
	if support.rez then
		self:rezFight(support, best)
	else
		support:Guard(guarded.id, "help")
	end
	self.counts.attached = self.counts.attached + 1
end

function SquadsTM:supportWaits(support, x, z) --to the rally point of its network, if it is far and not on its way
	local RALLY = self.RALLY[support.UNIT.mtype]
	if support.waiting or not RALLY then
		return
	end
	support.waiting, support.rezX = true, nil
	if Toolbox.DistanceSquared(x, z, RALLY.x, RALLY.z) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		support:Order(CMD.MOVE, RALLY.x, RALLY.z, self:unitTimeout(support, x, z, RALLY.x, RALLY.z), "rally")
	end
end

--order 88: a rez beyond the line of the builders (BuildingsTM:BeyondWork), not behind the push nor on the way back from it
--(pushX), leaves its work and goes to the point of the line closest to it (WorkPoint) by MOVE, given again once that
--moved more than LINE_MOVE; true if so
function SquadsTM:rezRecall(support)
	local militarytm, buildingstm = self.ai.militarytm, self.ai.buildingstm
	local x, z = support:Position()
	local push = support.pushX and (militarytm.army == "push" or militarytm.returning)
	if not x or push or not buildingstm:BeyondWork(x, z) then
		support.recallX = nil
		return false
	end
	support.rezCell, support.reclaimCell, support.rezX = nil, nil, nil
	local toX, toZ = buildingstm:WorkPoint(x, z)
	local far, lastX = MilitaryTM.LINE_MOVE ^ 2, support.recallX
	if toX and (not lastX or Toolbox.DistanceSquared(toX, toZ, lastX, support.recallZ) > far) then
		support.recallX, support.recallZ = toX, toZ
		support:Order(CMD.MOVE, toX, toZ, self:unitTimeout(support, x, z, toX, toZ), "return")
	end
	return true
end

--the FIGHT of a rez behind its squad: from the centre of the squad toward the rally point of its network, its circle
--away (MilitaryTM:Circle; the rally point if closer), with ALT or not (MilitaryTM:RezAlt). Given again only when that
--point is REZ_MOVE cells away from the last one (order 31) or ALT changes; no timeout: the next one replaces it. Never
--beyond the line (order 88): it waits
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
	local unitX, unitZ = support:Position()
	if unitX and self.ai.buildingstm:BeyondWork(x, z) then
		self:supportWaits(support, unitX, unitZ)
		return
	end
	local alt, why = militarytm:RezAlt(support, x, z)
	local near = MilitaryTM.REZ_MOVE * self.ai.gridgm.gridSize
	local lastX = support.rezX
	support.rezWhy = why
	if lastX and alt == support.rezAlt and Toolbox.DistanceSquared(x, z, lastX, support.rezZ) <= near * near then
		return
	end
	support.rezX, support.rezZ, support.rezAlt, support.why = x, z, alt, "rez"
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
	support.rezX, support.rezZ, support.rezAlt, support.why = POS.x, POS.z, alt, "rez"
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

--the rez behind the army (order 59, MilitaryTM:Behind): pushing only with push (order 88: who was behind it, on the way
--back too: returning), else in any state, not beyond the line (order 88); one FIGHT there, with
--ALT or not (RezAlt), given again once the place moved more than LINE_MOVE, ALT changed, or it stands still with work
--in its reach (MilitaryTM:WorkNear); true. False with no army, or not pushing with push (pushX: behind the push)
function SquadsTM:rezBehind(support, push)
	local militarytm = self.ai.militarytm
	local x, z, _, move = nil, nil, 0, 0 ---@type number?, number?, number, number
	if not push or militarytm.army == "push" or militarytm.returning and support.pushX then
		x, z, _, move = militarytm:Behind()
	end
	if x and not push and self.ai.buildingstm:BeyondWork(x, z) then
		x = nil
	end
	support.pushX = push and x or nil
	if not x then
		return false
	end
	local alt, why = militarytm:RezAlt(support, x, z)
	support.rezWhy = why
	local lastX, unitX, unitZ = support.rezX, support:Position()
	local moved = not lastX or alt ~= support.rezAlt or Toolbox.DistanceSquared(x, z, lastX, support.rezZ) > move * move
	if moved or unitX and militarytm:WorkNear(support, unitX, unitZ) then
		support.rezX, support.rezZ, support.rezAlt = x, z, alt
		support.why = push and militarytm:armyWhy() or "rez"
		self:UnitOrder(support, CMD.FIGHT, x, z, nil, MilitaryTM.RezOptions(alt))
		self.counts.rezFights = self.counts.rezFights + 1
	end
	return true
end

--the rez that reclaims (order 59, pandaro): the first rez of the team (SUPPORTS), the next when it dies; nil if none
function SquadsTM:Reclaimer()
	for _, support in ipairs(self.SUPPORTS) do
		if support.rez and support.UNIT.canResurrect then
			return support
		end
	end
	return nil
end

--the rez that reclaims (Reclaimer) on its cell of wrecks (MilitaryTM:RezCell): RECLAIM on the area of the cell (a
--radius that covers it; never resurrect nor repair: the engine takes the wrecks that could be resurrected too), given
--again when the cell changes; true. False for the others, and without a cell (it does as the others)
function SquadsTM:rezReclaim(support)
	local i = support == self:Reclaimer() and self.ai.militarytm:RezCell(support)
	if not i then
		support.reclaimCell = nil
		return false
	end
	support.rezCell, support.rezWhy = i, "reclaim"
	if support.reclaimCell ~= i then
		support.reclaimCell, support.rezX, support.why = i, nil, "rez"
		local grid = self.ai.gridgm
		local POS = grid.CELLS[i].POS
		self:UnitArea(support, CMD.RECLAIM, POS.x, POS.z, grid.gridSize * 0.71)
		self.counts.reclaims = self.counts.reclaims + 1
	end
	return true
end
