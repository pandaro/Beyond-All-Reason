---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, GAIA, LAND, DEEP = SgoAlly.ENEMY_TEAM, SgoAlly.GAIA_TEAM, SgoAlly.LAND, SgoAlly.DEEP
local gas = SgoAlly.gas

local GUN = 4 -- a weapon def ID
local FALL = -2 -- an engine damage: no weapon

describe("SGO DamageAM", function()
	local damageam ---@type table
	local world ---@type table

	before_each(function()
		local module, newWorld = SgoAlly.new("damage_am", "DamageAM")
		damageam, world = module, newWorld
		newWorld:place(1, "tank", ENEMY, 5)
	end)

	-- a hit on a unit, from the enemy tank unless another attacker is given (false: none)
	local function hit(unitID, amount, attackerID, weapon, paralyzer)
		local attacker = attackerID ~= false and world:engineUnit(attackerID or 1) or nil
		damageam:UnitDamaged(world:engineUnit(unitID), attacker, {
			paralyzer = paralyzer or false,
			Damage = function()
				return amount
			end,
			DamageType = function()
				return weapon or GUN
			end,
		})
	end

	local function damageAt(i)
		local CELL = damageam.DAMAGE:GetMarked(i)
		return CELL and gas(CELL)
	end

	local function turnAt(frame)
		world.frame = frame
		damageam:Update()
	end

	it("is an ally module named damageam", function()
		assert.same({ "DamageAM", "damageam", "ally" }, { damageam:Name(), damageam:internalName(), damageam:Scope() })
	end)

	it("adds up the damage in metal, in the cell and the layer of the unit hit", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "plane", 2, LAND)
		world:place(12, "sub", 1, DEEP)
		hit(10, 50)
		hit(10, 100)
		hit(11, 250)
		hit(12, 5)

		assert.same({ 30, 40, 0 }, damageAt(LAND))
		assert.same({ 0, 0, 2 }, damageAt(DEEP))
		assert.same({ LAND, DEEP }, damageam.DAMAGE.LIST)
	end)

	it("counts a unit of layer X by the water of its cell", function()
		world:place(10, "amphibious", 1, LAND)
		world:place(11, "amphibious", 1, DEEP)
		hit(10, 500)
		hit(11, 500)

		assert.same({ 150, 0, 0 }, damageAt(LAND))
		assert.same({ 0, 0, 150 }, damageAt(DEEP))
	end)

	it("counts the metal of the unit at most", function()
		world:place(10, "tank", 1, LAND)
		hit(10, 9000)

		assert.same({ 100, 0, 0 }, damageAt(LAND))
	end)

	it("counts a hit with no attacker, if a weapon made it", function()
		world:place(10, "tank", 1, LAND)
		hit(10, 50, false)
		assert.same({ 10, 0, 0 }, damageAt(LAND))

		hit(10, 50, false, FALL)
		assert.same({ 10, 0, 0 }, damageAt(LAND))
	end)

	it("does not count paralysis, hits of our own side, hits on others, hats, or units out of the map", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "tank", 2, LAND)
		world:place(12, "hat", 1, LAND)
		world:place(13, "tank", GAIA, LAND)
		world:place(14, "plane", 1, LAND).x = -10
		hit(10, 50, 1, GUN, true)
		hit(10, 50, 11)
		hit(1, 50, 10)
		hit(12, 50)
		hit(13, 50)
		hit(14, 50)

		assert.same({}, damageam.DAMAGE.LIST)
	end)

	it("fades by a tenth every 300 frames, rounded down", function()
		world:place(10, "tank", 1, LAND)
		world.frame = 100
		hit(10, 500)
		turnAt(399)
		assert.same({ 100, 0, 0 }, damageAt(LAND))

		turnAt(400)
		assert.same({ 90, 0, 0 }, damageAt(LAND))
		turnAt(699)
		assert.same({ 90, 0, 0 }, damageAt(LAND))
		turnAt(700)
		turnAt(1000)
		assert.same({ 72, 0, 0 }, damageAt(LAND))
	end)

	it("fades under fire too: a hit does not put the fading off", function()
		world:place(10, "tank", 1, LAND)
		hit(10, 500)
		world.frame = 299
		hit(10, 500)
		turnAt(300)

		assert.same({ 180, 0, 0 }, damageAt(LAND))
	end)

	it("drops a cell at 0 in all the layers, and the next hit starts it again", function()
		world:place(10, "tank", 1, LAND)
		world:place(11, "plane", 1, LAND)
		world:place(12, "tank", 1, 5)
		hit(10, 5)
		hit(11, 25)
		hit(12, 500)
		turnAt(300)
		assert.same({ 0, 3, 0 }, damageAt(LAND))
		turnAt(600)
		turnAt(900)
		assert.same({ 0, 1, 0 }, damageAt(LAND))
		turnAt(1200)

		assert.is_nil(damageAt(LAND))
		assert.same({ 5 }, damageam.DAMAGE.LIST)
		hit(10, 500)
		turnAt(1499)
		assert.same({ 100, 0, 0 }, damageAt(LAND))
	end)

	it("fades every cell whose time has come, in a turn", function()
		for i = 1, 4 do
			world:place(10, "tank", 1, i)
			hit(10, i % 2 == 0 and 5 or 500)
		end
		turnAt(300)

		assert.same({ 1, 3 }, damageam.DAMAGE.LIST)
		assert.same({ 90, 0, 0 }, damageAt(1))
		assert.same({ 90, 0, 0 }, damageAt(3))
	end)

	it("draws only when asked, a cell for every marked cell", function()
		world:place(10, "tank", 1, LAND)
		hit(10, 50)
		damageam:Update()
		assert.same({}, world.drawings)

		damageam.drawDebug = true
		damageam:Update()
		assert.same({ "EraseAll", 4 }, world.drawings[1])
		assert.equal(2, #world.drawings)
	end)

	describe("the events", function()
		local enemyam, alliesam ---@type table, table

		before_each(function()
			enemyam = SgoAlly.add(world, "enemy_am", "EnemyAM")
			alliesam = SgoAlly.add(world, "allies_am", "AlliesAM")
		end)

		local function kinds(module)
			local KINDS = {}
			for _, EVENT in ipairs((module:Events(0))) do
				KINDS[#KINDS + 1] = EVENT.kind
			end
			return KINDS
		end

		it("tells EnemyAM of a hit from an enemy it did not know", function()
			world:place(10, "tank", 1, LAND)
			hit(10, 50)

			assert.same({ "unknownHit", "lab" }, kinds(enemyam)) -- the lab that makes it, deduced
			local POS = world.grid.CELLS[LAND].POS
			assert.same({ name = "tank", level = 1, hit = 1, x = POS.x, z = POS.z }, enemyam:Events(0)[1].DATA)
		end)

		it("tells a big damage to the units without weapons of an ally, within the window", function()
			world:place(10, "fusion", 2, LAND) -- 3300 metal, 500 hp
			world:place(11, "tank", 2, LAND)
			hit(11, 500)
			hit(10, 100) -- 660
			world.frame = 1000
			hit(10, 100) -- the window is over: 660 again
			assert.same({}, kinds(alliesam))

			world.frame = 1100
			hit(10, 100)
			assert.same({ "bigDamage" }, kinds(alliesam))
			local EVENT = alliesam:Events(0)[1]
			assert.same({ 2, "received", 1320 }, { EVENT.team, EVENT.DATA.direction, EVENT.DATA.metal })
			assert.equal("tank", EVENT.DATA.attacker) -- the type of the unit that hit last
		end)

		it("tells a big damage that we deal to an enemy", function()
			world:place(20, "fusion", ENEMY, LAND)
			world:place(21, "tank", 1, LAND)
			hit(20, 200, 21)

			assert.same({ "bigDamage" }, kinds(enemyam))
			assert.same({ ENEMY, "dealt" }, { enemyam:Events(0)[1].team, enemyam:Events(0)[1].DATA.direction })
			hit(20, 200, 21, nil, true) -- a paralysis
			assert.equal(1, #kinds(enemyam))
		end)
	end)
end)
