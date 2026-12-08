---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, ALLY = SgoAlly.ENEMY_TEAM, SgoAlly.ALLY
local LAND, DEEP = SgoAlly.LAND, SgoAlly.DEEP
local LAYERS = { "G", "A", "S", "W" }

describe("SGO TerritoryAM", function()
	local territoryam ---@type table
	local enemyam ---@type table
	local alliesam ---@type table
	local world ---@type table

	before_each(function()
		alliesam, world = SgoAlly.new("allies_am", "AlliesAM")
		enemyam = SgoAlly.add(world, "enemy_am", "EnemyAM")
		SgoAlly.add(world, "threat_am", "ThreatAM")
		SgoAlly.add(world, "cover_am", "CoverAM")
		territoryam = SgoAlly.add(world, "territory_am", "TerritoryAM")
	end)

	local function ours(unitID, name, i) -- a turret of the alliance, seen by AlliesAM
		world:place(unitID, name, 1, i)
		alliesam:Update()
		alliesam:Update()
	end

	local function theirs(unitID, name, i) -- a building of the enemy, in los
		world:place(unitID, name, ENEMY, i)
		enemyam:UnitEnteredLos(unitID, ENEMY, ALLY, world.ids[name])
	end

	local function gone(unitID, isEnemy)
		if isEnemy then
			enemyam:UnitDead(world:engineUnit(unitID))
		end
		world.units[unitID] = nil
		alliesam:Update()
		alliesam:Update()
	end

	local function states(i) -- the state in G, A, S and W
		local list = {}
		for n, class in ipairs(LAYERS) do
			list[n] = territoryam:TerritoryAt(class, i)
		end
		return list
	end

	local function counts(class)
		return {
			territoryam:Count(class, "neutral"),
			territoryam:Count(class, "ours"),
			territoryam:Count(class, "enemy"),
			territoryam:Count(class, "contested"),
		}
	end

	local function hostile(i)
		return { territoryam:IsHostile("G", i), territoryam:IsHostile("A", i) }
	end

	-- every cell again, from COVER and THREAT_STATIC: the dense state and the counts must say the same
	local function assertFromScratch()
		for _, class in ipairs(LAYERS) do
			local count = { 0, 0, 0, 0 }
			for i = 1, world.grid.gridArea do
				local code = territoryam:stateOf(class, i)
				count[code] = count[code] + 1
				assert.equal(code, territoryam.STATE[class]:Get(i), class .. " " .. i)
			end
			assert.same(count, counts(class), class)
		end
	end

	it("is an ally module named territoryam, without Update", function()
		assert.same(
			{ "TerritoryAM", "territoryam", "ally" },
			{ territoryam:Name(), territoryam:internalName(), territoryam:Scope() }
		)
		assert.equal(world.grid.Update, territoryam.Update) -- the one of AIBase
	end)

	it("is neutral everywhere without turrets", function()
		assert.same({ "neutral", "neutral", "neutral", "neutral" }, states(LAND))
		assert.same({ 12, 0, 0, 0 }, counts("G"))
		assertFromScratch()
	end)

	it("has another version only in the classes where a cell changes", function()
		ours(10, "turret", LAND)
		local first = { territoryam.VERSION.G, territoryam.VERSION.W, territoryam.VERSION.A }
		ours(11, "turret", LAND)
		assert.same(first, { territoryam.VERSION.G, territoryam.VERSION.W, territoryam.VERSION.A })
		assert.same({ true, true, 0 }, { first[1] > 0, first[2] > 0, first[3] })
		gone(11)
		gone(10)
		assert.is_true(territoryam.VERSION.G > first[1])
	end)

	it("is ours where only our turrets reach, in the classes they hit", function()
		ours(10, "turret", LAND)

		assert.same({ "ours", "neutral", "neutral", "ours" }, states(LAND))
		assert.same({ "neutral", "neutral", "neutral", "neutral" }, states(DEEP))
		assert.same({ { false, false }, { false, false } }, { hostile(LAND), hostile(DEEP) })
		assert.same({ 6, 6, 0, 0 }, counts("G"))
		assert.same({ 12, 0, 0, 0 }, counts("A"))
		assertFromScratch()
	end)

	it("is the enemy's where only the turrets of the enemy reach", function()
		theirs(20, "flak", DEEP)

		assert.same({ "neutral", "enemy", "neutral", "neutral" }, states(LAND + 1))
		assert.same({ false, true }, hostile(LAND + 1))
		assert.same({ 12, 0, 0, 0 }, counts("G"))
		assert.equal(12, counts("A")[3])
		assertFromScratch()
	end)

	it("is contested where both reach, and each side's again where one is gone", function()
		ours(10, "turret", LAND)
		theirs(20, "turret", world.grid:GridToIndex(2, 1))
		assert.same({ "contested", "neutral", "neutral", "contested" }, states(LAND))
		assert.same({ true, false }, hostile(LAND))
		assert.same({ "enemy", "neutral", "neutral", "enemy" }, states(world.grid:GridToIndex(4, 1)))
		assert.same({ "ours", "neutral", "neutral", "ours" }, states(world.grid:GridToIndex(1, 3)))
		assertFromScratch()

		gone(20, true)
		assert.same({ "ours", "neutral", "neutral", "ours" }, states(LAND))
		assert.same({ 6, 6, 0, 0 }, counts("G"))
		assertFromScratch()

		theirs(21, "turret", DEEP)
		gone(10)
		assert.same({ "neutral", "neutral", "neutral", "neutral" }, states(LAND))
		assert.same({ "enemy", "neutral", "neutral", "enemy" }, states(DEEP))
		assertFromScratch()
	end)

	it("is neutral again in the cells that a turret leaves, and does not count the mobile ones", function()
		ours(10, "turret", LAND)
		theirs(20, "flak", 6)
		theirs(21, "torpedoes", DEEP)
		assertFromScratch()

		gone(10)
		gone(20, true)
		gone(21, true)
		assert.same({ 12, 0, 0, 0 }, counts("G"))
		assert.same({ 12, 0, 0, 0 }, counts("A"))
		assert.same({ 12, 0, 0, 0 }, counts("S"))
		assert.same({ 12, 0, 0, 0 }, counts("W"))

		world:place(30, "tank", ENEMY, LAND)
		enemyam:UnitEnteredLos(30, ENEMY, ALLY, world.ids.tank)
		enemyam:Update()
		assert.same({ "neutral", "neutral", "neutral", "neutral" }, states(LAND))
		assertFromScratch()
	end)

	it("draws only when asked, a class, with a colour for every state and a label only off neutral", function()
		ours(10, "turret", LAND)
		assert.same({}, world.drawings)

		territoryam.drawDebug = true
		territoryam.drawLayer = "W"
		theirs(20, "turret", world.grid:GridToIndex(2, 1))
		assert.same({ "EraseAll", 2 }, world.drawings[1])
		assert.equal(1 + 12, #world.drawings)
		local labels, neutral = {}, 0
		for n = 2, #world.drawings do
			local label = world.drawings[n][5] ---@type string?
			if label then
				labels[label] = world.drawings[n][4]
			else
				neutral = neutral + 1
				assert.same({ 1, 1, 1, 0.3 }, world.drawings[n][4])
			end
		end
		assert.same({ 1, 1, 0, 0.3 }, labels["W contested"])
		assert.same({ 1, 0, 0, 0.3 }, labels["W enemy"])
		assert.same({ 0, 1, 0, 0.3 }, labels["W ours"])
		assert.is_nil(labels["W neutral"])
		assert.is_true(neutral > 0)
	end)
end)
