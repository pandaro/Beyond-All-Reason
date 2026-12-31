---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- Runs ArmyGM on invented UnitDefs, WeaponDefs and FeatureDefs, in an environment of its own: no global of the suite
-- changes. The start of SGO with ArmyGM in it is in map_gm_spec.lua.
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"
local DEFAULT, VTOL, SUBS = 0, 7, 11

local function merged(base, changes)
	local result = {}
	for key, value in pairs(base) do
		result[key] = value
	end
	for key, value in pairs(changes or {}) do
		result[key] = value
	end
	return result
end

-- what the engine gives for a unit that its file says nothing of
local PLAIN_UNIT = {
	metalCost = 100,
	energyCost = 1000,
	health = 500,
	xsize = 4,
	zsize = 6,
	isImmobile = false,
	canCloak = false,
	stealth = false,
	isTransport = false,
	speed = 60,
	minWaterDepth = -10000000,
	canFly = false,
	isBuilder = false,
	isFactory = false,
	buildSpeed = 0,
	canAssist = false,
	canResurrect = false,
	extractsMetal = 0,
	needGeo = false,
	energyMake = 0,
	energyUpkeep = 0,
	windGenerator = 0,
	tidalGenerator = 0,
	energyStorage = 0,
	metalStorage = 0,
	sightDistance = 400,
	radarDistance = 0,
	sonarDistance = 0,
	radarDistanceJam = 0,
	seismicDistance = 0,
	targfac = false,
	isBomberAirUnit = false,
	isFighterAirUnit = false,
	canKamikaze = false,
}

local PLAIN_WEAPON = {
	type = "Cannon",
	range = 300,
	reload = 2,
	salvoSize = 1,
	salvoDelay = 0,
	projectiles = 1,
	beamtime = 0,
	beamburst = false,
	minIntensity = 0,
	shieldRadius = 0,
	interceptor = 0,
	targetable = 0,
	manualFire = false,
	damageAreaOfEffect = 8,
	energyCost = 0,
	waterWeapon = false,
	paralyzer = false,
	trajectoryHeight = 0,
	impactOnly = false,
}

local function weapon(targets, changes)
	local def = merged(PLAIN_WEAPON, changes)
	def.customParams = def.customParams or {}
	def.damages = def.damages or { [DEFAULT] = 50, [VTOL] = 5, [SUBS] = 10 }
	local onlyTargets = {}
	for target in string.gmatch(targets, "%S+") do
		onlyTargets[target] = true
	end
	return { def = def, onlyTargets = onlyTargets }
end

local function gun(changes)
	return weapon("notsub", changes)
end

local function flak(changes)
	return weapon("vtol", merged({ damages = { [DEFAULT] = 1, [VTOL] = 80, [SUBS] = 1 } }, changes))
end

local function torpedo(changes)
	return weapon("nothover", merged({ type = "TorpedoLauncher", waterWeapon = true }, changes))
end

local function torpedoFor(targets, range)
	return weapon(targets, { type = "TorpedoLauncher", waterWeapon = true, range = range })
end

-- a unit: its name, PLAIN_UNIT with the changes; params = customParams, categories = modCategories in a string,
-- class = movement class, weapons, builds = names
local function unit(name, changes)
	local def = merged(PLAIN_UNIT, changes)
	def.name = name
	def.customParams = def.params or {}
	def.moveDef = { name = def.class }
	def.modCategories = {}
	for category in string.gmatch(def.categories or "", "%S+") do
		def.modCategories[category] = true
	end
	return def
end

local function building(name, changes)
	return unit(name, merged({ isImmobile = true, speed = 0 }, changes))
end

local function engineDefs(units)
	local UnitDefs, WeaponDefs, ids = {}, {}, {}
	for id, def in ipairs(units) do
		UnitDefs[id], ids[def.name] = def, id
	end
	for _, def in ipairs(units) do
		local mounted, buildOptions = {}, {}
		for n, spec in ipairs(def.weapons or {}) do
			WeaponDefs[#WeaponDefs + 1] = spec.def
			mounted[n] = { weaponDef = #WeaponDefs, onlyTargets = spec.onlyTargets }
		end
		for n, name in ipairs(def.builds or {}) do
			buildOptions[n] = ids[name]
		end
		def.weapons, def.buildOptions = mounted, buildOptions
	end
	return UnitDefs, WeaponDefs
end

-- an ArmyGM after its Init on these units, and its environment; changes: features, exceptions (instead of ArmyExceptions)
local function newArmy(units, changes)
	changes = changes or {}
	local UnitDefs, WeaponDefs = engineDefs(units)
	local env = SpecEnv.new({
		UnitDefs = UnitDefs,
		WeaponDefs = WeaponDefs,
		FeatureDefs = changes.features or {},
		Game = { armorTypes = { default = DEFAULT, vtol = VTOL, subs = SUBS } },
	})
	env.shard_include = function(file)
		env.VFS.Include(ROOT .. "SGO/" .. file .. ".lua")
		if file == "army_exceptions" then
			env.ArmyExceptions = changes.exceptions or env.ArmyExceptions
		end
	end
	for _, file in ipairs({ "class", "aibase", "module" }) do
		env.VFS.Include(ROOT .. "shard_runtime/" .. file .. ".lua")
	end
	env.VFS.Include(ROOT .. "SGO/army_gm.lua")
	local army = env.ArmyGM()
	army.ai = {
		Name = function()
			return "ShardGlobal"
		end,
		Scope = function()
			return "global"
		end,
	}
	army:Init()
	return army, env
end

local function known(def) --the UNIT of one unit alone
	return newArmy({ def }).UNITS[def.name]
end

describe("SGO ArmyGM", function()
	it("is a global module", function()
		local army = newArmy({})

		assert.same({ "ArmyGM", "armygm", "global" }, { army:Name(), army:internalName(), army:Scope() })
	end)

	it("keeps every unit by name and by unit def ID", function()
		local army = newArmy({ unit("armpw"), unit("corak") })

		assert.equal(army.UNITS.corak, army.DEFS[2])
		assert.equal(2, army.UNITS.corak.defId)
		assert.equal("armpw", army.DEFS[1].name)
	end)

	it("tells the side from the start of the name, and a scavenger copy from its end", function()
		local names = {
			armpw = "arm",
			corak = "cor",
			leggob = "leg",
			leganavyantiswarm = "leg",
			babyleggob = "leg",
			raptor_hive = "raptor",
			scavengerbossv4_easy = "scav",
			armscavengerbossv2_easy = "scav",
			armpw_scav = "scav",
			nuketestcor = "unknown",
			critter_crab = "unknown",
		}
		for name, side in pairs(names) do
			assert.equal(side, known(unit(name)).side, name)
		end
	end)

	it("takes for official only arm, cor and leg, and their scavenger copies", function()
		local official = { "armpw", "corak", "leggob", "babyleggob", "armpw_scav", "legcom_scav" }
		local others = { "raptor_hive", "meteor", "nuketestcor", "volcano_projectile_unit", "meteor_scav", "critter_x" }
		for _, name in ipairs(official) do
			assert.is_true(known(unit(name)).official, name)
		end
		for _, name in ipairs(others) do
			assert.is_false(known(unit(name)).official, name)
		end
		for _, name in ipairs({ "scavengerbossv4_easy", "armscavengerbossv2_easy", "armscavengerbossv2_easy_scav" }) do
			assert.is_false(known(unit(name)).official, name)
		end
	end)

	it("reads cost, footprint, tech level and group", function()
		local UNIT = known(unit("armch", { params = { techlevel = "1.5", unitgroup = "builder" } }))

		assert.same({ 100, 1000, 500 }, { UNIT.metalCost, UNIT.energyCost, UNIT.hp })
		assert.same({ 4, 6 }, { UNIT.xsize, UNIT.zsize })
		assert.same({ 1.5, "builder" }, { UNIT.techLevel, UNIT.unitGroup })
		assert.equal(1, known(unit("armpw")).techLevel)
		assert.is_nil(known(unit("armpw")).unitGroup)
	end)

	describe("movement", function()
		it("takes the mtype of a mobile unit from its movement class", function()
			local classes = {
				bot2 = "bot",
				tbot3 = "spider",
				htbot6 = "spider",
				sbot2 = "bot",
				habot5 = "amp",
				abotbomb2 = "amp",
				commanderbot = "amp",
				vbot6 = "amp",
				tank3 = "veh",
				mtank3 = "veh",
				htank7 = "veh",
				atank3 = "amp",
				boat4 = "shp",
				uboat4 = "sub",
				hover3 = "hov",
				ahover2 = "hov",
				hover7 = "hov",
				raptorsmallhover = "hov",
				epicbot = "amp",
				epicveh = "amp",
				epicallterrain = "amp",
				epicship = "shp",
				epicsubmarine = "sub",
				scavmist = "veh",
			}
			for class, mtype in pairs(classes) do
				local UNIT = known(unit("armx", { class = class }))
				assert.same({ mtype, class }, { UNIT.mtype, UNIT.mclass }, class)
			end
			assert.equal("air", known(unit("armfig", { canFly = true })).mtype)
		end)

		it("takes the mtype of a building from the water it needs", function()
			local land, water = known(building("armllt")), known(building("armtl", { minWaterDepth = 12 }))
			local shore = known(building("armfmine3", { minWaterDepth = 0 }))

			assert.same({ "veh", false }, { land.mtype, land.needsWater })
			assert.same({ "sub", true }, { water.mtype, water.needsWater })
			assert.same({ "sub", true }, { shore.mtype, shore.needsWater })
		end)

		it("takes the layer from what the weapons can aim at", function()
			assert.equal("G", known(unit("armpw", { categories = "surface notsub" })).LAYER)
			assert.equal("G", known(building("armtl", { minWaterDepth = 12, categories = "surface" })).LAYER)
			assert.equal("S", known(unit("armsub", { class = "uboat4", categories = "underwater" })).LAYER)
			assert.equal("S", known(building("armuwfus", { minWaterDepth = 25, categories = "underwater" })).LAYER)
			assert.equal("X", known(unit("armamph", { class = "abot3", categories = "canbeuw" })).LAYER)
			assert.equal("A", known(unit("armsfig", { canFly = true, categories = "canbeuw vtol" })).LAYER)
		end)
	end)

	describe("weapons", function()
		it("keeps range and dps of every layer apart", function()
			local UNIT = known(unit("armx", {
				weapons = {
					gun({ range = 300, reload = 2 }),
					gun({ range = 500, reload = 1, salvoSize = 2, projectiles = 3 }),
					flak({ range = 700 }),
					torpedo({ range = 400 }),
				},
			}))

			assert.same({ G = 500, A = 700, S = 400, W = 500 }, UNIT.RANGE)
			assert.same({ G = 25 + 300, A = 40, S = 5, W = 25 + 300 + 25 }, UNIT.DPS)
			assert.equal(700, UNIT.maxRange)
		end)

		-- order 148, 3 and 7 (pandaro)
		it(
			"the harm: the layer of land and water it hurts the most, and the air; of a plane its dps or a pass",
			function()
				local bombs = gun({ type = "AircraftBomb", reload = 7, salvoSize = 5 }) -- 50 each
				local tank = known(unit("armx", { weapons = { bombs, torpedo(), flak() } }))
				assert.same({ tank.DPS.W, tank.DPS.A }, { tank.harm, tank.airHarm }) -- the bombs and the torpedo
				local plane = known(unit("army", { canFly = true, weapons = { bombs } }))
				assert.same({ 250, 0 }, { plane.harm, plane.airHarm })
				assert.near(50 * 5 / 7, plane.DPS.G, 1e-9)
				local fish =
					known(unit("armz", { canFly = true, weapons = { torpedo({ reload = 5, salvoSize = 3 }) } }))
				assert.equal(0, fish.DPS.G) -- 50 each
				assert.equal(150, fish.harm)
				local fast = known(unit("armq", { canFly = true, weapons = { gun({ reload = 0.5 }) } }))
				assert.equal(100, fast.harm) -- the dps is the higher
				local emp = known(unit("arme", { canFly = true, weapons = { gun({ paralyzer = true }) } }))
				assert.equal(0, emp.harm)
			end
		)

		it(
			"takes the firing cycle of BAR: a salvo or a beam longer than the reload, the reload in whole frames",
			function()
				local salvo = gun({ reload = 1, salvoSize = 4, salvoDelay = 0.5 }) --4 shots in 2 seconds
				local beam = gun({ type = "BeamLaser", reload = 0.2, beamtime = 0.5 }) --a shot in 0.5 seconds
				local fast = gun({ reload = 0.11 }) --3 frames

				assert.equal(50 * 4 / 2, known(unit("armx", { weapons = { salvo } })).DPS.G)
				assert.equal(50 / 0.5, known(unit("armx", { weapons = { beam } })).DPS.G)
				assert.near(50 / 0.1, known(unit("armx", { weapons = { fast } })).DPS.G, 1e-9)
			end
		)

		it("gives what a metal buys: dps of every layer and hp, none for a unit that costs no metal", function()
			local UNIT = known(unit("armx", { metalCost = 50, health = 600, weapons = { gun(), flak() } }))
			local free = known(unit("armfree", { metalCost = 0, weapons = { gun() } }))

			assert.same({ G = 0.5, A = 0.8, S = 0, W = 0.5 }, UNIT.DPS_METAL)
			assert.equal(12, UNIT.hpMetal)
			assert.same({ 0, 0 }, { free.DPS_METAL.G, free.hpMetal })
		end)

		it("puts a weapon in the layers it is made for", function()
			local cases = { --targets, water weapon, layers
				{ "surface", false, "GW" },
				{ "empable", false, "GW" },
				{ "surface vtol", false, "GW" },
				{ "vtol", false, "A" },
				{ "vtol", true, "A" },
				{ "vtol notsub", false, "A" },
				{ "t4air vtol", false, "A" },
				{ "notair", true, "GSW" },
				{ "notsub", true, "GW" },
				{ "notship", false, "G" },
				{ "nothover", true, "SW" },
				{ "canbeuw underwater", true, "S" },
				{ "all vtol notair surface notsub", true, "GSW" },
				{ "all vtol notair surface notsub", false, "GW" },
				{ "mine", false, "" },
				{ "", true, "" },
			}
			for _, case in ipairs(cases) do
				local damages = { [DEFAULT] = 10, [VTOL] = 10, [SUBS] = 10 }
				local shot = weapon(case[1], { waterWeapon = case[2], damages = damages })
				local RANGE = known(unit("armx", { weapons = { shot } })).RANGE
				local layers = ""
				for _, layer in ipairs({ "G", "A", "S", "W" }) do
					layers = layers .. (RANGE[layer] > 0 and layer or "")
				end
				assert.equal(case[3], layers, case[1])
			end
			assert.same({ G = 0, A = 0, S = 300, W = 300 }, known(unit("armx", { weapons = { torpedo() } })).RANGE)
			local both = weapon("notair", { type = "TorpedoLauncher", waterWeapon = true })
			assert.same({ G = 0, A = 0, S = 300, W = 300 }, known(unit("armx", { weapons = { both } })).RANGE)
		end)

		it("counts the weapons always on and the best of the sets, never the disabled ones", function()
			local function set(group, salvoSize)
				return gun({ reload = 1, salvoSize = salvoSize, customParams = { weapons_group = group } })
			end
			local UNIT = known(unit("armx", {
				weapons = { set("0", 1), set("1", 2), set("1", 1), set("2", 4), set("-1", 9) },
			}))

			assert.equal(50 * (1 + 4), UNIT.DPS.G)
			local disabled = gun({ range = 900, customParams = { weapons_group = "-1" } })
			assert.equal(0, known(unit("armx", { weapons = { disabled } })).maxRange)
		end)

		it("does not count dummies and weapons that do no harm", function()
			local UNIT = known(unit("armx", {
				weapons = {
					gun({ customParams = { bogus = "1" } }),
					gun({ damages = { [DEFAULT] = 1, [VTOL] = 1, [SUBS] = 1 } }),
				},
			}))

			assert.same({ 0, 0, 0 }, { UNIT.maxRange, UNIT.DPS.G, UNIT.threat })
		end)

		it("counts the acid and the fire that a shot leaves", function()
			local none = { [DEFAULT] = 1, [VTOL] = 1, [SUBS] = 1 }
			local acid = gun({ reload = 1, damages = none, customParams = { area_onhit_damage = "39" } })
			local UNIT = known(unit("armx", { weapons = { acid } }))

			assert.same({ 300, 40 }, { UNIT.RANGE.G, UNIT.DPS.G })
		end)

		it("gives a paralyzer range and no dps", function()
			local UNIT = known(unit("armspid", { weapons = { weapon("empable", { paralyzer = true }) } }))

			assert.same({ true, 300, 0, 100 }, { UNIT.paralyzer, UNIT.RANGE.G, UNIT.DPS.G, UNIT.threat })
			assert.is_false(known(unit("armpw", { weapons = { gun() } })).paralyzer)
		end)

		it("keeps the weapons that shoot only by order apart", function()
			local nuke = known(building("armsilo", { weapons = { gun({ range = 72000, targetable = 1 }) } }))
			local com = known(unit("armcom", { weapons = { gun(), gun({ range = 250, manualFire = true }) } }))

			assert.same({ 72000, 0, 0 }, { nuke.strikeRange, nuke.maxRange, nuke.threat })
			assert.same({ 250, 50, 300, 25 }, { com.strikeRange, com.strikeDamage, com.RANGE.G, com.DPS.G })
		end)

		it(
			"reads the dgun from the weapon fired by order: range, half its width and the energy of a shot (order 52)",
			function()
				local dgun = gun({ range = 250, manualFire = true, damageAreaOfEffect = 18, energyCost = 500 })
				local com = known(unit("armcom", { weapons = { gun(), dgun } }))
				local nuke = known(building("armsilo", { weapons = { gun({ range = 72000, targetable = 1 }) } }))

				assert.same({ 250, 18, 500 }, { com.dgunRange, com.dgunHalf, com.dgunCost })
				assert.same({ 0, 0, 0 }, { nuke.dgunRange, nuke.dgunHalf, nuke.dgunCost })
				assert.same({ 2, 0 }, { com.dgunWeapon, nuke.dgunWeapon })
			end
		)

		it("knows shields, antinukes and drones", function()
			local shield = known(building("armgate", { weapons = { gun({ shieldRadius = 550 }) } }))
			local amd = known(building("armamd", { weapons = { gun({ interceptor = 1, range = 72000 }) } }))
			local hive = known(building("leghive", {
				weapons = { gun({ damages = {}, customParams = { carried_unit = "legdrone" } }) },
			}))

			assert.same({ 550, 0, "shield" }, { shield.shieldRadius, shield.maxRange, shield.category })
			assert.same({ true, 0, "antinuke" }, { amd.antiNuke, amd.maxRange, amd.category })
			assert.same({ true, 0, "hive" }, { hive.carries, hive.maxRange, hive.category })
			assert.same({ 0, false, false }, { amd.shieldRadius, shield.antiNuke, amd.carries })
		end)

		it("measures the threat in metal, for the layers a unit shoots at", function()
			local UNIT = known(unit("armx", { metalCost = 230, weapons = { gun(), flak() } }))
			local brtha = known(building("armbrtha", { params = { islrpc = "1" }, weapons = { gun() } }))

			assert.same({ G = 230, A = 230, S = 0, W = 230 }, UNIT.THREAT)
			assert.equal(230, UNIT.threat)
			assert.same({ 0, 0, 300 }, { brtha.threat, brtha.THREAT.G, brtha.RANGE.G })
			assert.equal(0, known(unit("armck")).threat)
			assert.equal(0, known(unit("critter_x", { categories = "object", weapons = { gun() } })).threat)
		end)
	end)

	describe("classes of target", function()
		-- the weapons of the named units of BAR
		local function charges(range)
			return torpedoFor("canbeuw underwater", range)
		end

		it("give a destroyer (armroy) its gun in G and W, and its depth charges only in S", function()
			local plasma = weapon("surface", { range = 700 })
			local UNIT = known(unit("armroy", { class = "boat4", metalCost = 880, weapons = { plasma, charges(400) } }))
			assert.same({ G = 700, A = 0, S = 400, W = 700 }, UNIT.RANGE)
			assert.same({ G = 880, A = 0, S = 880, W = 880 }, UNIT.THREAT)

			local only = known(unit("armroy", { class = "boat4", metalCost = 880, weapons = { charges(400) } }))
			assert.same({ G = 0, A = 0, S = 400, W = 0 }, only.RANGE)
			assert.same({ G = 0, A = 0, S = 880, W = 0 }, only.THREAT)
		end)

		it("give a submarine (armsub) and a torpedo launcher (armtl) S and W", function()
			local sub = { class = "uboat4", categories = "underwater", metalCost = 440 }
			sub.weapons = { torpedoFor("nothover", 500) }
			local armsub = known(unit("armsub", sub))
			local armtl = known(building("armtl", {
				minWaterDepth = 12,
				metalCost = 170,
				weapons = { torpedoFor("nothover", 500) },
			}))

			assert.same({ G = 0, A = 0, S = 500, W = 500 }, armsub.RANGE)
			assert.same({ G = 0, A = 0, S = 440, W = 440 }, armsub.THREAT)
			assert.same({ G = 0, A = 0, S = 170, W = 170 }, armtl.THREAT)
			assert.same({ "sub", "turret" }, { armsub.category, armtl.category })
		end)

		it("give a tower of the surface (armllt) G and W, and an antiair one (armrl) only A", function()
			local armllt =
				known(building("armllt", { metalCost = 85, weapons = { weapon("notsub", { range = 430 }) } }))
			local armrl = known(building("armrl", { metalCost = 80, weapons = { flak({ range = 765 }) } }))

			assert.same({ G = 85, A = 0, S = 0, W = 85 }, armllt.THREAT)
			assert.same({ G = 0, A = 80, S = 0, W = 0 }, armrl.THREAT)
			assert.same({ 430, 765 }, { armllt.RANGE.W, armrl.RANGE.A })
		end)

		it("keep the category of who shoots only torpedoes", function()
			local plane = { canFly = true, isBomberAirUnit = true, weapons = { torpedoFor("nothover", 500) } }

			assert.equal("torpedoer", known(unit("armlance", plane)).category)
		end)

		it("read one layer of threat: A, S, W or G", function()
			local _, env = newArmy({})
			local cases = { -- unit, what it reads on land, in water 20 deep and in deeper water
				{ unit("armfig", { canFly = true }), "AAA" },
				{ unit("armsub", { class = "uboat4", categories = "underwater" }), "SSS" },
				{ building("armuwfus", { minWaterDepth = 25, categories = "underwater" }), "SSS" },
				{ unit("armcom", { class = "commanderbot", categories = "canbeuw" }), "GWS" },
				{ building("armmex", { categories = "canbeuw surface" }), "GWS" },
				{ unit("armroy", { class = "boat4", minWaterDepth = 10, categories = "ship surface" }), "WWW" },
				{ building("armfhlt", { minWaterDepth = 2, categories = "surface" }), "WWW" },
				{ building("armllt", { categories = "surface" }), "GGG" },
				{ unit("armsh", { class = "hover2", categories = "hover surface" }), "GGG" },
				{ unit("armpw", { class = "bot2", categories = "surface" }), "GGG" },
				{ unit("legfloat", { class = "hover2", categories = "hover surface" }), "GWW" },
				{ unit("leganavybattleship", { class = "hover3", categories = "hover surface" }), "WWW" },
			}
			for _, case in ipairs(cases) do
				local UNIT, layers = known(case[1]), ""
				for _, depth in ipairs({ 0, 20, 20.5 }) do
					layers = layers .. env.Toolbox.ThreatLayerAt(UNIT, depth)
				end
				assert.equal(case[2], layers, UNIT.name)
			end
			local armcom = known(unit("armcom", { class = "commanderbot", categories = "canbeuw" }))
			assert.equal("W", env.Toolbox.ThreatLayerAt(armcom, 0.5))
		end)
	end)

	it("takes range and threat from who is not official, in every class, and leaves the category", function()
		local weapons = { gun({ range = 30000 }), flak(), torpedoFor("nothover", 400) }
		for _, name in ipairs({ "raptor_land_swarmer_basic_t2_v1", "meteor", "nuketest_scav", "scavengerbossv4_easy" }) do
			local UNIT = known(unit(name, { weapons = weapons }))
			assert.same({ G = 0, A = 0, S = 0, W = 0 }, UNIT.RANGE, name)
			assert.same({ G = 0, A = 0, S = 0, W = 0 }, UNIT.THREAT, name)
			assert.same({ 0, 0, "attack" }, { UNIT.maxRange, UNIT.threat, UNIT.category }, name)
		end
		local copy = known(unit("armx_scav", { weapons = weapons }))
		assert.same({ G = 100, A = 100, S = 100, W = 100 }, copy.THREAT)
		assert.equal(30000, copy.RANGE.W)
	end)

	it("reads economy and sensors", function()
		local solar = known(building("armsolar", { energyMake = 1, energyUpkeep = -20, energyStorage = 50 }))
		local mex = known(building("armmex", { extractsMetal = 0.001, energyUpkeep = 3, metalStorage = 75 }))
		local wind = known(building("armwin", { windGenerator = 25 }))
		local maker = known(building("armmakr", { params = { energyconv_capacity = "70" } }))
		local radar = known(building("armrad", { radarDistance = 2100, sonarDistance = 5, radarDistanceJam = 7 }))

		assert.same({ 21, 50 }, { solar.energyMake, solar.energyStorage })
		assert.same({ 0.001, 0, 75 }, { mex.extractsMetal, mex.energyMake, mex.metalStorage })
		assert.equal(25, wind.windGenerator)
		assert.same({ 70, 0 }, { maker.energyConv, wind.energyConv })
		assert.same({ 2100, 5, 7 }, { radar.radarDistance, radar.sonarDistance, radar.radarDistanceJam })
		assert.equal(400, radar.sightDistance)
	end)

	describe("builders", function()
		local function builders()
			return newArmy({
				unit("armck", { isBuilder = true, canAssist = true, builds = { "armmex", "armlab" } }),
				unit("armfark", { isBuilder = true, builds = { "armmex" } }),
				unit("armrectr", { isBuilder = true, canResurrect = true }),
				unit("armspy", { isBuilder = true, canCloak = true }),
				building("armnanotc", { isBuilder = true, canAssist = true }),
				building("armlab", { isBuilder = true, isFactory = true, builds = { "armck", "armfark" } }),
				building("armmex", { extractsMetal = 0.001 }),
				building("legmohobp", { isBuilder = true, isFactory = true, extractsMetal = 0.004 }),
			}).UNITS
		end

		it("knows what is built, and which of it are factories", function()
			local UNITS = builders()

			assert.same({ "armmex", "armlab" }, UNITS.armck.BUILDS)
			assert.same({ "armlab" }, UNITS.armck.FACTORIES)
			assert.same({}, UNITS.armfark.FACTORIES)
			assert.same({ "armck", "armfark" }, UNITS.armlab.BUILDS)
			assert.same({}, UNITS.armmex.BUILDS)
		end)

		-- pandaro, 24 December: a team with none of these is dead (Players:lookDead)
		it("lists the types that keep a team alive: mobile units and labs, no other building, no drone", function()
			local army = newArmy({
				unit("armck", { isBuilder = true, canAssist = true, builds = { "armlab" } }),
				building("armnanotc", { isBuilder = true, canAssist = true }),
				building("armlab", { isBuilder = true, isFactory = true, builds = { "armck" } }),
				building("armmex", { extractsMetal = 0.001 }),
				building("armllt", { weapons = { gun() } }),
				building("armdrag", { params = { objectify = "1" } }),
				building("armmine1", { params = { mine = "1" }, weapons = { gun() } }),
				unit("armpw", { weapons = { gun() } }),
				unit("critter_ant", { params = { iscritter = "1" } }),
				unit("legdrone", { canFly = true, params = { drone = "1" }, weapons = { gun() } }),
			})

			assert.same({ 1, 3, 8 }, army.LIVING)
		end)

		it("commanderMetal: of the cheapest commander", function()
			local army = newArmy({
				unit("armcomlvl4", { params = { iscommander = "1" }, metalCost = 4500 }),
				unit("armcom", { params = { iscommander = "1" }, metalCost = 2700 }),
				unit("armpw", { metalCost = 54 }),
			})
			assert.equal(2700, army.commanderMetal)
		end)

		it("has the layers of mines unarmed, so of purpose rez; the armed commando has none", function()
			local NAMES = { "armmlv", "cormlv", "legmlv" }
			local units = {
				building("cormine1", { params = { mine = "1" } }),
				unit("cormando", {
					isBuilder = true,
					params = { techlevel = "2" },
					builds = { "cormine1" },
					weapons = { gun() },
				}),
			}
			for _, name in ipairs(NAMES) do -- their weapon only sweeps mines
				units[#units + 1] =
					unit(name, { isBuilder = true, builds = { "cormine1" }, weapons = { weapon("mine") } })
			end
			local army, env = newArmy(units)
			env.VFS.Include(ROOT .. "SGO/lots_gm.lua")
			local function purpose(name)
				return env.LotsGM.PurposeOfUnit(army.UNITS[name], army.UNITS)
			end
			for _, name in ipairs(NAMES) do
				assert.same(
					{ "engineer", false },
					{ army.UNITS[name].category, env.LotsGM.Armed(army.UNITS[name]) },
					name
				)
				assert.equal("rez", purpose(name), name)
			end
			assert.same({ "engineer", true }, { army.UNITS.cormando.category, env.LotsGM.Armed(army.UNITS.cormando) })
			assert.is_nil(purpose("cormando"))
		end)

		it("tells factories, builders and the others apart", function()
			local UNITS = builders()

			assert.same({ "con", "engineer", "rez", "spy", "nano", "factory", "mex", "mex" }, {
				UNITS.armck.category,
				UNITS.armfark.category,
				UNITS.armrectr.category,
				UNITS.armspy.category,
				UNITS.armnanotc.category,
				UNITS.armlab.category,
				UNITS.armmex.category,
				UNITS.legmohobp.category,
			})
			assert.same({ true, false, false }, {
				UNITS.armlab.isFactory,
				UNITS.armnanotc.isFactory,
				UNITS.legmohobp.isFactory,
			})
			assert.is_true(UNITS.armck.canAssist)
		end)
	end)

	it("takes the category of buildings from the data", function()
		local cases = {
			mine = { params = { mine = "1" }, weapons = { gun() } },
			wall = { params = { objectify = "1" } },
			geo = { needGeo = true, energyMake = 300, params = { unitgroup = "energy" } },
			converter = { params = { energyconv_capacity = "70", unitgroup = "metal" } },
			wind = { windGenerator = 25, params = { unitgroup = "energy" } },
			tidal = { tidalGenerator = 1, params = { unitgroup = "energy" } },
			solar = { params = { solar = "1", unitgroup = "energy" }, energyUpkeep = -20 },
			fusion = { params = { unitgroup = "energy" }, energyMake = 750, energyStorage = 2500 },
			estor = { params = { unitgroup = "energy" }, energyStorage = 6000 },
			mstor = { params = { unitgroup = "metal" }, metalStorage = 3000 },
			nuke = { params = { unitgroup = "nuke" }, weapons = { gun({ targetable = 1 }) } },
			lrpc = { params = { islrpc = "1" }, weapons = { gun() } },
			tactical = { weapons = { gun({ manualFire = true }) } },
			juno = { weapons = { gun({ manualFire = true, damages = {} }) } },
			turret = { weapons = { flak() }, radarDistance = 500 },
			targeting = { targfac = true, radarDistance = 500 },
			intrusion = { seismicDistance = 2000 },
			jammer = { radarDistanceJam = 500, radarDistance = 1 },
			radar = { radarDistance = 2100, sonarDistance = 900 },
			sonar = { sonarDistance = 1200 },
			other = {},
		}
		for category, changes in pairs(cases) do
			assert.equal(category, known(building("armx", changes)).category)
		end
	end)

	it("does not take a building that makes or keeps some energy for a power plant or a storage", function()
		assert.equal("other", known(building("armx", { energyMake = 10 })).category)
		assert.equal("other", known(building("armx", { energyStorage = 500 })).category)
	end)

	it("takes the category of mobile units from the data", function()
		local air = { canFly = true }
		local cases = {
			{ "commander", { params = { iscommander = "1" }, weapons = { gun() } } },
			{ "decoy", { params = { isdecoycommander = "1" }, weapons = { gun() } } },
			{ "drone", merged(air, { params = { drone = "1" }, weapons = { gun() } }) },
			{ "object", { categories = "object" } },
			{ "object", { params = { iscritter = "1" }, weapons = { gun() } } },
			{ "antinuke", { weapons = { gun({ interceptor = 1 }) } } },
			{ "nuke", { params = { unitgroup = "nuke" }, class = "uboat4", weapons = { torpedo() } } },
			{ "transport", merged(air, { isTransport = true, weapons = { gun() } }) },
			{ "crawler", { params = { unitgroup = "explo" } } },
			{ "crawler", { canKamikaze = true, weapons = { gun() } } },
			{ "carrier", { weapons = { flak(), gun({ damages = {}, customParams = { carried_unit = "x" } }) } } },
			{ "attack", { weapons = { gun(), gun({ damages = {}, customParams = { carried_unit = "x" } }) } } },
			{ "fighter", merged(air, { weapons = { flak() }, isFighterAirUnit = true }) },
			{ "torpedoer", merged(air, { weapons = { torpedo() }, isBomberAirUnit = true }) },
			{ "bomber", merged(air, { weapons = { gun() }, isBomberAirUnit = true }) },
			{ "bomber", merged(air, { weapons = { gun() }, isFighterAirUnit = true }) },
			{ "gunship", merged(air, { weapons = { gun() } }) },
			{ "airscout", merged(air, { radarDistance = 1000 }) },
			{ "antiair", { weapons = { flak() }, radarDistance = 1000 } },
			{ "attack", { weapons = { flak(), gun() } } },
			{ "attack", { class = "boat4", weapons = { torpedo() } } },
			{ "sub", { class = "uboat4", weapons = { torpedo() } } },
			{ "jammer", { radarDistanceJam = 500 } },
			{ "radar", { radarDistance = 2000 } },
			{ "attack", { isBuilder = true, weapons = { gun() } } },
			{ "other", { isBuilder = true } },
			{ "other", {} },
		}
		for n, case in ipairs(cases) do
			assert.equal(case[1], known(unit("armx", case[2])).category, n)
		end
	end)

	describe("exceptions", function()
		it("overwrite the fields from the data, before the category, for the scavenger copies too", function()
			local ship = { class = "boat3", weapons = { gun() } }
			local UNITS = newArmy({ unit("armsubx", ship), unit("armsubx_scav", ship), unit("armshipx", ship) }, {
				exceptions = { armsubx = { mtype = "sub" } },
			}).UNITS

			assert.same({ "sub", "sub" }, { UNITS.armsubx.mtype, UNITS.armsubx.category })
			assert.equal("sub", UNITS.armsubx_scav.mtype)
			assert.same({ "shp", "attack" }, { UNITS.armshipx.mtype, UNITS.armshipx.category })
		end)

		-- D95-35: the drones of the commander have no parameter drone; as planes that build they called for antiair
		it("make the assist drones of the commander drones, their scavenger copies too", function()
			local plane = { canFly = true, isBuilder = true, canAssist = true, builds = { "armmex", "armap" } }
			local UNITS = newArmy({
				unit("armassistdrone", plane),
				unit("corassistdrone_scav", plane),
				unit("legassistdrone", plane),
				unit("armca", plane),
				building("armmex", { extractsMetal = 0.001 }),
				building("armap", { isBuilder = true, isFactory = true, builds = { "armca" } }),
				unit("armdrone", { canFly = true, params = { drone = "1" }, weapons = { gun() } }),
			}).UNITS

			assert.same({ "drone", "drone", "drone", "con", "drone" }, {
				UNITS.armassistdrone.category,
				UNITS.corassistdrone_scav.category,
				UNITS.legassistdrone.category,
				UNITS.armca.category,
				UNITS.armdrone.category,
			})
		end)

		it("name units of the game and fields of UNIT", function()
			local army, env = newArmy({ unit("armx") })
			local files = {}
			---@diagnostic disable-next-line: redundant-parameter
			for _, path in ipairs(VFS.DirList("units/", "*.lua", nil, true)) do
				files[string.match(path, "([^/\\]+)%.lua$")] = true
			end

			assert.is_not_nil(next(env.ArmyExceptions))
			for name, FIELDS in pairs(env.ArmyExceptions) do
				assert.is_true(files[name], name)
				for field in pairs(FIELDS) do
					assert.is_not_nil(army.UNITS.armx[field], name .. " " .. field)
				end
			end
		end)

		it("give the three underwater geothermals the same movement", function()
			local twins = { "armuwgeo", "coruwgeo", "leguwgeo" }
			local files, defs = {}, {}
			---@diagnostic disable-next-line: redundant-parameter
			for _, path in ipairs(VFS.DirList("units/", "*uwgeo.lua", nil, true)) do
				files[string.match(path, "([^/\\]+)%.lua$")] = path
			end
			for n, name in ipairs(twins) do
				local data = VFS.Include(files[name])[name]
				defs[n] = building(name, {
					minWaterDepth = data.minwaterdepth, --nil leaves the value of the engine for a file without it
					class = data.movementclass,
					categories = name ~= "armuwgeo" and "underwater" or nil,
				})
			end
			local UNITS = newArmy(defs).UNITS
			local function movement(name)
				local UNIT = UNITS[name]
				return { UNIT.mtype, UNIT.LAYER, UNIT.minWaterDepth, UNIT.needsWater }
			end

			assert.same({ "sub", "S", 6, true }, movement("armuwgeo"))
			assert.same(movement("armuwgeo"), movement("coruwgeo"))
			assert.same(movement("armuwgeo"), movement("leguwgeo"))
		end)
	end)

	it("keeps the metal and the energy of every feature", function()
		local FEATURES = newArmy({}, {
			features = {
				{
					name = "armpw_dead",
					metal = 30,
					energy = 0,
					blocking = true,
				},
				{ name = "rock", metal = 5, energy = 1, blocking = false },
			},
		}).FEATURES

		assert.same({
			name = "armpw_dead",
			metal = 30,
			energy = 0,
			blocking = true,
		}, FEATURES.armpw_dead)
		assert.same({ 5, 1, false }, { FEATURES.rock.metal, FEATURES.rock.energy, FEATURES.rock.blocking })
	end)

	it("marks as artillery the army of the ground over 750 elmos of range, no ship, none of level 3", function()
		local function shooter(name, range, changes)
			return unit(name, merged({ class = "bot2", weapons = { gun({ range = range }) } }, changes))
		end
		local UNITS = newArmy({
			shooter("armfar", 751),
			shooter("armnear", 750),
			shooter("armship", 1500, { class = "boat5" }),
			shooter("armgiant", 1400, { params = { techlevel = "3" } }),
			unit("armflak", { class = "bot2", weapons = { flak({ range = 1200 }) } }),
			shooter("raptorfar", 1500),
			building("armtower", { weapons = { gun({ range = 1300 }) } }),
		}).UNITS
		local FOUND = {}
		for name, UNIT in pairs(UNITS) do
			FOUND[#FOUND + 1] = UNIT.artillery and name or nil
		end
		assert.same({ "armfar" }, FOUND)
		--where it fights: of an artillery its sight, of the others the range too
		assert.same({ UNITS.armfar.sightDistance, 750 }, { UNITS.armfar.engage, UNITS.armnear.engage })
	end)

	-- order 110 (pandaro): from the files of the units, who shoots over 750 and not straight
	it(
		"the artillery of the game: its rockets, missiles on an arc and shells; not a straight shot, nor a short one",
		function()
			local ARTILLERY = {
				"units/CorVehicles/T2/cortrem.lua",
				"units/CorVehicles/T2/corvroc.lua",
				"units/ArmVehicles/T2/armmerl.lua",
				"units/Legion/Vehicles/T2 Vehicles/legavroc.lua",
				"units/CorBots/T2/corhrk.lua",
				"units/Legion/Bots/T2 Bots/leghrk.lua",
				"units/Legion/Vehicles/T2 Vehicles/leginf.lua",
				"units/Legion/Vehicles/T2 Vehicles/legmed.lua",
				"units/Legion/Vehicles/T2 Vehicles/legamcluster.lua",
				"units/CorBots/T2/cormort.lua",
				"units/ArmVehicles/T2/armmart.lua",
				"units/CorVehicles/T2/corban.lua",
				"units/CorVehicles/T2/cormart.lua",
			}
			local OTHERS = { -- straight: the first four; short; the hovercraft; the carrier, that only aims
				"units/ArmVehicles/T2/armmanni.lua",
				"units/CorVehicles/T2/corsiegebreaker.lua",
				"units/ArmBots/T2/armsnipe.lua",
				"units/Legion/Bots/T2 Bots/legsrail.lua",
				"units/CorVehicles/corwolv.lua",
				"units/ArmVehicles/armart.lua",
				"units/Legion/Bots/T2 Bots/legbart.lua",
				"units/ArmHovercraft/armmh.lua",
				"units/CorHovercraft/cormh.lua",
				"units/Legion/Hovercraft/legmh.lua",
				"units/Legion/Vehicles/T2 Vehicles/legvcarry.lua",
			}
			local units, NAMES = {}, {}
			local function read(file)
				for name, FILE in pairs(VFS.Include(file)) do
					local mounted = {}
					for _, mount in ipairs(FILE.weapons) do
						local def
						for key, weaponFile in pairs(FILE.weapondefs) do
							def = key:lower() == mount.def:lower() and weaponFile or def
						end
						mounted[#mounted + 1] = weapon((mount.onlytargetcategory or ""):lower(), {
							type = def.weapontype,
							range = def.range,
							trajectoryHeight = def.trajectoryheight or 0,
							impactOnly = def.impactonly == true or def.impactonly == 1,
							damages = { [DEFAULT] = def.damage.default or 0, [VTOL] = 0, [SUBS] = 0 },
							customParams = def.customparams,
						})
					end
					local class = FILE.movementclass:lower()
					units[#units + 1] = unit(name, { class = class, weapons = mounted, params = FILE.customparams })
					NAMES[#NAMES + 1] = name
				end
			end
			for _, file in ipairs(ARTILLERY) do
				read(file)
			end
			for _, file in ipairs(OTHERS) do
				read(file)
			end
			local UNITS = newArmy(units).UNITS
			for n, name in ipairs(NAMES) do
				assert.same({ name, n <= #ARTILLERY }, { name, UNITS[name].artillery })
			end
		end
	)

	it("marks as raider the army of the ground fast and cheap for its level and mtype, that hits the ground", function()
		local function bot(name, speed, metal, changes)
			return unit(
				name,
				merged({ class = "bot2", speed = speed, metalCost = metal, weapons = { gun() } }, changes)
			)
		end
		local UNITS = newArmy({
			bot("armslow", 40, 100),
			bot("armmid", 60, 100), -- the medians of the bots of level 1: speed 70, metal 100
			bot("armquick", 84, 100), -- 1.2 × 70, 100: a raider
			bot("armdear", 80, 150),
			bot("armflak", 90, 50, { weapons = { flak(), flak({ damages = { [DEFAULT] = 0, [VTOL] = 80 } }) } }),
			bot("armbig", 90, 50, { params = { techlevel = "2" } }), -- alone at level 2: its own median
			unit("armtank", { class = "tank3", speed = 90, metalCost = 50, weapons = { gun() } }), -- alone as veh
			bot("armquick_scav", 84, 100),
		}).UNITS
		local raiders = {}
		for _, name in ipairs({ "armslow", "armmid", "armquick", "armdear", "armflak", "armbig", "armtank" }) do
			raiders[#raiders + 1] = UNITS[name].raider
		end
		assert.same({ false, false, true, false, false, false, false }, raiders)
		assert.is_true(UNITS.armquick_scav.raider)
	end)

	it("keeps the longest range of the raiders of level 1 that come by land", function()
		local function shooter(name, speed, range, changes)
			local base = { class = "bot2", speed = speed, weapons = { gun({ range = range }) } }
			return unit(name, merged(base, changes))
		end
		local units = {
			shooter("armslow", 40, 400),
			shooter("armmid", 60, 400),
			shooter("armquick", 90, 180),
			shooter("legquick", 90, 260), -- of any side
			shooter("armship", 60, 500, { class = "boat5" }),
			shooter("armboat", 60, 500, { class = "boat5" }),
			shooter("armfastboat", 90, 300, { class = "boat5" }), -- a raider, of the water
		}
		for _, ROW in ipairs({ { "armslow2", 40 }, { "armmid2", 60 }, { "armquick2", 90 } }) do
			units[#units + 1] = shooter(ROW[1], ROW[2], 350, { params = { techlevel = "2" } })
		end
		local army = newArmy(units)
		assert.is_true(army.UNITS.armfastboat.raider and army.UNITS.armquick2.raider)
	end)

	it("takes the raiders from the roles, whatever their data, for a scavenger copy too", function()
		local function bot(name, speed)
			return unit(name, { class = "bot2", speed = speed, metalCost = 100, weapons = { gun() } })
		end
		local UNITS = newArmy({ bot("armpw", 40), bot("armpw_scav", 40), bot("armham", 90), bot("armrock", 40) }).UNITS
		assert.is_true(UNITS.armpw.raider and UNITS.armpw_scav.raider)
		assert.is_false(UNITS.armham.raider or UNITS.armrock.raider)
	end)
end)
