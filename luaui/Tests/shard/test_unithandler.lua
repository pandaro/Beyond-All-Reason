-- The runtime's UnitHandler with the unit of shard_null and the loader's dead-unit registry: a unit of another team
-- and a unit without behaviours get nothing, the dying unit gets OwnerDead, and no later event brings it back. Then
-- shardify_unit over a dying engine unit, whose ID stays valid: it keeps the unit the loader marked destroyed.
local RUNTIME_PATH = "luarules/gadgets/ai/shard_runtime/"

local function assertEqual(expected, actual, what)
	assert(expected == actual, ("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)))
end

local function environment(spring)
	local env = setmetatable({}, { __index = getfenv(1) })
	env.Spring = setmetatable(spring, { __index = Spring })
	return env
end

local function load_handler()
	local env = environment({ Echo = function() end })
	for _, name in ipairs({ "class", "aibase", "module", "behaviour", "unit", "shard_null/unit", "unithandler" }) do
		VFS.Include(RUNTIME_PATH .. name .. ".lua", env)
	end

	local heard = { made = 0, OwnerDead = 0, OwnerIdle = 0, Update = 0 }
	local class = env.class(env.Behaviour)
	function class:Name()
		return "CountingBST"
	end
	for _, call in ipairs({ "OwnerDead", "OwnerIdle", "Update" }) do
		class[call] = function()
			heard[call] = heard[call] + 1
		end
	end

	env.BehaviourFactory = env.class(env.AIBase)
	function env.BehaviourFactory:Init() end
	function env.BehaviourFactory:AddBehaviours(unit)
		heard.made = heard.made + 1
		if unit.engineID ~= 2 then
			unit:AddBehaviour(class())
		end
	end

	local handler = env.UnitHandler()
	handler.ai = {}
	-- the unit of shard_null is of team 1
	handler.game = {
		GetTeamID = function()
			return 1
		end,
	}
	handler:Init()
	return env, handler, heard
end

local function test_unit_handler()
	local env, handler, heard = load_handler()
	local registry = VFS.Include(RUNTIME_PATH .. "loader/unitregistry.lua", env)

	local other = env.ShardUnit(3)
	other.Team = function()
		return 2
	end
	handler:UnitCreated(other)
	handler:UnitIdle(other)
	assertEqual(0, heard.made, "Units made for another team's unit")

	local idle, worker = env.ShardUnit(2), env.ShardUnit(1)
	handler:UnitCreated(idle)
	handler:UnitCreated(worker)
	handler:Update()
	assertEqual(1, heard.Update, "Update calls with one unit with behaviours out of two")

	handler:UnitDead(worker)
	assertEqual(1, heard.OwnerDead, "OwnerDead of the dying unit")
	-- the loader marks the unit destroyed after it has delivered UnitDead
	registry.UnitDied(1, worker, 0)
	handler:UnitIdle(worker)
	handler:UnitDamaged(worker)
	handler:UnitCreated(worker)
	assertEqual(2, heard.made, "Units made after the death")
	assertEqual(nil, handler.units[1], "the dead unit's Unit")
	assertEqual(0, heard.OwnerIdle, "OwnerIdle after the death")
end

local function test_a_dying_unit_stays_destroyed()
	local env = environment({
		ValidUnitID = function()
			return true
		end,
		GetUnitIsDead = function()
			return true
		end,
	})
	env.ShardUnit = function(id)
		return { id = id }
	end
	local shard = VFS.Include(RUNTIME_PATH .. "spring_lua/shard.lua", env)

	local unit = shard:shardify_unit(1)
	unit.destroyed = true
	assertEqual(unit, shard:shardify_unit(1), "the unit of a dying engine unit")
end

local function test()
	test_unit_handler()
	test_a_dying_unit_stays_destroyed()
end

return { test = test }
