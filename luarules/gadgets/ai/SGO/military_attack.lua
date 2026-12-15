--the mission attack of MilitaryTM: of the enemy blobs that the squad beats (the force it needs there over the force of
--the squad, 1 at most), the closest to the base of the team (the user, order 32); the squad goes as an escort to a rally
--point, then strikes in an arc (military_arc.lua; the planes one FIGHT). The squad goes whole, and only with
--the size of a group (AttackSize: ATTACK_SECONDS of our income of metal, or GroupUnits units) and the metal with which the estimate of the
--fight there is ENTER (military_engage.lua: the blob, the blobs near it and our turrets near), the same count as in the
--fight, and the same along the road to it (military_route.lua), whichever is more; at the goal the squad is engaged,
--and follows the blob if it goes (military_engage.lua). It is over when no blob of its kind holds the cell of the goal,
--or when the squad at the goal has no contact for a while. A blob that squads of attack go to already needs, of the
--need there, what they lack, and the squad joins them (military_squads.lua). The team attacks one target at once
--(TargetLimit, decision 84): a squad that leaves with an attack out only joins it. Its option and input
--are in TacticTM: the attack is the choice of a squad that has what it needs (attackReady).
--The recall: on the way, with a point of ours threatened (MilitaryTM:Threat), the squad goes on while it is closer to
--its target than to the threat; it turns to defend that point only if it is closer to the threat than to the target,
--closer to the base centre than to the target (not past half the way), and the squad that forms alone does not hold
--there (its estimate under EXIT; once it went to defend the point, the squad that defends it). Engaged, it does not
--turn. In a straight line from the middle of the squad
--Suspended (pandaro, order 42): with ATTACKS_ON false the option attack is not offered, no squad takes the mission; the
--code stays, and the pushes of the front line (military_escort.lua) are the only way out

--the switch of the attacks (order 42): false, no squad takes the mission attack
local ATTACKS_ON = false
MilitaryTM.ATTACKS_ON = ATTACKS_ON

--the least size of a group of attack, in seconds of our income of metal (EconomyTM): with 3 a second it is 300 of metal,
--with 30 it is 3000
local ATTACK_SECONDS = 100 --@tune 30 200
--the cap in units of the size of a group (the user, decision 63: over 25 they cannot be handled): a squad with
--GROUP_UNITS units of attack (its members: not the scouts nor the supports) goes whatever the size in metal, with no
--squad of attack out; GROUP_UNITS_GROWTH more for every one out (15, 18, 22...), GROUP_UNITS_MOST at most (GroupUnits)
local GROUP_UNITS = 15 --@tune 10 20
local GROUP_UNITS_GROWTH = 1.2 --@tune 1.1 1.5
local GROUP_UNITS_MOST = 25 --@tune 20 30
--TEMPORARY: the numbers of the choice of a goal. Force and need are in metal
local ROAD_CHOICES = 3 --@tune 2 6 the blobs closest to the base in a straight line whose road from the base is measured
local KINDS = { "STATIC", "G" } --the blobs of BlobsAM that are goals of an attack
--order 36 (pandaro): a blob is a goal only within ATTACK_REACH times the distance from the middle of the base of the
--front point closest to it (pastLine)
local ATTACK_REACH = 1 --@tune 0.5 2

local MISSION = {
	name = "attack",
	mode = "escort", --of squads_move.lua: to the rally point (Rally), then the arc (Strike)
	endsOnArrival = false,
	engagesOnArrival = true, --at the goal the squad is engaged
	follows = true, --the goal follows the blob
	avoids = true, --the bad contacts on the way (military_route.lua)
	joins = false,
	aaWhenHit = true, --an antiair goes with it only once planes hit the attacks (squads_supports.lua)
	OPTION = {
		name = "military:attack",
		family = "military",
		mode = "attack",
		CONSIDERATIONS = {
			{ input = "attackReady", curve = "linear", from = 0, to = 1 },
			--the user (order 32): no attack while our advanced lab is under way, only the defence; the attacks out go on
			{ input = "t2Building", curve = "inverse", from = 0, to = 1 },
		},
	},
}
MilitaryTM.MISSIONS.attack = MISSION

function MISSION.Accepts(behaviour) --the units of the army, not the scouts
	return behaviour ~= nil and not behaviour.isScout
end

MISSION.Fits = MilitaryTM.NotAirMission --not the fighters nor the bombers: they have missions of their own (T81)

function MISSION.Rally(tm, SQUAD, x, z, count) --the rally point on the road in STEPS (military_arc.lua)
	return tm:Rally(SQUAD, x, z, count)
end

function MISSION.Strike(tm, SQUAD) --the rally, then the arc (military_arc.lua)
	return tm:Strike(SQUAD)
end

--the size of a group, or the force with which the estimate at the blob and along the road is ENTER less what the
--attacks going there have at the blob, whichever is more (chooseAttack)
function MISSION.Need(_, _, GOAL)
	return GOAL.need
end

function MISSION.Choose(tm, SQUAD, x, z, GOAL)
	return tm:chooseAttack(SQUAD, x, z, GOAL)
end

--on the way, the recall (Recall): true if the squad turned to defend
function MISSION.Turn(tm, SQUAD, frame)
	return tm:Recall(SQUAD, frame)
end

--the blob is there while a blob of its kind holds the cell of the goal: its id changes when it joins or splits
function MISSION.Over(tm, _, GOAL)
	local blobsam = tm.ai.blobsam ---@type table
	return blobsam:BlobByID(GOAL.blobId) == nil and blobsam:BlobAt(GOAL.blobKind, GOAL.cell) == nil
end

--over, and the squad neither fought its blob (TRIP.fought: MilitaryTM:noteTarget) nor arrived: the blob went away,
--it is not a success (SquadsTM:Outcome). Only the lines read it
function MISSION.Gone(_, SQUAD)
	local TRIP = SQUAD.LOG.TRIP
	return not TRIP.fought and TRIP.arrived < 0
end

-- the inputs of TacticTM: of the squad that picks; without one (the intents of the team), armyForce of the strongest
-- network of movement and attackReady of the squads that form, as they got it last (the line of TacticTM reads armyForce
-- too)

TacticTM.AddInput("armyForce", function(tactic, SQUAD) --the metal of the squad
	return tactic.ai.militarytm:Force(SQUAD)
end, true)

--1 if the squad has what the easiest blob that it reaches needs (its BestRatio is 1 at most), else 0
TacticTM.AddInput("attackReady", function(tactic, SQUAD)
	local militarytm = tactic.ai.militarytm
	local ratio = SQUAD and militarytm:BestRatio(SQUAD) or militarytm:FormingRatio()
	return ratio <= 1 and 1 or 0
end, true)

if ATTACKS_ON then
	TacticTM.AddOption(MISSION.OPTION)
end

-- the choice of a goal

--the least force of a group of attack: ATTACK_SECONDS of our income of metal; 0 for a SQUAD with GroupUnits units or
--more: it went past the other threshold. The need at the target stays
function MilitaryTM:AttackSize(SQUAD)
	if SQUAD and #SQUAD.MEMBERS >= self:GroupUnits(SQUAD) then
		return 0
	end
	return ATTACK_SECONDS * self.ai.economytm:Now("metal", "income")
end

--the cap in units of a group (GROUP_UNITS), rounded, with the squads of attack out but SQUAD
function MilitaryTM:GroupUnits(SQUAD)
	local out = 0
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER ~= SQUAD and not OTHER.gone and OTHER.state == "active" and OTHER.MISSION == MISSION then
			out = out + 1
		end
	end
	return math.min(math.floor(GROUP_UNITS * GROUP_UNITS_GROWTH ^ out + 0.5), GROUP_UNITS_MOST)
end

--our armed mobile units in the squads: not the scouts nor the supports (the T2 of tactic_t2.lua)
function MilitaryTM:ArmyUnits()
	local count = 0
	for _, SQUAD in ipairs(self.SQUADS) do
		count = count + (SQUAD.gone and 0 or #SQUAD.MEMBERS)
	end
	return count
end

--the targets of attack of the team at once: one (decision 84, order 23: one group forms, the others merge in the attack)
function MilitaryTM:TargetLimit()
	return 1
end

--the goal of the attack of OTHER is the blob, or its cell; a cell nil (the blob out of the grid, or on its edge:
--RawPosToIndex) matches none, the blob still does
local function goesTo(OTHER, blobId, cell)
	local GOAL = OTHER.GOAL
	return OTHER.MISSION == MISSION and (GOAL.blobId == blobId or GOAL.cell == cell)
end

--the targets that the attacks of the team but SQUAD go to: how many different ones (by blob or cell)
function MilitaryTM:targetCount(SQUAD)
	local SQUADS, count = self.SQUADS, 0
	for n, OTHER in ipairs(SQUADS) do
		if OTHER ~= SQUAD and OTHER.MISSION == MISSION then
			local new = true
			for k = 1, n - 1 do
				local BEFORE = SQUADS[k]
				if BEFORE ~= SQUAD and goesTo(BEFORE, OTHER.GOAL.blobId, OTHER.GOAL.cell) then
					new = false
					break
				end
			end
			count = count + (new and 1 or 0)
		end
	end
	return count
end

--the force of the squads of attack but SQUAD that go to the blob blobId or to the cell, and the one of them to join:
--the strongest that joins no other (else the strongest); 0, nil if none
function MilitaryTM:attackThere(SQUAD, blobId, cell)
	local force, LEAD = 0, nil ---@type number, table?
	for _, OTHER in ipairs(self.SQUADS) do
		if OTHER ~= SQUAD and goesTo(OTHER, blobId, cell) then
			force = force + OTHER.force
			local leads = not OTHER.joining
			if not LEAD or leads and LEAD.joining or leads == not LEAD.joining and OTHER.force > LEAD.force then
				LEAD = OTHER
			end
		end
	end
	return force, LEAD
end

--the blob as a target of the squad at x, z, if its ratio is limit at most: the need at the target less what the attacks
--going there have (it joins them), the need of its road (it goes alone till it joins) or the size of a group
--(AttackSize), whichever is more, over the force. At the limit of the targets (atLimit) only a blob that our attacks go
--to. The need along the road (blobNeed, military_route.lua) is asked only if what it lacks at least passes. The ratio,
--the need, what it lacks and the squad to join; nil if not. The need is the one of a squad alone at the target
function MilitaryTM:candidate(SQUAD, BLOB, x, z, limit, atLimit)
	local there, LEAD = self:attackThere(SQUAD, BLOB.id, self.ai.gridgm:RawPosToIndex(BLOB.POS.x, BLOB.POS.z))
	local force, size = SQUAD.force, self:AttackSize(SQUAD)
	if atLimit and not LEAD or math.max(self:targetNeed(SQUAD, BLOB, x, z) - there, size, 0) / force > limit then
		return nil
	end
	if not self.ai.mapgm:Reachable(SQUAD.mtype, x, z, BLOB.POS.x, BLOB.POS.z) then
		return nil
	end
	local need, road = self:blobNeed(SQUAD, BLOB, x, z)
	local lacks = math.max(need - there, road, size, 0) ---@type number
	local ratio = lacks / force
	if ratio > limit then
		return nil
	end
	return ratio, need, lacks, LEAD
end

--the lowest ratio (candidate) of the enemy blobs that the squad reaches from where its first unit is, huge if none;
--kept in SQUAD.bestRatio (FormingRatio). The blobs are looked at in the order of what the squad lacks at the target
--alone, the least first, while that is under the best: the road costs a path
function MilitaryTM:BestRatio(SQUAD)
	SQUAD.bestRatio = self:bestRatio(SQUAD)
	return SQUAD.bestRatio
end

--the lowest BestRatio of the squads that form (the others keep their goal), as each got it last; huge if none
function MilitaryTM:FormingRatio()
	local best = math.huge
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.state == "forming" then
			best = math.min(best, SQUAD.bestRatio)
		end
	end
	return best
end

function MilitaryTM:bestRatio(SQUAD)
	local anchor = SQUAD.MEMBERS[1]
	local x, z = nil, nil ---@type number?, number?
	if anchor then
		x, z = anchor:Position()
	end
	if not x or SQUAD.force <= 0 then
		return math.huge
	end
	local blobsam, best, size = self.ai.blobsam, math.huge, self:AttackSize(SQUAD) ---@type table, number, number
	local atLimit = self:targetCount(SQUAD) >= self:TargetLimit()
	local BLOBS, LOW, count = self.ORDER_BLOBS, self.ORDER_LOW, 0
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local there = self:attackThere(SQUAD, BLOB.id, self.ai.gridgm:RawPosToIndex(BLOB.POS.x, BLOB.POS.z))
			local low = math.max(self:targetNeed(SQUAD, BLOB, x, z) - there, size, 0) / SQUAD.force --what it lacks at least
			if low < math.huge then
				count = count + 1
				BLOBS[count], LOW[count] = BLOB, low
			end
		end
	end
	while true do
		local next = 0
		for n = 1, count do
			if LOW[n] < best and (next == 0 or LOW[n] < LOW[next]) then
				next = n
			end
		end
		if next == 0 then
			break
		end
		LOW[next] = math.huge
		local ratio = self:candidate(SQUAD, BLOBS[next], x, z, best, atLimit)
		if ratio and ratio < best then
			best = ratio
		end
	end
	for n = 1, count do
		BLOBS[n] = nil
	end
	return best
end

--of the blobs of the enemy that the network of the squad reaches with a ratio (candidate) of 1 at most, the force is
--enough, the closest to the base of the team (BuildingsTM:BaseCentre; the squad without one): the ROAD_CHOICES closest
--in a straight line, then by road from the base (the closest in a straight line if none has a road). In GOAL: where, the
--blob, the need there (threat) and what it lacks (need); its road is measured from the squad (MilitaryTM:assign). The
--squad to join is self.LEAD. Order 35 (the revisore): never a mobile blob faster than the slowest unit of the squad
--(BLOB.speed of BlobsAM): it stays to the defence. Order 36: with a line, never a blob past the line (pastLine). The
--black box has a line attack for every attack chosen, with the blobs left as faster and as past the line. Order 41:
--none while the front line stands back (backX)
function MilitaryTM:chooseAttack(SQUAD, x, z, GOAL)
	local blobsam, mtype = self.ai.blobsam, SQUAD.mtype
	if self.backX or self:BestRatio(SQUAD) > 1 then
		return false
	end
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	baseX, baseZ = baseX or x, baseZ or z
	local TIED, TIED_BLOBS, TIED_KINDS, tied = self.TIED, self.TIED_BLOBS, self.TIED_KINDS, 0
	local TIED_NEEDS, TIED_LACKS, TIED_LEADS = self.TIED_NEEDS, self.TIED_LACKS, self.TIED_LEADS
	local atLimit = self:targetCount(SQUAD) >= self:TargetLimit()
	local slowest, faster, far = self.squadstm:slowestSpeed(SQUAD), 0, 0
	local _, _, fronts = self.ai.buildingstm:Line()
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local fast = kind ~= "STATIC" and (BLOB.speed or 0) > slowest
			local past = not fast and fronts > 0 and self:pastLine(BLOB, baseX, baseZ)
			local ratio, need, lacks, LEAD = nil, nil, nil, nil ---@type number?, number?, number?, table?
			if not fast and not past then
				ratio, need, lacks, LEAD = self:candidate(SQUAD, BLOB, x, z, 1, atLimit)
			end
			faster, far = faster + (fast and 1 or 0), far + (past and 1 or 0)
			if ratio then
				tied = tied + 1
				TIED_BLOBS[tied], TIED[tied] = BLOB, Toolbox.DistanceSquared(baseX, baseZ, BLOB.POS.x, BLOB.POS.z)
				TIED_KINDS[tied], TIED_NEEDS[tied], TIED_LACKS[tied], TIED_LEADS[tied] =
					kind, need, lacks, LEAD or false
			end
		end
	end
	local CHOICE, CHOICE_X, CHOICE_Z = self.CHOICE, self.CHOICE_X, self.CHOICE_Z
	local choices = math.min(ROAD_CHOICES, tied)
	for k = 1, choices do --the closest in a straight line first, each once
		local closest = 1
		for n = 2, tied do
			if TIED[n] < TIED[closest] then
				closest = n
			end
		end
		local BLOB = TIED_BLOBS[closest] --[[@as table]]
		TIED[closest] = math.huge
		CHOICE[k], CHOICE_X[k], CHOICE_Z[k] = closest, BLOB.POS.x, BLOB.POS.z
	end
	local k = self.ai.pathgm:ClosestByRoad(mtype, self.ai.allyId, baseX, baseZ, CHOICE_X, CHOICE_Z, choices)
	local best = k > 0 and CHOICE[k] or choices > 0 and CHOICE[1] or 0 ---@type integer
	local chosen = TIED_BLOBS[best] ---@type table?
	local chosenKind, chosenNeed, chosenLacks = TIED_KINDS[best], TIED_NEEDS[best], TIED_LACKS[best]
	self.LEAD = TIED_LEADS[best] or false
	for n = 1, tied do
		TIED_BLOBS[n], TIED_LEADS[n] = nil, nil
	end
	if not chosen then
		self.LEAD = false
		return false
	end
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT = chosen.POS.x, chosen.POS.z, chosen.id, false
	GOAL.blobKind, GOAL.cell = chosenKind, self.ai.gridgm:RawPosToIndex(chosen.POS.x, chosen.POS.z)
	GOAL.threat, GOAL.need, GOAL.road = chosenNeed, chosenLacks, 0
	if DebugGM.BLACKBOX then
		local text = "squad=%d units=%d kind=%s speed=%d slowest=%d faster=%d far=%d"
		local speed = math.floor(chosen.speed or 0)
		text = string.format(text, SQUAD.id, #SQUAD.MEMBERS, chosenKind, speed, math.floor(slowest), faster, far)
		DebugGM.BB(Spring.GetGameFrame(), self.teamId, "attack", text)
	end
	return true
end

--the blob is farther from the front point closest to it than ATTACK_REACH times that point from the middle of the base
function MilitaryTM:pastLine(BLOB, baseX, baseZ)
	local frontX, frontZ, distance = self.ai.buildingstm:ClosestFront(BLOB.POS.x, BLOB.POS.z)
	return frontX ~= nil
		and distance > ATTACK_REACH * ATTACK_REACH * Toolbox.DistanceSquared(frontX, frontZ, baseX, baseZ)
end

-- the recall

--the attack on the way turns to defend the point of ours threatened (Threat), as the recall says (at the top of the
--file): the mission defense (military_defense.lua) takes it as the squad that forms, if it finds the point and the
--force; else the attack goes on. True if it turned; the line recall of the black box
function MilitaryTM:Recall(SQUAD, frame)
	if SQUAD.engaged or SQUAD.arrived then
		return false
	end
	local POINT = self:Threat()
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if not POINT or not baseX then
		return false
	end
	local x, z, GOAL = SQUAD.centreX, SQUAD.centreZ, SQUAD.GOAL
	local toTarget = Toolbox.DistanceSquared(x, z, GOAL.x, GOAL.z)
	local toThreat = Toolbox.DistanceSquared(x, z, POINT.POS.x, POINT.POS.z)
	if toThreat >= toTarget or Toolbox.DistanceSquared(x, z, baseX, baseZ) >= toTarget then
		return false
	end
	local HOME = self:defenderOf(POINT, SQUAD.mtype) or self.FORMING[SQUAD.mtype]
	local home = HOME and HOME ~= SQUAD and self:Estimate(HOME, POINT.POS.x, POINT.POS.z, nil) or 0
	if home >= MilitaryTM.EXIT then
		return false
	end
	SQUAD.recalled = true
	local turned = self:assign(SQUAD, MilitaryTM.MISSIONS.defense)
	SQUAD.recalled = false
	if turned and DebugGM.BLACKBOX then
		local text = string.format(
			"squad=%d units=%d force=%d threat=%d home=%.2f",
			SQUAD.id,
			#SQUAD.MEMBERS,
			SQUAD.force,
			POINT.threat,
			math.min(home, 99)
		)
		DebugGM.BB(frame, self.teamId, "recall", text)
	end
	return turned
end
