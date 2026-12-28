--the support of the army. A support unit (radar, jammer, targeting, a shield: categories of ArmyGM,
--MilitaryTM.IsSupport; a rez, military_rez.lua) makes no squad: it waits at the rally point of its network (supportWaits).
--A radar goes behind the army and moves with it (order 105, pandaro: radarBehind); with no army, to the rally point.
--A rez (order 59, pandaro: only FIGHT, never REPAIR): the first of the team only reclaims (rezReclaim: RECLAIM on its cell
--of wrecks) while it has one; the others, with the army pushing, behind it (rezBehind); else to a wounded unit of the line
--(rezHeal, order 95); else to a cell of wrecks (rezArea, order 32); else behind the army on the line; with no army it goes
--to the rally point. The mobile antiair is no support since order 63
--(pandaro: never in the base, it is army as the others)

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand

function MilitaryTM:addSupport(behaviour)
	behaviour.support, behaviour.waiting = true, false
	self.SUPPORTS[#self.SUPPORTS + 1] = behaviour
	if not self:radarBehind(behaviour) then
		self:supportWaits(behaviour)
	end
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
end

function MilitaryTM:turnSupports() --a rez to its work, a radar behind the army, else to the rally point
	local SUPPORTS = self.SUPPORTS
	for n = 1, #SUPPORTS do
		if SUPPORTS[n].rez then --only a rez reads the wounded of the line
			self:lookLineWounded()
			break
		end
	end
	for n = 1, #SUPPORTS do
		local support = SUPPORTS[n]
		local placed = support.rez
			and (
				self:rezReclaim(support)
				or self:rezBehind(support, true)
				or self:rezHeal(support)
				or self:rezArea(support)
				or self:rezBehind(support, false)
			)
		if placed or self:radarBehind(support) then
			support.waiting, support.rallyTimeout = false, 0
		else
			self:supportWaits(support)
		end
	end
end

--to the rally point of its network, if it is far and not on its way: a MOVE, given again only past its timeout
function MilitaryTM:supportWaits(support)
	local x, z = support:Position()
	local RALLY = self.RALLY[support.UNIT.mtype]
	if not x or not RALLY or support.waiting and spGetGameFrame() < support.rallyTimeout then
		return
	end
	support.waiting, support.rezX = true, nil
	if Toolbox.DistanceSquared(x, z, RALLY.x, RALLY.z) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		support.rallyTimeout = support:TimeoutTo(x, z, RALLY.x, RALLY.z)
		support:Order(CMD.MOVE, RALLY.x, RALLY.z, support.rallyTimeout, "rally")
	end
end

--the rez to a wounded unit of the line (order 95, MilitaryTM:woundedFor), that stays where it is: one FIGHT there, with
--ALT or not (RezAlt), given again for another unit, once it moved more than LINE_MOVE, ALT changed, or the rez has no
--order (EcoAM:WorkNear would not see one out of its reach); true. False without one
function MilitaryTM:rezHeal(support)
	local behaviour = self:woundedFor(support)
	local new = behaviour ~= support.heals
	support.heals = behaviour
	if not behaviour then
		return false
	end
	local x, z = behaviour:Position()
	local alt, why = self:RezAlt(support, x, z)
	support.rezCell, support.rezWhy = nil, why --its cell of wrecks is free for another
	local move, lastX = MilitaryTM.LINE_MOVE, support.rezX
	local moved = not lastX or alt ~= support.rezAlt or Toolbox.DistanceSquared(x, z, lastX, support.rezZ) > move * move
	if new or moved or not spGetUnitCurrentCommand(support.id) then
		support.rezX, support.rezZ, support.rezAlt = x, z, alt
		support:Order(CMD.FIGHT, x, z, nil, "rez", MilitaryTM.RezOptions(alt))
		self.counts.rezFights = self.counts.rezFights + 1
	end
	self.counts.rezHeals = self.counts.rezHeals + (new and 1 or 0)
	return true
end

--the rez in its cell of wrecks (MilitaryTM:RezCell): one FIGHT to the middle of the cell, with ALT or not (RezAlt),
--given again only when the cell or ALT changes. False without a cell
function MilitaryTM:rezArea(support)
	local i = self:RezCell(support)
	support.rezCell = i
	if not i then
		return false
	end
	local POS = self.ai.gridgm.CELLS[i].POS
	local alt, why = self:RezAlt(support, POS.x, POS.z)
	support.rezWhy = why
	if support.rezX == POS.x and support.rezZ == POS.z and alt == support.rezAlt then
		return true
	end
	support.rezX, support.rezZ, support.rezAlt = POS.x, POS.z, alt
	support:Order(CMD.FIGHT, POS.x, POS.z, nil, "rez", MilitaryTM.RezOptions(alt))
	self.counts.rezFights = self.counts.rezFights + 1
	return true
end

--a rez idle in its cell of wrecks: what the engine found there is done, the cell is left (EcoAM sees it late)
function MilitaryTM:rezIdle(support)
	if support.rezCell then
		support.rezLeft, support.rezCell = support.rezCell, nil
	end
end

--the rez behind the army (order 59, MilitaryTM:Behind): pushing only with push, else in any state; one FIGHT there, with
--ALT or not (RezAlt), given again once the place moved more than LINE_MOVE, ALT changed, or it stands still with work
--in its reach (EcoAM:WorkNear); true. False with no army, or not pushing with push (pushX: behind the push)
function MilitaryTM:rezBehind(support, push)
	local tactictm = self.ai.tactictm
	local x, z, _, move = nil, nil, 0, 0 ---@type number?, number?, number, number
	if not push or tactictm:Out() then
		x, z, _, move = self:Behind()
	end
	support.pushX = push and x or nil
	if not x then
		return false
	end
	support.heals = nil
	local alt, why = self:RezAlt(support, x, z)
	support.rezCell, support.rezWhy = nil, why --its cell of wrecks is free for another
	local lastX, unitX, unitZ = support.rezX, support:Position()
	local moved = not lastX or alt ~= support.rezAlt or Toolbox.DistanceSquared(x, z, lastX, support.rezZ) > move * move
	if moved or unitX and self.ai.ecoam:WorkNear(self.teamId, support.id, support.UNIT, unitX, unitZ) then
		support.rezX, support.rezZ, support.rezAlt = x, z, alt
		support:Order(CMD.FIGHT, x, z, nil, push and tactictm:armyWhy() or "rez", MilitaryTM.RezOptions(alt))
		self.counts.rezFights = self.counts.rezFights + 1
	end
	return true
end

--a radar behind the army (order 105, MilitaryTM:Behind), in every state of it: a MOVE, given again once the place moved
--more than LINE_MOVE, or if the outbox refused it; true. False for the others, and with no army
function MilitaryTM:radarBehind(support)
	if support.UNIT.category ~= "radar" then
		return false
	end
	local tactictm = self.ai.tactictm
	local x, z, _, move = self:Behind()
	support.pushX = tactictm:Out() and x or nil
	if not x then
		return false
	end
	local lastX = support.rezX
	if not lastX or Toolbox.DistanceSquared(x, z, lastX, support.rezZ) > move * move then
		local given = support:Order(CMD.MOVE, x, z, nil, tactictm:armyWhy())
		support.rezX, support.rezZ = given and x or nil, z
	end
	return true
end

--the rez that reclaims (order 59, pandaro): the first rez of the team (SUPPORTS), the next when it dies; nil if none
function MilitaryTM:Reclaimer()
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
function MilitaryTM:rezReclaim(support)
	local i = support == self:Reclaimer() and self:RezCell(support)
	if not i then
		support.reclaimCell = nil
		return false
	end
	support.rezCell, support.rezWhy, support.heals = i, "reclaim", nil
	if support.reclaimCell ~= i then
		support.reclaimCell, support.rezX = i, nil
		local grid = self.ai.gridgm
		local POS = grid.CELLS[i].POS
		support:OrderArea(CMD.RECLAIM, POS.x, POS.z, grid.gridSize * Toolbox.CELL_COVER, "rez")
		self.counts.reclaims = self.counts.reclaims + 1
	end
	return true
end
