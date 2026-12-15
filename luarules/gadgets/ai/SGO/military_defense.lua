--the mission defense of MilitaryTM, of the squad that forms only (the force at home), or of an attack recalled
--(military_attack.lua, Recall): the goal is the point of the team (Defendable: ours or contested, and closer to our base
--than to the start of every ally; the user, order 32) closest to the base of the team, with a threat at or over the
--threshold of the defense (DefendThreat: the threat of the smallest armed enemy
--seen, at least DEFEND_SHARE of the metal of our army; the user: at the start a unit hurts a lot), that the squad holds,
--as FIGHT. The arrival does not end it: it is over when the threat of the point goes under the threshold, and the squad
--goes back to form. A squad that takes the same point joins the one there. Its option and input are in TacticTM: the
--defense is the choice of the squad that forms while a point of ours is threatened (defendReady). The zone of the base
--(ZonesGM) is looked at here too.
--Who goes (order 40, pandaro: the pincer): an enemy got past. Of the squad that forms, the units closer to the middle of
--the base than the point (behind: the ones just out of the lab too) go at any speed, the enemy comes toward them; of the
--others (at the front) the ones with a speed of at least CHASE_SPEED of the fastest enemy seen in the blob of the ground
--closest to the point (none seen: none from the front); the rest stays at the front, with its post (Fits: the units
--that do not fit stay forming, squads_split.lua). At every turn the squad that forms looks again: the new units join
--the defense while the point is threatened. A line defend in the black box at every choice, even when none goes.
--Order 41: the pincer only if the enemy got past the line (BuildingsTM:Passed); else the squad that forms takes no
--defense: the front stays whole and fights with the rules of the line. Without a line (the opening) as before

--TEMPORARY: the numbers of the choice of a goal. Force and threat are in metal, as ThreatAM counts
local DEFEND_SHARE = 0.1 --@tune 0.05 0.2 share of the metal of our army: the least threshold of the defense
local CHASE_SPEED = 0.95 --@tune 0.8 1.1 part of the speed of the enemy over which a unit at the front goes (order 40)

local NONE = {} ---@type table[]
local spGetGameFrame = Spring.GetGameFrame

local MISSION = {
	name = "defense",
	mode = "fight", --of squads_move.lua
	endsOnArrival = false,
	engagesOnArrival = false,
	follows = false,
	joins = true,
	defends = true, --MilitaryTM.Defends
	OPTION = {
		name = "military:defense",
		family = "military",
		mode = "defense",
		CONSIDERATIONS = {
			{ input = "defendReady", curve = "linear", from = 0, to = 1 },
		},
	},
}
MilitaryTM.MISSIONS.defense = MISSION

function MISSION.Accepts(behaviour) --the units of the army, not the scouts
	return behaviour ~= nil and not behaviour.isScout
end

--of an attack recalled, or of the squad that forms the ones that go (DefendKind); not the fighters nor the bombers: they
--have missions of their own (T81)
function MISSION.Fits(behaviour, SQUAD)
	if not MilitaryTM.NotAirMission(behaviour) then
		return false
	elseif SQUAD.recalled == true then
		return true
	end
	return SQUAD.state == "forming" and behaviour.ai.militarytm:DefendKind(behaviour) ~= nil
end

--what the estimate at the point needs (pointNeed), at least a raider of the enemy; a line defend
function MISSION.Need(tm, SQUAD, GOAL)
	local need = tm:pointNeed(SQUAD, GOAL, tm.ai.placementtm:groundLeast())
	if DebugGM.BLACKBOX then
		tm:defendLine(SQUAD, GOAL, need)
	end
	return need
end

function MISSION.Choose(tm, SQUAD, x, z, GOAL)
	return tm:chooseDefence(SQUAD, x, z, GOAL)
end

function MISSION.Over(tm, _, GOAL)
	return GOAL.POINT.threat <= 0 or GOAL.POINT.threat < tm:DefendThreat()
end

-- the input of TacticTM

TacticTM.AddInput("defendReady", function(tactic) --1 while a point of ours is threatened (Threatened), else 0
	return tactic.ai.militarytm:Threatened() and 1 or 0
end)

TacticTM.AddOption(MISSION.OPTION)

-- the choice of a goal

--the threshold of the defense: the threat of the smallest armed enemy on the ground seen (EnemyAM), at least
--DEFEND_SHARE of the metal of our squads; once a frame
function MilitaryTM:DefendThreat()
	local frame = spGetGameFrame()
	if self.defendFrame ~= frame then
		local army = 0 ---@type number
		for _, SQUAD in ipairs(self.SQUADS) do
			army = army + SQUAD.force
		end
		local least = self.ai.enemyam.leastArmed ---@type number
		self.defendFrame = frame
		self.defendThreat = math.max(least < math.huge and least or 0, DEFEND_SHARE * army)
	end
	return self.defendThreat
end

--a point of the team has a threat over 0, at or over the threshold of the defense
function MilitaryTM:Threatened()
	return self:Threat() ~= nil
end

--the point is of the team: x, z closer to our base than to the start of every ally alive (AlliesAM.STARTS)
function MilitaryTM:OurSide(x, z, baseX, baseZ)
	local alliesam = self.ai.alliesam
	local ours = Toolbox.DistanceSquared(x, z, baseX, baseZ)
	for _, team in ipairs(alliesam.TEAMS) do
		local START = team ~= self.teamId and not alliesam.DEAD[team] and alliesam.STARTS[team]
		if START and Toolbox.DistanceSquared(x, z, START.x, START.z) < ours then
			return false
		end
	end
	return true
end

--the distance squared of the point from the base at baseX, baseZ if the team defends it: territory ours or contested
--(of the alliance), on our side (OurSide), a threat over 0 and at or over threshold; nil if not
function MilitaryTM:Defendable(POINT, threshold, baseX, baseZ)
	local mine = POINT.territory == "ours" or POINT.territory == "contested"
	if not mine or POINT.threat <= 0 or POINT.threat < threshold then
		return nil
	end
	local x, z = POINT.POS.x, POINT.POS.z
	return self:OurSide(x, z, baseX, baseZ) and Toolbox.DistanceSquared(x, z, baseX, baseZ) or nil
end

--the point of the team to defend (Defendable) closest to its base; nil if none, or without a base
function MilitaryTM:Threat()
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local best, least, threshold = nil, math.huge, self:DefendThreat() ---@type table?, number, number
	for _, POINT in ipairs(baseX and self.ai.controlam:Points() or NONE) do
		local far = self:Defendable(POINT, threshold, baseX, baseZ)
		if far and far < least then
			best, least = POINT, far
		end
	end
	return best
end

function MilitaryTM:baseZoneAt(x, z) --the zone of the base, looked at again when the base centre moves
	if x ~= self.baseX or z ~= self.baseZ then
		self.baseX, self.baseZ = x, z
		local zonesgm = self.ai.zonesgm ---@type table?
		self.baseZone = zonesgm and zonesgm:BaseZone(x, z) or 0
		self.ai.controlam:TeamBase(self.teamId, self.baseZone)
	end
end

--the point of the team to defend (Defendable) closest to its base that the squad reaches and holds (holds): its
--estimate there (Estimate: our turrets near) EXIT or more, or our turrets cover it (back to the wall, T75). In GOAL
function MilitaryTM:chooseDefence(SQUAD, x, z, GOAL)
	local mapgm, mtype = self.ai.mapgm, SQUAD.mtype ---@type table, string
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local best, least, threshold = nil, math.huge, self:DefendThreat() ---@type table?, number, number
	for _, POINT in ipairs(baseX and self.ai.controlam:Points() or NONE) do
		local far = self:Defendable(POINT, threshold, baseX, baseZ)
		if far and far < least then
			local pointX, pointZ = POINT.POS.x, POINT.POS.z
			if mapgm:Reachable(mtype, x, z, pointX, pointZ) and self:holds(SQUAD, pointX, pointZ) then
				best, least = POINT, far
			end
		end
	end
	if not best then
		return false
	end
	self:defendEnemy(best)
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT = best.POS.x, best.POS.z, 0, best
	GOAL.threat, GOAL.road = best.threat, 0
	if SQUAD.state == "forming" and self.ai.buildingstm:Passed(GOAL.x, GOAL.z) == false then
		if DebugGM.BLACKBOX then
			MISSION.Need(self, SQUAD, GOAL) --its line defend, passed=no
		end
		return false
	end
	return true
end

--the squad holds x, z: our turrets cover it (the wall), or its estimate there is EXIT or more, with the squads of its
--network that defend it already (the estimate grows as the metal)
function MilitaryTM:holds(SQUAD, x, z)
	if self:UnderTurrets(SQUAD, x, z) then
		return true
	end
	local force = SQUAD.force > 0 and SQUAD.force or 1
	local together = (force + self:defendersAt(SQUAD, x, z)) / force
	return self:Estimate(SQUAD, x, z, nil) * together >= MilitaryTM.EXIT
end

function MilitaryTM:defenderOf(POINT, mtype) --a squad of the network that defends the point; nil if none
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.mtype == mtype and SQUAD.MISSION == MISSION and SQUAD.GOAL.POINT == POINT then
			return SQUAD
		end
	end
	return nil
end

--the force of the squads of the network of the squad that defend the point x, z, but the squad
function MilitaryTM:defendersAt(SQUAD, x, z)
	local near, force = MilitaryTM.REACHED * MilitaryTM.REACHED, 0
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER ~= SQUAD and OTHER.mtype == SQUAD.mtype and OTHER.MISSION == MISSION then
			if Toolbox.DistanceSquared(OTHER.GOAL.x, OTHER.GOAL.z, x, z) <= near then
				force = force + OTHER.force
			end
		end
	end
	return force
end

--the need of a point to defend: what the estimate there needs to be EXIT (NeedOfFight), at least least (a raider of
--the enemy); under our turrets only least (the wall)
function MilitaryTM:pointNeed(SQUAD, GOAL, least)
	if self:UnderTurrets(SQUAD, GOAL.x, GOAL.z) then
		return least
	end
	self:Estimate(SQUAD, GOAL.x, GOAL.z, nil)
	return math.max(self:NeedOfFight(MilitaryTM.EXIT), least)
end

-- who goes (order 40)

--the enemy at the point to defend, for this frame (DEFEND): its distance squared from the middle of the base, and of the
--blob of the ground closest to it the units (seen and dots of the radar), the metal and the speed of the fastest unit
--seen in its cells (0 if none seen)
function MilitaryTM:defendEnemy(POINT)
	local D = self.DEFEND or {}
	self.DEFEND = D
	D.frame, D.POINT, D.count, D.metal, D.speed = spGetGameFrame(), POINT, 0, 0, 0
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if not POINT or not baseX then
		D.POINT = nil
		return D
	end
	local x, z = POINT.POS.x, POINT.POS.z
	D.far = Toolbox.DistanceSquared(x, z, baseX, baseZ)
	local blobsam, BLOB, least = self.ai.blobsam, nil, math.huge ---@type table, table?, number
	for _, OTHER in ipairs(blobsam:Blobs("G")) do
		local distance = Toolbox.DistanceSquared(x, z, OTHER.POS.x, OTHER.POS.z)
		if distance < least then
			BLOB, least = OTHER, distance
		end
	end
	if not BLOB then
		return D
	end
	D.count, D.metal = BLOB.KNOWN.count + BLOB.GUESS.count, BLOB.metal
	local enemyam, grid, SIGHT = self.ai.enemyam, self.ai.gridgm, self.ai.enemyam.SIGHT
	for n = 1, enemyam:InSight() do
		local SEEN = SIGHT[n]
		local i = grid:RawPosToIndex(SEEN.x, SEEN.z)
		if i and not SEEN.UNIT.isImmobile and blobsam:BlobAt("G", i) == BLOB then
			D.speed = math.max(D.speed, SEEN.UNIT.speed or 0)
		end
	end
	return D
end

--how a unit of the squad that forms goes to the defense: behind (closer to the middle of the base than the point), front
--(at least CHASE_SPEED of the speed of the enemy), nil if it stays. Before a choice of this frame, the point is Threat
function MilitaryTM:DefendKind(behaviour)
	local D = self.DEFEND
	if not D or D.frame ~= spGetGameFrame() then
		D = self:defendEnemy(self:Threat())
	end
	local x, z = behaviour:Position()
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if not D.POINT or not x or not baseX then
		return nil
	elseif Toolbox.DistanceSquared(x, z, baseX, baseZ) < D.far then
		return "behind"
	elseif D.speed > 0 and (behaviour.UNIT.speed or 0) >= CHASE_SPEED * D.speed then
		return "front"
	end
	return nil
end

--"[SGO bb] 9000 1 defend x=1500 z=2300 enemies=4 metal=600 speed=80 behind=3 front=2 sent=900 stay=12 need=500 go=yes
--passed=yes": go: the metal sent, with the squads that defend there already, is the need or more; passed: the point is
--past the line (BuildingsTM:Passed; noline without a line; a squad that forms goes only with yes or noline)
function MilitaryTM:defendLine(SQUAD, GOAL, need)
	local D = self.DEFEND
	local behind, front, stay, sent = 0, 0, 0, 0
	for _, behaviour in ipairs(SQUAD.MEMBERS) do
		local kind = MISSION.Fits(behaviour, SQUAD) and self:DefendKind(behaviour)
		behind, front = behind + (kind == "behind" and 1 or 0), front + (kind == "front" and 1 or 0)
		stay = stay + (kind and 0 or 1)
		sent = sent + (kind and behaviour.UNIT.metalCost or 0)
	end
	local go = sent + self:defendersAt(SQUAD, GOAL.x, GOAL.z) >= need and "yes" or "no"
	local passed = self.ai.buildingstm:Passed(GOAL.x, GOAL.z)
	local past = passed == nil and "noline" or passed and "yes" or "no"
	local text = "x=%d z=%d enemies=%d metal=%d speed=%d behind=%d front=%d sent=%d stay=%d need=%d go=%s passed=%s"
	local line =
		string.format(text, GOAL.x, GOAL.z, D.count, D.metal, D.speed, behind, front, sent, stay, need, go, past)
	DebugGM.BB(spGetGameFrame(), self.teamId, "defend", line)
end
