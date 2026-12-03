---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"

describe("SGO DebugGM", function()
	local debuggm ---@type table
	local registered ---@type table the chat actions: name -> function
	local echoes ---@type string[]
	local erased ---@type table[] the calls of EraseAll: module name, channel
	local drawn ---@type string[] the modules that drew

	local function fakeModule(name, channels)
		local module = { drawDebug = false, drawChannels = channels }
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
			if self.drawDebug then
				drawn[#drawn + 1] = name
			end
		end
		return module
	end

	-- gadgetHandler: what the AI environment has in the engine, nil under shard_null
	local function load(gadgetHandler)
		registered, echoes, erased, drawn = {}, {}, {}, {}
		local env = SpecEnv.new({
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
		local threat, control = fakeModule("ThreatAM", { 15 }), fakeModule("ControlAM", { 20, 21 })
		local buildingsA, buildingsB = fakeModule("BuildingsTM", { 22 }), fakeModule("BuildingsTM", { 22 })
		local ally = { modules = { threat, { drawDebug = nil } } }
		debuggm.ai = {
			modules = { debuggm, control },
			AIs = {
				{ ally = ally, modules = { buildingsA } },
				{ ally = ally, modules = { buildingsB } },
			},
		}
		debuggm.ai.A, debuggm.ai.B, debuggm.ai.threat, debuggm.ai.control = buildingsA, buildingsB, threat, control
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

	describe("the command", function()
		before_each(function()
			load(true):Init()
		end)

		it("lists the modules with drawings, once each, without switching any", function()
			run()
			assert.are.equal("[SGO debug] drawings of: BuildingsTM ControlAM ThreatAM", echoes[1])
			assert.is_false(debuggm.ai.control.drawDebug)
		end)

		it("switches a module on, whatever the case, draws it at once, and says so", function()
			run("controlam", "on")
			assert.is_true(debuggm.ai.control.drawDebug)
			assert.are.same({ "ControlAM" }, drawn)
			assert.are.same({ "[SGO debug] controlam on (1 object)" }, echoes)
			assert.are.same({}, erased)
		end)

		it("switches a module off and erases its channels, all of them", function()
			run("ControlAM", "on")
			run("ControlAM", "off")
			assert.is_false(debuggm.ai.control.drawDebug)
			assert.are.same({ { "ControlAM", 20 }, { "ControlAM", 21 } }, erased)
		end)

		it("without on or off flips the module", function()
			run("ThreatAM")
			assert.is_true(debuggm.ai.threat.drawDebug)
			run("ThreatAM")
			assert.is_false(debuggm.ai.threat.drawDebug)
		end)

		it("reaches the module of every team, and the one of the ally team once", function()
			run("BuildingsTM", "on")
			assert.is_true(debuggm.ai.A.drawDebug and debuggm.ai.B.drawDebug)
			assert.are.equal("[SGO debug] buildingstm on (2 objects)", echoes[1])
			run("ThreatAM", "on")
			assert.are.equal("[SGO debug] threatam on (1 object)", echoes[2])
		end)

		it("off alone switches every module off", function()
			run("ControlAM", "on")
			run("BuildingsTM", "on")
			erased = {}
			run("off")
			assert.is_false(debuggm.ai.control.drawDebug or debuggm.ai.A.drawDebug or debuggm.ai.B.drawDebug)
			assert.are.equal(5, #erased) -- ControlAM twice, BuildingsTM once for each team, ThreatAM once
			assert.are.equal("[SGO debug] all the drawings off", echoes[#echoes])
		end)

		it("tells the module that is not there or the state that is not one, and changes nothing", function()
			run("nothing", "on")
			assert.is_truthy(string.find(echoes[1] or "", "no module 'nothing'", 1, true))
			run("ControlAM", "maybe")
			assert.are.equal("[SGO debug] 'maybe' is not on or off", echoes[2])
			assert.is_false(debuggm.ai.control.drawDebug)
		end)
	end)
end)
