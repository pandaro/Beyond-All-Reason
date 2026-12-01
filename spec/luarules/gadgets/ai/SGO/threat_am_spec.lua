---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ALLY, ENEMY = SgoAlly.ALLY, SgoAlly.ENEMY_TEAM
local LAND, DEEP, SHALLOW = SgoAlly.LAND, SgoAlly.DEEP, SgoAlly.SHALLOW
local LAYERS = { "G", "A", "S" }

describe("SGO ThreatAM", function()
	local threatam ---@type table
	local enemyam ---@type table
	local world ---@type table

	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM")
		threatam = SgoAlly.add(world, "threat_am", "ThreatAM")
	end)

	local function unitOf(name)
		return world.DEFS[world.ids[name]]
	end

	-- an enemy seen, through the events of EnemyAM
	local function seen(unitID, name, i)
		world:place(unitID, name, ENEMY, i)
		enemyam:UnitEnteredLos(unitID, ENEMY, ALLY, world.ids[name])
	end

	local function dead(unitID)
		enemyam:UnitDead(world:engineUnit(unitID))
	end

	-- a round: EnemyAM counts, then a turn for every layer
	local function round()
		enemyam:Update()
		for _ = 1, 3 do
			threatam:Update()
		end
	end

	local function values(THREAT) -- a copy of its three layers
		local copy = {}
		for _, layer in ipairs(LAYERS) do
			copy[layer] = { unpack(THREAT[layer].VALUES) }
		end
		return copy
	end

	-- the dense layers that a Spread for every unit would give: { name, cell } ...
	local function spreadOneByOne(list)
		local THREAT = {}
		for _, layer in ipairs(LAYERS) do
			THREAT[layer] = world.grid:NewDense()
			for _, unit in ipairs(list) do
				local UNIT = unitOf(unit[1])
				if UNIT.RANGE[layer] > 0 then
					local range = math.ceil(UNIT.RANGE[layer] / 256)
					world.grid:Spread(THREAT[layer], unit[2], UNIT.metalCost, range, 1)
				end
			end
		end
		return values(THREAT)
	end

	local function at(THREAT, i)
		return SgoAlly.gas({ G = THREAT.G:Get(i), A = THREAT.A:Get(i), S = THREAT.S:Get(i) })
	end

	it("is an ally module named threatam", function()
		assert.same({ "ThreatAM", "threatam", "ally" }, { threatam:Name(), threatam:internalName(), threatam:Scope() })
	end)

	describe("THREAT_STATIC", function()
		it("has the metal of a building everywhere in its range, in the layers it hits", function()
			seen(20, "turret", LAND) -- range 500: 2 cells

			assert.same({ 300, 0, 0 }, at(threatam.THREAT_STATIC, LAND))
			assert.same({ 300, 0, 0 }, at(threatam.THREAT_STATIC, world.grid:GridToIndex(3, 1)))
			assert.same({ 300, 0, 0 }, at(threatam.THREAT_STATIC, world.grid:GridToIndex(2, 2)))
			assert.same({ 0, 0, 0 }, at(threatam.THREAT_STATIC, world.grid:GridToIndex(4, 1)))
			assert.same({ 0, 0, 0 }, at(threatam.THREAT_STATIC, world.grid:GridToIndex(3, 2)))
			assert.same(spreadOneByOne({ { "turret", LAND } }), values(threatam.THREAT_STATIC))
		end)

		it("adds every building to the others, and an unarmed one adds nothing", function()
			local list = { { "turret", LAND }, { "flak", 6 }, { "torpedoes", DEEP }, { "turret", 6 }, { "lab", 5 } }
			for unitID, unit in ipairs(list) do
				seen(unitID, unit[1], unit[2])
			end

			assert.same(spreadOneByOne(list), values(threatam.THREAT_STATIC))
			assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))
		end)

		it("is as before a building that died, and 0 when all of them did", function()
			seen(20, "turret", LAND)
			seen(21, "flak", 6)
			local before = values(threatam.THREAT_STATIC)
			seen(22, "turret", 6)
			seen(23, "torpedoes", 6)
			dead(22)
			dead(23)
			assert.same(before, values(threatam.THREAT_STATIC))

			dead(20)
			dead(21)
			assert.same(spreadOneByOne({}), values(threatam.THREAT_STATIC))
		end)

		it("takes back to 0 what the floats leave", function()
			local TURRET = unitOf("turret")
			TURRET.THREAT.G = 0.1
			for unitID = 1, 12 do
				seen(unitID, "turret", unitID)
			end
			threatam.THREAT_STATIC.G:Add(6, 0.3)
			threatam.THREAT_STATIC.G:Add(7, -0.3)
			for unitID = 1, 12 do
				dead(unitID)
			end

			assert.same(spreadOneByOne({}), values(threatam.THREAT_STATIC))
		end)
	end)

	describe("THREAT_MOBILE", function()
		local MIXED = {}
		for n, name in ipairs({ "tank", "tank", "ship", "commander", "con", "plane", "sub", "tank", "ship", "hover" }) do
			for k = 0, 2 do
				MIXED[#MIXED + 1] = { name, (n * 5 + k * k * 3) % 12 + 1 }
			end
		end

		it("is the sum of a Spread for every unit, with one for every cell, layer and range", function()
			for unitID, unit in ipairs(MIXED) do
				seen(unitID, unit[1], unit[2])
			end
			local spreads, done = 0, {}
			for _, unit in ipairs(MIXED) do
				local UNIT = unitOf(unit[1])
				for _, layer in ipairs(LAYERS) do
					local key = layer .. math.ceil(UNIT.RANGE[layer] / 256) .. "-" .. unit[2]
					if UNIT.RANGE[layer] > 0 and not done[key] then
						done[key] = true
						spreads = spreads + 1
					end
				end
			end
			local gridSpread, calls = world.grid.Spread, 0
			world.grid.Spread = function(...)
				calls = calls + 1
				return gridSpread(...)
			end
			round()
			world.grid.Spread = nil

			assert.same(spreadOneByOne(MIXED), values(threatam.THREAT_MOBILE))
			assert.same(spreadOneByOne({}), values(threatam.THREAT_STATIC))
			assert.is_true(spreads < #MIXED)
			assert.equal(spreads, calls)
		end)

		it("starts again every round: what moved or died leaves nothing behind", function()
			for unitID, unit in ipairs(MIXED) do
				seen(unitID, unit[1], unit[2])
			end
			round()
			round()
			assert.same(spreadOneByOne(MIXED), values(threatam.THREAT_MOBILE))

			for unitID = 2, #MIXED do
				dead(unitID)
			end
			world:place(1, "tank", ENEMY, 5)
			round()
			assert.same(spreadOneByOne({ { "tank", 5 } }), values(threatam.THREAT_MOBILE))

			dead(1)
			round()
			assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))
		end)

		it("makes again one layer a turn, S, G and then A, of the units there were at the first", function()
			seen(10, "commander", 6)
			seen(11, "plane", 6)
			unitOf("plane").RANGE, unitOf("plane").THREAT = { G = 0, A = 300, S = 0 }, { G = 0, A = 80, S = 0 }
			enemyam:Update()

			threatam:Update()
			assert.same({ 0, 0, 2700 }, at(threatam.THREAT_MOBILE, 6))
			seen(12, "tank", 6)
			enemyam:Update()
			threatam:Update()
			assert.same({ 2700, 0, 2700 }, at(threatam.THREAT_MOBILE, 6))
			threatam:Update()
			assert.same({ 2700, 80, 2700 }, at(threatam.THREAT_MOBILE, 6))

			round()
			assert.same({ 2800, 80, 2700 }, at(threatam.THREAT_MOBILE, 6))
		end)

		it("touches only the cells of the last round", function()
			seen(10, "tank", LAND) -- range 300: 2 cells
			round()
			local G = threatam.THREAT_MOBILE.G
			local set, cells = G.Set, {}
			G.Set = function(layer, i, value)
				cells[#cells + 1] = i
				set(layer, i, value)
			end
			round()
			G.Set = nil

			table.sort(cells)
			assert.same({ 1, 2, 3, 4, 5, 7 }, cells)
			assert.equal(6, #threatam.TOUCHED.G)
			assert.same({}, threatam.GROUPS.G[1].CELLS)
		end)

		it("takes a dot of the radar for the guess of EnemyAM, in its layer, with a range of 3 cells", function()
			world.frame = 1800
			world:place(10, "tank", ENEMY, LAND, 61)
			enemyam:UnitEnteredRadar(10, ENEMY)
			round()

			assert.same({ 0, 50, 0 }, at(threatam.THREAT_MOBILE, LAND))
			assert.same({ 0, 50, 0 }, at(threatam.THREAT_MOBILE, world.grid:GridToIndex(4, 1)))
			assert.same({ 0, 0, 0 }, at(threatam.THREAT_MOBILE, world.grid:GridToIndex(4, 2)))
		end)

		it("takes what EnemyAM has not counted yet, or out of the map, for nothing", function()
			seen(10, "tank", LAND)
			for _ = 1, 3 do
				threatam:Update()
			end
			assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))

			round()
			world.units[10].x = -50
			round()
			assert.same(spreadOneByOne({}), values(threatam.THREAT_MOBILE))
		end)
	end)

	describe("ThreatFor", function()
		before_each(function()
			for n, layer in ipairs(LAYERS) do
				for i = 1, 12 do
					threatam.THREAT_STATIC[layer]:Set(i, 10 ^ (n - 1))
					threatam.THREAT_MOBILE[layer]:Set(i, 2 * 10 ^ (n - 1))
				end
			end
		end)

		local G, A, S = 3, 30, 300 -- static and mobile

		local function threatFor(name, i)
			return threatam:ThreatFor(unitOf(name), i)
		end

		it("gives a plane what hits the air, and a submarine what hits the submerged", function()
			assert.same({ A, A }, { threatFor("plane", LAND), threatFor("plane", DEEP) })
			assert.equal(S, threatFor("sub", DEEP))
		end)

		it("gives an amphibious unit or a building of layer X what its water says", function()
			for _, name in ipairs({ "amphibious", "commander", "mex" }) do
				assert.same({ G, G, S }, { threatFor(name, LAND), threatFor(name, SHALLOW), threatFor(name, DEEP) })
			end
		end)

		it("gives a ship the torpedoes too", function()
			assert.same({ G + S, G + S }, { threatFor("ship", DEEP), threatFor("ship", SHALLOW) })
		end)

		it("gives everything else what hits the surface, a hover too", function()
			for _, name in ipairs({ "hover", "tank", "con", "turret", "lab" }) do
				assert.same({ G, G }, { threatFor(name, LAND), threatFor(name, DEEP) })
			end
		end)
	end)

	it("draws only when asked, once a round, the cells with threat", function()
		seen(10, "tank", LAND)
		seen(20, "torpedoes", DEEP)
		round()
		assert.same({}, world.drawings)

		threatam.drawDebug = true
		round()
		assert.same({ "EraseAll", 15 }, world.drawings[1])
		assert.equal(1 + 6 + 3, #world.drawings)
		for n = 2, #world.drawings do
			assert.equal(15, world.drawings[n][7])
		end
	end)
end)
