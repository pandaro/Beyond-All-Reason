-- the analyzer does not see the behaviours change what the asserts read
---@diagnostic disable: unnecessary-assert, unnecessary-if

-- Unit:UnitDead of the runtime, with the unit of shard_null: an OwnerDead that raises does not stop the others, and
-- a dead unit can be told of another death.
local RUNTIME_PATH = "luarules/gadgets/ai/shard_runtime/"

-- the runtime classes and the null unit in an environment of their own; what they echo goes to lines
local function load_runtime()
	local lines = {}
	local env = setmetatable({}, { __index = getfenv(1) })
	env.Spring = setmetatable({
		Echo = function(text)
			lines[#lines + 1] = tostring(text)
		end,
	}, { __index = Spring })
	for _, name in ipairs({ "class", "aibase", "behaviour", "unit", "shard_null/unit" }) do
		VFS.Include(RUNTIME_PATH .. name .. ".lua", env)
	end
	return env, lines
end

local function new_unit(env, id)
	local unit = env.Unit()
	unit.ai = {}
	unit:SetEngineRepresentation(env.ShardUnit(id))
	unit:Init()
	return unit
end

local function add_behaviour(env, unit, name, ownerDead)
	local class = env.class(env.Behaviour)
	function class:Name()
		return name
	end
	class.OwnerDead = ownerDead
	unit:AddBehaviour(class())
end

local function count(lines, text)
	local found = 0
	for _, line in ipairs(lines) do
		if string.find(line, text, 1, true) then
			found = found + 1
		end
	end
	return found
end

local function test_an_error_in_an_owner_dead_does_not_stop_the_others()
	local env, lines = load_runtime()
	local unit = new_unit(env, 11)
	local heard = false
	add_behaviour(env, unit, "FailingBST", function()
		error("owner dead fails")
	end)
	add_behaviour(env, unit, "LaterBST", function()
		heard = true
	end)

	unit:UnitDead(unit)

	assert(heard, "the second behaviour did not get OwnerDead")
	assert(unit.behaviours == nil, "the dead unit keeps its behaviours")
	local expected = "[Shard debug] OwnerDead error: frame="
	assert(count(lines, expected) == 1, "debug lines: " .. table.concat(lines, " | "))
	assert(count(lines, "unit=11 name=nullunit behaviour=FailingBST error=") == 1, table.concat(lines, " | "))
	-- synced code has no traceback; the AIs run unsynced
	if debug and debug.traceback then
		assert(count(lines, "stack traceback") == 1, "no traceback: " .. table.concat(lines, " | "))
	end
end

local function test_a_dead_unit_hears_of_another_death()
	local env, lines = load_runtime()
	local dead = new_unit(env, 12)
	local other = new_unit(env, 13)
	add_behaviour(env, dead, "QuietBST", function() end)
	dead:UnitDead(dead)

	dead:UnitDead(other)
	dead:UnitDead(other)

	local expected = "unit=12 event_unit=13"
	assert(count(lines, expected) == 1, "debug lines: " .. table.concat(lines, " | "))
end

local function test()
	test_an_error_in_an_owner_dead_does_not_stop_the_others()
	test_a_dead_unit_hears_of_another_death()
end

return { test = test }
