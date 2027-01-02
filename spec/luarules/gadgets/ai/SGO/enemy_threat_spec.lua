---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ALLY, ENEMY = SgoAlly.ALLY, SgoAlly.ENEMY_TEAM
local LAND, DEEP, SHALLOW = SgoAlly.LAND, SgoAlly.DEEP, SgoAlly.SHALLOW
local LAYERS = { "G", "A", "S", "W" }

describe("SGO EnemyAM, the threat", function()
	local enemyam ---@type table
	local world ---@type table

	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM")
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
		for _ = 1, 4 do
			enemyam:threatStep()
		end
	end

	local function values(THREAT) -- a copy of its four layers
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
		return SgoAlly.gasw({ G = THREAT.G:Get(i), A = THREAT.A:Get(i), S = THREAT.S:Get(i), W = THREAT.W:Get(i) })
	end

	it("tells apart the fire of the buildings under way in our sight (order 136)", function()
		assert.is_nil(enemyam:YardFire())
		seen(20, "turret", LAND)
		assert.is_nil(enemyam:YardFire())
		local before = enemyam.THREAT_STATIC.G:Get(LAND)
		seen(21, "turret", LAND)
		world.units[21].nanoframe = true
		local whole = enemyam.THREAT_STATIC.G:Get(LAND)
		assert.is_true(before > 0)
		assert.equal(whole - before, enemyam:YardFire():Get(LAND))
		assert.equal(whole - before, enemyam:YardFire():Get(LAND)) -- made again, not added
		assert.equal(whole, enemyam.THREAT_STATIC.G:Get(LAND))
		world.units[21].hidden = true
		assert.is_nil(enemyam:YardFire())
	end)

	-- order 157, item 12
	describe("RoadCosts, kept while the threat does not change", function()
		local TYPES = { "tank", "con", "commander", "hover", "ship", "sub", "amphibious", "plane", "torpedoes" }

		before_each(function()
			unitOf("hover").floats, unitOf("plane").mtype = true, "air"
			world.inLos = function()
				return world.lit == true
			end
		end)

		local function same(event) -- of every type what is made from nothing, asked twice
			for _ = 1, 2 do
				for _, name in ipairs(TYPES) do
					local again = setmetatable({ ROAD_COSTS = {} }, { __index = enemyam })
					local NEW = again:RoadCosts(unitOf(name))
					assert.same(NEW.VALUES, enemyam:RoadCosts(unitOf(name)).VALUES, event .. ": " .. name)
				end
			end
		end

		local function lost(unitID)
			enemyam:UnitLeftLos(unitID, ENEMY, ALLY, world.ids[world.units[unitID].name])
		end

		it("is what is made from nothing, after every thing that changes it", function()
			for _, air in ipairs({ false, true }) do
				world.env.AirSwitch.ON = air
				same("the start")
				seen(20, "turret", LAND)
				same("a tower")
				seen(21, "flak", 5)
				same("a tower against the air")
				seen(22, "torpedoes", DEEP)
				same("one in the water")
				dead(21)
				same("a tower dead")
				seen(30, "tank", 6)
				seen(31, "fighter", 7)
				seen(32, "ship", DEEP)
				same("the mobile ones, not counted yet")
				enemyam:Update()
				for step = 1, 5 do
					enemyam:threatStep()
					same("step " .. step)
				end
				world:place(30, "tank", ENEMY, LAND)
				round()
				same("one that moved")
				lost(30)
				same("one lost")
				enemyam:Update()
				same("in the memory")
				seen(30, "tank", LAND)
				same("out of it")
				lost(30)
				same("in it again")
				enemyam:Update()
				lost(32)
				enemyam:Update()
				same("a ship in the memory")
				world.lit = true
				enemyam:Update()
				same("their places seen empty")
				world.lit = false
				seen(30, "tank", 3)
				same("seen again")
				for _, unitID in ipairs({ 20, 22, 30, 31, 32 }) do
					dead(unitID)
					same("dead " .. unitID)
				end
				round()
				same("nobody")
			end
			world.env.AirSwitch.ON = false
		end)

		it("is made once for the types of a kind, and not again in another frame", function()
			seen(20, "turret", LAND)
			local read, ThreatLayerAt = 0, world.env.Toolbox.ThreatLayerAt
			world.env.Toolbox.ThreatLayerAt = function(...)
				read = read + 1
				return ThreatLayerAt(...)
			end
			finally(function()
				world.env.Toolbox.ThreatLayerAt = ThreatLayerAt
			end)
			enemyam:RoadCosts(unitOf("tank"))
			assert.equal(world.grid.gridArea, read)
			world.frame = 100
			enemyam:RoadCosts(unitOf("con"))
			round() -- no mobile enemy: nothing changed
			enemyam:RoadCosts(unitOf("tank"))
			assert.equal(world.grid.gridArea, read)
			enemyam:RoadCosts(unitOf("ship"))
			assert.equal(2 * world.grid.gridArea, read)
			dead(20)
			enemyam:RoadCosts(unitOf("tank"))
			assert.equal(3 * world.grid.gridArea, read)
		end)
	end)

	it("does a step every Schedule.STEP frames, whatever the period of its turns", function()
		assert.equal(57, world.env.Schedule.STEP) -- a turn of the 8v8 before the calendar
		local stepsAt = SgoAlly.stepsAt
		assert.same({ 1, 1, 1 }, stepsAt(world, enemyam, { 0, 57, 114 }, "threatStep", "UpdateThreat")) -- the 8v8 before the calendar: as then
		assert.same(
			{ 0, 0, 0, 1, 0, 0, 0, 1 },
			stepsAt(world, enemyam, { 129, 144, 159, 174, 189, 204, 219, 234 }, "threatStep", "UpdateThreat")
		)
		assert.same({ 2, 3, 3 }, stepsAt(world, enemyam, { 384, 534, 684 }, "threatStep", "UpdateThreat")) -- every 150 frames
	end)

	describe("THREAT_STATIC", function()
		it("has the metal of a building everywhere in its range, in the layers it hits", function()
			seen(20, "turret", LAND) -- range 500: 2 cells

			assert.same({ 300, 0, 0, 300 }, at(enemyam.THREAT_STATIC, LAND))
			assert.same({ 300, 0, 0, 300 }, at(enemyam.THREAT_STATIC, world.grid:GridToIndex(3, 1)))
			assert.same({ 300, 0, 0, 300 }, at(enemyam.THREAT_STATIC, world.grid:GridToIndex(2, 2)))
			assert.same({ 0, 0, 0, 0 }, at(enemyam.THREAT_STATIC, world.grid:GridToIndex(4, 1)))
			assert.same({ 0, 0, 0, 0 }, at(enemyam.THREAT_STATIC, world.grid:GridToIndex(3, 2)))
			assert.same(spreadOneByOne({ { "turret", LAND } }), values(enemyam.THREAT_STATIC))
		end)

		it(
			"TowerOver: the closest building seen that covers the cell on the ground, until it dies (order 95)",
			function()
				local grid = world.grid
				local FAR, NEAR, EDGE = LAND, grid:GridToIndex(2, 1), grid:GridToIndex(4, 1)
				local function over(i, away)
					local POS, AWAY = grid.CELLS[i].POS, away and grid.CELLS[away].POS or {}
					local TOWER = enemyam:TowerOver(POS.x, POS.z, AWAY.x, AWAY.z)
					return TOWER and TOWER.id
				end
				seen(20, "turret", FAR)
				seen(21, "turret", NEAR)
				seen(22, "flak", EDGE)
				seen(23, "mex", EDGE)
				assert.same({ 20, 21, 21 }, { over(FAR), over(NEAR), over(EDGE) })
				for i = 1, grid.gridArea do -- as THREAT_STATIC says
					assert.equal(enemyam.THREAT_STATIC.G:Get(i) > 0, over(i) ~= nil)
				end
				assert.equal(20, over(NEAR, EDGE)) -- the closest covers EDGE too: the other
				assert.is_nil(over(EDGE, NEAR))
				dead(21)
				assert.is_nil(over(EDGE))
				assert.is_nil(enemyam:TowerOver(-100, -100))
			end
		)

		describe("TowersAt", function()
			local function towersAt(i, name)
				local POS = world.grid.CELLS[i].POS
				return enemyam:TowersAt(POS.x, POS.z, name and unitOf(name))
			end

			it("the metal of the towers that cover the cell on the ground, where TowerOver finds one", function()
				local grid = world.grid
				local EDGE, OUT = grid:GridToIndex(3, 1), grid:GridToIndex(4, 1)
				seen(20, "turret", LAND) -- 2 cells
				seen(21, "flak", OUT)
				assert.same({ 300, 300, 0 }, { towersAt(LAND), towersAt(EDGE), towersAt(OUT) })
				seen(22, "turret", OUT)
				assert.same({ 300, 600, 300 }, { towersAt(LAND), towersAt(EDGE), towersAt(OUT) })
				for i = 1, grid.gridArea do
					local POS = grid.CELLS[i].POS
					assert.equal(towersAt(i) > 0, enemyam:TowerOver(POS.x, POS.z) ~= nil)
				end
				dead(20)
				dead(22)
				assert.same({ 0, 0, 0 }, { towersAt(LAND), towersAt(EDGE), towersAt(OUT) })
			end)

			it("for a type, in the layer it is in there; no mobile enemy; 0 out of the map", function()
				seen(20, "torpedoes", DEEP)
				seen(21, "tank", DEEP)
				round()
				assert.same({ 180, 180, 0 }, { towersAt(DEEP, "ship"), towersAt(DEEP, "sub"), towersAt(DEEP, "tank") })
				assert.equal(0, towersAt(DEEP)) -- without a type, on the ground
				assert.same({ 0, 0 }, { enemyam:TowersAt(-100, -100), enemyam:TowersAt(-100, -100, unitOf("ship")) })
			end)
		end)

		-- order 138, 4 (pandaro): the true range and a tenth, from where the tower stands, for all who ask
		describe("the true range", function()
			-- a building seen dx elmos to the right of the centre of its cell
			local function off(unitID, name, i, dx)
				world:place(unitID, name, ENEMY, i)
				world.units[unitID].x = world.units[unitID].x + dx
				enemyam:UnitEnteredLos(unitID, ENEMY, ALLY, world.ids[name])
			end

			-- what each of the ones that ask says of the cell i
			local function asked(i)
				local TANK, POS = unitOf("tank"), world.grid.CELLS[i].POS
				local FIRE, TOWER = enemyam:YardFire(), enemyam:TowerOver(POS.x, POS.z)
				world.frame = world.frame + 1
				return {
					enemyam:ThreatFor(TANK, i),
					enemyam:TowersAt(POS.x, POS.z),
					enemyam:TowersAt(POS.x, POS.z, TANK),
					enemyam:RoadCosts(TANK):Get(i),
					FIRE and FIRE:Get(i) or 0,
					TOWER and 300 or 0,
				}
			end

			it("holds the centre of the cell or not, for all who ask alike", function()
				local EDGE = world.grid:GridToIndex(3, 1) -- 512 from the centre of LAND
				local ALL, NONE = { 300, 300, 300, 300, 300, 300 }, { 0, 0, 0, 0, 0, 0 }
				off(20, "turret", LAND, -38) -- 500 and a tenth: 550
				world.units[20].nanoframe = true
				assert.same({ ALL, ALL }, { asked(LAND), asked(EDGE) })
				off(21, "turret", LAND, -39)
				world.units[21].nanoframe = true
				dead(20)
				assert.same({ ALL, NONE }, { asked(LAND), asked(EDGE) })
				dead(21)
				assert.same(NONE, asked(LAND))
			end)

			it("on every layer: added and taken away in any order, all is at 0 and ControlAM knows", function()
				local OFF = { turret = 90, flak = -70, torpedoes = 45 }
				local TURNED = { G = {}, A = {}, S = {}, W = {} }
				local changed = world.ally.controlam.Changed
				world.ally.controlam.Changed = function(self, CHANGED)
					for _, layer in ipairs(LAYERS) do
						for _, i in ipairs(CHANGED[layer]) do
							TURNED[layer][i] = not TURNED[layer][i] or nil
							assert.equal(TURNED[layer][i] == true, enemyam.THREAT_STATIC[layer]:Get(i) > 0)
						end
					end
					changed(self, CHANGED)
				end
				local id = 20
				for name, dx in pairs(OFF) do
					for i = 1, world.grid.gridArea, 5 do
						id = id + 1
						off(id, name, i, dx)
					end
				end
				for _, layer in ipairs(LAYERS) do
					for i = 1, world.grid.gridArea do
						assert.equal(TURNED[layer][i] == true, enemyam.THREAT_STATIC[layer]:Get(i) > 0)
					end
				end
				for n = 0, id - 21 do
					dead(21 + (n * 7) % (id - 20))
				end
				assert.same(spreadOneByOne({}), values(enemyam.THREAT_STATIC))
				assert.same({ G = {}, A = {}, S = {}, W = {} }, TURNED)
			end)

			it("a mobile enemy goes by whole cells", function()
				seen(20, "tank", LAND) -- 300, the centre at 512
				round()
				assert.is_true(enemyam:ThreatFor(unitOf("tank"), world.grid:GridToIndex(3, 1)) > 0)
			end)
		end)

		it("TowerMayCover: a tower known, or a dot that never moved within the range of the light tower", function()
			world.ally.armygm.UNITS.armllt = { RANGE = { G = 430 } }
			world.ally.armygm.UNITS.corllt = { RANGE = { G = 435 } }
			local POS = world.grid.CELLS[LAND].POS
			local function may(dx)
				return enemyam:TowerMayCover(POS.x + dx, POS.z, unitOf("tank"))
			end
			assert.is_false(may(0))
			world.frame = 1800
			world:place(10, "mex", ENEMY, LAND)
			enemyam:UnitEnteredRadar(10, ENEMY)
			round()
			assert.equal(10, enemyam.UNKNOWN_STATIC[1].id)
			assert.same({ true, true, false }, { may(0), may(430), may(431) }) -- not UNKNOWN_RANGE, 600
			seen(10, "mex", LAND) -- it is no tower
			assert.is_false(may(0))
			seen(20, "turret", LAND) -- its own range
			assert.same({ true, false }, { may(431), may(700) }) -- the centres at 512 and 768
		end)

		it("has the torpedoes in S and W, and the depth charges only in S", function()
			seen(20, "torpedoes", LAND)
			assert.same({ 0, 0, 180, 180 }, at(enemyam.THREAT_STATIC, LAND))

			unitOf("charges").isImmobile = true
			seen(21, "charges", LAND)
			assert.same({ 0, 0, 1080, 180 }, at(enemyam.THREAT_STATIC, LAND))
		end)

		it("tells ControlAM the cells that come to or go back to 0, by layer, and only those", function()
			local function sorted(list)
				table.sort(list)
				return list
			end
			local cells = { 1, 2, 3, 4, 5, 7 }
			seen(20, "turret", LAND)
			seen(21, "turret", LAND)
			dead(20)
			dead(21)

			assert.equal(4, #world.changed)
			assert.same(
				{ cells, {}, {}, cells },
				{ sorted(world.changed[1].G), world.changed[1].A, world.changed[1].S, sorted(world.changed[1].W) }
			)
			assert.same(
				{ {}, {}, {}, {} },
				{ world.changed[2].G, world.changed[2].W, world.changed[3].G, world.changed[3].W }
			)
			assert.same({ cells, cells }, { sorted(world.changed[4].G), sorted(world.changed[4].W) })
			assert.same({}, enemyam.THREAT_CHANGED.G)
		end)

		it("has a building that is being built, whole", function()
			seen(20, "turret", LAND)
			world.units[20].nanoframe = true
			world:place(21, "flak", ENEMY, LAND).nanoframe = true
			enemyam:UnitEnteredLos(21, ENEMY, ALLY, world.ids.flak)

			assert.same({ 300, 400, 0, 300 }, at(enemyam.THREAT_STATIC, LAND))
		end)

		it("adds every building to the others, and an unarmed one adds nothing", function()
			local list = { { "turret", LAND }, { "flak", 6 }, { "torpedoes", DEEP }, { "turret", 6 }, { "lab", 5 } }
			for unitID, unit in ipairs(list) do
				seen(unitID, unit[1], unit[2])
			end

			assert.same(spreadOneByOne(list), values(enemyam.THREAT_STATIC))
			assert.same(spreadOneByOne({}), values(enemyam.THREAT_MOBILE))
		end)

		it("is as before a building that died, and 0 when all of them did", function()
			seen(20, "turret", LAND)
			seen(21, "flak", 6)
			local before = values(enemyam.THREAT_STATIC)
			seen(22, "turret", 6)
			seen(23, "torpedoes", 6)
			dead(22)
			dead(23)
			assert.same(before, values(enemyam.THREAT_STATIC))

			dead(20)
			dead(21)
			assert.same(spreadOneByOne({}), values(enemyam.THREAT_STATIC))
		end)

		it("takes back to 0 what the floats leave", function()
			local TURRET = unitOf("turret")
			TURRET.THREAT.G = 0.1
			for unitID = 1, 12 do
				seen(unitID, "turret", unitID)
			end
			enemyam.THREAT_STATIC.G:Add(6, 0.3)
			enemyam.THREAT_STATIC.G:Add(7, -0.3)
			for unitID = 1, 12 do
				dead(unitID)
			end

			assert.same(spreadOneByOne({}), values(enemyam.THREAT_STATIC))
		end)
	end)

	describe("THREAT_MOBILE", function()
		local MIXED = {}
		for n, name in ipairs({ "tank", "tank", "ship", "commander", "con", "plane", "sub", "tank", "ship", "charges" }) do
			for k = 0, 2 do
				MIXED[#MIXED + 1] = { name, (n * 5 + k * k * 3) % 12 + 1 }
			end
		end

		it("is the sum of a Spread for every unit, with one for every cell, layer and range", function()
			for unitID, unit in ipairs(MIXED) do
				seen(unitID, unit[1], unit[2])
			end
			local hits, spreads, done = 0, 0, {}
			for _, unit in ipairs(MIXED) do
				local UNIT = unitOf(unit[1])
				for _, layer in ipairs(LAYERS) do
					local key = layer .. math.ceil(UNIT.RANGE[layer] / 256) .. "-" .. unit[2]
					hits = hits + (UNIT.RANGE[layer] > 0 and 1 or 0)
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

			assert.same(spreadOneByOne(MIXED), values(enemyam.THREAT_MOBILE))
			assert.same(spreadOneByOne({}), values(enemyam.THREAT_STATIC))
			assert.is_true(spreads < hits)
			assert.equal(spreads, calls)
		end)

		it("starts again every round: what moved or died leaves nothing behind", function()
			for unitID, unit in ipairs(MIXED) do
				seen(unitID, unit[1], unit[2])
			end
			round()
			round()
			assert.same(spreadOneByOne(MIXED), values(enemyam.THREAT_MOBILE))

			for unitID = 2, #MIXED do
				dead(unitID)
			end
			world:place(1, "tank", ENEMY, 5)
			round()
			assert.same(spreadOneByOne({ { "tank", 5 } }), values(enemyam.THREAT_MOBILE))

			dead(1)
			round()
			assert.same(spreadOneByOne({}), values(enemyam.THREAT_MOBILE))
		end)

		it("makes again one layer a turn, S, G, A and then W, of the units there were at the first", function()
			seen(10, "commander", 6)
			seen(11, "plane", 6)
			unitOf("plane").RANGE = { G = 0, A = 300, S = 0, W = 0 }
			unitOf("plane").THREAT = { G = 0, A = 80, S = 0, W = 0 }
			enemyam:Update()

			enemyam:threatStep()
			assert.same({ 0, 0, 2700, 0 }, at(enemyam.THREAT_MOBILE, 6))
			seen(12, "tank", 6)
			enemyam:Update()
			enemyam:threatStep()
			assert.same({ 2700, 0, 2700, 0 }, at(enemyam.THREAT_MOBILE, 6))
			enemyam:threatStep()
			assert.same({ 2700, 80, 2700, 0 }, at(enemyam.THREAT_MOBILE, 6))
			enemyam:threatStep()
			assert.same({ 2700, 80, 2700, 2700 }, at(enemyam.THREAT_MOBILE, 6))

			round()
			assert.same({ 2800, 80, 2700, 2800 }, at(enemyam.THREAT_MOBILE, 6))
		end)

		it("touches only the cells of the last round", function()
			seen(10, "tank", LAND) -- range 300: 2 cells
			round()
			local G, TOUCHED = enemyam.THREAT_MOBILE.G, enemyam.TOUCHED
			local set, cells = G.Set, {}
			G.Set = function(layer, i, value)
				cells[#cells + 1] = i
				set(layer, i, value)
			end
			round()
			G.Set = nil

			table.sort(cells)
			assert.same({ 1, 2, 3, 4, 5, 7 }, cells)
			assert.same({ 6, 0, 0, 6 }, { #TOUCHED.G, #TOUCHED.A, #TOUCHED.S, #TOUCHED.W })
			assert.same({}, enemyam.GROUPS.G[1].CELLS)
		end)

		it("has an enemy that hit a builder of ours out of the los and the radar, where it hit from", function()
			local damageam = SgoAlly.add(world, "damage_am", "DamageAM")
			world:place(10, "con", 1, LAND)
			world:place(30, "tank", ENEMY, 5)
			damageam:UnitDamaged(world:engineUnit(10), world:engineUnit(30), {
				paralyzer = false,
				Damage = function()
					return 50
				end,
				DamageType = function()
					return 4
				end,
			})
			round()
			assert.same(spreadOneByOne({ { "tank", 5 } }), values(enemyam.THREAT_MOBILE))
		end)

		it("takes a dot of the radar for the guess of EnemyAM, in its layer, with a range of 3 cells", function()
			world.frame = 1800
			world:place(10, "tank", ENEMY, LAND, 61)
			enemyam:UnitEnteredRadar(10, ENEMY)
			round()

			assert.same({ 0, 120, 0, 0 }, at(enemyam.THREAT_MOBILE, LAND))
			assert.same({ 0, 120, 0, 0 }, at(enemyam.THREAT_MOBILE, world.grid:GridToIndex(4, 1)))
			assert.same({ 0, 0, 0, 0 }, at(enemyam.THREAT_MOBILE, world.grid:GridToIndex(4, 2)))
		end)

		it(
			"takes a dot of the radar on the ground for G, on the water for W, under it for S and W, in the air for A",
			function()
				world.frame = 1800
				world.groundAt = function(x)
					return x > 3 * 256 and -50 or 10
				end
				local cases = { -- the cell, the height of the dot, the threat in it
					{ LAND, 10, { 120, 0, 0, 0 } },
					{ DEEP, -2, { 0, 0, 0, 120 } },
					{ SHALLOW, -40, { 0, 0, 120, 120 } },
					{ 5, 70, { 0, 120, 0, 0 } },
				}
				for unitID, case in ipairs(cases) do
					world:place(unitID, "tank", ENEMY, case[1], case[2])
					enemyam:UnitEnteredRadar(unitID, ENEMY)
					round()
					assert.same(case[3], at(enemyam.THREAT_MOBILE, case[1]), unitID)
					dead(unitID)
					round()
					assert.same(spreadOneByOne({}), values(enemyam.THREAT_MOBILE))
				end
			end
		)

		it("takes a dot that EnemyAM has not counted yet, or a unit out of the map, for nothing", function()
			world:place(11, "tank", ENEMY, LAND)
			enemyam:UnitEnteredRadar(11, ENEMY)
			for _ = 1, 4 do
				enemyam:threatStep()
			end
			assert.same(spreadOneByOne({}), values(enemyam.THREAT_MOBILE))

			dead(11)
			seen(10, "tank", LAND)
			round()
			world.units[10].x = -50
			round()
			assert.same(spreadOneByOne({}), values(enemyam.THREAT_MOBILE))
		end)
	end)

	describe("ThreatFor", function()
		before_each(function()
			for n, layer in ipairs(LAYERS) do
				for i = 1, 12 do
					enemyam.THREAT_STATIC[layer]:Set(i, 10 ^ (n - 1))
					enemyam.THREAT_MOBILE[layer]:Set(i, 2 * 10 ^ (n - 1))
				end
			end
		end)

		local G, A, S, W = 3, 30, 300, 3000 -- static and mobile

		local function threatFor(name, i)
			return enemyam:ThreatFor(unitOf(name), i)
		end

		it(
			"RoadCosts: the metal of the turrets that cover a cell, AVOID_COST where only mobiles shoot (order 33)",
			function()
				enemyam.THREAT_STATIC.G:Set(LAND, 300.7)
				enemyam:threatChanged()
				assert.equal(300, enemyam:RoadCosts(unitOf("tank")):Get(LAND))
				enemyam.THREAT_STATIC.G:Set(LAND, 0.4) -- what the floats leave: only the mobiles
				enemyam:threatChanged()
				assert.equal(enemyam.AVOID_COST, enemyam:RoadCosts(unitOf("con")):Get(LAND))
				enemyam.THREAT_MOBILE.G:Set(LAND, 0)
				enemyam:threatChanged()
				assert.equal(0, enemyam:RoadCosts(unitOf("commander")):Get(LAND))
			end
		)

		it("RoadCosts: AVOID_COST around an enemy remembered on the ground, not one seen gone (order 95)", function()
			local GONE = { id = 95, UNIT = unitOf("tank"), layer = "G", INDEX = LAND }
			enemyam.THREAT_MOBILE.G:Set(LAND, 0)
			enemyam.THREAT_STATIC.G:Set(LAND, 0)
			enemyam.MEMORY[95] = GONE
			enemyam:threatChanged()
			assert.equal(enemyam.AVOID_COST, enemyam:RoadCosts(unitOf("tank")):Get(LAND))
			GONE.out = true
			enemyam:threatChanged()
			assert.equal(0, enemyam:RoadCosts(unitOf("con")):Get(LAND))
		end)

		-- order 147 (pandaro)
		it("RoadCosts: for a plane around who is remembered and hits the air, not a tank", function()
			world.env.AirSwitch.ON = true
			unitOf("plane").mtype = "air"
			enemyam.THREAT_MOBILE.A:Set(LAND, 0)
			enemyam.THREAT_STATIC.A:Set(LAND, 0)
			local GONE = { id = 95, UNIT = { RANGE = { G = 300, A = 0 } }, layer = "G", INDEX = LAND }
			enemyam.MEMORY[95] = GONE
			assert.equal(0, enemyam:RoadCosts(unitOf("plane")):Get(LAND))
			GONE.UNIT.RANGE.A = 300
			enemyam:threatChanged()
			assert.equal(enemyam.AVOID_COST, enemyam:RoadCosts(unitOf("plane")):Get(LAND))
		end)

		it("gives a plane what hits the air, and a submarine what hits the submerged", function()
			assert.same({ A, A }, { threatFor("plane", LAND), threatFor("plane", DEEP) })
			assert.equal(S, threatFor("sub", DEEP))
		end)

		it("gives an amphibious unit or a building of layer X what its water says: none, shallow or deep", function()
			for _, name in ipairs({ "amphibious", "commander", "mex" }) do
				assert.same({ G, W, S }, { threatFor(name, LAND), threatFor(name, SHALLOW), threatFor(name, DEEP) })
			end
		end)

		it("gives a ship and a building that floats what hits the afloat, and nothing else", function()
			for _, name in ipairs({ "ship", "charges", "torpedoes" }) do
				assert.same({ W, W }, { threatFor(name, DEEP), threatFor(name, SHALLOW) })
			end
		end)

		it("gives everything else what hits the surface, a hover too", function()
			for _, name in ipairs({ "hover", "tank", "con", "turret", "lab" }) do
				local threats = { threatFor(name, LAND), threatFor(name, SHALLOW), threatFor(name, DEEP) }
				assert.same({ G, G, G }, threats)
			end
		end)

		it("gives a mobile unit that only goes in the water, not a ship, what hits the surface", function()
			unitOf("hover").needsWater = true
			assert.equal(G, threatFor("hover", DEEP))
		end)
	end)

	describe("how far they fire on the ground (order 95)", function()
		local function range(name)
			return enemyam.GroundRange({ x = 0, z = 0, UNIT = unitOf(name) })
		end

		it("GroundRange: of a mobile of the ground, or a dot of the radar", function()
			local TANK = unitOf("tank")
			assert.is_true(TANK.RANGE.G > 0)
			assert.equal(TANK.RANGE.G, range("tank"))
			assert.same({ 0, 0 }, { range("turret"), range("gunship") })
			assert.equal(0, enemyam.GroundRange({ UNIT = TANK })) -- nowhere
			assert.equal(enemyam.UNKNOWN_RANGE, enemyam.GroundRange({ x = 0, z = 0, layer = "G" }))
			assert.equal(0, enemyam.GroundRange({ x = 0, z = 0, layer = "A" }))
		end)

		it("BackDepth: the least at which none of them fires at a point, one behind the other too", function()
			local RANGE = enemyam.UNKNOWN_RANGE
			local LIST, XS, ZS = {}, { 1000, 1000 }, { 0, 100 }
			enemyam.LIST = LIST
			local function depth(cells)
				return enemyam:BackDepth(XS, ZS, cells or 1, 1, 0) -- the enemy is toward x
			end
			assert.equal(0, depth())
			LIST[1] = { x = 1000 + RANGE + 1, z = 0, layer = "G" }
			assert.equal(0, depth()) -- out of its range
			LIST[1].x = 1000 + RANGE - 200
			assert.equal(200, depth())
			LIST[2] = { x = 1000 - RANGE - 100, z = 0, layer = "G" } -- not at the line, but there
			assert.equal(2 * RANGE + 100, depth())
			LIST[2].x = 1000 - RANGE - 300 -- past it
			assert.equal(200, depth())
			LIST[2] = nil
			LIST[1].z = 100 -- the second point is the one ahead of it
			assert.is_true(depth() < 200)
			assert.equal(200, depth(2))
			assert.equal(0, depth(0))
			LIST[1].layer = "A"
			assert.equal(0, depth(2))
		end)

		-- one that fires from out of the sight goes from the list to the memory between two of its shots
		it("BackDepth, MobileMayFire: the same with it remembered, till its place is seen empty", function()
			local TANK = unitOf("tank")
			local ENEMY = { id = 95, UNIT = TANK, layer = "G", x = 1000 + TANK.RANGE.G - 200, z = 0 }
			local function reached()
				local depth = enemyam:BackDepth({ 1000 }, { 0 }, 1, 1, 0)
				return { depth, enemyam:MobileMayFire(1000, 0), enemyam:MobileMayFire(799, 0) }
			end
			enemyam.LIST = { ENEMY }
			assert.same({ 200, true, false }, reached())
			enemyam.LIST, enemyam.MEMORY[95] = {}, ENEMY
			assert.same({ 200, true, false }, reached())
			ENEMY.out = true
			assert.same({ 0, false, false }, reached())
		end)
	end)

	it("draws only when asked, in a layer of its own, the cells with threat", function()
		seen(10, "tank", LAND)
		seen(20, "torpedoes", DEEP)
		round()
		assert.same({}, world.drawings)

		enemyam.drawDebug = true
		enemyam.DRAW_LAYERS.enemies, enemyam.DRAW_LAYERS.threat = false, true
		enemyam:Update()
		assert.same({ "EraseAll", 3 }, world.drawings[1])
		assert.equal(1 + 6 + 3, #world.drawings)
		for n = 2, #world.drawings do
			assert.equal(3, world.drawings[n][7])
		end
		local labels = {}
		for n = 2, #world.drawings do
			labels[world.drawings[n][5]] = true
		end
		assert.is_true(labels[" mobile G100 A0 S0 W100"])
		assert.is_true(labels["static G0 A0 S180 W180 mobile G0 A0 S0 W0"])

		dead(10)
		dead(20)
		enemyam.THREAT_STATIC.W:Set(LAND, 7)
		round()
		world.drawings = {}
		enemyam:Update()
		assert.equal(1 + 1, #world.drawings)
	end)
end)
