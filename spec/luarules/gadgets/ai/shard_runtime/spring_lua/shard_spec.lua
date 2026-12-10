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

describe("Shard:shardify_damage", function()
	-- shard.lua and damage.lua over an engine with one weapon def, 7, and projectiles that fly along +x
	local function loadDamage()
		local env = setmetatable({
			Spring = {
				GetGameFrame = function()
					return 300
				end,
				GetProjectileDirection = function()
					return 1, 0, 0
				end,
			},
			WeaponDefs = { [7] = { name = "laser" } },
		}, { __index = _G })
		for _, file in ipairs({ "class", "spring_lua/damage" }) do
			local chunk = assert(loadfile("luarules/gadgets/ai/shard_runtime/" .. file .. ".lua"))
			setfenv(chunk, env)
			chunk()
		end
		local chunk = assert(loadfile("luarules/gadgets/ai/shard_runtime/spring_lua/shard.lua"))
		setfenv(chunk, env)
		return chunk()
	end

	it("hands every event the same object, filled with the values of that event", function()
		local Shard = loadDamage()
		local attacker = {}

		local first = Shard:shardify_damage(50, 7, false, 900, attacker)
		assert.same({ x = 1, y = 0, z = 0 }, first:Direction())
		assert.equal("laser", first:WeaponType())

		local second = Shard:shardify_damage(20, nil, true)

		assert.equal(first, second)
		assert.equal(20, second:Damage())
		assert.is_true(second.paralyzer)
		assert.is_nil(second:Attacker())
		assert.is_nil(second:Direction())
		assert.is_nil(second:WeaponType())
		assert.is_nil(second:DamageType())
	end)
end)
