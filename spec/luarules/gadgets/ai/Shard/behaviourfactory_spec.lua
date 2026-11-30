---@diagnostic disable: undefined-field, need-check-nil, inject-field

-- Shard's BehaviourFactory, with a behaviour table that gives one behaviour to every unit.
local function loadFactory()
	local Behaviour = setmetatable({}, {
		__call = function()
			return {
				SetAI = function() end,
				SetUnit = function() end,
				Init = function() end,
			}
		end,
	})
	local env
	env = setmetatable({
		AIBase = {},
		class = function()
			return {}
		end,
		shard_include = function() end,
		behaviours = {},
		defaultBehaviours = function()
			return { Behaviour }
		end,
	}, { __index = _G })
	local chunk = assert(loadfile("luarules/gadgets/ai/Shard/behaviourfactory.lua"))
	setfenv(chunk, env)
	chunk()
	return env.BehaviourFactory
end

local function behavioursFor(factory, name)
	local added = {}
	local internal = {
		Name = function()
			return name
		end,
	}
	factory:AddBehaviours({
		Internal = function()
			return internal
		end,
		AddBehaviour = function(_, behaviour)
			added[#added + 1] = behaviour
		end,
	})
	return #added
end

describe("Shard BehaviourFactory", function()
	it("gives no behaviour to the buildings of its list", function()
		local factory = loadFactory()

		assert.equal(0, behavioursFor(factory, "armsolar"))
		assert.equal(0, behavioursFor(factory, "cormex"))
	end)

	it("gives its behaviours to any other unit", function()
		local factory = loadFactory()

		assert.equal(1, behavioursFor(factory, "armck"))
		assert.equal(1, behavioursFor(factory, "corlab"))
	end)
end)
