--the mission attack of MilitaryTM: the enemy blob that the squad beats most easily (its risk over the force under
--ATTACK_RATIO; of the ones as good, the closest by road), as FIGHT. It needs the risk over ATTACK_RATIO; at the goal
--the squad is engaged, and follows the blob if it goes (military_engage.lua). It is over when no blob of its kind
--holds the cell of the goal, or when the squad at the goal has no contact for a while. A blob that the squads of attack going there
--already have SPLIT times the need of (MilitaryTM:Full) is not chosen again. Its option and inputs are in TacticTM

--TEMPORARY: the numbers of the choice of a goal. Force and threat are in metal, as ThreatAM counts
local ATTACK_RATIO = 0.7 --@tune 0.35 1.4 threat of a blob over the force of the squad under which the squad attacks it
local RATIO_TIE = 0.1 --@tune 0.05 0.2 blobs whose ratio is this near to the best one are told apart by the road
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
			{ input = "attackRatio", curve = "inverse", from = 0.2, to = 0.7 },
			{ input = "baseThreat", curve = "inverse", from = 100, to = 400, floor = 0.2 },
		},
	},
}
MilitaryTM.MISSIONS.attack = MISSION

function MISSION.Accepts(behaviour) --the units of the army, not the scouts
	return behaviour ~= nil and not behaviour.isScout
end

function MISSION.Need(_, _, GOAL) --the force under which the risk of the blob is over ATTACK_RATIO
	return GOAL.threat / ATTACK_RATIO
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

TacticTM.AddInput("attackRatio", function(tactic, SQUAD) --the risk of the weakest blob that it reaches over its force
	return tactic.ai.militarytm:BestRatio(SQUAD)
end, true)

TacticTM.AddOption(MISSION.OPTION)

-- the choice of a goal

function MilitaryTM:blobThreat(BLOB, layer) --what the units in the layer risk against the blob: what it shoots and the dots
	return BLOB.KNOWN.THREAT[layer] + BLOB.GUESS.metal
end

--what the squad risks if it attacks the blob: the blob, or what shoots where it is (towers and units near it) if that
--is more, as mustRetreat counts it at the goal
function MilitaryTM:blobRisk(SQUAD, BLOB, layer)
	return math.max(self:blobThreat(BLOB, layer), self:threatAt(SQUAD, BLOB.POS.x, BLOB.POS.z))
end

--the lowest risk (blobRisk) over the force of the squad of the enemy blobs that it reaches from where its first unit
--is; of all the squads without one. Huge if none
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
	local layer = self:layerAt(SQUAD, x, z)
	local best = math.huge
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local risk = self:blobRisk(SQUAD, BLOB, layer)
			local ratio = risk / SQUAD.force
			if ratio < best and mapgm:Reachable(SQUAD.mtype, x, z, BLOB.POS.x, BLOB.POS.z) then
				if not self:taken(SQUAD, BLOB, risk) then
					best = ratio
				end
			end
		end
	end
	return best
end

--the squads of attack but SQUAD that go to the blob, or to its cell, have what it needs (its risk), and more
function MilitaryTM:taken(SQUAD, BLOB, risk)
	local cell, force = self.ai.gridgm:RawPosToIndex(BLOB.POS.x, BLOB.POS.z), 0
	for _, OTHER in ipairs(self.SQUADS) do
		local GOAL = OTHER.GOAL
		if OTHER ~= SQUAD and OTHER.MISSION == MISSION and (GOAL.blobId == BLOB.id or GOAL.cell == cell) then
			force = force + OTHER.force
		end
	end
	return force > 0 and self:Full(force, risk / ATTACK_RATIO)
end

--the blob of the enemy that the network of the squad reaches with the lowest risk over the force, under
--ATTACK_RATIO; of the ones as good as that, the closest by road. In GOAL: where, the blob, its risk and the road
function MilitaryTM:chooseAttack(SQUAD, x, z, GOAL)
	local mapgm, blobsam = self.ai.mapgm, self.ai.blobsam
	local mtype, force = SQUAD.mtype, SQUAD.force
	local layer = self:layerAt(SQUAD, x, z)
	local bestRatio = self:BestRatio(SQUAD)
	if bestRatio >= ATTACK_RATIO then
		return false
	end
	local TIED, TIED_BLOBS, TIED_KINDS, tied = self.TIED, self.TIED_BLOBS, self.TIED_KINDS, 0
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local risk = self:blobRisk(SQUAD, BLOB, layer)
			local ratio = risk / force
			if ratio <= bestRatio + RATIO_TIE and ratio < ATTACK_RATIO then
				if mapgm:Reachable(mtype, x, z, BLOB.POS.x, BLOB.POS.z) and not self:taken(SQUAD, BLOB, risk) then
					tied = tied + 1
					TIED_BLOBS[tied], TIED[tied] = BLOB, self:distanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
					TIED_KINDS[tied] = kind
				end
			end
		end
	end
	local chosen, chosenRoad, chosenKind = nil, math.huge, "" ---@type table?, number, string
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
			chosen, chosenRoad, chosenKind = BLOB, road, TIED_KINDS[closest] --[[@as string]]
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
	GOAL.threat, GOAL.road = self:blobRisk(SQUAD, chosen, layer), chosenRoad
	return true
end
