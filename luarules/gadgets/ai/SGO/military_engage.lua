--the contact of the squads of MilitaryTM. A squad of attack at its goal is engaged while its target is there: it gets
--no new order while the target stays within REACHED of the goal, and follows it with one FIGHT once it goes farther.
--A hit on one of its units is a contact; QUIET_FRAMES without one end the engagement: at the goal, the attack is over

--TEMPORARY: the numbers of the contact
local QUIET_FRAMES = 300 --@tune 150 600 frames without contact after which a squad is no longer engaged

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt

function MilitaryTM:engage(SQUAD, frame) --the squad is engaged from this frame, if it was not
	SQUAD.contactFrame = frame
	if not SQUAD.engaged then
		SQUAD.engaged = frame
	end
end

function MilitaryTM:disengage(SQUAD) --no longer engaged
	SQUAD.engaged = false
end

--a unit of the squad is hit: a contact
function MilitaryTM:Contact(SQUAD, frame)
	SQUAD.contactFrame = frame
end

function MilitaryTM:quiet(SQUAD, frame) --engaged with no contact for QUIET_FRAMES
	return SQUAD.engaged ~= false and frame - SQUAD.contactFrame >= QUIET_FRAMES
end

--the contact is over: at the goal of an attack nothing is left to fight there, the attack is over
function MilitaryTM:afterQuiet(SQUAD, frame)
	self:disengage(SQUAD)
	if SQUAD.arrived and SQUAD.MISSION.engagesOnArrival then
		self:endMission(SQUAD, "over", frame)
		self:afterMission(SQUAD)
	end
end

--the target of an attack: the blob of the goal, or one of its kind that holds the cell of the goal; nil if gone
function MilitaryTM:target(GOAL)
	local blobsam = self.ai.blobsam ---@type table
	return blobsam:BlobByID(GOAL.blobId) or blobsam:BlobAt(GOAL.blobKind, GOAL.cell)
end

--the target of an attack is farther than REACHED from the goal: the goal goes there, and the squad FIGHTs to it (true);
--an attack whose target went where the squad does not reach is over (true)
function MilitaryTM:follow(SQUAD)
	if not SQUAD.MISSION.follows then
		return false
	end
	local GOAL = SQUAD.GOAL
	local BLOB = self:target(GOAL)
	if not BLOB then
		return false
	end
	local x, z = BLOB.POS.x, BLOB.POS.z
	if self:distanceSquared(x, z, GOAL.x, GOAL.z) <= MilitaryTM.REACHED * MilitaryTM.REACHED then
		return false
	end
	if not self.ai.mapgm:Reachable(SQUAD.mtype, SQUAD.centreX, SQUAD.centreZ, x, z) then
		self:endMission(SQUAD, "over", spGetGameFrame())
		self:afterMission(SQUAD)
		return true
	end
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.cell = x, z, BLOB.id, self.ai.gridgm:RawPosToIndex(x, z)
	SQUAD.arrived = false
	self:Order(SQUAD, CMD.FIGHT, x, z, mathSqrt(self:distanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z)))
	return true
end
