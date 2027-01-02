---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"

describe("SGO DebugGM", function()
	local env ---@type table
	local debuggm ---@type table
	local registered ---@type table the chat actions: name -> function
	local echoes ---@type string[]
	local markers ---@type table[] the markers on the map: x, y, z, text, only for this client
	local erased ---@type table[] the calls of EraseAll: module name, channel
	local drawn ---@type string[] the modules that drew
	local M ---@type table<string, table> the fake modules by a short name
	local frame ---@type integer the frame of the game
	-- the teams for the lines team: 0 and 1, and gaia 2; the units of team 1 (ID -> def ID, built), at 0, 0
	local UNITS = { [5] = { 1, true }, [6] = { 1, false }, [7] = { 2, true } }

	-- a module of the container that draws as the modules of SGO do; LAYERS: its layers in order, the first one on
	local function fakeModule(name, container, LAYERS)
		local module = { drawDebug = false, ai = container }
		module.map = {
			EraseAll = function(_, channel)
				erased[#erased + 1] = { name, channel }
			end,
		}
		function module.Name()
			return name
		end
		function module.internalName()
			return string.lower(name)
		end
		function module.DrawDebug(self)
			if env.DebugGM.Clear(self) then
				drawn[#drawn + 1] = name
			end
		end
		if LAYERS then
			module.DRAW_LAYER_ORDER, module.DRAW_LAYERS = LAYERS, {}
			for n, layer in ipairs(LAYERS) do
				module.DRAW_LAYERS[layer] = n == 1
			end
		end
		container.modules[#container.modules + 1] = module
		return module
	end

	-- gadgetHandler: what the AI environment has in the engine, nil under shard_null
	local function load(gadgetHandler)
		registered, echoes, erased, drawn, markers = {}, {}, {}, {}, {}
		env = SpecEnv.new({
			Spring = {
				Echo = function(line)
					echoes[#echoes + 1] = line
				end,
				MarkerAddPoint = function(x, y, z, text, localOnly)
					markers[#markers + 1] = { x, y, z, text, localOnly }
				end,
				GetGameFrame = function()
					return frame
				end,
				GetGaiaTeamID = function()
					return 2
				end,
				GetTeamList = function()
					return { 0, 1, 2 }
				end,
				GetTeamStatsHistory = function(team, from)
					if not from then
						return team == 1 and 2 or 0
					end
					return { { metalProduced = 300.6, metalUsed = 250, unitsKilled = 3, unitsDied = 1 } }
				end,
				GetTeamInfo = function(team)
					return team, 0, team == 0, false, "", team
				end,
				GetTeamLuaAI = function(team)
					return team == 1 and "SGO" or ""
				end,
				GetAIInfo = function(team)
					if team == 0 then
						return 0, "BARb", 0, "BARb"
					end
				end,
				GetTeamUnits = function(team)
					return team == 1 and { 5, 6, 7 } or {}
				end,
				GetUnitDefID = function(unitID)
					return UNITS[unitID][1]
				end,
				GetUnitIsBeingBuilt = function(unitID)
					return not UNITS[unitID][2]
				end,
				GetUnitPosition = function(unitID)
					return unitID * 10, 5, unitID * 20
				end,
			},
			gadgetHandler = gadgetHandler and {
				AddChatAction = function(_, name, func)
					registered[name] = func
				end,
			} or nil,
		})
		for _, name in ipairs({ "class", "aibase", "module" }) do
			env.VFS.Include(ROOT .. "shard_runtime/" .. name .. ".lua")
		end
		env.shard_include = function(name)
			env.VFS.Include(ROOT .. "SGO/" .. name .. ".lua")
		end
		env.shard_include("debug_gm")
		debuggm = env.DebugGM()
		local global, ally = { modules = { debuggm } }, { modules = { { drawDebug = nil } } }
		local teamA = { id = 1, ally = ally, global = global, modules = {} }
		local teamB = { id = 2, ally = ally, global = global, modules = {} }
		global.AIs, ally.AIs = { teamA, teamB }, { teamA, teamB }
		debuggm.ai = global
		M = {
			map = fakeModule("MapGM", global, { "spots", "buildable", "veh" }),
			static = fakeModule("StaticAM", ally),
			damage = fakeModule("DamageAM", ally),
			control = fakeModule("ControlAM", ally),
			zones = fakeModule("ZonesGM", global),
			A = fakeModule("BuildingsTM", teamA),
			B = fakeModule("BuildingsTM", teamB),
		}
		return debuggm
	end

	local function run(...)
		registered.sgodebug("sgodebug", "", { ... }, 0)
	end

	describe("what the lines share", function()
		local DebugGM ---@type table

		before_each(function()
			load(true)
			DebugGM = env.DebugGM
			DebugGM.BLACKBOX = true
		end)

		it("EachMinute: a minute after the last one, at once with none; never with the black box off", function()
			local OWNER = { first = 0 }
			local function at(key, ...)
				local SAID = {}
				for n, now in ipairs({ ... }) do
					SAID[n] = DebugGM.EachMinute(OWNER, key, now)
				end
				return SAID
			end
			assert.same({ false, true, false, true }, at("first", 1799, 1824, 3600, 3624))
			assert.same({ true, false, true }, at("none", 10, 1809, 1810))
			DebugGM.BLACKBOX = false
			assert.same({ false }, at("none", 9000))
			assert.same({ first = 3624, none = 1810 }, OWNER)
		end)

		it("the stopwatch: nil when it is off, and then it reads nothing; the milliseconds in the sums", function()
			local reads = 0
			env.Spring.GetTimerMicros = function()
				reads = reads + 1
				return 10 * reads
			end
			env.Spring.DiffTimers = function(now, start, ms, micros)
				assert.is_true(ms and micros)
				return now - start
			end
			local SUMS = { vote = 5 }
			local start = DebugGM.Clock()
			assert.same({ 10, 20 }, { start, DebugGM.Lap(SUMS, "vote", start) })
			assert.same({ 15, 20, 30 }, { SUMS.vote, DebugGM.Since(start) })
			assert.equal(40, DebugGM.Clock(true))
			assert.is_nil(DebugGM.Clock(false))
			DebugGM.BLACKBOX = false
			assert.is_nil(DebugGM.Clock())
			assert.is_nil(DebugGM.Lap(SUMS, "vote", nil))
			assert.same({ 15, 4 }, { SUMS.vote, reads })
		end)
	end)

	describe("the black box", function()
		before_each(function()
			load(false):Init()
			frame = 0
		end)

		it("sorts a unit in the classes of the lines lost", function()
			local CLASSES = {}
			for _, UNIT in ipairs({
				{ category = "mex", isImmobile = true },
				{ category = "wind", isImmobile = true },
				{ category = "solar", isImmobile = true },
				{ category = "con" },
				{ category = "commander" },
				{ category = "llt", isImmobile = true, maxRange = 400 },
				{ category = "tank" },
				{ category = "lab", isImmobile = true, maxRange = 0 },
			}) do
				CLASSES[#CLASSES + 1] = env.DebugGM.ClassOf(UNIT)
			end
			assert.same({ "mex", "energy", "energy", "builder", "builder", "tower", "army", "other" }, CLASSES)
		end)

		it(
			"finds the AI of a team in the object of its ally team; it holds no rule of the game (WhereFor is ControlAM's)",
			function()
				local AI = { id = 1 }
				assert.equal(AI, env.DebugGM.TeamAI({ AIs = { { id = 0 }, AI } }, 1))
				assert.same({ nil, nil }, { env.DebugGM.WhereFor, env.DebugGM.BB_NEAR })
			end
		)

		it("writes a line team of every team but gaia every minute, only when it is on", function()
			debuggm.ai.armygm = { DEFS = { { metalCost = 100 }, { metalCost = 40 } } }
			debuggm.ai.lotsgm = {
				PurposeOf = function(_, defID)
					return defID == 1 and "army" or "eco"
				end,
			}
			frame = 1800
			debuggm:Update()
			assert.same({}, echoes)

			env.DebugGM.BLACKBOX = true
			frame = 1799
			debuggm:Update()
			assert.same({}, echoes)
			frame = 1801
			debuggm:Update()
			assert.same({
				"[SGO bb] 1801 0 team ally=0 ai=BARb dead=1 metal_produced=0 metal_used=0 energy_produced=0 energy_used=0"
					.. " metal_excess=0 units_killed=0 units_died=0 damage_dealt=0 damage_received=0 army_metal=0",
				"[SGO bb] 1801 1 team ally=1 ai=SGO dead=0 metal_produced=300 metal_used=250 energy_produced=0"
					.. " energy_used=0 metal_excess=0 units_killed=3 units_died=1 damage_dealt=0 damage_received=0"
					.. " army_metal=100",
			}, echoes)
			frame = 3599
			debuggm:Update()
			assert.equal(2, #echoes)
			frame = 3600
			debuggm:Update()
			assert.equal(4, #echoes)
		end)
	end)

	describe("the mark", function()
		-- the commanders: def 3; team 1 is of SGO, team 0 of BARb
		local function created(unitID, defID, team)
			debuggm:UnitCreated({
				ID = function()
					return unitID
				end,
			}, defID, team)
		end

		before_each(function()
			load(false):Init()
			debuggm.ai.armygm = { DEFS = { { category = "con" }, { category = "mex" }, { category = "commander" } } }
		end)

		it(
			"puts «SGO» and the team on the map at the commander of a team of SGO, once, for this client only",
			function()
				created(40, 1, 1) -- not a commander
				created(41, 3, 0) -- of BARb
				assert.same({}, markers)
				created(42, 3, 1)
				created(43, 3, 1) -- once
				assert.same({ { 420, 5, 840, "SGO 1", true } }, markers)
			end
		)

		it("puts nothing with its switch off", function()
			env.DebugGM.LINES.mark = false
			created(42, 3, 1)
			assert.same({}, markers)
		end)
	end)

	describe("the switches of the lines", function()
		it("are in one table: the rare events on, the measures off but the minute of the calendar", function()
			load(false)
			local ON, OFF = {}, {}
			for family, on in pairs(env.DebugGM.LINES) do
				local LIST = on and ON or OFF
				LIST[#LIST + 1] = family
			end
			table.sort(ON)
			table.sort(OFF)
			assert.same({
				"cell",
				"composition",
				"front",
				"idle",
				"lab",
				"mark",
				"order",
				"reclaim",
				"schedule",
				"t2",
				"tactic",
			}, ON)
			assert.same({
				"buildersStats",
				"compositionStats",
				"economyStats",
				"event",
				"labsStats",
				"militaryStats",
				"staticStats",
				"tacticStats",
				"zonesStats",
			}, OFF)
		end)
	end)

	it("registers one chat action in the engine, and none without it", function()
		load(true):Init()
		assert.is_function(registered.sgodebug)

		load(false):Init()
		assert.is_nil(next(registered))
	end)

	describe("the channels", function()
		-- the internal name of every file of SGO that has drawings, from its text
		local function drawers()
			local NAMES = {}
			local modules = assert(io.open(ROOT .. "SGO/modules.lua")):read("*a")
			for file in modules:gmatch('shard_include%("([%w_]+)"%)') do
				local handle = io.open(ROOT .. "SGO/" .. file .. ".lua")
				local text = handle and handle:read("*a") or ""
				if handle then
					handle:close()
				end
				if text:find("function %w+:DrawDebug%(%)") then
					NAMES[#NAMES + 1] = text:match(':internalName%(%)%s*return%s*"([%w]+)"')
				end
			end
			return NAMES
		end

		it("are 1 to 9, one for every module of SGO that draws, the decisions on 8 and the army on 9", function()
			load(true)
			local CHANNELS = env.DebugGM.CHANNELS ---@type table<string, integer>
			local NAMES = drawers()
			assert.is_true(#NAMES >= 12)
			for _, name in ipairs(NAMES) do
				assert.is_number(CHANNELS[name], name)
			end
			for name, channel in pairs(CHANNELS) do
				assert.is_true(channel >= 1 and channel <= 9 and channel % 1 == 0, name)
			end
			assert.same({ 1, 8, 9 }, { CHANNELS.mapgm, CHANNELS.tactictm, CHANNELS.militarytm })
		end)

		it("are erased whole: a module that draws draws again the others of its scope on its channel", function()
			load(true):Init()
			M.static.drawDebug, M.damage.drawDebug, M.control.drawDebug = true, true, true
			M.static:DrawDebug()
			assert.same({ { "StaticAM", 4 } }, erased)
			assert.same({ "DamageAM", "StaticAM" }, drawn) -- ControlAM is on channel 2
		end)

		it("are drawn again by the modules of every scope that draw there for the same team", function()
			load(true):Init()
			local otherAlly = { modules = {} }
			local teamC = { id = 3, ally = otherAlly, global = M.map.ai, modules = {} }
			otherAlly.AIs = { teamC }
			table.insert(M.map.ai.AIs, teamC)
			local other = fakeModule("ControlAM", otherAlly)
			M.control.drawDebug, M.zones.drawDebug, other.drawDebug = true, true, true
			M.zones:DrawDebug()
			assert.same({ { "ZonesGM", 2 } }, erased)
			assert.same({ "ControlAM", "ZonesGM" }, drawn) -- not the one of team 3
			erased, drawn = {}, {}
			M.control:DrawDebug()
			assert.same({ { "ControlAM", 2 } }, erased)
			assert.same({ "ZonesGM", "ControlAM" }, drawn)
		end)
	end)

	describe("the command", function()
		before_each(function()
			load(true):Init()
		end)

		it("lists every channel, its modules and whether they are on, without switching any", function()
			M.A.drawDebug = true
			run()
			assert.are.equal(9, #echoes)
			assert.are.equal("[SGO debug] 1: mapgm off (spots:on buildable:off veh:off)", echoes[1])
			assert.are.equal("[SGO debug] 2: controlam off, zonesgm off", echoes[2])
			assert.are.equal("[SGO debug] 3: -", echoes[3])
			assert.are.equal("[SGO debug] 4: damageam off, staticam off", echoes[4])
			assert.are.equal("[SGO debug] 7: buildingstm on", echoes[7])
			assert.is_false(M.control.drawDebug)
		end)

		it("switches a module on by its name in lower case, draws it at once, and says so", function()
			run("controlam", "on")
			assert.is_true(M.control.drawDebug)
			assert.same({ "ControlAM" }, drawn)
			assert.are.equal("[SGO debug] controlam on (1 object)", echoes[1])
		end)

		it("knows no name with capitals", function()
			run("ControlAM", "on")
			assert.is_false(M.control.drawDebug)
			assert.is_truthy(string.find(echoes[1] or "", "no module 'ControlAM'", 1, true))
		end)

		it("switches a module off: its channel is erased, and the others there draw again", function()
			run("staticam", "on")
			run("damageam", "on")
			erased, drawn = {}, {}
			run("staticam", "off")
			assert.is_false(M.static.drawDebug)
			assert.same({ { "StaticAM", 4 } }, erased)
			assert.same({ "DamageAM" }, drawn)
		end)

		it("reaches the module of every team, and the one of the ally team once", function()
			run("buildingstm", "on")
			assert.is_true(M.A.drawDebug and M.B.drawDebug)
			assert.are.equal("[SGO debug] buildingstm on (2 objects)", echoes[1])
			run("staticam", "on")
			assert.are.equal("[SGO debug] staticam on (1 object)", echoes[2])
		end)

		it("switches a whole channel", function()
			run("4", "on")
			assert.is_true(M.static.drawDebug and M.damage.drawDebug)
			assert.is_false(M.control.drawDebug)
			assert.are.equal("[SGO debug] channel 4 on (2 objects)", echoes[1])
			run("4", "off")
			assert.is_false(M.static.drawDebug or M.damage.drawDebug)
			run("0", "on")
			assert.are.equal("[SGO debug] no channel 0: they are 1 to 9", echoes[3])
		end)

		it("switches everything, every layer too, on and off", function()
			run("all", "on")
			for _, module in pairs(M) do
				assert.is_true(module.drawDebug)
			end
			assert.same({ spots = true, buildable = true, veh = true }, M.map.DRAW_LAYERS)
			erased = {}
			run("all", "off")
			for _, module in pairs(M) do
				assert.is_false(module.drawDebug)
			end
			assert.same({ spots = false, buildable = false, veh = false }, M.map.DRAW_LAYERS)
			assert.are.equal(7, #erased)
			assert.are.equal("[SGO debug] all the drawings off", echoes[#echoes])
		end)

		it("switches a layer of a module, and the module on with it", function()
			run("mapgm", "veh", "on")
			assert.is_true(M.map.drawDebug)
			assert.same({ spots = true, buildable = false, veh = true }, M.map.DRAW_LAYERS)
			assert.are.equal("[SGO debug] mapgm veh on (1 object)", echoes[1])
			run("mapgm", "spots", "off")
			assert.is_true(M.map.drawDebug)
			assert.is_false(M.map.DRAW_LAYERS.spots)
			run("mapgm", "bot", "on")
			assert.are.equal("[SGO debug] no layer 'bot' of mapgm; spots:off buildable:off veh:on", echoes[3])
		end)

		it("tells the module that is not there or the state that is not one, and changes nothing", function()
			run("nothing", "on")
			assert.is_truthy(string.find(echoes[1] or "", "no module 'nothing'", 1, true))
			run("controlam", "maybe")
			assert.is_truthy(string.find(echoes[2] or "", "'maybe' is not on or off", 1, true))
			run("controlam")
			assert.is_truthy(string.find(echoes[3] or "", "'controlam' is not on or off", 1, true))
			assert.is_false(M.control.drawDebug)
		end)
	end)
end)
