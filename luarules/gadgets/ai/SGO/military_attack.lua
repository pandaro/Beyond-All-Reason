--the mission attack of MilitaryTM: the enemy blob that the squad beats most easily (the force it needs there over the
--force of the squad, 1 at most; of the ones as good, the closest by road), as FIGHT. It needs the force with which the
--estimate of the fight there is ENTER (military_engage.lua: the blob, the blobs near it and our turrets near, times
--the courage), the same count as in the fight, and the same along the road to it (military_route.lua); at the goal
--the squad is engaged, and follows the blob if it goes (military_engage.lua). It is over when no blob of its kind
--holds the cell of the goal, or when the squad at the goal has no contact for a while. A blob that the squads of attack going there
--already have SPLIT times the need of (MilitaryTM:Full) is not chosen again. Its option and inputs are in TacticTM

--TEMPORARY: the numbers of the choice of a goal. Force and need are in metal
local RATIO_TIE = 0.15 --@tune 0.07 0.3 blobs whose need over the force is this near to the best one are told apart by the road
local ROAD_CHOICES = 3 --@tune 2 6 the closest of them in a straight line whose road is measured
local KINDS = { "STATIC", "G" } --the blobs of BlobsAM that are goals of an attack

local MISSION = {
	name = "attack",
	mode = "fight", --of military_move.lua
	endsOnArrival = false,
	engagesOnArrival = true, --at the goal the squad is engaged
	follows = true, --the goal follows the blob
	ENGAGE = { wallAtGoal = false }, --military_engage.lua
	joins = false,
	OPTION = {
		name = "military:attack",
		family = "military",
		mode = "attack",
		CONSIDERATIONS = {
			{ input = "armyForce", curve = "logistic", mid = 600, slope = 0.012 },
			{ input = "attackRatio", curve = "inverse", from = 0.3, to = 1 },
			{ input = "baseThreat", curve = "inverse", from = 100, to = 400, floor = 0.2 },
		},
	},
}
MilitaryTM.MISSIONS.attack = MISSION

function MISSION.Accepts(behaviour) --the units of the army, not the scouts
	return behaviour ~= nil and not behaviour.isScout
end

function MISSION.Need(_, _, GOAL) --the force with which the estimate at the blob is ENTER (chooseAttack)
	return GOAL.need
end

function MISSION.Choose(tm, SQUAD, x, z, GOAL)
	return tm:chooseAttack(SQUAD, x, z, GOAL)
end

--the blob is there while a blob of its kind holds the cell of the goal: its id changes when it joins or splits
function MISSION.Over(tm, _, GOAL)
	local blobsam = tm.ai.blobsam ---@type table
	return blobsam:BlobByID(GOAL.blobId) == nil and blobsam:BlobAt(GOAL.blobKind, GOAL.cell) == nil
end

-- the inputs of TacticTM: of the squad that picks, or of the strongest network of movement without one (the mission
-- defense reads armyForce too)

TacticTM.AddInput("armyForce", function(tactic, SQUAD) --the metal of the squad
	return tactic.ai.militarytm:Force(SQUAD)
end, true)

TacticTM.AddInput("attackRatio", function(tactic, SQUAD) --the need of the easiest blob that it reaches over its force
	return tactic.ai.militarytm:BestRatio(SQUAD)
end, true)

TacticTM.AddOption(MISSION.OPTION)

-- the choice of a goal

--the lowest need over the force of the squad of the enemy blobs that it reaches from where its first unit is, and
--that the attacks going there do not have already; of all the squads without one. Huge if none. The need along the
--road (blobNeed, military_route.lua) is asked only of the blobs whose need at the target alone is under the best
function MilitaryTM:BestRatio(SQUAD)
	if not SQUAD then
		local best = math.huge
		for _, OTHER in ipairs(self.SQUADS) do
			best = math.min(best, self:BestRatio(OTHER))
		end
		return best
	end
	local anchor = SQUAD.MEMBERS[1]
	local x, z = nil, nil ---@type number?, number?
	if anchor then
		x, z = anchor:Position()
	end
	if not x or SQUAD.force <= 0 then
		return math.huge
	end
	local mapgm, blobsam = self.ai.mapgm, self.ai.blobsam ---@type table, table
	local best = math.huge
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			if self:targetNeed(SQUAD, BLOB) / SQUAD.force < best then
				if mapgm:Reachable(SQUAD.mtype, x, z, BLOB.POS.x, BLOB.POS.z) then
					local need = self:blobNeed(SQUAD, BLOB, x, z)
					if need / SQUAD.force < best and not self:taken(SQUAD, BLOB, need) then
						best = need / SQUAD.force
					end
				end
			end
		end
	end
	return best
end

--the squads of attack but SQUAD that go to the blob, or to its cell, have what it needs, and more
function MilitaryTM:taken(SQUAD, BLOB, need)
	local cell, force = self.ai.gridgm:RawPosToIndex(BLOB.POS.x, BLOB.POS.z), 0
	for _, OTHER in ipairs(self.SQUADS) do
		local GOAL = OTHER.GOAL
		if OTHER ~= SQUAD and OTHER.MISSION == MISSION and (GOAL.blobId == BLOB.id or GOAL.cell == cell) then
			force = force + OTHER.force
		end
	end
	return force > 0 and self:Full(force, need)
end

--the blob of the enemy that the network of the squad reaches with the lowest need over the force, 1 at most: the
--force is enough; of the ones as good as that, the closest by road. In GOAL: where, the blob, its need and the road
function MilitaryTM:chooseAttack(SQUAD, x, z, GOAL)
	local mapgm, blobsam = self.ai.mapgm, self.ai.blobsam
	local mtype, force = SQUAD.mtype, SQUAD.force
	local bestRatio = self:BestRatio(SQUAD)
	if bestRatio > 1 then
		return false
	end
	local TIED, TIED_BLOBS, TIED_KINDS, tied = self.TIED, self.TIED_BLOBS, self.TIED_KINDS, 0
	local TIED_NEEDS = self.TIED_NEEDS
	local limit = math.min(bestRatio + RATIO_TIE, 1) ---@type number
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			if
				self:targetNeed(SQUAD, BLOB) / force <= limit and mapgm:Reachable(mtype, x, z, BLOB.POS.x, BLOB.POS.z)
			then
				local need = self:blobNeed(SQUAD, BLOB, x, z)
				if need / force <= limit and not self:taken(SQUAD, BLOB, need) then
					tied = tied + 1
					TIED_BLOBS[tied], TIED[tied] = BLOB, self:distanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
					TIED_KINDS[tied], TIED_NEEDS[tied] = kind, need
				end
			end
		end
	end
	local chosen, chosenRoad, chosenKind, chosenNeed = nil, math.huge, "", 0 ---@type table?, number, string, number
	for _ = 1, math.min(ROAD_CHOICES, tied) do --the closest in a straight line first, each once
		local closest = 1
		for n = 2, tied do
			if TIED[n] < TIED[closest] then
				closest = n
			end
		end
		local BLOB = TIED_BLOBS[closest] --[[@as table]]
		TIED[closest] = math.huge
		local road = self:roadLength(mtype, x, z, BLOB.POS.x, BLOB.POS.z)
		if road < chosenRoad then
			chosen, chosenRoad = BLOB, road
			chosenKind = TIED_KINDS[closest] --[[@as string]]
			chosenNeed = TIED_NEEDS[closest] --[[@as number]]
		end
	end
	for n = 1, tied do
		TIED_BLOBS[n] = nil
	end
	if not chosen then
		return false
	end
	GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.hold = chosen.POS.x, chosen.POS.z, chosen.id, false, false
	GOAL.blobKind, GOAL.cell = chosenKind, self.ai.gridgm:RawPosToIndex(chosen.POS.x, chosen.POS.z)
	GOAL.threat, GOAL.need, GOAL.road = chosenNeed, chosenNeed, chosenRoad
	return true
end
