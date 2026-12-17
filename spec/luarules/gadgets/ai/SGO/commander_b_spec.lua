---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 49: the commander, CommanderB (commander_b.lua): its steps, its point of the line, its flight; order 50: out of
-- the expansion
describe("SGO CommanderB (order 49)", function()
	local world ---@type table
	local builderstm ---@type table
	local buildingstm ---@type table
	local commander ---@type table
	local B ---@type table<integer, table>
	local MIDDLE ---@type table<integer, number>

	-- four spots: two near the start (384, 384), two far east
	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 500, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
		{ x = 900, y = 10, z = 500 },
	}

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		buildingstm, builderstm = SgoTeam.load(world)
		world.env.DebugGM.BLACKBOX = true
		local UNITS = world.ai.armygm.UNITS
		UNITS.armck.buildSpeed, UNITS.armack.buildSpeed, UNITS.armcom.buildSpeed = 90, 180, 300
		UNITS.armcom.metalCost = 1000
		buildingstm.areaSpots = 4
		local placementtm = world.ai.placementtm
		placementtm.SafeSpots = function(self) -- all four free and safe
			for n = 1, 4 do
				self.SAFE_LIST[n] = n
			end
			return 4
		end
		MIDDLE = {}
		buildingstm.Middle = function(_, i)
			return MIDDLE[i] or 0
		end
		SgoTeam.place(world, 10, "armcom", 1, 384, 384)
		commander = SgoTeam.behaviour(world, 10)
		commander.ready = true
		B = builderstm.BUILDERS
	end)

	local function lines(text) -- the lines of the black box with text
		local count = 0
		for _, line in ipairs(world.echoes) do
			count = count + (line:find(text, 1, true) and 1 or 0)
		end
		return count
	end

	describe("as expander", function()
		-- order 51: of the spots ahead of it (a shorter road to the centre of the lane) the closest; none, the closest
		local function wholeMap(X, Z) -- every cell in the lane, its centre (X, Z)
			buildingstm.areaMade = true
			for i = 1, world.grid.gridArea do
				buildingstm.LANE[i] = true
			end
			MIDDLE[cell(X, Z)] = 1
		end

		local function expands() -- the spot it takes
			world.ai.alliesam:Unpromise(10)
			assert.is_true(commander:expand())
			return commander.x .. "," .. commander.z
		end

		it("takes the closest spot ahead of it: ahead, aside and behind", function()
			world.units[10].x, world.units[10].z = 640, 384
			wholeMap(4, 2) -- the centre (896, 384), 256 from it: ahead only 4 (900, 500); 2 (500, 300) aside and closer
			assert.equal("900,500", expands())
		end)

		it("takes the closest spot with only spots behind it; one ahead before a closer one behind", function()
			world.units[10].x, world.units[10].z = 940, 600
			wholeMap(4, 3) -- the centre (896, 640), 59 from it: every spot behind; 4 the closest, 108 (3 117)
			assert.equal("900,500", expands())
			world.units[10].x, world.units[10].z = 420, 300
			MIDDLE[cell(4, 3)] = 0
			wholeMap(1, 1) -- the centre (128, 128), 339 from it: 1 (300, 300) ahead, 120 from it; 2 closer, behind
			assert.equal("300,300", expands())
		end)

		it("takes no spot with none free in its lane", function()
			buildingstm.areaMade = true
			buildingstm.LANE[cell(1, 4)] = true -- no spot there
			MIDDLE[cell(1, 4)] = 1
			assert.is_false(commander:expand())
		end)

		-- order 50: the lane the cells (4, 2) and (4, 3), its centre (4, 2): the spot 4 first, then 3
		local function eastLane()
			buildingstm.areaMade = true
			buildingstm.LANE[cell(4, 2)], buildingstm.LANE[cell(4, 3)], buildingstm.LANE[cell(4, 4)] = true, true, true
			MIDDLE[cell(4, 2)] = 1
		end

		it("finds an enemy tower ahead on its next extractor, or on the road to it", function()
			eastLane()
			world.threat[cell(4, 2)] = 85
			assert.is_false(commander:expand())
			assert.is_true(commander.towerAhead)
			world.threat[cell(4, 2)], commander.towerAhead = nil, false
			world.threat[cell(3, 2)] = 85 -- on the road, every road
			assert.is_false(commander:expand())
			assert.is_true(commander.towerAhead)
		end)

		it("goes on with an enemy tower in its lane not in the way", function()
			eastLane()
			world.threat[cell(4, 4)] = 85
			world.ai.enemyam.LIST[1] = { UNIT = world.DEFS[world.ids.armllt], x = 896, z = 896 }
			assert.is_true(commander:expand())
			assert.same({ false, 900, 500 }, { commander.towerAhead, commander.x, commander.z })
		end)

		it("passes to the next extractor at a mobile enemy on the first", function()
			eastLane()
			world.mobileThreat[cell(4, 2)] = 270
			world.ai.enemyam.LIST[1] = { UNIT = world.DEFS[world.ids.armwar], x = 900, z = 500 }
			assert.is_true(commander:expand())
			assert.same({ false, 1000, 700 }, { commander.towerAhead, commander.x, commander.z })
		end)

		it("takes only a spot of its lane", function()
			buildingstm.areaMade = true
			buildingstm.LANE[cell(4, 2)], buildingstm.LANE[cell(4, 3)] = true, true
			MIDDLE[cell(4, 2)] = 1
			assert.is_true(commander:expand())
			assert.same({ 900, 500 }, { commander.x, commander.z })
		end)
	end)

	describe("its steps", function()
		local upgrades ---@type integer

		before_each(function()
			upgrades = 0
			buildingstm.UpgradeCount = function()
				return upgrades
			end
			-- the jobs, made up: every one taken, but the extractors
			builderstm.tryGeo = function()
				return false
			end
			builderstm.tryMex = function()
				return false
			end
			commander.expand = function()
				return false
			end
			builderstm.frontNano = function()
				return false
			end
			for _, name in ipairs({ "staticJob", "frontTower", "intentJob", "tryMex2" }) do
				builderstm[name] = function(_, unit)
					unit:Clear()
					unit.job = name
					return true
				end
			end
			builderstm.nanoFirst = function()
				return false
			end
			world.ai.tactictm.RoleEnergy = function()
				return false
			end
			builderstm.needOf = function()
				return 0
			end
		end)

		local function out(unitID, name)
			SgoTeam.place(world, unitID, name or "armck", 1, 384, 384)
			local builder = SgoTeam.behaviour(world, unitID)
			builder:OwnerBuilt()
			return builder
		end

		local function dies(unitID)
			B[unitID]:OwnerDead()
			world.units[unitID] = nil
		end

		local function turn()
			world.frame = world.frame + 30
			commander:Turn(world.frame)
			return commander.step, commander.job == "follow" and commander.leaderID or 0
		end

		-- order 51
		it(
			"leaves the expansion when the third expander of level 1 comes out (order 57: 3, N if fewer); one dead after, it does not come back",
			function()
				for unitID = 21, 23 do -- eco, two expanders
					out(unitID)
				end
				assert.same({ 1, 0 }, { turn() })
				out(24) -- the third: the static next
				assert.same({ 2, 0 }, { turn() })
				assert.equal(1, lines("commander unit=10 step=2 name=static from=1 why=expanders leader=0"))
				out(25) -- the static of level 1: it helps it
				assert.same({ "static", 3, 25 }, { B[25].post, turn() })
				dies(22)
				assert.same({ 3, 25 }, { turn() })
			end
		)

		it("leaves the expansion for the static at an enemy tower ahead", function()
			out(21)
			commander.towerAhead = true
			assert.same({ 2, 0 }, { turn() })
			assert.same({ "staticJob" }, { commander.job })
			assert.equal(1, lines("why=tower leader=0"))
		end)

		it("goes up the six steps, and down when the one it follows dies", function()
			for unitID = 21, 24 do -- eco, three expanders: no static
				out(unitID)
			end
			commander.towerAhead = true
			assert.same({ 2, 0 }, { turn() })
			assert.equal(B[10], builderstm:leaderOf("static")) -- it is the static: helpers follow it
			out(25) -- the static of level 1
			assert.same({ 3, 25 }, { turn() })
			out(41, "armack") -- of level 2 the extractors
			assert.same({ 4, 41 }, { turn() })
			out(42, "armack") -- the eco
			out(43, "armack") -- the static
			assert.same({ 5, 43 }, { turn() })
			out(26) -- the second eco: more than 5 builders
			out(27)
			builderstm:follow(B[27], B[43]) -- 90 of 180
			assert.same({ 5, 43 }, { turn() })
			out(28)
			builderstm:follow(B[28], B[43]) -- 180, of level 1 only: it helps the eco
			assert.same({ 6, 42 }, { turn() })
			assert.equal(1, lines("step=6 name=t2eco from=5 why=up leader=42"))
			builderstm:release(B[28]) -- it stays while the two are there
			B[28]:Wait()
			assert.same({ 6, 42 }, { turn() })
			dies(42)
			assert.same({ 5, 43 }, { turn() })
			dies(43)
			assert.same({ 4, 41 }, { turn() })
			dies(41)
			assert.same({ 3, 25 }, { turn() })
			B[27].home, B[28].home = true, true -- no helper to take the static
			dies(25)
			assert.same({ 2, 0 }, { turn() })
			assert.equal("staticJob", commander.job)
		end)

		it("helps the eco of level 2 with a builder of level 2 among the helpers of the static", function()
			out(21)
			commander.towerAhead = true
			out(41, "armack")
			out(42, "armack")
			out(43, "armack")
			assert.same({ 5, 43 }, { turn() })
			out(44, "armack") -- a helper of level 2: 180
			builderstm:follow(B[44], B[43])
			assert.same({ 6, 42 }, { turn() })
		end)

		it("is a point of the line as expander or static, not when it helps nor dead", function()
			local alliesam = world.ai.alliesam
			out(21)
			turn()
			assert.same({ 384, 384 }, { alliesam.COMMANDER_X[SgoTeam.TEAM], alliesam.COMMANDER_Z[SgoTeam.TEAM] })
			local version = alliesam.commanderVersion
			world.units[10].x = 400 -- the same cell: no change
			turn()
			assert.equal(version, alliesam.commanderVersion)
			world.units[10].x = 700
			turn()
			assert.same({ 640, version + 1 }, { alliesam.COMMANDER_X[SgoTeam.TEAM], alliesam.commanderVersion })
			for unitID = 22, 26 do
				out(unitID)
			end
			commander.towerAhead = true
			turn() -- it helps the static
			assert.same({ 3, nil }, { commander.step, alliesam.COMMANDER_X[SgoTeam.TEAM] })
			B[26].home = true
			dies(25) -- no helper: it is the static
			turn()
			assert.same({ 2, 640 }, { commander.step, alliesam.COMMANDER_X[SgoTeam.TEAM] })
			commander:OwnerDead()
			assert.is_nil(alliesam.COMMANDER_X[SgoTeam.TEAM])
		end)

		it("writes its step in the line posts", function()
			out(21)
			assert.equal("expansion", builderstm:commanderText())
			commander.towerAhead = true
			turn()
			assert.equal("static", builderstm:commanderText())
		end)
	end)

	describe("its flight", function()
		local function enemies(count) -- count enemy armwar (270 of metal each) by it
			local LIST = world.ai.enemyam.LIST
			for n = 1, count do
				LIST[n] = { UNIT = world.DEFS[world.ids.armwar], x = 500, z = 384 }
			end
			for n = count + 1, #LIST do
				LIST[n] = nil
			end
		end

		local function flee(health)
			world.units[10].health = health
			world.frame = world.frame + 30
			builderstm:flee(world.frame)
			return commander.home
		end

		local function army(count) -- count armwar of ours (270 of metal each) by it
			local ALL = world.ai.alliesam.ALL
			for n = 1, count do
				SgoTeam.place(world, 800 + n, "armwar", 1, 450, 384)
				ALL[#ALL + 1] =
					{ id = 800 + n, team = SgoTeam.TEAM, UNIT = world.DEFS[world.ids.armwar], finished = true }
			end
		end

		-- order 51: as every builder, its metal not counted: only the army and the towers
		it("alone and whole it stays; alone and hit it flees at once", function()
			enemies(1) -- r 0
			assert.is_false(flee(100))
			assert.is_true(flee(99))
			assert.equal(1, lines("bflee unit=10 def=armcom event=leave health=0.99 to=home job=nil ratio=0.00"))
		end)

		it("with an army stronger it stays; with one weaker it flees by its health", function()
			enemies(2)
			army(4) -- 1080 over 540: r 2
			assert.is_false(flee(50))
			assert.is_false(flee(25))
			enemies(8) -- 1080 over 2160: r 0.5, 0.45 + its health
			assert.is_false(flee(60))
			assert.is_true(flee(50))
			assert.equal(1, lines("bflee unit=10 def=armcom event=leave health=0.50 to=home job=nil ratio=0.50"))
		end)

		it("flees under 20% of its health, with no enemy too", function()
			enemies(0)
			assert.is_false(flee(30))
			assert.is_true(flee(15))
			assert.equal(1, lines("event=leave health=0.15 to=home job=nil ratio=-1.00"))
		end)

		it("comes back with its health full, with the place it left still lost too", function()
			enemies(8)
			assert.is_true(flee(50))
			world.units[10].x, world.units[10].z = 128, 128 -- home, far from them
			assert.is_true(flee(90))
			assert.is_false(flee(100)) -- with its health full the rule never has it flee
			assert.is_true(commander.waiting)
			assert.equal(1, lines("bflee unit=10 def=armcom event=back to=home job=nil seconds=2 ratio=0.00"))
		end)
	end)

	-- order 52: the dgun, at 250 of range, 18 of half width, 500 of energy a shot (as armcom)
	describe("its dgun", function()
		local CMD = SgoTeam.CMD

		before_each(function()
			local UNIT = world.ai.armygm.UNITS.armcom
			UNIT.dgunRange, UNIT.dgunHalf, UNIT.dgunCost = 250, 18, 500
			world.energy = 501
			world.orders = {}
			world.ai.enemyam.ENEMIES = {}
		end)

		local function enemy(id, name, x, z) -- an enemy known, in its place in the world too
			local LIST = world.ai.enemyam.LIST
			LIST[#LIST + 1] = { id = id, UNIT = world.DEFS[world.ids[name]], x = x, z = z }
			world.ai.enemyam.ENEMIES[id] = LIST[#LIST]
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		end

		local function ally(id, name, x, z) -- a unit of the alliance, finished
			SgoTeam.place(world, id, name, 1, x, z)
			local ALL = world.ai.alliesam.ALL
			ALL[#ALL + 1] = { id = id, team = SgoTeam.TEAM, UNIT = world.DEFS[world.ids[name]], finished = true }
		end

		local function shot() -- the target of the shot given at this turn, nil without one
			world.frame = world.frame + 1
			local before = #world.orders
			commander:Turn(world.frame)
			local order = world.orders[before + 1]
			if not order then
				return nil
			end
			assert.same({ CMD.INSERT }, order.commands)
			assert.same({ CMD.OPT_ALT }, order.options)
			assert.same({ 0, CMD.MANUALFIRE, 0 }, { order.params[1][1], order.params[1][2], order.params[1][3] })
			return order.params[1][4]
		end

		it("fires with more energy than a shot costs", function()
			enemy(901, "armwar", 584, 384)
			world.energy = 499
			assert.is_nil(shot())
			world.energy = 501
			assert.equal(901, shot())
		end)

		it("fires at an enemy within its range, not beyond it", function()
			enemy(901, "armwar", 384 + 251, 384)
			assert.is_nil(shot())
			world.ai.enemyam.LIST[1].x = 384 + 249
			assert.equal(901, shot())
		end)

		it("never at a commander of the enemy, nor at a plane", function()
			enemy(901, "armcom", 484, 384)
			assert.is_nil(shot())
			world.ai.armygm.UNITS.armwar.mtype = "air"
			enemy(902, "armwar", 484, 400)
			assert.is_nil(shot())
		end)

		it("of two targets at the one of the most metal", function()
			enemy(901, "armpw", 484, 384) -- 54
			enemy(902, "armwar", 384, 484) -- 270
			assert.equal(902, shot())
		end)

		it("over an ally in the strip of less metal, not of more; an ally to the side does not count", function()
			enemy(901, "armpw", 584, 384) -- 54
			ally(801, "armflea", 484, 384) -- 21: in the strip
			assert.equal(901, shot())
			world.orders, commander.dgunID = {}, nil
			ally(802, "armrock", 600, 400) -- 120: in the strip, beyond the target, 16 from its line
			assert.is_nil(shot())
			world.units[802].z = 384 + 19 -- out of the strip by 1
			assert.equal(901, shot())
		end)

		it("while it builds: the shot in front of its orders, its job and its building stay", function()
			enemy(901, "armwar", 584, 384)
			commander.job, commander.key, commander.buildingID, commander.orderFrame = "solar", 7, 950, 0
			world.units[10].cmd = -world.ids.armsolar
			assert.equal(901, shot())
			world.units[10].cmd = CMD.MANUALFIRE
			world.frame = world.frame + 60
			builderstm:check(commander)
			assert.same({ "solar", 7, 950 }, { commander.job, commander.key, commander.buildingID })
		end)

		it("while it flees", function()
			enemy(901, "armwar", 584, 384)
			commander.home = true
			assert.equal(901, shot())
		end)

		it("waits for the shot given, then writes it: hit, or not given", function()
			enemy(901, "armwar", 584, 384)
			enemy(902, "armpw", 384, 584)
			assert.equal(901, shot())
			world.units[10].cmd = CMD.MANUALFIRE
			assert.is_nil(shot()) -- firing
			world.units[10].cmd = nil
			world.units[901].dying = true
			table.remove(world.ai.enemyam.LIST, 1) -- as EnemyAM at its death
			assert.equal(902, shot()) -- the next one, once the first is done
			assert.equal(1, lines("dgun unit=10 target=901 def=armwar metal=270 allies=0 energy=501 given=1 hit=1"))
			assert.is_nil(shot()) -- its command not come yet
			world.frame = world.frame + 30 -- never come
			assert.equal(902, shot()) -- written, and given again
			assert.equal(1, lines("target=902 def=armpw metal=54 allies=0 energy=501 given=0 hit=0"))
		end)
	end)

	-- order 53: why it does not fire, the black box only
	describe("its dgun not fired", function()
		local CMD = SgoTeam.CMD

		before_each(function()
			local UNIT = world.ai.armygm.UNITS.armcom
			UNIT.dgunRange, UNIT.dgunHalf, UNIT.dgunCost = 250, 18, 500
			world.energy = 501
			world.orders = {}
			world.ai.enemyam.ENEMIES = {}
		end)

		local function enemy(id, name, x, z, known) -- an enemy of the world; known: of EnemyAM too, at x, z
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
			if known then
				local LIST = world.ai.enemyam.LIST
				LIST[#LIST + 1] = { id = id, UNIT = world.DEFS[world.ids[name]], x = x, z = z }
				world.ai.enemyam.ENEMIES[id] = LIST[#LIST]
			end
			return world.ai.enemyam.ENEMIES[id]
		end

		local function turn()
			world.frame = world.frame + 1
			commander:Turn(world.frame)
		end

		it(
			"writes why once when a real enemy of the ground comes in range: energy, again when it comes back",
			function()
				world.energy = 499
				enemy(901, "armwar", 584, 384, true)
				turn()
				turn()
				assert.equal(
					1,
					lines("dgunno unit=10 target=901 def=armwar metal=270 distance=200 why=energy allies=0 energy=499")
				)
				world.units[901].x = 700 -- out of range
				turn()
				world.units[901].x = 584 -- back
				turn()
				assert.equal(2, lines("dgunno unit=10 target=901"))
			end
		)

		it("not known to EnemyAM: type; its place there out of range: place", function()
			enemy(901, "armwar", 584, 384)
			turn()
			assert.equal(1, lines("target=901 def=armwar metal=270 distance=200 why=type allies=0 energy=501"))
			enemy(902, "armpw", 384, 584, true).x = 384 + 300 -- EnemyAM saw it farther
			turn()
			assert.equal(1, lines("target=902 def=armpw metal=54 distance=200 why=place"))
		end)

		it("allies in the strip; none for the target of a shot, a commander or a plane", function()
			enemy(901, "armpw", 584, 384, true) -- 54
			SgoTeam.place(world, 801, "armrock", 1, 484, 384)
			local ALL = world.ai.alliesam.ALL
			ALL[#ALL + 1] = { id = 801, team = SgoTeam.TEAM, UNIT = world.DEFS[world.ids.armrock], finished = true }
			turn()
			assert.equal(1, lines("target=901 def=armpw metal=54 distance=200 why=allies allies=120 energy=501"))
			world.units[801].z = 600 -- out of the strip: a shot
			enemy(902, "armcom", 384, 484, true)
			world.ai.armygm.UNITS.armflea.mtype = "air"
			enemy(903, "armflea", 484, 484, true)
			turn()
			assert.equal(1, #world.orders)
			assert.equal(1, lines("dgunno"))
		end)

		it("a shot that waits: pending for the one that comes", function()
			enemy(901, "armwar", 584, 384, true)
			turn()
			assert.equal(1, #world.orders)
			world.units[10].cmd = CMD.MANUALFIRE
			enemy(902, "armpw", 384, 584, true)
			turn()
			assert.equal(1, lines("target=902 def=armpw metal=54 distance=200 why=pending"))
		end)
	end)

	-- order 52: the repair of an area, at 200 of build distance
	describe("its repair", function()
		local CMD = SgoTeam.CMD
		local PUSH ---@type number[]? x, z, radius of the push; nil without one

		before_each(function()
			world.ai.armygm.UNITS.armcom.buildDistance = 200
			world.ai.tactictm.OpeningOver = function()
				return true
			end
			PUSH = nil
			world.ai.militarytm = world.ai.militarytm or {}
			world.ai.militarytm.PushRepair = function()
				if PUSH then
					return PUSH[1], PUSH[2], PUSH[3], 150
				end
			end
			commander.step = 2
			world.orders = {}
		end)

		local function ally(id, name, x, z, health) -- a unit of ours, finished
			SgoTeam.place(world, id, name, 1, x, z).health = health
			local ALL = world.ai.alliesam.ALL
			ALL[#ALL + 1] = { id = id, team = SgoTeam.TEAM, UNIT = world.DEFS[world.ids[name]], finished = true }
		end

		local function turn() -- its turn; the orders it gave
			world.frame = world.frame + 1
			local before = #world.orders
			commander:Turn(world.frame)
			local OUT = {}
			for n = before + 1, #world.orders do
				OUT[#OUT + 1] = world.orders[n]
			end
			return OUT
		end

		local function repairs(ORDER, x, z, radius) -- the area repair alone, with ALT, where it stands
			assert.same({ CMD.REPAIR }, ORDER.commands)
			assert.same({ { x, 10, z, radius } }, ORDER.params)
			assert.same({ CMD.OPT_ALT }, ORDER.options)
		end

		local function pushes(ORDER, x, z, radius) -- a MOVE to the place, then the area repair, with ALT
			assert.same({ CMD.MOVE, CMD.REPAIR }, ORDER.commands)
			assert.same({ { x, 10, z }, { x, 10, z, radius } }, ORDER.params)
			assert.same({ 0, CMD.OPT_SHIFT + CMD.OPT_ALT }, ORDER.options)
		end

		it("wounded, with wounded units of ours around: it repairs where it stands", function()
			world.units[10].health = 50
			ally(801, "armpw", 500, 384, 50)
			local ORDERS = turn()
			repairs(ORDERS[1], 384, 384, 200)
			assert.equal("repair", commander.job)
			assert.equal(1, lines("commander unit=10 step=2 name=repair from=2 why=wounded leader=0"))
			assert.equal(0, #turn()) -- once
			world.units[801].health = 100 -- nothing more to repair: its jobs again
			turn()
			assert.are_not.equal("repair", commander.job)
			assert.equal(1, lines("commander unit=10 step=2 name=static from=2 why=repaired leader=0"))
		end)

		it("nothing to repair: whole with wounded around, wounded with none around or out of reach", function()
			ally(801, "armpw", 500, 384, 50)
			turn()
			assert.are_not.equal("repair", commander.job)
			world.units[10].health, world.units[801].health = 50, 100
			ally(802, "armpw", 600, 384, 50) -- 216 away
			turn()
			assert.are_not.equal("repair", commander.job)
			assert.equal(0, lines("name=repair"))
		end)

		it("fled, back home and waiting: it repairs; not while it walks, and never an expander", function()
			ally(801, "armpw", 500, 384, 50)
			commander.home, commander.waiting = true, true
			world.units[10].cmd = CMD.MOVE -- still walking home
			turn()
			assert.equal(0, lines("name=repair"))
			world.units[10].cmd = nil
			repairs(turn()[1], 384, 384, 200)
			assert.equal(1, lines("name=repair from=2 why=back"))
			commander.home, commander.job, commander.repairing = false, nil, nil -- an expander, wounded
			commander.step, world.units[10].health = 1, 50
			turn()
			assert.equal(1, lines("name=repair"))
		end)

		it(
			"with the push: behind the group, again once the place moved; wounded it stays; after it its jobs",
			function()
				world.units[10].health = 50
				ally(801, "armpw", 500, 384, 50)
				PUSH = { 800, 384, 250 } -- the gather
				pushes(turn()[1], 800, 384, 250)
				assert.equal(1, lines("name=repair from=2 why=push"))
				PUSH = { 900, 384, 260 } -- the group moves less than 150: the same order
				assert.equal(0, #turn())
				PUSH = { 960, 384, 260 }
				pushes(turn()[1], 960, 384, 260)
				assert.equal(0, lines("why=wounded"))
				PUSH = nil -- the end of the push: wounded with wounded around, it repairs where it stands
				repairs(turn()[1], 384, 384, 200)
				assert.equal(1, lines("why=wounded"))
				world.units[801].health = 100
				turn()
				assert.equal(1, lines("why=repaired"))
			end
		)

		it("a tower of its own half built: it finishes it before the push", function()
			commander.job, commander.defID, commander.buildingID = "llt", world.ids.armllt, 950
			PUSH = { 800, 384, 250 }
			assert.equal(0, #turn())
			assert.same({ "llt", 950 }, { commander.job, commander.buildingID })
			commander.buildingID = nil -- finished
			commander.job = nil
			pushes(turn()[1], 800, 384, 250)
		end)

		it(
			"the builders at the front with no job go with the push, a job takes them away; after it to the front",
			function()
				buildingstm.InLane = function()
					return true
				end
				builderstm.InBase = function(_, x)
					return x < 400
				end
				buildingstm.ClosestFront = function()
					return 640, 384
				end
				SgoTeam.place(world, 11, "armck", 1, 700, 384)
				SgoTeam.place(world, 12, "armck", 1, 300, 384)
				local front, home = SgoTeam.behaviour(world, 11), SgoTeam.behaviour(world, 12)
				front.ready, front.waiting, home.ready, home.waiting = true, true, true, true
				PUSH = { 800, 384, 250 }
				builderstm:pushRepair()
				assert.equal(1, #world.orders) -- the one in the base stays
				assert.equal(11, world.orders[1].unit)
				pushes(world.orders[1], 800, 384, 250)
				PUSH = nil
				builderstm:pushRepair()
				assert.same({ CMD.MOVE }, world.orders[2].commands) -- back to the front
				assert.same({ 640, 10, 384 }, world.orders[2].params[1])
				PUSH = { 800, 384, 250 }
				builderstm:pushRepair()
				front.waiting = false -- a job
				PUSH = { 1000, 384, 250 }
				builderstm:pushRepair()
				assert.equal(3, #world.orders) -- no order more
				assert.is_nil(front.pushX)
			end
		)

		-- order 53: the expander closest to the push goes with it; it repairs until the push arrives, then the extractor
		-- of the spot and its tower
		it(
			"the expander closest to the push goes with it, and makes the extractor of the spot once it arrives",
			function()
				local militarytm = world.ai.militarytm
				militarytm.pushSpot, militarytm.pushArrived = nil, false
				SgoTeam.place(world, 21, "armck", 1, 700, 384)
				SgoTeam.place(world, 22, "armck", 1, 300, 384)
				SgoTeam.place(world, 23, "armck", 1, 750, 384)
				local near, far, static =
					SgoTeam.behaviour(world, 21), SgoTeam.behaviour(world, 22), SgoTeam.behaviour(world, 23)
				near.ready, near.post, near.job, near.helping = true, "expansion", "follow", true -- it helps
				far.ready, far.waiting, far.post = true, true, "expansion"
				static.ready, static.waiting, static.post = true, true, "static" -- not an expander
				builderstm.InBase = function()
					return true
				end
				PUSH = { 800, 384, 250 }
				builderstm:pushRepair()
				assert.same({ 21, true }, { builderstm.pushExpanderID, near.waiting })
				assert.equal(1, #world.orders) -- the expander alone: the other one is farther, the static in the base
				pushes(world.orders[1], 800, 384, 250)
				builderstm:assign(near) -- the push has not arrived: it waits, and repairs
				assert.same({ true, nil }, { near.waiting, near.job })
				builderstm:pushRepair()
				assert.equal(1, #world.orders)
				militarytm.pushSpot, militarytm.pushArrived = 3, true -- arrived at 1000, 700
				militarytm.towerOn = function() -- order 56: an enemy tower covers the spot, it waits
					return true
				end
				builderstm:assign(near)
				assert.same({ true, nil }, { near.waiting, near.job })
				militarytm.towerOn = function() -- the tower destroyed
					return false
				end
				builderstm:assign(near)
				assert.same(
					{ "mex", "push", 1000, 700, "tower" },
					{ near.job, near.need, near.x, near.z, near.pairNext }
				)
				builderstm:pushRepair()
				assert.is_nil(near.pushX) -- a job: it leaves the repair
				assert.equal(21, builderstm.pushExpanderID)
				near:Wait() -- done; the spot is ours: its jobs as before
				assert.is_false(builderstm:pushJob(near))
				PUSH = nil -- the push is over
				builderstm:pushRepair()
				assert.is_nil(builderstm.pushExpanderID)
			end
		)

		it("the expander of the push is chosen again when it dies or flees; none with a building of its own", function()
			SgoTeam.place(world, 21, "armck", 1, 700, 384)
			SgoTeam.place(world, 22, "armck", 1, 300, 384)
			local near, far = SgoTeam.behaviour(world, 21), SgoTeam.behaviour(world, 22)
			near.ready, near.waiting, near.post = true, true, "expansion"
			far.ready, far.post, far.job = true, "expansion", "mex" -- it builds an extractor
			PUSH = { 800, 384, 250 }
			builderstm:pushRepair()
			assert.equal(21, builderstm.pushExpanderID)
			near.home = true -- fled
			builderstm:pushRepair()
			assert.is_nil(builderstm.pushExpanderID)
			far.job, far.waiting = nil, true
			builderstm:pushRepair()
			assert.equal(22, builderstm.pushExpanderID)
		end)
	end)
end)
