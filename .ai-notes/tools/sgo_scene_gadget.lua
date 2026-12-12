-- The test bench of SGO: a fixed scene in a short game, for a change of the play of SGO that a whole game does not show
-- (the noise between two games covers it). Team 0 is SGO, team 1 an enemy without AI (NullAI) that this gadget moves.
-- At SETUP_FRAME the commanders go, then the units of the scene come at their frames: our turrets and units (the ones
-- "out of the lab" one at a time, at the door), the enemy and what it does (one thing). Every SAMPLE_FRAMES the fight
-- is measured; at the end of the scene one line "[SGO scene] result ..." gives the numbers, read by sgo_scene.py with
-- the lines of the black box of SGO. The scene is the mod option sgo_scene (muro, caccia, bombe, attacco, gittata,
-- gittata2, costruzione, metallo); with no such option this gadget does nothing. Copied to luarules/gadgets/ by
-- run_sgo_scene.sh, never committed there. The scene costruzione keeps our commander and has no enemy: SGO builds alone,
-- and the gadget writes its build ladder as engine_game_gadget.lua does (lines [SHARD-GAME] built and buildings, read
-- by scaletta.py). The scene metallo is costruzione on a metal map (run_sgo_scene.sh) for five minutes, with a line
-- "[SGO scene] economy" every minute: our extractors finished and the metal income.

local gadget = gadget ---@type Gadget

local SCENE = (Spring.GetModOptions() or {}).sgo_scene
local MINUTE = 1800
-- the minutes of every scene: its numbers are taken then, and the game quits a second later
local MINUTES = { muro = 4, caccia = 6, bombe = 6, attacco = 5, gittata = 4, gittata2 = 4, costruzione = 10, metallo = 5 }

function gadget:GetInfo()
	return {
		name = "SGO scene",
		desc = "A fixed scene for a test of SGO (mod option sgo_scene)",
		author = "SGO",
		date = "December 2026",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = SCENE ~= nil and SCENE ~= "",
	}
end

if not gadgetHandler:IsSyncedCode() then
	-- nobody presses "ready" in a headless game: ask the test environment helper, every two seconds until it starts;
	-- quit a second after the end of the scene
	local lastAsked = nil
	local quitFrame = (MINUTES[SCENE] or 0) * MINUTE + 30
	function gadget:Update()
		local frame = Spring.GetGameFrame()
		if frame >= quitFrame then
			Spring.SendCommands("quitforce")
			gadgetHandler:RemoveCallIn("Update")
			return
		elseif frame > 0 then
			return
		end
		local now = os.clock()
		if lastAsked == nil or now - lastAsked > 2 then
			lastAsked = now
			Spring.SendCommands("luarules setTestReadyPlayers")
		end
	end
	return
end

local TAG = "[SGO scene]"
local US, ENEMY = 0, 1
local SETUP_FRAME = 30
local SAMPLE_FRAMES = 15
local FIGHT_NEAR = 600 -- elmos from an enemy within which a unit of ours is in the fight
local KEEP_NEAR = 1200 -- elmos: the distance to the closest enemy is measured while it is under this
local PREY_HEALTH = 30 -- times its health: the prey is not caught (killed) in the short time of a hunt

-- along: elmos from our start toward the enemy start; side: elmos to the side. every: frames between two (a unit at a
-- time); count at once otherwise, spread apart. order of the enemy: fight (FIGHT to our start), hold (stays), prey
-- (back and forth between along and preyTo, through our base zone)
local function wave(frame, team, name, count, along, side, extra)
	local W = { frame = frame, team = team, name = name, count = count, along = along, side = side }
	for key, value in pairs(extra or {}) do
		W[key] = value
	end
	return W
end

local function oneByOne(first, every, count, team, name, along, side)
	local list = {}
	for n = 0, count - 1 do
		list[#list + 1] = wave(first + n * every, team, name, 1, along, side)
	end
	return list
end

local function join(...)
	local all = {}
	for _, list in ipairs({ ... }) do
		for _, W in ipairs(list) do
			all[#all + 1] = W
		end
	end
	return all
end

local SCENES = {
	-- the wall: two turrets behind the base centre, six units out of the lab one at a time in front of it, then an
	-- enemy group stronger than any squad alone and weaker than all of them together that comes to the base
	muro = {
		frames = MINUTES.muro * MINUTE,
		WAVES = join(
			{
				wave(SETUP_FRAME, US, "armllt", 1, -200, -150),
				wave(SETUP_FRAME, US, "armllt", 1, -200, 150),
			},
			oneByOne(300, 300, 6, US, "armpw", 300, 0),
			{
				wave(2250, ENEMY, "corak", 7, 2600, 0, { spread = 60, order = "fight" }),
			}
		),
	},
	-- the hunt: a garrison, and a fast enemy that does not shoot, comes into our base zone and runs away, again and
	-- again; it has PREY_HEALTH times its health
	caccia = {
		frames = MINUTES.caccia * MINUTE,
		WAVES = join(
			{
				wave(SETUP_FRAME, US, "armllt", 1, -200, 0),
			},
			oneByOne(300, 150, 4, US, "armpw", 300, 0),
			{
				wave(1800, ENEMY, "corfav", 1, 2600, 400, { order = "prey", preyTo = 700 }),
			}
		),
	},
	-- the bombs: a building of the enemy seen (a camera of ours near it), defended by antiair; two bombers of ours
	-- every minute
	bombe = {
		frames = MINUTES.bombe * MINUTE,
		WAVES = join({
			wave(SETUP_FRAME, ENEMY, "cormstor", 1, 2600, 0, { order = "hold" }),
			wave(SETUP_FRAME, ENEMY, "corrl", 1, 2500, -150, { order = "hold" }),
			wave(SETUP_FRAME, ENEMY, "corrl", 1, 2500, 150, { order = "hold" }),
			wave(SETUP_FRAME, ENEMY, "corrl", 1, 2750, -150, { order = "hold" }),
			wave(SETUP_FRAME, ENEMY, "corrl", 1, 2750, 150, { order = "hold" }),
			wave(SETUP_FRAME, US, "armeyes", 1, 2300, 0),
		}, oneByOne(300, MINUTE, 5, US, "armthund", -300, 0), oneByOne(330, MINUTE, 5, US, "armthund", -300, 80)),
	},
	-- the attack: twelve units of ours ready at once, and a target of the enemy with a known defense (a camera of ours
	-- near it)
	attacco = {
		frames = MINUTES.attacco * MINUTE,
		WAVES = {
			wave(SETUP_FRAME, ENEMY, "corak", 4, 2600, 0, { spread = 80, order = "hold" }),
			wave(SETUP_FRAME, ENEMY, "corllt", 1, 2750, 0, { order = "hold" }),
			wave(SETUP_FRAME, US, "armeyes", 1, 2250, 200),
			wave(300, US, "armpw", 12, 300, 0, { spread = 50 }),
		},
	},
	-- the range: six units of long range (and as fast) against a group of short range that comes
	gittata = {
		frames = MINUTES.gittata * MINUTE,
		WAVES = {
			wave(300, US, "armrock", 6, 300, 0, { spread = 50 }),
			wave(1200, ENEMY, "corthud", 5, 2600, 0, { spread = 60, order = "fight" }),
		},
	},
	-- the range far from the base: six units of long range (and as fast) out in the field, fifty seconds before a
	-- stronger group of short range that comes toward them (SGO makes its squads of them: it may not keep all six in one)
	gittata2 = {
		frames = MINUTES.gittata2 * MINUTE,
		WAVES = {
			wave(300, US, "armrock", 6, 1500, 0, { spread = 50 }),
			wave(1800, ENEMY, "corthud", 8, 3000, 0, { spread = 60, order = "fight" }),
		},
	},
	-- the build: SGO alone with its commander, no enemy
	costruzione = {
		frames = MINUTES.costruzione * MINUTE,
		keepOurs = true,
		WAVES = {},
	},
	-- the build on a metal map: the same, shorter, with the economy every minute
	metallo = {
		frames = MINUTES.metallo * MINUTE,
		keepOurs = true,
		economy = true,
		WAVES = {},
	},
}

local SPEC = SCENES[SCENE]
local startX, startZ, dirX, dirZ = 0, 0, 0, 1
local LOST = { [US] = 0, [ENEMY] = 0 } -- metal of the units of a team that died after the setup
local DEAD = { [US] = 0, [ENEMY] = 0 }
local PREY = {} -- unit ID -> { from x, z; to x, z; going to "to" }
local fightMost, keepSum, keepCount = 0, 0, 0
local setupDone = false

local function at(along, side)
	local x = startX + dirX * along - dirZ * side
	local z = startZ + dirZ * along + dirX * side
	x = math.max(64, math.min(Game.mapSizeX - 64, x))
	z = math.max(64, math.min(Game.mapSizeZ - 64, z))
	return x, z
end

local function create(name, team, x, z)
	local DEF = UnitDefNames[name]
	if not DEF then
		Spring.Echo(TAG .. " error: no unit " .. name)
		return nil
	end
	local facing = math.abs(dirX) > math.abs(dirZ) and (dirX > 0 and 1 or 3) or (dirZ > 0 and 0 or 2)
	if team == ENEMY then
		facing = (facing + 2) % 4
	end
	return Spring.CreateUnit(DEF.id, x, Spring.GetGroundHeight(x, z), z, facing, team)
end

local function setup()
	local ux, _, uz = Spring.GetTeamStartPosition(US)
	local ex, _, ez = Spring.GetTeamStartPosition(ENEMY)
	startX, startZ = ux, uz
	local dx, dz = ex - ux, ez - uz
	local length = math.sqrt(dx * dx + dz * dz)
	dirX, dirZ = dx / length, dz / length
	for _, team in ipairs({ US, ENEMY }) do
		if team == ENEMY or not SPEC.keepOurs then
			for _, unitID in ipairs(Spring.GetTeamUnits(team) or {}) do
				Spring.DestroyUnit(unitID, false, true)
			end
		end
	end
	setupDone = true
	Spring.Echo(
		string.format(
			"%s setup scene=%s start=%d,%d enemy=%d,%d frames=%d",
			TAG,
			SCENE,
			startX,
			startZ,
			ex,
			ez,
			SPEC.frames
		)
	)
end

local function spawn(W)
	local count, spread = W.count, W.spread or 0
	for n = 1, count do
		local side = W.side + (n - (count + 1) / 2) * spread
		local x, z = at(W.along, side)
		local unitID = create(W.name, W.team, x, z)
		if unitID and W.team == ENEMY then
			if W.order == "fight" then
				Spring.GiveOrderToUnit(unitID, CMD.FIGHT, { startX, Spring.GetGroundHeight(startX, startZ), startZ }, 0)
			elseif W.order == "hold" then
				Spring.GiveOrderToUnit(unitID, CMD.MOVE_STATE, { 0 }, 0)
			elseif W.order == "prey" then
				local toX, toZ = at(W.preyTo, W.side)
				PREY[unitID] = { fromX = x, fromZ = z, toX = toX, toZ = toZ, going = true }
				local health = Spring.GetUnitHealth(unitID) * PREY_HEALTH
				Spring.SetUnitMaxHealth(unitID, health)
				Spring.SetUnitHealth(unitID, health)
				Spring.GiveOrderToUnit(unitID, CMD.FIRE_STATE, { 0 }, 0)
				Spring.GiveOrderToUnit(unitID, CMD.MOVE, { toX, Spring.GetGroundHeight(toX, toZ), toZ }, 0)
				Spring.Echo(string.format("%s prey id=%d", TAG, unitID))
			end
		end
	end
	Spring.Echo(
		string.format("%s wave frame=%d team=%d name=%s count=%d", TAG, Spring.GetGameFrame(), W.team, W.name, count)
	)
end

-- the prey turns at each end of its way
local function turnPrey()
	for unitID, P in pairs(PREY) do
		local x, _, z = Spring.GetUnitPosition(unitID)
		if not x then
			PREY[unitID] = nil
		else
			local goalX, goalZ = P.going and P.toX or P.fromX, P.going and P.toZ or P.fromZ
			local dx, dz = x - goalX, z - goalZ
			if dx * dx + dz * dz < 150 * 150 then
				P.going = not P.going
				goalX, goalZ = P.going and P.toX or P.fromX, P.going and P.toZ or P.fromZ
				Spring.GiveOrderToUnit(unitID, CMD.MOVE, { goalX, Spring.GetGroundHeight(goalX, goalZ), goalZ }, 0)
			end
		end
	end
end

-- how many of our armed units are within FIGHT_NEAR of an enemy (the most of the scene), and the distance from each of
-- ours to its closest enemy while under KEEP_NEAR (its mean)
local function sample()
	local OURS, THEIRS = Spring.GetTeamUnits(US) or {}, Spring.GetTeamUnits(ENEMY) or {}
	local EX, EZ = {}, {}
	for _, unitID in ipairs(THEIRS) do
		local DEF = UnitDefs[Spring.GetUnitDefID(unitID)]
		if DEF and DEF.weapons and #DEF.weapons > 0 then
			local x, _, z = Spring.GetUnitPosition(unitID)
			EX[#EX + 1], EZ[#EZ + 1] = x, z
		end
	end
	if #EX == 0 then
		return
	end
	local fighting = 0
	for _, unitID in ipairs(OURS) do
		local DEF = UnitDefs[Spring.GetUnitDefID(unitID)]
		if DEF and DEF.canMove and DEF.weapons and #DEF.weapons > 0 then
			local x, _, z = Spring.GetUnitPosition(unitID)
			local closest = math.huge
			for k = 1, #EX do
				local dx, dz = x - EX[k], z - EZ[k]
				closest = math.min(closest, dx * dx + dz * dz)
			end
			closest = math.sqrt(closest)
			if closest <= FIGHT_NEAR then
				fighting = fighting + 1
			end
			if closest <= KEEP_NEAR then
				keepSum, keepCount = keepSum + closest, keepCount + 1
			end
		end
	end
	fightMost = math.max(fightMost, fighting)
end

local function alive(team)
	local count = 0
	for _, unitID in ipairs(Spring.GetTeamUnits(team) or {}) do
		local DEF = UnitDefs[Spring.GetUnitDefID(unitID)]
		if DEF and DEF.weapons and #DEF.weapons > 0 then
			count = count + 1
		end
	end
	return count
end

-- the build ladder of the scene costruzione, by the classes of engine_game_gadget.lua: lab (lab2 at tech level 2 or
-- more), mex, nano (an immobile builder), tower (an immobile one with weapons), other
local ladderClass = {}
for unitDefID, unitDef in pairs(UnitDefs) do
	if unitDef.isImmobile then
		local level = tonumber(unitDef.customParams and unitDef.customParams.techlevel) or 1
		if unitDef.isFactory then
			ladderClass[unitDefID] = level >= 2 and "lab2" or "lab"
		elseif (unitDef.extractsMetal or 0) > 0 then
			ladderClass[unitDefID] = "mex"
		elseif unitDef.isBuilder then
			ladderClass[unitDefID] = "nano"
		elseif #(unitDef.weapons or {}) > 0 then
			ladderClass[unitDefID] = "tower"
		else
			ladderClass[unitDefID] = "other"
		end
	end
end

function gadget:UnitFinished(unitID, unitDefID, teamID)
	local class = SPEC and SPEC.keepOurs and teamID == US and ladderClass[unitDefID]
	if class then
		Spring.Echo(
			string.format(
				"[SHARD-GAME] built frame=%d team=%d ai=SGO class=%s def=%s",
				Spring.GetGameFrame(),
				teamID,
				class,
				UnitDefs[unitDefID].name
			)
		)
	end
end

-- the buildings of ours finished now, by name
local function ladderCounts(minute)
	local COUNTS = {}
	for _, unitID in ipairs(Spring.GetTeamUnits(US) or {}) do
		local unitDefID = Spring.GetUnitDefID(unitID)
		if ladderClass[unitDefID] and not Spring.GetUnitIsBeingBuilt(unitID) then
			local name = UnitDefs[unitDefID].name
			COUNTS[name] = (COUNTS[name] or 0) + 1
		end
	end
	local parts = {}
	for name, count in pairs(COUNTS) do
		parts[#parts + 1] = name .. "=" .. count
	end
	table.sort(parts)
	Spring.Echo(
		string.format("[SHARD-GAME] buildings minute=%d team=%d ai=SGO %s", minute, US, table.concat(parts, " "))
	)
end

-- our extractors finished and the metal income now, and the metal spots of the map (api_resource_spot_finder)
local function economy(minute)
	local mex = 0
	for _, unitID in ipairs(Spring.GetTeamUnits(US) or {}) do
		if ladderClass[Spring.GetUnitDefID(unitID)] == "mex" and not Spring.GetUnitIsBeingBuilt(unitID) then
			mex = mex + 1
		end
	end
	local _, _, _, income = Spring.GetTeamResources(US, "metal")
	local spots = Spring.GetGameRulesParam("mex_count") or 0
	Spring.Echo(
		string.format("[SGO scene] economy minute=%d mex=%d income=%.2f spots=%d", minute, mex, income or 0, spots)
	)
end

function gadget:UnitDestroyed(unitID, unitDefID, unitTeam)
	if not setupDone or Spring.GetGameFrame() <= SETUP_FRAME then
		return
	end
	if LOST[unitTeam] then
		LOST[unitTeam] = LOST[unitTeam] + (UnitDefs[unitDefID].metalCost or 0)
		DEAD[unitTeam] = DEAD[unitTeam] + 1
	end
end

function gadget:GameFrame(frame)
	if not SPEC then
		return
	end
	if frame == SETUP_FRAME then
		setup()
	end
	if setupDone then
		for _, W in ipairs(SPEC.WAVES) do
			if W.frame == frame then
				spawn(W)
			end
		end
		if frame % SAMPLE_FRAMES == 0 then
			turnPrey()
			sample()
		end
		if SPEC.keepOurs and frame % (5 * MINUTE) == 0 then
			ladderCounts(frame / MINUTE)
		end
		if SPEC.economy and frame % MINUTE == 0 then
			economy(frame / MINUTE)
		end
	end
	if frame == SPEC.frames then
		Spring.Echo(
			string.format(
				"%s result scene=%s lost=%d killed=%d dead=%d enemy_dead=%d alive=%d enemy_alive=%d fight_most=%d"
					.. " keep=%d",
				TAG,
				SCENE,
				LOST[US],
				LOST[ENEMY],
				DEAD[US],
				DEAD[ENEMY],
				alive(US),
				alive(ENEMY),
				fightMost,
				keepCount > 0 and math.floor(keepSum / keepCount) or -1
			)
		)
	end
end
