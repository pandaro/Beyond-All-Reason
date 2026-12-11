shard_include("toolbox")
shard_include("utility")
shard_include("debug_gm")

--where the static defences go: the points (fronts, chokes, groups of extractors, the base), the one that a tower is
--wanted for, and the towers of ours. How much to spend on the defence is for TacticTM, who builds it for BuildersTM
StaticTM = class(Module)

--TEMPORARY, all the numbers: a first tuning, to be measured
--the defence of the points (fronts, chokes, groups of extractors, the base): one tower for a point and a layer, the army
--for more. The threat of a point is never under the least of the layer of the role of the team: on the ground the
--threat of a raider of the enemy (LotsGM:Raider); in the air, only without an ally of the air: once planes, or a lab
--of planes, of the enemy were seen, the threat of the air seen now (EnemyAM:AirMetal), never under AIR_SEEN_LEAST of
--the raider; else AIR_LEAST of the raider when the income of the enemy may afford planes: AIR_INCOME, or
--AIR_INCOME_UNSEEN with one of its bases not seen for AIR_UNSEEN (its extractors there are not counted). Not seen alone
--is not enough
local AIR_LEAST = 0.5 --@tune 0.25 1
local AIR_SEEN_LEAST = 1 --@tune 0.5 2 with less, a point with no tower on the ground always wins over one for the air
local AIR_UNSEEN = 9000 --@tune 4500 18000 frames
local AIR_INCOME = 15 --@tune 8 30 metal a second of an enemy team, estimated: its extractors seen and its commander
local AIR_INCOME_UNSEEN = 10 --@tune 5 20
--where planes hit us (T81): the damage by planes (DamageAM, in metal, fading) within AIR_DAMAGE_RADIUS of a point is
--threat of the air seen there, AIR_DAMAGE_WEIGHT a metal; the points are looked at again when the damage of the whole
--ally team changes by AIR_DAMAGE_CHANGE
local AIR_DAMAGE_RADIUS = 1000 --@tune 500 2000 elmos
local AIR_DAMAGE_WEIGHT = 1 --@tune 0.5 2
local AIR_DAMAGE_CHANGE = 100 --@tune 50 300 metal
local MEX_METAL = 2 --@tune 1 4 metal a second of an enemy extractor, for its income
local COMMANDER_METAL = 2 --@tune 1 4 and of its commander
local CHOKE_SIDE = 1.1 --@tune 1 2.2 a choke is ours to defend while its path from our base is at most this over the enemy's
--the mtypes of the builders that defend the chokes of ControlAM, of the land
local LAND_BUILDERS = { veh = true, bot = true, amp = true, spider = true, hov = true } ---@type table<string, boolean>
--the user: never a tower for one extractor. A point is worth a tower if the tower covers more things, at least
--TOWER_SPOTS metal spots in its range from the point, or if it is a choke, the front or the base (the user, 10 December
--2026: "where you take 2 or 3, put them"). A group of extractors of ours as big gets its tower from the builder that
--made the last one (GroupTower)
local TOWER_SPOTS = 2 --@tune 2 3
--the considerations of a point and a layer (see lookPoint): threat, the most of the threat seen and the least,
--over the least on the ground; choke, the value of the choke over the best; position, on the frontier (1) or in the base
--(0); resources, of its cell over the richest (1 for the base); vulnerability, the paths of StaticAM:Weak through its
--cell over the most; breach, its cell on a path of StaticAM to a target of ours (1) or not (0). Vetoes: the territory
--of the enemy, a point that the builders do not reach, a tower of ours or of an ally that covers it on the layer.
--A choke with no tower comes before a second tower (one on a point that a tower covers on the other layer) of no more
--vulnerability, whatever the scores. The last two say where, not how much: the need (Need) is the best score without
--them
local POINT_CONSIDERATIONS = {
	{ input = "threat", curve = "linear", from = 0, to = 1 },
	{ input = "choke", curve = "linear", from = 0, to = 1, floor = 0.4 },
	{ input = "position", curve = "linear", from = 0, to = 0.8, floor = 0.3 },
	{ input = "resources", curve = "linear", from = 0, to = 1, floor = 0.4 },
	{ input = "vulnerability", curve = "linear", from = 0, to = 1, floor = 0.6 },
	{ input = "breach", curve = "linear", from = 0, to = 1, floor = 0.8 },
}
local VULNERABILITY = 5 --its place in POINT_CONSIDERATIONS
StaticTM.POINT_CONSIDERATIONS = POINT_CONSIDERATIONS
--the sides of GetTeamInfo -> the start of the names of their units (FactionLists)
local SIDES = { armada = "arm", cortex = "cor", legion = "leg" } ---@type table<string, string>
local DEFENDED_LAYERS = { "G", "A" } ---@type string[] the layers a tower defends a point on
local OTHER_LAYER = { G = "A", A = "G" } ---@type table<string, string>
local TOWER_KEY = "turret" --the category of ArmyGM of a tower, and its key in the lists of AlliesAM
--the input of TacticTM that is Need: asked for the look of the frame, once, as the inputs of TacticTM make it (Target,
--Held). A point taken is looked at again at the next frame
local NEED_INPUT = "defenceNeed"

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamInfo = Spring.GetTeamInfo

function StaticTM.IsTower(UNIT) --the towers are the buildings of the category TOWER_KEY of ArmyGM
	return UNIT.isImmobile and UNIT.category == TOWER_KEY
end

function StaticTM:Name()
	return "StaticTM"
end

function StaticTM:internalName()
	return "statictm"
end

function StaticTM:Scope()
	return "team"
end

function StaticTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("StaticTM START")
	self.teamId = self.ai.id ---@type integer
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self:initDefence()
	self:EchoDebug("StaticTM STOP")
end

function StaticTM:Update()
	self:lookAir()
	self:lookDefence()
end

--the best score of a point to defend without the considerations of StaticAM (see lookDefence), 0 if none
function StaticTM:Need()
	self:lookDefence()
	return self.hasTarget and self.need or 0
end

function StaticTM:initDefence()
	--the point to defend with the best score: kind (base, group, geo, choke), POINT of ControlAM (nil for the base),
	--x, z, i (its cell), layer, the threat seen and the least there, score and the values of its considerations
	self.TARGET = { kind = "", POINT = nil, x = 0, z = 0, i = 0, layer = "G", seen = 0, least = 0, score = 0 } ---@type table
	self.TARGET.VALUES, self.TARGET.RESULTS = {}, {}
	self.BARE = { VALUES = {}, RESULTS = {}, score = 0 } ---@type table as TARGET: the best choke with no tower
	--as TARGET: the best point on the ground in zone (NEXT of TacticTM at its last look), for its first tower
	self.ZONE_TARGET = { VALUES = {}, RESULTS = {}, score = 0, zone = 0 } ---@type table
	self.CANDIDATE = { VALUES = {}, RESULTS = {} } ---@type table the point that is looked at
	self.hasTarget = false ---@type boolean
	self.need = 0 ---@type number of Need, at the last look
	--the events since the last look at the points: dirty, the ones of the team; the versions of the ones of the others
	self.dirty = true ---@type boolean
	self.towersLooked = 0 ---@type integer the towers of ours at the last look: one more, or less, is a change
	self.coverVersion, self.staticVersion = -1, -1 ---@type integer, integer of CoverAM and StaticAM
	self.territoryVersion, self.pointsVersion = -1, -1 ---@type integer, integer of ControlAM
	self.drawnWith = false ---@type boolean drawDebug at the last look
	self.looks = 0 ---@type integer
	--POINT (or "base") where no tower could be placed: left out until the territory changes or a building of ours is lost
	self.FAILED_POINTS = {} ---@type table<table|string, boolean?>
	self.PATHS_AT = {} ---@type table<integer, integer?> cell -> paths of StaticAM:Weak, at the last look
	self.ON_BREACH = {} ---@type table<integer, boolean?> the cells of the paths of StaticAM, at the last look
	self.mostPaths = 0 ---@type integer
	self.BUILDER = nil ---@type table? the UNIT of the builder of the last look
	self.leastGround = nil ---@type number? the threat of a raider of the enemy, once known
	self.raiderName = "-" ---@type string
	self.LEAST = { G = 0, A = 0 } ---@type table<string, number> the least threat of every layer, at the last look
	self.air = nil ---@type string? what turns the least of the air on now: seen, income, unseen; nil if nothing
	self.airFirst = nil ---@type integer? when it was first on
	self.airFirstWhy = "-" ---@type string
	self.airOrder = nil ---@type string? the antiair that the orders of TacticTM ask: more, hold or nil (SetAir)
	self.airDamage = 0 ---@type number the damage by planes to the ally team (DamageAM) at the last look at the points
	--the point with the best score of every layer at the last look, for the towers of the orders (OrderPlace)
	self.LAYER_BEST = { G = { x = 0, z = 0, score = 0 }, A = { x = 0, z = 0, score = 0 } } ---@type table<string, table>
	self.bestChoke = 0 ---@type number
	--for the anchors of the army (MilitaryTM:Anchors): the middle of the base and the points looked at with a tower of ours
	--on the ground (x, z, threat seen, position on the frontier), used again
	self.baseX, self.baseZ = nil, nil ---@type number?, number?
	self.HELD = {} ---@type table[]
	self.heldCount = 0 ---@type integer
	self.TOWER_RANGE = { G = 0, A = 0 } ---@type table<string, number> of the tower the builders make, at the last look
	---@type table<string, table<table|string, table>> layer -> POINT (or "base") -> x, z, range and the spots in it
	self.SPOTS_IN = { G = {}, A = {} }
	self.frontX, self.frontZ = nil, nil ---@type number?, number? the front point, at the last look
	--for the drawings: the points looked at, scored (kind, x, z, layer, score, spots), used again
	self.DRAWN = {} ---@type table[]
	self.drawnCount = 0 ---@type integer
	self.DRAW_POS = { x = 0, z = 0 } ---@type table
end

--the threat of a raider of the enemy (in metal, as ThreatAM): the cheapest of the raiders of the sides of the enemy
--teams, of every side in the game if one of them is not known. 0 without one
function StaticTM:groundLeast()
	if self.leastGround then
		return self.leastGround
	end
	local lotsgm = self.ai.lotsgm
	local least, name, unknown = nil, nil, false ---@type number?, string?, boolean
	local function add(side)
		local RAIDER = lotsgm:Raider(side)
		if RAIDER and (not least or RAIDER.metalCost < least) then
			least, name = RAIDER.metalCost, RAIDER.name
		end
	end
	for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
		local side = select(5, spGetTeamInfo(teamId, false)) ---@type string?
		local prefix = type(side) == "string" and SIDES[string.lower(side)]
		if prefix then
			add(prefix)
		else
			unknown = true
		end
	end
	if unknown or not least then
		for prefix, FACTION in pairs(FactionLists) do
			if self.ai.armygm.UNITS[FACTION.commander] then
				add(prefix)
			end
		end
	end
	self.leastGround, self.raiderName = least or 0, name or "-"
	return self.leastGround
end

--what turns the least threat of the air on: planes or a lab of planes of the enemy seen (seen), the income of an enemy
--team that may afford planes (income: AIR_INCOME), or a lower one with a start of the enemy not seen for AIR_UNSEEN
--(income+unseen: AIR_INCOME_UNSEEN); nil with none of them, or with an ally of the air. A start not seen without the
--income turns nothing on
function StaticTM:airFact()
	local ai = self.ai ---@type table
	if ai.alliesam:AirAlly(self.teamId) then
		return nil
	end
	local enemyam = ai.enemyam
	if enemyam:AirSeen() then
		return "seen"
	end
	local teams = 0
	for _ in pairs(enemyam.ENEMY_TEAMS) do
		teams = teams + 1
	end
	local income = teams > 0 and enemyam:Extractors() * MEX_METAL / teams + COMMANDER_METAL or 0
	if teams == 0 or income < AIR_INCOME_UNSEEN then
		return nil
	elseif income >= AIR_INCOME then
		return "income"
	end
	for teamId in pairs(enemyam.ENEMY_TEAMS) do
		local i = ai.ecoam:StartOf(teamId)
		if i and ai.scoutedam:Age(i) > AIR_UNSEEN then
			return "income+unseen"
		end
	end
	return nil
end

function StaticTM:lookAir() --the fact of the air now; when it changes, an event and its line
	local damageam = self.ai.damageam ---@type table?
	local damage = damageam and damageam.AirDamage and damageam:AirDamage() or 0
	if math.abs(damage - self.airDamage) >= AIR_DAMAGE_CHANGE or damage == 0 and self.airDamage > 0 then
		self.airDamage, self.dirty = damage, true
	end
	local fact = self:airFact()
	if fact == self.air then
		return
	end
	self.air, self.dirty = fact, true
	if fact and not self.airFirst then
		local _, what = self.ai.enemyam:AirSeen()
		self.airFirst, self.airFirstWhy = spGetGameFrame(), fact == "seen" and fact .. ":" .. tostring(what) or fact
	end
	if DebugGM.LINES.defenceStats then
		Spring.Echo(
			string.format(
				"[SGO defence] team=%d frame=%d air=%s first=%s:%s",
				self.teamId,
				spGetGameFrame(),
				fact or "off",
				tostring(self.airFirst),
				self.airFirstWhy
			)
		)
	end
end

--true if something that the points depend on changed since the last look
function StaticTM:changed()
	local control = self.ai.controlam ---@type table
	if control.VERSION.G ~= self.territoryVersion then
		self:retry()
	end
	return self.dirty
		or #self:Towers() ~= self.towersLooked
		or self.drawDebug ~= self.drawnWith
		or self.ai.coveram.version ~= self.coverVersion
		or self.ai.staticam.version ~= self.staticVersion
		or control.VERSION.G ~= self.territoryVersion
		or control.pointsVersion ~= self.pointsVersion
end

function StaticTM:retry() --the points where no tower could be placed are looked at again
	for key in pairs(self.FAILED_POINTS) do
		self.FAILED_POINTS[key] = nil
		self.dirty = true
	end
end

--the paths through every cell and the cells on a path, from StaticAM
function StaticTM:lookPaths()
	local staticam, PATHS_AT, ON_BREACH = self.ai.staticam, self.PATHS_AT, self.ON_BREACH
	for i in pairs(PATHS_AT) do
		PATHS_AT[i] = nil
	end
	for i in pairs(ON_BREACH) do
		ON_BREACH[i] = nil
	end
	self.mostPaths = 0
	for _, WEAK in ipairs(staticam:Weak()) do
		PATHS_AT[WEAK.INDEX] = WEAK.paths
		self.mostPaths = math.max(self.mostPaths, WEAK.paths)
	end
	for _, TARGET in ipairs(staticam:Targets()) do
		local _, CELLS = staticam:Breach(TARGET.INDEX)
		for _, i in ipairs(CELLS or {}) do
			ON_BREACH[i] = true
		end
	end
end

--the points to defend, when something changed (changed): the best one and its score in TARGET, and the ones the army
--may hold
function StaticTM:lookDefence()
	if not self:changed() then
		return
	end
	self.hasTarget, self.need, self.TARGET.score, self.BARE.score = false, 0, 0, 0
	self.LAYER_BEST.G.score, self.LAYER_BEST.A.score = 0, 0
	self.ZONE_TARGET.score, self.ZONE_TARGET.zone = 0, self.ai.tactictm.nextZone or 0
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	self.baseX, self.baseZ, self.heldCount = baseX, baseZ, 0
	local FACTION = self.ai.builderstm.FACTION
	local BUILDER = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	if not BUILDER or not baseX or not baseZ then
		return
	end
	local control = self.ai.controlam
	self.dirty, self.drawnWith, self.looks = false, self.drawDebug, self.looks + 1
	self.towersLooked = #self:Towers()
	self.coverVersion, self.staticVersion = self.ai.coveram.version, self.ai.staticam.version
	self.territoryVersion, self.pointsVersion = control.VERSION.G, control.pointsVersion
	self.BUILDER = BUILDER
	self:lookPaths()
	local least = self:groundLeast()
	self.LEAST.G, self.LEAST.A = least, self:airLeast(least)
	for _, layer in ipairs(DEFENDED_LAYERS) do
		self.TOWER_RANGE[layer] = self:towerRange(BUILDER, layer)
	end
	self.frontX, self.frontZ = self.ai.tactictm:FrontPoint()
	self.drawnCount = 0
	local mtype, POINTS = BUILDER.mtype, self.ai.controlam:Points()
	self.bestChoke = 0
	for _, POINT in ipairs(POINTS) do
		if POINT.kind == "choke" and LAND_BUILDERS[mtype] then
			self.bestChoke = math.max(self.bestChoke, POINT.value or 0)
		end
	end
	local baseI = self.ai.gridgm:RawPosToIndex(baseX, baseZ)
	if baseI then
		self:lookPoint("base", nil, baseX, baseZ, baseI, BUILDER, baseX, baseZ)
	end
	for _, POINT in ipairs(POINTS) do
		if self:isDefended(POINT, mtype) then
			self:lookPoint(POINT.kind, POINT, POINT.POS.x, POINT.POS.z, POINT.INDEX, BUILDER, baseX, baseZ)
		end
	end
	self:bareFirst()
	self:DrawDebug()
end

--the least threat of the air: with planes seen the threat of the air seen now, at least AIR_SEEN_LEAST of the raider;
--AIR_LEAST of it for the income of the enemy; 0 else. An order of antiair (more) makes it at least AIR_LEAST of the
--raider, hold at most that
function StaticTM:airLeast(raider)
	local least = 0 ---@type number
	if self.air == "seen" then
		least = math.max(AIR_SEEN_LEAST * raider, self.ai.enemyam:AirMetal())
	elseif self.air then
		least = AIR_LEAST * raider
	end
	if self.airOrder == "more" then
		least = math.max(least, AIR_LEAST * raider)
	elseif self.airOrder == "hold" then
		least = math.min(least, AIR_LEAST * raider)
	end
	return least
end

function StaticTM:SetAir(state) --the antiair that the orders of TacticTM ask: more, hold or nil
	self.airOrder, self.dirty = state, true
end

--where the building of an order goes (TacticTM:OrderJob): x, z and the role of the cell of BuildingsTM. A tower of the
--ground or of the air at the point of its layer with the best score at the last look (outpost), else in the base; a
--naval tower where the order says (the attack came from there), else in the base; the rest in the base (mix). nil
--without a base
function StaticTM:OrderPlace(what, x, z)
	self:lookDefence()
	local layer = what == "antiair" and "A" or what == "ground" and "G" or nil
	local BEST = layer and self.LAYER_BEST[layer]
	if BEST and BEST.score > 0 then
		return BEST.x, BEST.z, "outpost"
	elseif what == "naval" and x then
		return x, z, "outpost"
	end
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	return baseX, baseZ, "mix"
end

function StaticTM:towerRange(BUILDER, layer) --of the tower that the builder makes for the layer, 0 if none
	local compositiontm = self.ai.compositiontm
	local defId = compositiontm and compositiontm:ChooseTower(BUILDER, layer)
	local UNIT = defId and self.ai.armygm.DEFS[defId] ---@type table?
	return UNIT and UNIT.RANGE[layer] or 0
end

--the metal spots in the range of the tower of the layer from x, z, counted again only when the point moves or the range
--changes; and whether the point is worth a tower: TOWER_SPOTS of them, or a choke, the front or the base
function StaticTM:worth(kind, POINT, x, z, layer)
	local range, CACHE = self.TOWER_RANGE[layer], self.SPOTS_IN[layer]
	local key = POINT or "base"
	local SEEN = CACHE[key]
	if not SEEN or SEEN.range ~= range or SEEN.x ~= x or SEEN.z ~= z then
		local count, reach = 0, range * range
		for _, spot in ipairs(range > 0 and self.ai.mapgm.METALS or {}) do
			if (spot.x - x) ^ 2 + (spot.z - z) ^ 2 <= reach then
				count = count + 1
			end
		end
		SEEN = SEEN or {}
		SEEN.range, SEEN.x, SEEN.z, SEEN.count = range, x, z, count
		CACHE[key] = SEEN
	end
	local special = kind == "base" or kind == "choke" or x == self.frontX and z == self.frontZ
	return SEEN.count, special or SEEN.count >= TOWER_SPOTS
end

--the tower of the group of an extractor of ours at x, z just made (BuildersTM): the metal spots within range of it are
--the group; x, z of their middle if they are TOWER_SPOTS or more, every one has an extractor of ours, built or under
--way, and no tower of ours (built, under way, or that a builder goes to make: BuildersTM:Planned) covers the middle on
--the ground. nil else
function StaticTM:GroupTower(x, z, range)
	local buildingstm, reach = self.ai.buildingstm, range * range
	local count, sumX, sumZ = 0, 0, 0
	for k = 1, buildingstm:SpotCount() do
		local spotX, spotZ = buildingstm:SpotAt(k)
		if (spotX - x) ^ 2 + (spotZ - z) ^ 2 <= reach then
			if not buildingstm:Extractor(k) then
				return nil
			end
			count, sumX, sumZ = count + 1, sumX + spotX, sumZ + spotZ
		end
	end
	if count < TOWER_SPOTS then
		return nil
	end
	local middleX, middleZ = sumX / count, sumZ / count
	if self:ownCover("G", middleX, middleZ) or self.ai.builderstm:Planned("G", middleX, middleZ) then
		return nil
	end
	return middleX, middleZ
end

--a point that the team defends: not of the enemy; a group of extractors or a geo with some of ours, or contested; a choke
--on our side of the frontier, for builders of the land
function StaticTM:isDefended(POINT, mtype)
	if POINT.territory == "enemy" then
		return false
	elseif POINT.kind == "choke" then
		if not LAND_BUILDERS[mtype] then
			return false
		end
		local ratio = self.ai.controlam:Ratio(POINT.INDEX, mtype)
		return ratio ~= nil and ratio <= CHOKE_SIDE
	elseif POINT.kind == "group" or POINT.kind == "geo" then
		return POINT.COUNT.ours > 0 or POINT.territory == "contested"
	end
	return false
end

function StaticTM:airDamageAt(x, z) --the damage by planes near x, z as threat of the air, AIR_DAMAGE_WEIGHT a metal
	if self.airDamage <= 0 then
		return 0
	end
	return AIR_DAMAGE_WEIGHT * self.ai.damageam:AirDamage(x, z, AIR_DAMAGE_RADIUS)
end

--the threat of the air seen around the cell i: the armed planes and the dots of the radar in the air, in metal
function StaticTM:airSeenAt(i)
	local MOBILE = self.ai.enemyam.ENEMY_MOBILE
	local ARMED, UNKNOWN = MOBILE.ARMED.A, MOBILE.UNKNOWN.A
	local seen = ARMED:Get(i) + UNKNOWN:Get(i)
	for _, j in ipairs(self.ai.gridgm.NEIGHBOURS[i]) do
		seen = seen + ARMED:Get(j) + UNKNOWN:Get(j)
	end
	return seen
end

local function inRange(UNIT, layer, fromX, fromZ, x, z)
	local range = UNIT.RANGE[layer]
	return range > 0 and (fromX - x) ^ 2 + (fromZ - z) ^ 2 <= range * range
end

--a tower covers x, z on the layer: of ours, built or under way, of a builder of ours on its way to make one, or of an ally
function StaticTM:Covered(layer, x, z)
	if self:ownCover(layer, x, z) or self.ai.builderstm:Planned(layer, x, z) then
		return true
	end
	for _, TURRET in ipairs(self.ai.alliesam.TURRET_LIST) do --their places in the register
		if inRange(TURRET.UNIT, layer, TURRET.x, TURRET.z, x, z) then
			return true
		end
	end
	return false
end

--a tower of ours covers x, z on the layer
function StaticTM:ownCover(layer, x, z)
	for _, TOWER in ipairs(self:Towers()) do
		if TOWER.x and inRange(TOWER.UNIT, layer, TOWER.x, TOWER.z, x, z) then
			return true
		end
	end
	return false
end

function StaticTM:bareFirst() --the choke with no tower in place of a second tower of no more vulnerability
	local TARGET, BARE = self.TARGET, self.BARE
	if BARE.score > 0 and TARGET.second and BARE.VALUES[VULNERABILITY] >= TARGET.VALUES[VULNERABILITY] then
		self.TARGET, self.BARE = BARE, TARGET
	end
end

--a point for every layer: its score in CANDIDATE, kept in TARGET if it is the best so far; held with a tower of ours
function StaticTM:lookPoint(kind, POINT, x, z, i, BUILDER, baseX, baseZ)
	if self.FAILED_POINTS[POINT or "base"] then
		return
	elseif not self.ai.mapgm:Reachable(BUILDER.mtype, baseX, baseZ, x, z) then
		return
	end
	local mtype = BUILDER.mtype
	local SCORES = POINT and POINT.SCORES and POINT.SCORES[mtype]
	local choke = kind == "choke" and self.bestChoke > 0 and (POINT.value or 0) / self.bestChoke or 0
	local position = SCORES and SCORES.position or 0
	local resources = POINT and self.ai.controlam:Resources(POINT.INDEX) or 1
	local seenGround = POINT and POINT.threat or self.ai.threatam:ThreatFor(BUILDER, i)
	if self:ownCover("G", x, z) then
		self:addHeld(POINT, x, z, i, seenGround, position)
	end
	local vulnerability = self.mostPaths > 0 and (self.PATHS_AT[i] or 0) / self.mostPaths or 0
	local breach = self.ON_BREACH[i] and 1 or 0
	local ground = self.LEAST.G
	for _, layer in ipairs(DEFENDED_LAYERS) do
		local seen = layer == "G" and seenGround or self:airSeenAt(i) + self:airDamageAt(x, z)
		local threat = ground > 0 and math.max(seen, self.LEAST[layer]) / ground or 0
		local spots, worth = self:worth(kind, POINT, x, z, layer)
		if threat > 0 and worth and not self:Covered(layer, x, z) then
			local C, VALUES, RESULTS = self.CANDIDATE, self.CANDIDATE.VALUES, self.CANDIDATE.RESULTS
			VALUES[1], VALUES[2], VALUES[3], VALUES[4] = threat, choke, position, resources
			VALUES[VULNERABILITY], VALUES[VULNERABILITY + 1] = vulnerability, breach
			local score = 1.0 ---@type number
			for n, CONSIDERATION in ipairs(POINT_CONSIDERATIONS) do
				RESULTS[n] = Utility.Curve(CONSIDERATION, VALUES[n])
				score = score * RESULTS[n]
				if n == VULNERABILITY - 1 then
					self.need = math.max(self.need, score)
				end
			end
			C.score, C.spots, C.second = score, spots, self:Covered(OTHER_LAYER[layer], x, z)
			local BEST = self.LAYER_BEST[layer]
			if score > BEST.score then
				BEST.x, BEST.z, BEST.score = x, z, score
			end
			if score > self.TARGET.score then
				self:keepTarget(self.TARGET, kind, POINT, x, z, i, layer, seen)
				self.hasTarget = true
			end
			if kind == "choke" and layer == "G" and not C.second and score > self.BARE.score then
				self:keepTarget(self.BARE, kind, POINT, x, z, i, layer, seen)
			end
			if layer == "G" and score > self.ZONE_TARGET.score and self:inZone(POINT, x, z, self.ZONE_TARGET.zone) then
				self:keepTarget(self.ZONE_TARGET, kind, POINT, x, z, i, layer, seen)
			end
			if self.drawDebug then
				self:drawn(kind, x, z, layer, score, spots)
			end
		end
	end
end

function StaticTM:inZone(POINT, x, z, zone) --the point is in the zone, or a choke of it; never in zone 0
	if zone == 0 then
		return false
	elseif POINT and POINT.ZONES then
		return POINT.ZONES[1] == zone or POINT.ZONES[2] == zone
	end
	return self.ai.tactictm:ZoneOf(x, z) == zone
end

function StaticTM:addHeld(POINT, x, z, i, threat, position)
	local n = self.heldCount + 1
	local HELD = self.HELD[n] or {}
	self.HELD[n], self.heldCount = HELD, n
	HELD.POINT, HELD.i, HELD.x, HELD.z, HELD.threat, HELD.position = POINT, i, x, z, threat, position
end

function StaticTM:keepTarget(TARGET, kind, POINT, x, z, i, layer, seen)
	local C = self.CANDIDATE ---@type table
	TARGET.kind, TARGET.POINT, TARGET.x, TARGET.z, TARGET.i = kind, POINT, x, z, i
	TARGET.layer, TARGET.seen, TARGET.least, TARGET.score = layer, seen, self.LEAST[layer], C.score
	TARGET.spots, TARGET.second = C.spots, C.second
	for n = 1, #POINT_CONSIDERATIONS do
		TARGET.VALUES[n], TARGET.RESULTS[n] = C.VALUES[n], C.RESULTS[n]
	end
end

--the point that a tower is wanted for: kind, POINT (nil for the base), x, z, layer, seen, least, score, the metal spots in
--the range of its tower; nil if none.
--Do not change it
function StaticTM:Target()
	self.ai.tactictm:Input(NEED_INPUT)
	return self.hasTarget and self.TARGET or nil
end

--a builder took the point (BuildersTM): the points are looked at again at the next turn, with its tower planned
function StaticTM:Taken()
	self.hasTarget, self.dirty = false, true
end

function StaticTM:Failed(TARGET) --no tower could be placed for the point: it is left out until retry
	self.FAILED_POINTS[TARGET.POINT or "base"] = true
	self:Taken()
end

--x, z of the point with the best score on the ground in the zone, if it is NEXT (TacticTM): for its first tower. nil if
--none
function StaticTM:ZoneTarget(zone)
	self:lookDefence()
	local TARGET = self.ZONE_TARGET
	if TARGET.zone == zone and TARGET.score > 0 then
		return TARGET.x, TARGET.z
	end
end

--the land chokes of the zone to a zone that is not ours (TacticTM:OurZones) with no cover of the land, of ours or of an
--ally (CoverAM), on the cell of their neck
function StaticTM:OpenChokes(zone)
	local zonesgm = self.ai.zonesgm
	if not zonesgm then
		return 0
	end
	local OURS = self.ai.tactictm:OurZones()
	local COVER, CHOKES, count = self.ai.coveram.COVER.G, zonesgm:Chokes(), 0 ---@type table, table, integer
	local grid = self.ai.gridgm
	for _, NEIGHBOUR in ipairs(zonesgm:Neighbours(zone)) do
		if not OURS[NEIGHBOUR.zone] then
			local CHOKE = CHOKES[NEIGHBOUR.choke] ---@type table
			local i = grid:RawPosToIndex(CHOKE.x, CHOKE.z)
			if not i or COVER:Get(i) <= 0 then
				count = count + 1
			end
		end
	end
	return count
end

function StaticTM:Closed(zone) --every choke of the land of the zone to a zone not ours is covered (OpenChokes)
	return self:OpenChokes(zone) == 0
end

function StaticTM:Dropped() --a builder gave up a tower it had not started (BuildersTM): its point is bare again
	self.dirty = true
end

--the points of the last look with a tower of ours on the ground (do not change them), how many, and x, z of the middle
--of the base then (nil without one): for MilitaryTM:Anchors
function StaticTM:Held()
	self.ai.tactictm:Input(NEED_INPUT)
	for n = 1, self.heldCount do --the threat of now: the look may be old
		local HELD = self.HELD[n] --[[@as table]]
		HELD.threat = HELD.POINT and HELD.POINT.threat or self.ai.threatam:ThreatFor(self.BUILDER, HELD.i)
	end
	return self.HELD, self.heldCount, self.baseX, self.baseZ
end

--"[SGO defence] team=1 frame=9000 point=choke:1500,2300 layer=G spots=1 seen=0 least=G:43,A:0 score=0.40 why=threat:...
--tower=armllt score=0.76 builder=12:armck distance=800 share=0.05/0.20 air=off advantage=0.80"
function StaticTM:Line(builder, defId, TOWER_RECORD, TARGET, distance)
	if DebugGM.LINES.defenceStats then
		Spring.Echo(self:DefenceText(builder, defId, TOWER_RECORD, TARGET, distance))
	end
end

function StaticTM:DefenceText(builder, defId, TOWER_RECORD, TARGET, distance) --the line of Line
	local WHY = {}
	local tactictm = self.ai.tactictm ---@type table
	for n, C in ipairs(POINT_CONSIDERATIONS) do
		WHY[n] = string.format("%s:%.2f>%.2f", C.input, TARGET.VALUES[n], TARGET.RESULTS[n])
	end
	return string.format(
		"[SGO defence] team=%d frame=%d point=%s:%d,%d layer=%s spots=%d seen=%d least=G:%d,A:%d raider=%s score=%.2f"
			.. " why=%s tower=%s score=%.2f builder=%d:%s distance=%d share=%.2f/%.2f air=%s advantage=%.2f",
		self.teamId,
		spGetGameFrame(),
		TARGET.kind,
		TARGET.x,
		TARGET.z,
		TARGET.layer,
		TARGET.spots or 0,
		TARGET.seen,
		self.LEAST.G,
		self.LEAST.A,
		self.raiderName,
		TARGET.score,
		table.concat(WHY, ","),
		self.ai.armygm.DEFS[defId].name,
		TOWER_RECORD and TOWER_RECORD.score or 0,
		builder.id,
		builder.UNIT.name,
		distance,
		tactictm.VALUES.defenceShare,
		tactictm:Shares().defence,
		self.air or "off",
		tactictm.VALUES.advantage or 0
	)
end

-- the towers and the buildings of ours: their cards in the register of AlliesAM. A tower that comes changes their count
-- (changed); a building that dies is heard

--the towers of ours, built or under way: the cards of AlliesAM (UNIT, x, z). CAUTION: its list, read only, not kept
function StaticTM:Towers()
	return self.ai.alliesam:List(self.teamId, TOWER_KEY)
end

--a building of ours: room, maybe, for a tower that had none; its card is read until the next turn of AlliesAM
function StaticTM:UnitDead(unit)
	local CARD = self.ai.alliesam:Unit(unit:ID()) ---@type table?
	if not CARD or CARD.team ~= self.teamId or not CARD.UNIT.isImmobile then
		return
	end
	if StaticTM.IsTower(CARD.UNIT) then
		self.dirty = true
	end
	self:retry()
end

function StaticTM:towerCount() --the towers of ours, built or under way
	return #self:Towers()
end

-- debug drawing: the points of the defence

local COLOURS = Toolbox.COLOURS
local CHANNEL = DebugGM.CHANNELS.statictm ---@type integer of the drawings

function StaticTM:drawn(kind, x, z, layer, score, spots) --a point looked at, for the drawings
	local n = self.drawnCount + 1
	local DRAWN = self.DRAWN[n] or {}
	self.DRAWN[n], self.drawnCount = DRAWN, n
	DRAWN.kind, DRAWN.x, DRAWN.z, DRAWN.layer, DRAWN.score, DRAWN.spots = kind, x, z, layer, score, spots
end

--at every look at the points: the points scored for a tower and the one chosen, and the front
function StaticTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local POS = self.DRAW_POS
	for n = 1, self.drawnCount do
		local DRAWN = self.DRAWN[n] --[[@as table]]
		POS.x, POS.z = DRAWN.x, DRAWN.z
		local label = string.format("%s %s %.2f spots %d", DRAWN.kind, DRAWN.layer, DRAWN.score, DRAWN.spots)
		self.map:DrawPoint(POS, DRAWN.layer == "A" and COLOURS.aqua or COLOURS.yellow, label, CHANNEL)
	end
	local TARGET = self.TARGET
	if self.hasTarget then
		POS.x, POS.z = TARGET.x, TARGET.z
		local label = string.format("defend %s %s %.2f", TARGET.kind, TARGET.layer, TARGET.score)
		self.map:DrawCircle(POS, 200, COLOURS.red, label, false, CHANNEL)
	end
	if self.frontX then
		POS.x, POS.z = self.frontX, self.frontZ
		self.map:DrawCircle(POS, 260, COLOURS.purple, "front", false, CHANNEL)
	end
end
