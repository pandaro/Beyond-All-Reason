---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local SCHEDULE = "luarules/gadgets/ai/SGO/schedule.lua"

describe("SGO Schedule", function()
	local env ---@type table
	local frame ---@type integer the frame of the game
	local runs ---@type table[] every run: object, method, frame
	local echoes ---@type string[]
	local clock ---@type number microseconds
	local game = {
		Frame = function()
			return frame
		end,
	}

	-- a class of a module in the environment, whose methods write their runs
	local function module(name, ...)
		local class = {}
		for _, method in ipairs({ ... }) do
			class[method] = function(self)
				runs[#runs + 1] = { self, method, frame }
			end
		end
		env[name] = class
		return class
	end

	local function object(class, team)
		return setmetatable({ game = game, team = team }, { __index = class })
	end

	-- Update of every object in every frame from first to last, as the framework gives it
	local function play(objects, first, last)
		for f = first, last do
			frame = f
			for _, o in ipairs(objects) do
				o:Update()
			end
		end
	end

	-- the frames of the runs of an object's method
	local function framesOf(o, method)
		local FRAMES = {}
		for _, run in ipairs(runs) do
			if run[1] == o and run[2] == method then
				FRAMES[#FRAMES + 1] = run[3]
			end
		end
		return FRAMES
	end

	-- the number of runs in each frame
	local function perFrame()
		local COUNT = {}
		for _, run in ipairs(runs) do
			COUNT[run[3]] = (COUNT[run[3]] or 0) + 1
		end
		return COUNT
	end

	before_each(function()
		runs, echoes, frame, clock = {}, {}, 0, 0
		env = SpecEnv.new({
			Spring = {
				Echo = function(line)
					echoes[#echoes + 1] = line
				end,
				GetTimerMicros = function()
					return clock
				end,
				DiffTimers = function(a, b)
					return (a - b) / 1000
				end,
			},
		})
		env.VFS.Include(SCHEDULE)
	end)

	it("runs an entry once every period exactly, and leaves at once in the other frames", function()
		local A = object(module("A", "Update"))
		env.Schedule.Install({ { "A", "Update", 57 } })
		play({ A }, 1, 400)
		local FRAMES = framesOf(A, "Update")
		assert.are.equal(7, #FRAMES)
		for i = 2, #FRAMES do
			assert.are.equal(57, FRAMES[i] - FRAMES[i - 1])
		end
		assert.are.equal(0, FRAMES[1] % 57) -- the first entry of a period has phase 0
	end)

	it("gives the k-th entry of a period the frames k, k + period...", function()
		local A, B, C = object(module("A", "Update")), object(module("B", "Update")), object(module("C", "Update"))
		env.Schedule.Install({ { "A", "Update", 30 }, { "B", "Update", 30 }, { "C", "Update", 30 } })
		play({ A, B, C }, 1, 60)
		assert.are.same({ 30, 60 }, framesOf(A, "Update"))
		assert.are.same({ 1, 31 }, framesOf(B, "Update"))
		assert.are.same({ 2, 32 }, framesOf(C, "Update"))
	end)

	it("never runs two teams of a module in the same frame", function()
		local class = module("M", "Update")
		local TEAMS = {}
		for team = 1, 8 do
			TEAMS[team] = object(class, team)
		end
		env.Schedule.Install({ { "M", "Update", 57 } })
		play(TEAMS, 0, 57 * 3 - 1)
		for _, count in pairs(perFrame()) do
			assert.are.equal(1, count)
		end
		for team = 1, 8 do
			assert.are.equal(3, #framesOf(TEAMS[team], "Update"))
		end
	end)

	it("never runs two entries of a period in the same frame, of a team or of two", function()
		local P, Q = module("P", "Update"), module("Q", "Plan", "React")
		local TABLE = { { "P", "Update", 30 }, { "Q", "Plan", 30 }, { "Q", "React", 30 } }
		env.Schedule.Install(TABLE)
		local objects = { object(P), object(Q, 1), object(Q, 2), object(Q, 3) }
		play(objects, 0, 89)
		local COUNT = perFrame()
		for _, count in pairs(COUNT) do
			assert.are.equal(1, count)
		end
		assert.are.equal(1 + 2 * 3, #runs / 3) -- seven entries, three times each in 90 frames
	end)

	it("runs the entries of a module with their own periods", function()
		local Q = object(module("Q", "Plan", "React"))
		env.Schedule.Install({ { "Q", "Plan", 60 }, { "Q", "React", 15 } })
		play({ Q }, 1, 120)
		assert.are.same({ 60, 120 }, framesOf(Q, "Plan"))
		assert.are.same({ 15, 30, 45, 60, 75, 90, 105, 120 }, framesOf(Q, "React"))
	end)

	it("an entry at 8 frames does not move the ones at 57", function()
		local function framesWith(TABLE) -- the runs of A and C, at 57
			env.VFS.Include(SCHEDULE)
			runs = {}
			local A, B, C = object(module("A", "Update")), object(module("B", "Look")), object(module("C", "Update"))
			B.Update = function() end -- for the table without it
			env.Schedule.Install(TABLE)
			B.Update = nil
			play(#TABLE == 3 and { A, B, C } or { A, C }, 1, 300)
			return { framesOf(A, "Update"), framesOf(C, "Update") }, #framesOf(B, "Look")
		end
		local without = framesWith({ { "A", "Update", 57 }, { "C", "Update", 57 } })
		local with, looks = framesWith({ { "A", "Update", 57 }, { "B", "Look", 8 }, { "C", "Update", 57 } })
		assert.are.same({ { 57, 114, 171, 228, 285 }, { 1, 58, 115, 172, 229, 286 } }, without)
		assert.are.same(without, with)
		assert.are.equal(37, looks)
	end)

	it("runs the method of the class as it was before the calendar, also when it is Update", function()
		local class = module("A", "Update")
		local before = class.Update
		env.Schedule.Install({ { "A", "Update", 15 } })
		assert.are_not.equal(before, class.Update)
		play({ object(class) }, 0, 0)
		assert.are.equal(1, #runs)
	end)

	it("refuses an entry under 8 frames, not whole, or of a module or method that does not exist", function()
		module("A", "Update")
		assert.has_error(function()
			env.Schedule.Install({ { "A", "Update", 7 } })
		end)
		assert.has_error(function()
			env.Schedule.Install({ { "A", "Update", 30.5 } })
		end)
		assert.has_error(function()
			env.Schedule.Install({ { "B", "Update", 30 } })
		end)
		assert.has_error(function()
			env.Schedule.Install({ { "A", "Plan", 30 } })
		end)
		assert.are.equal(8, env.Schedule.MIN_PERIOD)
	end)

	it("installs once: a second table changes nothing", function()
		local class = module("A", "Update")
		env.Schedule.Install({ { "A", "Update", 15 } })
		local wrapped = class.Update
		env.Schedule.Install({ { "A", "Update", 30 } })
		assert.are.equal(wrapped, class.Update)
	end)

	describe("in SGO", function()
		local ROOT = "luarules/gadgets/ai/SGO/"

		local function read(file) -- "" for a file of the framework
			local handle = io.open(ROOT .. file)
			if not handle then
				return ""
			end
			local text = handle:read("*a")
			handle:close()
			return text
		end

		it("has its table in ai.lua: methods of modules of modules.lua, from 8 frames up; MScheduler empty", function()
			local AI = read("ai.lua")
			assert.is_truthy(AI:find("SGO.MScheduler = {}", 1, true))
			local MODULES = read("modules.lua")
			local count = 0
			local INCLUDE = 'shard_include%("([%w_]+)"%)'
			local function inFamily(include, text) -- in the file, or in one of the files it takes: enemy_threat of enemy_am
				local source = read(include .. ".lua")
				local found = source:find(text, 1, true)
				for part in source:gmatch(INCLUDE) do
					found = found or read(part .. ".lua"):find(text, 1, true)
				end
				return found
			end
			for name, method, period in AI:gmatch('{ "(%w+)", "(%w+)", (%d+) }') do
				count = count + 1
				assert.is_true(tonumber(period) >= 8, name)
				local found = false
				for include in MODULES:gmatch(INCLUDE) do
					found = found or inFamily(include, "function " .. name .. ":" .. method .. "(")
				end
				assert.is_truthy(found, name .. ":" .. method)
			end
			assert.is_true(count >= 15)
		end)

		it("installs the table of ai.lua where modules.lua is read, and nothing without it", function()
			local SgoTeam = VFS.Include("spec/support/sgo_team.lua")
			local function source(env)
				return debug.getinfo(env.EconomyTM.Update, "S").source
			end
			local team = SgoTeam.new().env
			team.SGO = { SCHEDULE = { { "EconomyTM", "Update", 57 } } }
			team.shard_include("profile")
			team.shard_include("modules")
			assert.is_truthy(source(team):find("schedule.lua", 1, true))
			local other = SgoTeam.new().env
			other.shard_include("profile")
			other.shard_include("modules")
			assert.is_nil(source(other):find("schedule.lua", 1, true))
		end)
	end)

	-- the real UnitHandler and ShardAI of the framework, and one unit of ours whose behaviour writes what it is told
	it("leaves the units out of the Update of every frame, and still tells them their events", function()
		local world = VFS.Include("spec/support/sgo_team.lua").new()
		local team, told = world.env, {}
		for _, name in ipairs({ "unit", "unithandler", "shardai" }) do
			team.VFS.Include("luarules/gadgets/ai/shard_runtime/" .. name .. ".lua")
		end
		team.shard_include("profile")
		team.BehaviourFactory = team.class(team.AIBase)
		team.BehaviourFactory.AddBehaviours = function(_, unit)
			local behaviour = team.Behaviour()
			for _, name in ipairs({ "OwnerCreated", "OwnerBuilt", "OwnerDamaged", "OwnerIdle", "OwnerDead", "GameEnd" }) do
				behaviour[name] = function()
					told[#told + 1] = name
				end
			end
			unit:AddBehaviour(behaviour)
		end

		local MODULES = team.VFS.Include("luarules/gadgets/ai/SGO/modules.lua")
		local sgo = team.ShardAI()
		sgo.game, sgo.ownUnitIds = world.game, { [7] = true }
		sgo.modules = { MODULES[#MODULES]() }
		sgo.unithandler = sgo.modules[1]
		assert.equal("unithandler", sgo.unithandler:internalName())
		sgo.unithandler:SetAI(sgo)
		sgo.unithandler:Init()
		sgo:BuildHandlers()
		assert.same({}, sgo.handlers.Update)

		local unit = {
			ID = function()
				return 7
			end,
			IsBeingBuilt = function()
				return false
			end,
		}
		sgo:UnitCreated(unit)
		sgo:UnitBuilt(unit)
		sgo:UnitGiven(unit) -- created and built again, for its new team
		sgo:UnitDamaged(unit)
		sgo:UnitIdle(unit)
		sgo:GameEnd()
		sgo.gameend = false
		sgo:UnitDead(unit)
		assert.same({
			"OwnerCreated",
			"OwnerBuilt",
			"OwnerCreated",
			"OwnerBuilt",
			"OwnerDamaged",
			"OwnerIdle",
			"GameEnd",
			"OwnerDead",
		}, told)
	end)

	describe("with the measure", function()
		it("writes no line without it, and reads no clock", function()
			local A = object(module("A", "Update"))
			env.Spring.GetTimerMicros = nil
			env.Schedule.Install({ { "A", "Update", 15 } })
			play({ A }, 0, 3700)
			assert.are.equal(0, #echoes)
		end)

		it("writes a line every minute: the most turns and ms in a frame, the turns and ms of the minute", function()
			local P = module("P", "Update")
			P.Update = function()
				clock = clock + 2000 -- 2 ms a turn
			end
			local Q = module("Q", "Update")
			Q.Update = function()
				clock = clock + 500
			end
			env.Schedule.Install({ { "P", "Update", 60 }, { "Q", "Update", 30 } }, true)
			-- P in frames 0, 60...; Q of team 1 in 0, 30..., of team 2 in 1, 31...: two turns in frame 0
			play({ object(P), object(Q, 1), object(Q, 2) }, 0, 1800)
			assert.are.equal(1, #echoes)
			-- frames 0 to 1799: 30 turns of P, 60 of each Q
			assert.are.equal("[SGO schedule] frame=1800 turns_max=2 ms_max=2.50 turns=150 ms=120.0", echoes[1])
		end)
	end)

	describe("the steps of a module that splits its work", function()
		-- the steps owed at each frame of FRAMES, to one clock
		local function stepsAt(FRAMES, every)
			local object, STEPS = {}, {}
			for n, frame in ipairs(FRAMES) do
				STEPS[n] = env.Schedule.Steps(object, "clock", frame, every)
			end
			return STEPS, object.clock
		end

		it("go one every 57 frames, the turn of the 8v8 before the calendar: one a turn at that pace", function()
			assert.equal(57, env.Schedule.STEP)
			assert.same({ { 1, 1, 1, 1 }, 171 + 100 }, { stepsAt({ 100, 157, 214, 271 }) })
		end)

		it("are owed from the frames gone by, the rest kept: none in a turn too early, more in a late one", function()
			-- every 15 frames: a step at the fourth turn, 60 frames, and 3 left; at the eighth
			assert.same({ 1, 0, 0, 0, 1, 0, 0, 0, 1 }, (stepsAt({ 0, 15, 30, 45, 60, 75, 90, 105, 120 })))
			-- every 150 frames: 2 and 36 left, 3 and 15 left, 2 and 51 left...
			assert.same({ 1, 2, 3, 2, 3 }, (stepsAt({ 0, 150, 300, 450, 600 })))
			assert.same({ 1, 0, 2 }, (stepsAt({ 0, 0, 30 }, 15))) -- another pace, and a turn twice in a frame
		end)

		it("start with one at the first turn, and at most 20 after a long stop, from the frame on", function()
			local STEPS, clock = stepsAt({ 5000, 5000 + 57 * 30, 5000 + 57 * 31 })
			assert.same({ { 1, 20, 1 }, 5000 + 57 * 31 }, { STEPS, clock })
		end)
	end)
end)
