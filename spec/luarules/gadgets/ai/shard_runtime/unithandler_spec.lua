---@diagnostic disable: undefined-field, need-check-nil, inject-field, call-non-callable

local RUNTIME_PATH = "luarules/gadgets/ai/shard_runtime/"
local RUNTIME_FILES = { "class", "aibase", "module", "behaviour", "unit", "unithandler" }

local OWN_TEAM = 3

local function loadFile(path, env)
	local chunk = assert(loadfile(path))
	setfenv(chunk, env)
	return chunk()
end

-- The runtime's UnitHandler in an environment of its own, with a BehaviourFactory that gives one behaviour to every
-- unit but those named "wall". Every call the behaviour gets goes to log as "<owner id>:<call>[:<other id>]".
local function loadRuntime()
	local env ---@type table
	env = setmetatable({
		Spring = {
			Echo = function() end,
			GetGaiaTeamID = function()
				return 99
			end,
		},
	}, { __index = _G })
	for _, name in ipairs(RUNTIME_FILES) do
		loadFile(RUNTIME_PATH .. name .. ".lua", env)
	end

	local log = {}
	local created = {}
	local Recorder = env.class(env.Behaviour)
	function Recorder:Name()
		return "RecorderBST"
	end
	local function record(call)
		return function(self, other)
			local line = self.ownerID .. ":" .. call
			if type(other) == "table" and other.engineID then
				line = line .. ":" .. other.engineID
			end
			log[#log + 1] = line
		end
	end
	for _, call in ipairs({
		"Update",
		"GameEnd",
		"OwnerCreated",
		"OwnerBuilt",
		"OwnerDead",
		"OwnerIdle",
		"OwnerDamaged",
		"UnitCreated",
		"UnitBuilt",
		"UnitDead",
		"UnitIdle",
		"UnitDamaged",
	}) do
		Recorder[call] = record(call)
	end

	env.BehaviourFactory = env.class(env.AIBase)
	function env.BehaviourFactory:Init() end
	function env.BehaviourFactory:AddBehaviours(unit)
		created[#created + 1] = unit.engineID
		if unit:Internal():Name() == "wall" then
			return
		end
		local behaviour = Recorder()
		behaviour.ownerID = unit.engineID
		unit:AddBehaviour(behaviour)
	end

	local handler = env.UnitHandler()
	handler.ai = {}
	handler.game = {
		GetTeamID = function()
			return OWN_TEAM
		end,
	}
	handler:Init()
	return env, handler, log, created
end

local function engineUnit(id, team, name)
	return {
		ID = function()
			return id
		end,
		Team = function()
			return team or OWN_TEAM
		end,
		Name = function()
			return name or "worker"
		end,
		IsBeingBuilt = function()
			return false
		end,
	}
end

describe("Shard runtime UnitHandler", function()
	local env, handler, log, created ---@type table, table, table, table

	before_each(function()
		env, handler, log, created = loadRuntime()
	end)

	it("is a team module named UnitHandler", function()
		assert.equal("UnitHandler", handler:Name())
		assert.equal("unithandler", handler:internalName())
		assert.equal("team", handler:Scope())
	end)

	it("makes one Unit, with its behaviours, for a unit of the team", function()
		local worker = engineUnit(1)

		handler:UnitCreated(worker, 10, OWN_TEAM)
		handler:UnitBuilt(worker)

		assert.same({ 1 }, created)
		assert.equal(worker, handler.units[1]:Internal())
		assert.same({ "1:OwnerCreated:1", "1:UnitCreated:1", "1:OwnerBuilt" }, log)
	end)

	it("hears a finished unit given to the team as created and built, and elects its behaviour", function()
		local worker = engineUnit(1)
		local addBehaviours = handler.behaviourFactory.AddBehaviours
		function handler.behaviourFactory:AddBehaviours(unit)
			addBehaviours(self, unit)
			unit.behaviours[1]:SetPriority(50)
		end

		handler:UnitGiven(worker, 10, OWN_TEAM, OWN_TEAM + 1)

		assert.same({ "1:OwnerCreated:1", "1:UnitCreated:1", "1:OwnerBuilt" }, log)
		assert.equal(handler.units[1].behaviours[1], handler.units[1].nextBehaviour)
	end)

	it("tells another team's unit apart by the AI's ownUnitIds, without asking the engine its team", function()
		handler.ai.ownUnitIds = { [1] = true }
		local teamAsked = 0
		local other = engineUnit(2, OWN_TEAM + 1)
		function other.Team()
			teamAsked = teamAsked + 1
			return OWN_TEAM + 1
		end

		handler:UnitIdle(other)
		handler:UnitCreated(engineUnit(1), 10, OWN_TEAM)

		assert.equal(0, teamAsked)
		assert.is_nil(handler.units[2])
		assert.is_not_nil(handler.units[1])
	end)

	it("tells an event to the Unit concerned only", function()
		local first, second = engineUnit(1), engineUnit(2)
		handler:UnitCreated(first, 10, OWN_TEAM)
		handler:UnitCreated(second, 10, OWN_TEAM)
		for i = #log, 1, -1 do
			log[i] = nil
		end

		handler:UnitBuilt(second)
		handler:UnitIdle(second)
		handler:UnitDamaged(second, nil, 5)
		handler:UnitDead(second)

		assert.same({ "2:OwnerBuilt", "2:OwnerIdle", "2:OwnerDamaged", "2:OwnerDead" }, log)
	end)

	it("makes no Unit for another team's unit, whatever the event", function()
		local other = engineUnit(1, OWN_TEAM + 1)

		handler:UnitCreated(other, 10, OWN_TEAM + 1)
		handler:UnitBuilt(other)
		handler:UnitIdle(other)
		handler:UnitDamaged(other, nil, 5)
		handler:UnitDead(other)

		assert.same({}, created)
		assert.same({}, handler.units)
		assert.same({}, log)
	end)

	it("gives Update and GameEnd to the units with behaviours only", function()
		handler:UnitCreated(engineUnit(1), 10, OWN_TEAM)
		handler:UnitCreated(engineUnit(2, OWN_TEAM, "wall"), 11, OWN_TEAM)
		for i = #log, 1, -1 do
			log[i] = nil
		end
		local updated = {}
		for id, unit in pairs(handler.units) do
			unit.Update = function(self)
				updated[#updated + 1] = id
				env.Unit.Update(self)
			end
		end

		handler:Update()
		handler:GameEnd()

		assert.same({ 1 }, updated)
		assert.same({ "1:Update", "1:GameEnd" }, log)
	end)

	it("sends no event to a unit without behaviours", function()
		local wall = engineUnit(2, OWN_TEAM, "wall")

		handler:UnitCreated(wall, 11, OWN_TEAM)
		handler:UnitBuilt(wall)
		handler:UnitIdle(wall)
		handler:UnitDamaged(wall, nil, 5)
		handler:UnitDead(wall)

		assert.same({}, log)
		assert.is_nil(handler.units[2])
	end)

	it("tells the dying unit OwnerDead, then drops it", function()
		local worker = engineUnit(1)
		handler:UnitCreated(worker, 10, OWN_TEAM)
		local unit = handler.units[1]

		handler:UnitDead(worker)

		assert.equal("1:OwnerDead", log[#log])
		assert.is_false(unit:HasBehaviours())
		assert.is_nil(handler.units[1])
	end)

	-- the loader's order: UnitDead is delivered, then UnitDied marks the engine unit destroyed
	it("makes no Unit again for a unit the loader marked destroyed", function()
		local registry = loadFile(RUNTIME_PATH .. "loader/unitregistry.lua", env)
		local worker = engineUnit(1)
		handler:UnitCreated(worker, 10, OWN_TEAM)
		handler:UnitDead(worker)
		assert.equal("1:OwnerDead", log[#log])
		registry.UnitDied(1, worker, 100)
		local heard = #log

		handler:UnitCreated(worker, 10, OWN_TEAM)
		handler:UnitBuilt(worker)
		handler:UnitIdle(worker)
		handler:UnitDamaged(worker, nil, 5)

		assert.same({ 1 }, created)
		assert.same({}, handler.units)
		assert.equal(heard, #log)
	end)

	it("makes a Unit for a new unit with the ID of a dead one", function()
		local dead = engineUnit(1)
		handler:UnitCreated(dead, 10, OWN_TEAM)
		handler:UnitDead(dead)
		dead.destroyed = true
		local born = engineUnit(1)

		handler:UnitCreated(born, 10, OWN_TEAM)

		assert.same({ 1, 1 }, created)
		assert.equal(born, handler.units[1]:Internal())
	end)

	it("makes no Unit for the death of a unit it never saw", function()
		handler:UnitDead(engineUnit(7))

		assert.same({}, created)
		assert.same({}, log)
	end)
end)
