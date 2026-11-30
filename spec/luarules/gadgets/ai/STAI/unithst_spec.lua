---@diagnostic disable: undefined-field, need-check-nil, inject-field

local FILES = {
	"shard_runtime/class",
	"shard_runtime/aibase",
	"shard_runtime/module",
	"shard_runtime/unithandler",
	"STAI/unithst",
}

-- STAI's UnitHST over the runtime's UnitHandler, with one unit of its team whose position is position.x, y, z
local function newUnitHST()
	---@type table
	local env = setmetatable({ shard_include = function() end }, { __index = _G })
	for _, file in ipairs(FILES) do
		local chunk = assert(loadfile("luarules/gadgets/ai/" .. file .. ".lua"))
		setfenv(chunk, env)
		chunk()
	end
	local position = { x = 1, y = 2, z = 3 }
	local engineUnit = {
		ID = function()
			return 5
		end,
		Team = function()
			return 0
		end,
		GetRawPos = function()
			return position.x, position.y, position.z
		end,
	}
	local heard = { Update = 0 }
	env.Unit = function()
		local unit = {
			SetAI = function() end,
			Init = function() end,
			HasBehaviours = function()
				return true
			end,
			SetEngineRepresentation = function(self, representation)
				self.engineUnit = representation
			end,
			Internal = function(self)
				return self.engineUnit
			end,
			Update = function()
				heard.Update = heard.Update + 1
			end,
			UnitCreated = function(self)
				heard.createdAt = self.engineUnit.x
			end,
		}
		return unit
	end
	env.BehaviourFactory = function()
		return {
			SetAI = function() end,
			Init = function() end,
			AddBehaviours = function() end,
		}
	end
	local handler = env.UnitHST()
	handler.ai = {}
	handler.game = {
		GetTeamID = function()
			return 0
		end,
	}
	handler:Init()
	return handler, engineUnit, position, heard
end

describe("STAI UnitHST", function()
	it("is the team's UnitHandler under the internal name unithst", function()
		local handler = newUnitHST()

		assert.equal("UnitHandler", handler:Name())
		assert.equal("unithst", handler:internalName())
		assert.equal("team", handler:Scope())
	end)

	it("has the position on the engine unit before the behaviours hear it was created", function()
		local handler, engineUnit, _, heard = newUnitHST()

		handler:UnitCreated(engineUnit)

		assert.equal(1, heard.createdAt)
	end)

	it("keeps the position up to date at every Update, before the unit's", function()
		local handler, engineUnit, position, heard = newUnitHST()
		handler:UnitCreated(engineUnit)
		position.x, position.y, position.z = 10, 20, 30

		handler:Update()

		assert.same({ 10, 20, 30 }, { engineUnit.x, engineUnit.y, engineUnit.z })
		assert.equal(1, heard.Update)
	end)

	it("does not update a unit without a position", function()
		local handler, engineUnit, position, heard = newUnitHST()
		handler:UnitCreated(engineUnit)
		position.x, position.y, position.z = nil, nil, nil

		handler:Update()

		assert.equal(0, heard.Update)
	end)
end)
