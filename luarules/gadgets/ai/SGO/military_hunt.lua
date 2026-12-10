--the hunt of MilitaryTM (step 2 of the defense): an intruder (EnemyAM: an enemy of the ground seen or on the radar in
--a zone of ours or near a builder) or the attacker of a builder of ours (BuildersB) is hunted by the armed units of the
--garrisons closest to it (not the squads on their way, not the commander, no planes), HUNTERS at most and until their
--metal is the one of the intruder: units that hit its layer and reach it (speed HUNT_SPEED times its own, or within
--HUNT_INTERCEPT of it), within HUNT_REACH. They leave their garrison, ATTACK it if it is seen (FIGHT to it if it is on
--the radar only), for HUNT_FRAMES at most, and then go back to their garrison (or form). The enemy scouts are hunted
--too. With few units the hunt comes first: its hunters come from the garrisons that stand for a blob as well
--(military_interpose.lua). The black box has a line hunt at its end: killed, escaped, hunter dead, timeout

--TEMPORARY: the numbers of the hunt
local HUNTERS = 2 --@tune 1 2 the most units of a hunt
local HUNT_SPEED = 1.1 --@tune 0.8 1.5 speed of a hunter over the one of the intruder from which it reaches it
local HUNT_INTERCEPT = 600 --@tune 300 1200 elmos from the intruder within which a slower hunter can intercept it
local HUNT_REACH = 3000 --@tune 1500 6000 elmos from the intruder within which a unit of a garrison may hunt it
local HUNT_FRAMES = 450 --@tune 300 900 frames of a hunt, its timeout
local HUNT_ORDER_FRAMES = 60 --@tune 30 120 frames between two orders of a hunter, while its prey moves
local INTRUDER_FRAMES = 900 --@tune 450 1800 frames after which an intruder that no hunt took is forgotten

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitDefID = Spring.GetUnitDefID

function MilitaryTM:initHunts()
	self.INTRUDERS, self.INTRUDER_FRAME = {}, {} ---@type integer[], table<integer, integer?> unit IDs, and when told
	self.INTRUDER_WHY = {} ---@type table<integer, string?> intruder or builder (a builder of ours hit)
	self.HUNTS = {} ---@type table[] the hunts on: prey, why, frame, HUNTERS (MilitaryB), metal
	self.HUNTED = {} ---@type table<integer, table?> unit ID of a prey -> its hunt
	self.HUNT_ENDS = {} ---@type table<string, integer>
	self.ATTACK_PARAMS = { 0 } ---@type number[]
end

-- the events

function MilitaryTM:Intruder(unitID) --EnemyAM: an enemy came into a zone of ours, or near a builder
	self:addPrey(unitID, "intruder")
end

function MilitaryTM:BuilderHit(attacker) --BuildersB: a builder of ours was hit (attacker: the unit of the framework)
	if attacker then
		self:addPrey(attacker:ID(), "builder")
	end
end

function MilitaryTM:addPrey(unitID, why)
	if self.HUNTED[unitID] or self.INTRUDER_FRAME[unitID] then
		return
	end
	self.INTRUDERS[#self.INTRUDERS + 1] = unitID
	self.INTRUDER_FRAME[unitID], self.INTRUDER_WHY[unitID] = spGetGameFrame(), why
end

-- the turn

--what we know of the prey: its unit of ArmyGM (nil on the radar only), whether it is seen, x, z; nil if it is dead or
--neither seen nor on the radar
function MilitaryTM:preyNow(unitID)
	local ENEMY = self.ai.enemyam.ENEMIES[unitID] ---@type table?
	if not ENEMY or spGetUnitIsDead(unitID) ~= false then
		return nil
	end
	local x, _, z = spGetUnitPosition(unitID)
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

--a unit of a garrison that may hunt the prey: armed for its layer, not a plane, fast enough or near enough, in reach
function MilitaryTM:mayHunt(behaviour, layer, speed, x, z)
	local UNIT = behaviour.UNIT
	if UNIT.mtype == "air" or (UNIT.THREAT[layer] or 0) <= 0 or behaviour.wounded then
		return false
	end
	local hx, hz = behaviour:Position()
	if not hx then
		return false
	end
	local distance = self:distanceSquared(hx, hz, x, z)
	if distance > HUNT_REACH * HUNT_REACH then
		return false
	end
	local fast = (UNIT.speed or 0) >= HUNT_SPEED * speed or distance <= HUNT_INTERCEPT * HUNT_INTERCEPT
	return fast and self.ai.mapgm:Reachable(UNIT.mtype, hx, hz, x, z), distance
end

--the garrisons (not engaged) give their units closest to the prey that may hunt it, HUNTERS at most and until their
--metal is the one of the prey: true if the hunt started
function MilitaryTM:startHunt(unitID, frame)
	local UNIT, seen, x, z = self:preyNow(unitID)
	if not x or (UNIT and (UNIT.mtype == "air" or UNIT.category == "object")) then
		return false
	end
	local layer, speed = self:preyLayer(UNIT, x, z), UNIT and UNIT.speed or 0
	local metal = UNIT and UNIT.metalCost or self.ai.enemyam:UnknownMetal()
	local HUNT = nil ---@type table?
	local DEFENSE = MilitaryTM.MISSIONS.defense
	while not HUNT or #HUNT.HUNTERS < HUNTERS and HUNT.metal < metal do
		local best, closest = nil, math.huge ---@type table?, number
		for _, SQUAD in ipairs(self.SQUADS) do
			if SQUAD.MISSION == DEFENSE and SQUAD.GOAL.hold and SQUAD.arrived and not SQUAD.engaged then
				for _, behaviour in ipairs(SQUAD.MEMBERS) do
					local may, distance = self:mayHunt(behaviour, layer, speed, x, z)
					if may and distance < closest then
						best, closest = behaviour, distance
					end
				end
			end
		end
		if not best then
			break
		end
		HUNT = HUNT or self:newHunt(unitID, frame, metal)
		self:addHunter(HUNT, best)
	end
	if not HUNT then
		return false
	end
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
		lastOrder = -1000,
		lastX = 0,
		lastZ = 0,
	}
	self.HUNTS[#self.HUNTS + 1] = HUNT
	self.HUNTED[unitID] = HUNT
	self.counts.hunts = self.counts.hunts + 1
	return HUNT
end

function MilitaryTM:addHunter(HUNT, behaviour) --it leaves its garrison, which it goes back to after the hunt
	local SQUAD = behaviour.squad
	behaviour.huntSquad = SQUAD or false
	self:leave(behaviour, "hunt")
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
			self.ATTACK_PARAMS[1] = HUNT.prey
			self.game:GiveOrder(behaviour.id, CMD.ATTACK, self.ATTACK_PARAMS, 0, "1-1", timeout)
		else
			behaviour:Order(CMD.FIGHT, x, z, timeout)
		end
	end
end

--the hunt goes on, or ends: the prey dead (killed), neither seen nor on the radar (escaped), the time over (timeout)
function MilitaryTM:turnHunt(HUNT, frame)
	local _, seen, x, z = self:preyNow(HUNT.prey)
	if not x then
		local dead = spGetUnitIsDead(HUNT.prey) ~= false and not spGetUnitDefID(HUNT.prey)
		self:endHunt(HUNT, dead and "killed" or "escaped", frame)
	elseif frame >= HUNT.frame + HUNT_FRAMES then
		self:endHunt(HUNT, "timeout", frame)
	elseif
		frame - HUNT.lastOrder >= HUNT_ORDER_FRAMES
		and self:distanceSquared(x, z, HUNT.lastX, HUNT.lastZ) > 100 * 100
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

--the hunt is over (how): the hunters go back to their garrison if it still holds its anchor, else they form; its line
function MilitaryTM:endHunt(HUNT, how, frame)
	local HUNTS = self.HUNTS
	for n = #HUNTS, 1, -1 do
		if HUNTS[n] == HUNT then
			table.remove(HUNTS, n)
		end
	end
	self.HUNTED[HUNT.prey] = nil
	self.HUNT_ENDS[how] = (self.HUNT_ENDS[how] or 0) + 1
	local left = #HUNT.HUNTERS
	for _, behaviour in ipairs(HUNT.HUNTERS) do
		self:backFromHunt(behaviour)
	end
	if DebugGM.BLACKBOX then
		local text = string.format(
			"prey=%d why=%s metal=%d hunters=%d left=%d metal_hunters=%d frames=%d how=%s",
			HUNT.prey,
			HUNT.why,
			HUNT.preyMetal,
			HUNT.hunters,
			left,
			HUNT.metal,
			frame - HUNT.frame,
			how
		)
		DebugGM.BB(frame, self.teamId, "hunt", text)
	end
end

function MilitaryTM:backFromHunt(behaviour)
	local SQUAD = behaviour.huntSquad
	behaviour.hunt, behaviour.huntSquad = false, false
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local DEFENSE = MilitaryTM.MISSIONS.defense
	if SQUAD and not SQUAD.gone and SQUAD.MISSION == DEFENSE and SQUAD.GOAL.hold then
		self.UNITS_OF[SQUAD.mtype] = (self.UNITS_OF[SQUAD.mtype] or 0) + 1
		self:addMember(SQUAD, behaviour)
		local GOAL = SQUAD.GOAL
		behaviour:Order(CMD.FIGHT, GOAL.x, GOAL.z, self:unitTimeout(behaviour, x, z, GOAL.x, GOAL.z))
	else
		self:toSquad(behaviour, false)
	end
end
