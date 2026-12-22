--the support of SquadsTM (squads_tm.lua). A support unit (radar, jammer, targeting, a shield: categories of ArmyGM,
--MilitaryTM.IsSupport; a rez, military_rez.lua) makes no squad: it waits at the rally point of its network (supportWaits).
--A rez (order 59, pandaro: only FIGHT, never REPAIR): the first of the team only reclaims (rezReclaim: RECLAIM on its cell
--of wrecks); the others, with the army pushing, behind it (rezBehind); else to a cell of wrecks (rezArea, order 32); else
--behind the army on the line; with no army it goes to the rally point. The mobile antiair is no support since order 63
--(pandaro: never in the base, it is army as the others)

function SquadsTM:addSupport(behaviour)
	behaviour.support, behaviour.waiting = true, false
	self.SUPPORTS[#self.SUPPORTS + 1] = behaviour
	self:supportWaits(behaviour)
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
end

function SquadsTM:turnSupports() --a rez to its work, every other support to the rally point
	local SUPPORTS = self.SUPPORTS
	for n = 1, #SUPPORTS do
		local support = SUPPORTS[n]
		local placed = support.rez
			and (
				self:rezReclaim(support)
				or self:rezBehind(support, true)
				or self:rezArea(support)
				or self:rezBehind(support, false)
			)
		if placed then
			support.waiting = false
		else
			self:supportWaits(support)
		end
	end
end

function SquadsTM:supportWaits(support) --to the rally point of its network, if it is far and not on its way
	local x, z = support:Position()
	local RALLY = self.RALLY[support.UNIT.mtype]
	if not x or support.waiting or not RALLY then
		return
	end
	support.waiting, support.rezX = true, nil
	if Toolbox.DistanceSquared(x, z, RALLY.x, RALLY.z) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		support:Order(CMD.MOVE, RALLY.x, RALLY.z, self:unitTimeout(support, x, z, RALLY.x, RALLY.z), "rally")
	end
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

--the rez behind the army (order 59, MilitaryTM:Behind): pushing only with push, else in any state; one FIGHT there, with
--ALT or not (RezAlt), given again once the place moved more than LINE_MOVE, ALT changed, or it stands still with work
--in its reach (MilitaryTM:WorkNear); true. False with no army, or not pushing with push (pushX: behind the push)
function SquadsTM:rezBehind(support, push)
	local militarytm = self.ai.militarytm
	local x, z, _, move = nil, nil, 0, 0 ---@type number?, number?, number, number
	if not push or militarytm.army == "push" then
		x, z, _, move = militarytm:Behind()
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
