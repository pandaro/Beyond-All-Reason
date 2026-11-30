---@diagnostic disable: undefined-field, need-check-nil, inject-field

-- shardify_unit over an engine where the IDs in valid exist and those in dying are in their death script
local function loadShard()
	local valid, dying = {}, {}
	local env = setmetatable({
		Spring = {
			ValidUnitID = function(unitID)
				return valid[unitID] == true
			end,
			GetUnitIsDead = function(unitID)
				if valid[unitID] then
					return dying[unitID] == true
				end
			end,
		},
		ShardUnit = function(unitID)
			return { id = unitID }
		end,
	}, { __index = _G })
	local chunk = assert(loadfile("luarules/gadgets/ai/shard_runtime/spring_lua/shard.lua"))
	setfenv(chunk, env)
	return chunk(), valid, dying
end

describe("Shard:shardify_unit", function()
	local Shard, valid, dying ---@type table, table, table

	before_each(function()
		Shard, valid, dying = loadShard()
	end)

	it("keeps the destroyed unit while the engine unit is dying, its ID still valid", function()
		valid[1] = true
		local unit = Shard:shardify_unit(1)
		unit.destroyed = true
		dying[1] = true

		assert.equal(unit, Shard:shardify_unit(1))
	end)

	it("keeps the destroyed unit once its ID is not valid any more", function()
		valid[1] = true
		local unit = Shard:shardify_unit(1)
		unit.destroyed = true
		valid[1] = nil

		assert.equal(unit, Shard:shardify_unit(1))
	end)

	it("makes a new unit once the ID belongs to a living one", function()
		valid[1] = true
		local unit = Shard:shardify_unit(1)
		unit.destroyed = true

		local born = Shard:shardify_unit(1)

		assert.are_not.equal(unit, born)
		assert.is_nil(born.destroyed)
	end)

	it("makes a unit for a dying one it never held", function()
		valid[1], dying[1] = true, true

		assert.equal(1, Shard:shardify_unit(1).id)
	end)
end)
