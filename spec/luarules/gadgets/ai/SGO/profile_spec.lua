---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SpecEnv = VFS.Include("spec/support/spec_env.lua")
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local PROFILE = "luarules/gadgets/ai/SGO/profile.lua"

describe("SGO Profile", function()
	it("off, as in the repository, installs nothing: no wrapper and no table Spring of its own", function()
		local world = SgoTeam.new()
		local env = world.env
		local SPRING = env.Spring
		env.shard_include("profile")
		env.shard_include("modules")
		assert.is_false(env.Profile.installed)
		assert.are.equal(0, env.Profile.wrapped)
		assert.are.equal(SPRING, rawget(env, "Spring"))
		for _, name in ipairs({ "BuildersTM", "MilitaryTM", "TacticTM", "DebugGM" }) do
			for key, value in pairs(env[name]) do
				if type(value) == "function" then
					assert.is_nil(string.find(debug.getinfo(value, "S").source, "profile.lua", 1, true), key)
				end
			end
		end
	end)

	describe("on", function()
		local env ---@type table
		local clock ---@type number ms
		local T ---@type table a table of SGO, with a function that calls another

		before_each(function()
			env = SpecEnv.new({ Spring = { Echo = function() end } })
			env.VFS.Include(PROFILE)
			clock = 0
			env.Profile.SetClock(function()
				return clock
			end, function(a, b)
				return a - b
			end)
			local SPRING = env.Profile.CountingSpring({
				GetUnitPosition = function()
					return 1, 2, 3
				end,
				GetGameFrame = function()
					return 9
				end,
			})
			T = {}
			function T.Outer()
				clock = clock + 1
				SPRING.GetUnitPosition(5)
				T.Inner()
				clock = clock + 2
				return "done", 2
			end
			function T.Inner()
				clock = clock + 5
				SPRING.GetUnitPosition(6)
				SPRING.GetGameFrame()
			end
			T.MISSIONS = { attack = { Choose = T.Inner } }
			env.Profile.Watch({ "T.Inner", "T.Outer" })
			env.Profile.WrapTable("T", T, 1, {})
			T.Outer()
			assert.are.same({ "done", 2 }, { T.Outer() })
			SPRING.GetGameFrame()
		end)

		local function lines(kind)
			local LIST = {}
			for _, line in ipairs(env.Profile.Lines(300, 0.002)) do
				if
					string.find(line, " " .. kind .. " rank=", 1, true)
					or string.find(line, " " .. kind .. " fn=", 1, true)
				then
					LIST[#LIST + 1] = line
				end
			end
			return LIST
		end

		it("wraps the functions and the tables one level down", function()
			assert.are.equal(3, env.Profile.wrapped)
		end)

		it("gives each function its own time, without the wrapped ones it calls, and its time in all", function()
			assert.are.same({
				"[SGO profile] frame=300 own rank=1 fn=T.Inner calls=2 own_ms=10.0 total_ms=10.0 max_ms=5.00 engine=4",
				"[SGO profile] frame=300 own rank=2 fn=T.Outer calls=2 own_ms=6.0 total_ms=16.0 max_ms=8.00 engine=2",
				"[SGO profile] frame=300 own rank=3 fn=T.MISSIONS.attack.Choose calls=0 own_ms=0.0 total_ms=0.0"
					.. " max_ms=0.00 engine=0",
			}, lines("own"))
		end)

		it("counts the calls to the engine by the function that makes them, and by function of the engine", function()
			assert.are.same({
				"[SGO profile] frame=300 engine rank=1 fn=T.Inner engine=4 calls=2 top=GetGameFrame:2,GetUnitPosition:2",
				"[SGO profile] frame=300 engine rank=2 fn=T.Outer engine=2 calls=2 top=GetUnitPosition:2",
				"[SGO profile] frame=300 engine rank=3 fn=- engine=1 calls=0 top=GetGameFrame:1",
				"[SGO profile] frame=300 engine rank=4 fn=T.MISSIONS.attack.Choose engine=0 calls=0 top=-",
			}, lines("engine"))
			assert.are.same({
				"[SGO profile] frame=300 spring rank=1 name=GetUnitPosition calls=4",
				"[SGO profile] frame=300 spring rank=2 name=GetGameFrame calls=3",
			}, lines("spring"))
		end)

		it("keeps the sums past the carry: the engine's floats are exact only up to 2^24", function()
			for _ = 1, 3000 do
				T.Inner()
			end
			assert.matches(" fn=T.Inner calls=3002 own_ms=15010.0 total_ms=15010.0 ", lines("own")[1])
			assert.equal("[SGO profile] frame=300 spring rank=1 name=GetUnitPosition calls=3004", lines("spring")[1])
		end)

		it("writes a head with the time in SGO and the step of the clock", function()
			assert.matches(
				"^%[SGO profile%] frame=300 head functions=3 engine_calls=7 sgo_ms=16.0 clock_step_ms=0.002 ",
				env.Profile.Lines(300, 0.002)[1]
			)
		end)

		it("counts the calls of the functions watched by caller: the wrapped one under them, - if none", function()
			T.MISSIONS.attack.Choose() -- not watched under this name
			T.Inner()
			assert.are.same({
				"[SGO profile] frame=300 caller fn=T.Inner rank=1 from=T.Outer calls=2 of=3",
				"[SGO profile] frame=300 caller fn=T.Inner rank=2 from=- calls=1 of=3",
				"[SGO profile] frame=300 caller fn=T.Outer rank=1 from=- calls=2 of=2",
			}, lines("caller"))
		end)
	end)
end)
