--the mission scout of MilitaryTM: every scout alone goes to the cell that nobody has seen for the longest time, as
--MOVE with a timeout, and chooses another once there or once the order is dropped (one choice a turn). It is not an
--option of TacticTM: the scouts are made for it (batch:scout)

local SCOUT_REACH = 150 --@tune 75 300 elmos from its cell where a scout has arrived

local MISSION = {
	name = "scout",
	mode = "move", --of military_move.lua, to one unit
	endsOnArrival = true,
	ENGAGE = false, --a scout does not engage
	joins = false,
	OPTION = nil,
}
MilitaryTM.MISSIONS.scout = MISSION

function MISSION.Accepts(behaviour) --the scouts, and the units of the army that LabsTM made for a lot of scouts
	return behaviour ~= nil and behaviour.isScout == true
end

function MISSION.Need()
	return 0
end

function MISSION.Choose(tm, scout, x, z)
	return tm:pickCell(scout, x, z)
end

function MISSION.Over(tm, scout, x, z, frame) --there, or the order dropped
	local arrived = tm:distanceSquared(x, z, scout.targetX, scout.targetZ) <= SCOUT_REACH * SCOUT_REACH
	return arrived or frame > scout.timeout, arrived
end

function MilitaryTM:release(scout) --the cell of the scout is free for the others
	if scout.targetCell and self.CLAIMED[scout.targetCell] == scout.id then
		self.CLAIMED[scout.targetCell] = nil
	end
	scout.targetCell = nil
end

function MilitaryTM:removeScout(scout) --it is dead
	self:release(scout)
	local SCOUTS = self.SCOUTS
	for n = 1, #SCOUTS do
		if SCOUTS[n] == scout then
			SCOUTS[n] = SCOUTS[#SCOUTS]
			SCOUTS[#SCOUTS] = nil
			break
		end
	end
end

function MilitaryTM:turnScouts(frame)
	local picked = false --one choice a turn: it looks at every cell
	local SCOUTS = self.SCOUTS
	for n = 1, #SCOUTS do
		local scout = SCOUTS[n]
		local x, z = scout:Position()
		if x then
			local over, arrived = false, false
			if scout.targetCell then
				over, arrived = MISSION.Over(self, scout, x, z, frame)
			end
			if not scout.targetCell or over then
				if arrived then
					self.counts.scouted = self.counts.scouted + 1
				end
				if not picked then
					picked = true
					MISSION.Choose(self, scout, x, z)
				end
			end
		end
	end
end

--the cell that nobody has seen for the longest time (of two, the closer) that the scout reaches and that has no threat,
--and that no other scout goes to: true if there is one
function MilitaryTM:pickCell(scout, x, z)
	self:release(scout)
	local gridgm = self.ai.gridgm ---@type table
	local scoutedam, threatam, mapgm = self.ai.scoutedam, self.ai.threatam, self.ai.mapgm ---@type table, table, table
	local UNIT, CLAIMED = scout.UNIT, self.CLAIMED
	local CELLS = gridgm.CELLS --[[@as table]]
	local best, bestAge, bestDistance = nil, -1, math.huge
	for i = 1, gridgm.gridArea do
		local age = scoutedam:Age(i)
		if age >= bestAge and not CLAIMED[i] then
			local POS = CELLS[i].POS --[[@as table]]
			local distance = self:distanceSquared(x, z, POS.x, POS.z)
			if (age > bestAge or distance < bestDistance) and threatam:ThreatFor(UNIT, i) <= 0 then
				if mapgm:Reachable(UNIT.mtype, x, z, POS.x, POS.z) then
					best, bestAge, bestDistance = i, age, distance
				end
			end
		end
	end
	if not best then
		return false
	end
	local POS = CELLS[best].POS
	scout.targetCell, scout.targetX, scout.targetZ = best, POS.x, POS.z
	CLAIMED[best] = scout.id
	local road = self:roadLength(UNIT.mtype, x, z, POS.x, POS.z)
	if road >= math.huge then
		road = math.sqrt(self:distanceSquared(x, z, POS.x, POS.z))
	end
	scout.timeout = self:Timeout(UNIT.speed or 0, road)
	scout:Order(CMD.MOVE, POS.x, POS.z, scout.timeout)
	return true
end
