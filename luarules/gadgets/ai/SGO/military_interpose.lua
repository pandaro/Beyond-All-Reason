--the interposition of MilitaryTM (step 1 of the defense; the user: with units, and something on the radar, you stand
--between it and our things, at the start but always if you take no damage): a blob of the enemy on the ground (seen
--or on the radar) within INTERPOSE_RADIUS of a thing of ours (a building, a builder, the base centre), that no squad of
--ours is engaged with, has the closest garrison that reaches it stand between it and the thing of ours closest to it:
--on the segment from the thing to the blob, at the range of the squad and INTERPOSE_MARGIN from the thing (half way at
--most). It is looked at again when the blobs of the ground change (BlobsAM); it ends when the blob is gone or no longer
--near a thing of ours, and the squad goes back to its anchor. Hit, the squad is engaged and the estimate decides
--(military_engage.lua), even if it is weaker: it blocks, delays and sees. The black box has a line interpose at its end

--TEMPORARY: the numbers of the interposition
local INTERPOSE_RADIUS = 1500 --@tune 800 3000 elmos from a thing of ours within which a blob of the ground is met
local INTERPOSE_MARGIN = 100 --@tune 50 300 elmos beyond the range of the squad, from the thing of ours

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local mathSqrt = math.sqrt
local mathMin = math.min

function MilitaryTM:initInterpose()
	self.interposeFrame = -1 ---@type integer the frame of the blobs of the ground at the last look
	--our things at the last look: x, z, and what (the name of a building, builder, base), in a row
	self.STUFF_X, self.STUFF_Z, self.STUFF_WHAT, self.stuffCount = {}, {}, {}, 0 ---@type number[], number[], string[], integer
	self.INTERPOSED = {} ---@type table<integer, table?> blob id -> the squad that stands for it, at this look
end

--our things: the buildings of ours on a place (BuildingsTM), the builders, the base centre
function MilitaryTM:lookStuff()
	self.stuffCount = 0
	for unitID in pairs(self.ai.buildingstm.BY_UNIT) do
		self:addStuff(unitID, nil)
	end
	for unitID in pairs(self.ai.builderstm.BUILDERS) do
		self:addStuff(unitID, "builder")
	end
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if baseX then
		local count = self.stuffCount + 1
		self.STUFF_X[count], self.STUFF_Z[count], self.STUFF_WHAT[count] = baseX, baseZ, "base"
		self.stuffCount = count
	end
end

function MilitaryTM:addStuff(unitID, what) --what: nil for a building, its name then
	local x, _, z = spGetUnitPosition(unitID)
	if not x then
		return
	end
	local count = self.stuffCount + 1
	self.STUFF_X[count], self.STUFF_Z[count], self.stuffCount = x, z, count
	if not what then
		local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unitID) or 0] ---@type table?
		what = UNIT and UNIT.name or "building"
	end
	self.STUFF_WHAT[count] = what
end

--the thing of ours closest to x, z within INTERPOSE_RADIUS (and the radius of the blob): its place in STUFF, nil if none
function MilitaryTM:stuffNear(x, z, radius)
	local X, Z = self.STUFF_X, self.STUFF_Z
	local reach = (INTERPOSE_RADIUS + radius) ^ 2
	local best, closest = nil, reach ---@type integer?, number
	for n = 1, self.stuffCount do
		local distance = self:distanceSquared(x, z, X[n], Z[n])
		if distance <= closest then
			best, closest = n, distance
		end
	end
	return best
end

--a squad of ours is engaged within ENGAGE_RADIUS of the blob
function MilitaryTM:blobEngaged(BLOB)
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.engaged and self:inFight(BLOB, SQUAD.centreX, SQUAD.centreZ) then
			return true
		end
	end
	return false
end

--a garrison that may stand between: at its anchor, not engaged, chasing or standing for another blob, with no order in
--this turn
function MilitaryTM:mayInterpose(SQUAD)
	return SQUAD.MISSION == MilitaryTM.MISSIONS.defense
		and SQUAD.GOAL.hold
		and SQUAD.arrived
		and not SQUAD.engaged
		and not SQUAD.chase
		and not SQUAD.interpose
		and #SQUAD.MEMBERS > 0
		and self:mayOrder(SQUAD)
end

--the place between the blob and the thing n of ours: from the thing toward the blob, at the range of the squad and
--INTERPOSE_MARGIN, half way at most
function MilitaryTM:interposePoint(SQUAD, BLOB, n)
	local x = self.STUFF_X[n] --[[@as number]]
	local z = self.STUFF_Z[n] --[[@as number]]
	local dx, dz = BLOB.POS.x - x, BLOB.POS.z - z
	local length = mathSqrt(dx * dx + dz * dz)
	if length <= 0 then
		return x, z
	end
	local far = mathMin(self:squadRange(SQUAD) + INTERPOSE_MARGIN, length * 0.5)
	return x + dx / length * far, z + dz / length * far
end

--at the turn, when the blobs of the ground changed: the interpositions that are over end, the others follow their
--blob, and a blob near our things that nobody meets gets the closest garrison that reaches it
function MilitaryTM:Interpose(frame)
	local blobsam = self.ai.blobsam ---@type table?
	local KIND = blobsam and blobsam.KINDS and blobsam.KINDS.G ---@type table?
	if not blobsam or not KIND or KIND.frame == self.interposeFrame then
		return
	end
	self.interposeFrame = KIND.frame
	self:lookStuff()
	local INTERPOSED = self.INTERPOSED
	for id in pairs(INTERPOSED) do
		INTERPOSED[id] = nil
	end
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.interpose then
			self:keepInterposing(SQUAD, blobsam, frame)
		end
	end
	for _, BLOB in ipairs(blobsam:Blobs("G")) do
		if not INTERPOSED[BLOB.id] and not self:blobEngaged(BLOB) then
			local n = self:stuffNear(BLOB.POS.x, BLOB.POS.z, BLOB.radius)
			if n then
				self:startInterposing(BLOB, n, frame)
			end
		end
	end
end

--the squad goes on standing for its blob, if the blob is still there and near a thing of ours (it follows it when the
--place moved beyond REACHED, not while engaged); else the interposition ends and the squad goes back to its anchor
function MilitaryTM:keepInterposing(SQUAD, blobsam, frame)
	local BLOB = blobsam:BlobByID(SQUAD.interpose)
	local n = BLOB and self:stuffNear(BLOB.POS.x, BLOB.POS.z, BLOB.radius)
	if not BLOB or not n then
		self:endInterpose(SQUAD, BLOB and "far" or "gone", frame)
		if self:mayOrder(SQUAD) and not SQUAD.engaged then
			self:endChase(SQUAD)
		end
		return
	end
	self.INTERPOSED[BLOB.id] = SQUAD
	if SQUAD.engaged or not self:mayOrder(SQUAD) then
		return
	end
	local x, z = self:interposePoint(SQUAD, BLOB, n)
	if self:distanceSquared(x, z, SQUAD.interX, SQUAD.interZ) > MilitaryTM.REACHED * MilitaryTM.REACHED then
		self:interposeOrder(SQUAD, x, z)
	end
end

--the closest garrison that reaches the place stands there for the blob
function MilitaryTM:startInterposing(BLOB, n, frame)
	local mapgm, best, closest = self.ai.mapgm, nil, math.huge ---@type table, table?, number
	for _, SQUAD in ipairs(self.SQUADS) do
		if self:mayInterpose(SQUAD) then
			local distance = self:distanceSquared(SQUAD.centreX, SQUAD.centreZ, BLOB.POS.x, BLOB.POS.z)
			if
				distance < closest
				and mapgm:Reachable(SQUAD.mtype, SQUAD.centreX, SQUAD.centreZ, BLOB.POS.x, BLOB.POS.z)
			then
				best, closest = SQUAD, distance
			end
		end
	end
	if not best then
		return
	end
	local x, z = self:interposePoint(best, BLOB, n)
	local RECORD = best.INTERPOSE
	best.interpose, RECORD.frame, RECORD.blob, RECORD.metal = BLOB.id, frame, BLOB.id, BLOB.metal
	RECORD.what, RECORD.engaged = self.STUFF_WHAT[n], false
	self.INTERPOSED[BLOB.id] = best
	self.counts.interposed = self.counts.interposed + 1
	self:interposeOrder(best, x, z)
end

function MilitaryTM:interposeOrder(SQUAD, x, z) --FIGHT to the place, in a straight line
	SQUAD.interX, SQUAD.interZ = x, z
	self:Order(SQUAD, CMD.FIGHT, x, z, mathSqrt(self:distanceSquared(SQUAD.centreX, SQUAD.centreZ, x, z)))
end

--the interposition of the squad is over (how: gone, far, retreat, dead, over, hunt...): its line in the black box
function MilitaryTM:endInterpose(SQUAD, how, frame)
	if not SQUAD.interpose then
		return
	end
	SQUAD.interpose = false
	local ENDED = self.INTERPOSE_ENDS
	ENDED[how] = (ENDED[how] or 0) + 1
	if not DebugGM.BLACKBOX then
		return
	end
	local RECORD = SQUAD.INTERPOSE
	local text = string.format(
		"squad=%d blob=%d metal=%d what=%s units=%d force=%d start=%d frames=%d engaged=%d how=%s",
		SQUAD.id,
		RECORD.blob,
		RECORD.metal,
		RECORD.what,
		#SQUAD.MEMBERS,
		SQUAD.force,
		RECORD.frame,
		frame - RECORD.frame,
		RECORD.engaged and 1 or 0,
		how
	)
	DebugGM.BB(frame, self.teamId, "interpose", text)
end
