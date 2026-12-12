--the hunt of MilitaryTM (step 2 of the defense): an intruder (EnemyAM: an enemy of the ground seen or on the radar in
--a zone of ours or near a builder) or the attacker of a builder of ours (BuildersB) is hunted by the armed units of the
--garrisons closest to it (not the squads on their way, not the commander, no planes), HUNTERS at most and until their
--metal is the one of the intruder: units that hit its layer and reach it, within HUNT_REACH: speed HUNT_SPEED times its
--own (fast), or, slower, the prey comes toward them or toward our base and they meet it on its way going HUNT_INTERCEPT
--at most (intercept). No hunt of a scout faster than the hunters that goes elsewhere (T78: 3 killed of 95 hunts): the
--turrets and the interposition are for it. They leave their garrison, one unit of which stays at its anchor, ATTACK it
--if it is seen (FIGHT to it if it is on the radar only), for HUNT_FRAMES at most, and then go back to their garrison, or
--to the one of its anchor if it is gone (else they form). The enemy scouts are hunted
--too. With few units the hunt comes first: its hunters come from the garrisons that stand for a blob as well
--(military_interpose.lua). The black box has a line hunt at its end: killed, escaped, hunter dead, timeout

--TEMPORARY: the numbers of the hunt
local HUNTERS = 2 --@tune 1 2 the most units of a hunt
local HUNT_SPEED = 1.3 --@tune 1.3 2 speed of a hunter over the one of the intruder from which it reaches it
local HUNT_INTERCEPT = 600 --@tune 300 1200 elmos that a slower hunter goes to meet an intruder that comes toward it
local HUNT_REACH = 3000 --@tune 1500 6000 elmos from the intruder within which a unit of a garrison may hunt it
local HUNT_FRAMES = 450 --@tune 300 900 frames of a hunt, its timeout
local HUNT_ORDER_FRAMES = 60 --@tune 30 120 frames between two orders of a hunter, while its prey moves
local INTRUDER_FRAMES = 900 --@tune 450 1800 frames after which an intruder that no hunt took is forgotten

local spGetGameFrame = Spring.GetGameFrame
local mathSqrt = math.sqrt
local FRAMES = 30 --a second

function MilitaryTM:initHunts()
	self.INTRUDERS, self.INTRUDER_FRAME = {}, {} ---@type integer[], table<integer, integer?> unit IDs, and when told
	self.INTRUDER_WHY = {} ---@type table<integer, string?> intruder or builder (a builder of ours hit)
	self.intrusionSeq = 0 ---@type integer the last intrusion of EnemyAM read (readIntruders)
	self.HUNTS = {} ---@type table[] the hunts on: prey, why, frame, HUNTERS (MilitaryB), metal
	self.HUNTED = {} ---@type table<integer, table?> unit ID of a prey -> its hunt
	self.HUNT_ENDS = {} ---@type table<string, integer>
	--the prey looked at: where, its velocity (elmos a second), its speed, toward our base or not; reused
	self.PREY = { x = 0, z = 0, vx = 0, vz = 0, speed = 0, toBase = false } ---@type table
end

-- the events

--an enemy came into a zone of ours, or near a builder, at frame (now if nil): EnemyAM published it (readIntruders)
function MilitaryTM:Intruder(unitID, frame)
	self:addPrey(unitID, "intruder", frame)
end

--the intrusions of this team that EnemyAM published since the last turn (SGO 3, task 3.5): the intruders
function MilitaryTM:readIntruders()
	local enemyam = self.ai.enemyam ---@type table
	local first, last = enemyam:Intrusions(self.intrusionSeq)
	for seq = first, last do
		local unitID, team, frame = enemyam:Intrusion(seq)
		if team == self.teamId then
			self:Intruder(unitID, frame)
		end
	end
	self.intrusionSeq = last
end

function MilitaryTM:BuilderHit(attacker) --BuildersB: a builder of ours was hit (attacker: the unit of the framework)
	if attacker then
		self:addPrey(attacker:ID(), "builder")
	end
end

function MilitaryTM:addPrey(unitID, why, frame) --told at frame, now if nil
	if self.HUNTED[unitID] or self.INTRUDER_FRAME[unitID] then
		return
	end
	self.INTRUDERS[#self.INTRUDERS + 1] = unitID
	self.INTRUDER_FRAME[unitID], self.INTRUDER_WHY[unitID] = frame or spGetGameFrame(), why
end

-- the turn

--what we know of the prey (EnemyAM): its unit of ArmyGM (nil on the radar only), whether it is seen, x, z; nil if it is
--dead or neither seen nor on the radar
function MilitaryTM:preyNow(unitID)
	local enemyam = self.ai.enemyam ---@type table
	local ENEMY = enemyam.ENEMIES[unitID] ---@type table?
	if not ENEMY or not enemyam:Alive(unitID) then
		return nil
	end
	local x, z = enemyam:Where(unitID)
	if not x then
		return nil
	end
	return ENEMY.UNIT, ENEMY.set == "los", x, z
end

--the hunts on go on or end; the intruders told start one each, if units are there for it (else they wait, and are
--forgotten after INTRUDER_FRAMES)
function MilitaryTM:Hunts(frame)
	local HUNTS = self.HUNTS
	for n = #HUNTS, 1, -1 do
		self:turnHunt(HUNTS[n], frame)
	end
	local INTRUDERS, kept = self.INTRUDERS, 0
	for n = 1, #INTRUDERS do
		local unitID = INTRUDERS[n]
		local keep = not self.HUNTED[unitID] and frame - (self.INTRUDER_FRAME[unitID] or frame) < INTRUDER_FRAMES
		if keep and self:startHunt(unitID, frame) then
			keep = false
		end
		if keep and self:preyNow(unitID) then
			kept = kept + 1
			INTRUDERS[kept] = unitID
		else
			self.INTRUDER_FRAME[unitID], self.INTRUDER_WHY[unitID] = nil, nil
		end
	end
	for n = #INTRUDERS, kept + 1, -1 do
		INTRUDERS[n] = nil
	end
end

--the layer of threat where the prey is, for the hunters that hit it
function MilitaryTM:preyLayer(UNIT, x, z)
	if not UNIT then
		return "G"
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local depth = i and self.ai.mapgm.TERRAIN.DEPTH:Get(i) or 0
	return Toolbox.ThreatLayerAt(UNIT, depth)
end

--the elmos that a hunter at hx, hz going at speed (elmos a second) goes to meet the prey PREY on its way; nil if it
--never meets it
local function interceptRoad(hx, hz, speed, PREY)
	local dx, dz, vx, vz = PREY.x - hx, PREY.z - hz, PREY.vx, PREY.vz
	--|d + v t| = speed t: a t^2 + b t + c = 0
	local a, b, c = vx * vx + vz * vz - speed * speed, 2 * (dx * vx + dz * vz), dx * dx + dz * dz
	local t = nil ---@type number?
	if math.abs(a) < 1e-6 then
		t = b < 0 and -c / b or nil
	else
		local delta = b * b - 4 * a * c
		if delta < 0 then
			return nil
		end
		local root = mathSqrt(delta)
		local first, second = (-b - root) / (2 * a), (-b + root) / (2 * a)
		if first > second then
			first, second = second, first
		end
		t = first >= 0 and first or second >= 0 and second or nil
	end
	return t and speed * t
end

--how a unit of a garrison may hunt the prey PREY: armed for its layer, not a plane, in reach, and fast (its speed
--HUNT_SPEED times the one of the prey) or intercept (the prey comes toward it or toward our base, and it meets it going
--HUNT_INTERCEPT at most); false if it may not; and the distance squared
function MilitaryTM:mayHunt(behaviour, layer, PREY)
	local UNIT = behaviour.UNIT
	if UNIT.mtype == "air" or (UNIT.THREAT[layer] or 0) <= 0 or behaviour.wounded then
		return false
	end
	local hx, hz = behaviour:Position()
	if not hx then
		return false
	end
	local x, z = PREY.x, PREY.z
	local distance = Toolbox.DistanceSquared(hx, hz, x, z)
	if distance > HUNT_REACH * HUNT_REACH or not self.ai.mapgm:Reachable(UNIT.mtype, hx, hz, x, z) then
		return false
	end
	local speed = UNIT.speed or 0
	if speed >= HUNT_SPEED * PREY.speed then
		return "fast", distance
	end
	local toward = (hx - x) * PREY.vx + (hz - z) * PREY.vz > 0
	if not (toward or PREY.toBase) then
		return false
	end
	local road = interceptRoad(hx, hz, speed, PREY)
	return road ~= nil and road <= HUNT_INTERCEPT and "intercept", distance
end

--the prey in PREY: where it is, its velocity (EnemyAM), its speed (of its unit, else the one measured), toward our base
--or not
function MilitaryTM:lookPrey(unitID, UNIT, x, z)
	local PREY = self.PREY
	local vx, vz = self.ai.enemyam:Velocity(unitID)
	PREY.x, PREY.z, PREY.vx, PREY.vz = x, z, vx * FRAMES, vz * FRAMES
	PREY.speed = UNIT and UNIT.speed or mathSqrt(PREY.vx * PREY.vx + PREY.vz * PREY.vz)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	PREY.toBase = baseX ~= nil and (baseX - x) * PREY.vx + (baseZ - z) * PREY.vz > 0
	return PREY
end

--the garrisons (not engaged) give their units closest to the prey that may hunt it, HUNTERS at most and until their
--metal is the one of the prey: true if the hunt started
function MilitaryTM:startHunt(unitID, frame)
	local UNIT, seen, x, z = self:preyNow(unitID)
	if not x or (UNIT and (UNIT.mtype == "air" or UNIT.category == "object")) then
		return false
	end
	local layer, PREY = self:preyLayer(UNIT, x, z), self:lookPrey(unitID, UNIT, x, z)
	local metal = UNIT and UNIT.metalCost or self.ai.enemyam:UnknownMetal()
	local reachable = "" ---@type string how its hunters reach it: fast, intercept, or both
	local HUNT = nil ---@type table?
	while not HUNT or #HUNT.HUNTERS < HUNTERS and HUNT.metal < metal do
		local best, closest, how = nil, math.huge, "" ---@type table?, number, string
		for _, SQUAD in ipairs(self.SQUADS) do
			local stays = #SQUAD.MEMBERS > 1 --one unit stays at the anchor (SGO 3, task 2)
			local failed = self:Failed("hunt", unitID, frame, nil, nil, SQUAD.id) --its hunt of the prey failed lately
			if
				stays
				and MilitaryTM.Defends(SQUAD)
				and SQUAD.GOAL.hold
				and SQUAD.arrived
				and not SQUAD.engaged
				and not failed
			then
				for _, behaviour in ipairs(SQUAD.MEMBERS) do
					local may, distance = self:mayHunt(behaviour, layer, PREY)
					if may and distance < closest then
						best, closest, how = behaviour, distance, may
					end
				end
			end
		end
		if not best then
			break
		end
		HUNT = HUNT or self:newHunt(unitID, frame, metal)
		self:addHunter(HUNT, best)
		reachable = (reachable == "" or reachable == how) and how or "both"
	end
	if not HUNT then
		return false
	end
	HUNT.reachable = reachable
	self:huntOrders(HUNT, seen, x, z, frame)
	return true
end

function MilitaryTM:newHunt(unitID, frame, metal)
	local HUNT = {
		prey = unitID,
		why = self.INTRUDER_WHY[unitID] or "intruder",
		frame = frame,
		metal = 0, --of the hunters
		preyMetal = metal,
		HUNTERS = {},
		hunters = 0, --how many it had
		FROM = {}, --the ids of the garrisons that its hunters left
		reachable = "", --how its hunters reach the prey: fast, intercept, both
		lastOrder = -1000,
		lastX = 0,
		lastZ = 0,
	}
	self.HUNTS[#self.HUNTS + 1] = HUNT
	self.HUNTED[unitID] = HUNT
	self.counts.hunts = self.counts.hunts + 1
	return HUNT
end

function MilitaryTM:addHunter(HUNT, behaviour) --it leaves its garrison and its anchor, where it goes back after the hunt
	local SQUAD = behaviour.squad
	behaviour.huntSquad = SQUAD or false
	if SQUAD then
		behaviour.huntX, behaviour.huntZ = SQUAD.GOAL.x, SQUAD.GOAL.z
		HUNT.FROM[#HUNT.FROM + 1] = SQUAD.id
	end
	self.squadstm:leave(behaviour, "hunt")
	behaviour.hunt = HUNT
	HUNT.HUNTERS[#HUNT.HUNTERS + 1] = behaviour
	HUNT.metal, HUNT.hunters = HUNT.metal + behaviour.UNIT.metalCost, HUNT.hunters + 1
end

--ATTACK the prey if seen, else FIGHT to where it is; again every HUNT_ORDER_FRAMES while it moves
function MilitaryTM:huntOrders(HUNT, seen, x, z, frame)
	HUNT.lastOrder, HUNT.lastX, HUNT.lastZ = frame, x, z
	local timeout = HUNT.frame + HUNT_FRAMES
	for _, behaviour in ipairs(HUNT.HUNTERS) do
		if seen then
			self.squadstm:UnitOnUnit(behaviour, CMD.ATTACK, HUNT.prey, timeout)
		else
			behaviour:Order(CMD.FIGHT, x, z, timeout)
		end
	end
end

--the hunt goes on, or ends: the prey dead (killed), neither seen nor on the radar (escaped), the time over (timeout)
function MilitaryTM:turnHunt(HUNT, frame)
	local _, seen, x, z = self:preyNow(HUNT.prey)
	if not x then
		self:endHunt(HUNT, self.ai.enemyam:Destroyed(HUNT.prey) and "killed" or "escaped", frame)
	elseif frame >= HUNT.frame + HUNT_FRAMES then
		self:endHunt(HUNT, "timeout", frame)
	elseif
		frame - HUNT.lastOrder >= HUNT_ORDER_FRAMES
		and Toolbox.DistanceSquared(x, z, HUNT.lastX, HUNT.lastZ) > 100 * 100
	then
		self:huntOrders(HUNT, seen, x, z, frame)
	end
end

--a hunter is dead (MilitaryTM:Remove): the hunt ends with the last one
function MilitaryTM:hunterDead(behaviour)
	local HUNT = behaviour.hunt
	behaviour.hunt = false
	local LIST = HUNT.HUNTERS
	for n = #LIST, 1, -1 do
		if LIST[n] == behaviour then
			table.remove(LIST, n)
		end
	end
	if #LIST == 0 then
		self:endHunt(HUNT, "hunter_dead", spGetGameFrame())
	end
end

--the hunt is over (how): the hunters go back to their garrison if it still holds its anchor, else they form; a hunt
--that timed out or lost its hunters is a failure of its garrisons on the prey (the trace); its line
function MilitaryTM:endHunt(HUNT, how, frame)
	local HUNTS = self.HUNTS
	for n = #HUNTS, 1, -1 do
		if HUNTS[n] == HUNT then
			table.remove(HUNTS, n)
		end
	end
	self.HUNTED[HUNT.prey] = nil
	self.HUNT_ENDS[how] = (self.HUNT_ENDS[how] or 0) + 1
	if how == "timeout" or how == "hunter_dead" then --a failure: its garrisons do not hunt the prey for as long again
		for _, id in ipairs(HUNT.FROM) do
			self:Fail("hunt", HUNT.prey, frame, frame - HUNT.frame, 0, nil, 0, id)
		end
	end
	local left = #HUNT.HUNTERS
	for _, behaviour in ipairs(HUNT.HUNTERS) do
		self:backFromHunt(behaviour)
	end
	if DebugGM.BLACKBOX then
		local text = string.format(
			"prey=%d why=%s metal=%d hunters=%d left=%d metal_hunters=%d frames=%d reachable=%s how=%s",
			HUNT.prey,
			HUNT.why,
			HUNT.preyMetal,
			HUNT.hunters,
			left,
			HUNT.metal,
			frame - HUNT.frame,
			HUNT.reachable,
			how
		)
		DebugGM.BB(frame, self.teamId, "hunt", text)
	end
end

--back to its garrison; if it is gone or no longer one, to a garrison of its network at its anchor; else it forms
function MilitaryTM:backFromHunt(behaviour)
	local SQUAD = behaviour.huntSquad
	behaviour.hunt, behaviour.huntSquad = false, false
	local x, z = behaviour:Position()
	if not x then
		return
	end
	if not (SQUAD and not SQUAD.gone and MilitaryTM.Defends(SQUAD) and SQUAD.GOAL.hold) then
		SQUAD = self:garrisonAt(behaviour.UNIT.mtype, behaviour.huntX, behaviour.huntZ)
	end
	if SQUAD then
		self.squadstm:enlist(behaviour, SQUAD)
		local GOAL = SQUAD.GOAL
		behaviour:Order(CMD.FIGHT, GOAL.x, GOAL.z, self.squadstm:unitTimeout(behaviour, x, z, GOAL.x, GOAL.z))
	else
		self:toSquad(behaviour, false)
	end
end

--a garrison of the network mtype at the anchor x, z (its goal within REACHED of it); nil if none
function MilitaryTM:garrisonAt(mtype, x, z)
	local near = MilitaryTM.REACHED * MilitaryTM.REACHED
	for _, SQUAD in ipairs(self.SQUADS) do
		local GOAL = SQUAD.GOAL
		if MilitaryTM.Defends(SQUAD) and GOAL.hold and SQUAD.mtype == mtype and #SQUAD.MEMBERS > 0 then
			if Toolbox.DistanceSquared(GOAL.x, GOAL.z, x, z) <= near then
				return SQUAD
			end
		end
	end
	return nil
end
