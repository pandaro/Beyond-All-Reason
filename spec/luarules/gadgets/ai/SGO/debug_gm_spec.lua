---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"

describe("SGO DebugGM", function()
	local env ---@type table
	local debuggm ---@type table
	local registered ---@type table the chat actions: name -> function
	local echoes ---@type string[]
	local erased ---@type table[] the calls of EraseAll: module name, channel
	local drawn ---@type string[] the modules that drew
	local M ---@type table<string, table> the fake modules by a short name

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
		registered, echoes, erased, drawn = {}, {}, {}, {}
		env = SpecEnv.new({
			Spring = {
				Echo = function(line)
					echoes[#echoes + 1] = line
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
		env.VFS.Include(ROOT .. "SGO/debug_gm.lua")
		debuggm = env.DebugGM()
		local global, ally = { modules = { debuggm } }, { modules = { { drawDebug = nil } } }
		local teamA = { id = 1, ally = ally, global = global, modules = {} }
		local teamB = { id = 2, ally = ally, global = global, modules = {} }
		global.AIs, ally.AIs = { teamA, teamB }, { teamA, teamB }
		debuggm.ai = global
		M = {
			map = fakeModule("MapGM", global, { "spots", "buildable", "veh" }),
			threat = fakeModule("ThreatAM", ally),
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
			M.threat.drawDebug, M.damage.drawDebug, M.control.drawDebug = true, true, true
			M.threat:DrawDebug()
			assert.same({ { "ThreatAM", 4 } }, erased)
			assert.same({ "DamageAM", "ThreatAM" }, drawn) -- ControlAM is on channel 2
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
			assert.are.equal("[SGO debug] 4: damageam off, threatam off", echoes[4])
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
			run("threatam", "on")
			run("damageam", "on")
			erased, drawn = {}, {}
			run("threatam", "off")
			assert.is_false(M.threat.drawDebug)
			assert.same({ { "ThreatAM", 4 } }, erased)
			assert.same({ "DamageAM" }, drawn)
		end)

		it("reaches the module of every team, and the one of the ally team once", function()
			run("buildingstm", "on")
			assert.is_true(M.A.drawDebug and M.B.drawDebug)
			assert.are.equal("[SGO debug] buildingstm on (2 objects)", echoes[1])
			run("threatam", "on")
			assert.are.equal("[SGO debug] threatam on (1 object)", echoes[2])
		end)

		it("switches a whole channel", function()
			run("4", "on")
			assert.is_true(M.threat.drawDebug and M.damage.drawDebug)
			assert.is_false(M.control.drawDebug)
			assert.are.equal("[SGO debug] channel 4 on (2 objects)", echoes[1])
			run("4", "off")
			assert.is_false(M.threat.drawDebug or M.damage.drawDebug)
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
