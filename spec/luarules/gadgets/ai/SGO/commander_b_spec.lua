---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

-- order 49: the commander, CommanderB (commander_b.lua): its steps, its point of the line, its flight; order 50: out of
-- the expansion
describe("SGO CommanderB (order 49)", function()
	local world ---@type table
	local builderstm ---@type table
	local statictm ---@type table
	local buildingstm ---@type table
	local tactictm ---@type table
	local commander ---@type table
	local t1Again ---@type string? why the T1 lab is to make again (LabsTM:T1Again), nil if it is not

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
		world.env.GameCMD = { WANT_CLOAK = 37382 }
		buildingstm, builderstm = SgoTeam.load(world)
		tactictm = world.ai.tactictm
		statictm = world.ai.statictm
		world.env.DebugGM.BLACKBOX = true
		local UNITS = world.ai.armygm.UNITS
		UNITS.armck.buildSpeed, UNITS.armack.buildSpeed, UNITS.armcom.buildSpeed = 90, 180, 300
		UNITS.armcom.metalCost = 1000
		local placementtm = world.ai.placementtm
		placementtm.SafeSpots = function(self) -- all four free and safe
			for n = 1, 4 do
				self.SAFE_LIST[n] = n
			end
			return 4
		end
		placementtm.commanderRule = "closest" -- not the default
		SgoTeam.place(world, 10, "armcom", 1, 384, 384)
		commander = SgoTeam.behaviour(world, 10)
		commander.ready = true
		t1Again = nil -- the team has its lab
		world.ai.labstm.T1Again = function()
			if t1Again then
				return world.ids.armlab, t1Again
			end
		end
	end)

	local function lines(text) -- the lines of the black box with text
		local count = 0
		for _, line in ipairs(world.echoes) do
			count = count + (line:find(text, 1, true) and 1 or 0)
		end
		return count
	end

	describe("as expander", function()
		local PART ---@type table<integer, number> cell -> its part of the way to the enemy, 0.2 where not given

		before_each(function()
			PART = {}
			world.ai.controlam.Advance = function(_, i)
				return PART[i] or 0.2
			end
		end)

		-- pandaro, 27 December: three rules, one for each team
		describe("by the rule of its team", function()
			local placementtm ---@type table

			before_each(function()
				placementtm = world.ai.placementtm
				world.units[10].x, world.units[10].z = 900, 384 -- the spot 4 is the closest, then the spot 3
			end)

			local function enemyBase(x, z)
				world.ai.enemyam.STARTS = { [SgoTeam.ENEMY_TEAM] = { x = x, z = z } }
			end

			it("closest: the closest spot, with another one further ahead and toward the enemy", function()
				enemyBase(1400, 400)
				PART[cell(4, 2)], PART[cell(4, 3)] = 0.1, 0.45
				assert.is_true(builderstm:expanderMex(commander))
				assert.same({ 900, 500 }, { commander.x, commander.z })
			end)

			it("toward: the spot on the way to the enemy base, not a closer one to the side", function()
				placementtm.commanderRule = "toward"
				enemyBase(1400, 400)
				assert.is_true(builderstm:expanderMex(commander))
				assert.same({ 1000, 700 }, { commander.x, commander.z })
			end)

			it("toward: the closest with every spot behind that way, never one past the middle", function()
				placementtm.commanderRule = "toward"
				world.units[10].z = 200
				enemyBase(900, -1000)
				assert.is_true(builderstm:expanderMex(commander))
				assert.same({ 900, 500 }, { commander.x, commander.z })
				buildingstm:Release(commander.key, 10)
				world.ai.alliesam:Unpromise(10)
				for i = 1, world.grid.gridArea do
					PART[i] = 0.5
				end
				assert.is_false(builderstm:expanderMex(commander))
			end)

			-- the commander at 500, 384, the enemy base straight along x, 900 away
			for _, case in ipairs({
				{ "straight ahead, not one behind five times closer", { 900, 384 }, { 420, 384 } },
				{ "behind, not one straight ahead twenty times farther", { 480, 384 }, { 900, 384 } },
				{ "60 degrees off the way, not one straight ahead at 2.1 times", { 600, 557.2 }, { 920, 384 } },
				{ "straight ahead at 1.9 times, not one 60 degrees off the way", { 880, 384 }, { 600, 557.2 } },
			}) do
				it("toward: the spot " .. case[1], function()
					placementtm.commanderRule = "toward"
					world.units[10].x = 500
					enemyBase(1400, 384)
					local taken, left = case[2], case[3]
					buildingstm.SPOTS = {
						{ x = left[1], y = 10, z = left[2] },
						{ x = taken[1], y = 10, z = taken[2] },
					}
					assert.is_true(builderstm:expanderMex(commander))
					assert.same(taken, { commander.x, commander.z })
				end)
			end

			it("toward: the closest with no enemy base known", function()
				placementtm.commanderRule = "toward"
				world.ai.enemyam.STARTS = {}
				assert.is_true(builderstm:expanderMex(commander))
				assert.same({ 900, 500 }, { commander.x, commander.z })
			end)

			-- near it times toward the front
			it("advance: the spot with the most way toward the front for its walk", function()
				placementtm.commanderRule = "advance"
				local near, far ---@type number, number the closest spot, and the one at 1000, 700
				for _, spot in ipairs(buildingstm.SPOTS) do
					local distance = math.sqrt((spot.x - 900) ^ 2 + (spot.z - 384) ^ 2)
					near = math.min(near or distance, distance)
					far = spot.x == 1000 and spot.z == 700 and distance or far
				end
				for i = 1, world.grid.gridArea do
					PART[i] = 0.1
				end
				for _, case in ipairs({ { 0.9, false }, { 1.1, true } }) do
					PART[cell(4, 3)] = 0.1 * far / near * case[1] -- as good as the closest, a little less, a little more
					assert.is_true(builderstm:expanderMex(commander))
					assert.equal(case[2], commander.x == 1000 and commander.z == 700)
					buildingstm:Release(commander.key, 10)
					world.ai.alliesam:Unpromise(10)
				end
			end)

			it("advance: takes one with every spot at our start", function()
				placementtm.commanderRule = "advance"
				for i = 1, world.grid.gridArea do
					PART[i] = 0
				end
				assert.is_true(builderstm:expanderMex(commander))
			end)
		end)

		describe("the rule of a team", function()
			local PINNED = SgoTeam.PINNED["placement_spots.lua"]

			after_each(function()
				SgoTeam.PINNED["placement_spots.lua"] = PINNED
			end)

			-- the rule of a new team with these constants, the draw giving drawn (nil: no draw allowed)
			local function ruleWith(CONSTANTS, drawn)
				SgoTeam.PINNED["placement_spots.lua"] = CONSTANTS
				world = SgoTeam.new(SPOTS)
				SgoTeam.load(world)
				local random = world.env.math.random
				world.env.math.random = function(count)
					assert.equal(6, count)
					return assert(drawn, "a draw")
				end
				world.env.DebugGM.BLACKBOX = true -- load turns it off
				world.ai.placementtm:initSpots()
				world.env.math.random = random
				local rule = world.ai.placementtm.commanderRule
				assert.equal(1, lines("mexrule rule="))
				assert.equal(1, lines("mexrule rule=" .. rule))
				return rule
			end

			it("is toward, with no draw", function()
				assert.equal("toward", ruleWith(nil))
			end)

			it("is the one that COMMANDER_RULE sets, the draw on or off", function()
				for n, rule in ipairs({ "closest", "toward", "advance" }) do
					for draw = 0, 1 do
						assert.equal(rule, ruleWith({ COMMANDER_RULE = n, COMMANDER_DRAW = draw }))
					end
				end
			end)

			it("is drawn by the weights with COMMANDER_DRAW on: toward 4 in 6, the others 1 each", function()
				local COUNTS = { closest = 0, toward = 0, advance = 0 }
				for drawn = 1, 6 do
					local rule = ruleWith({ COMMANDER_DRAW = 1 }, drawn)
					COUNTS[rule] = COUNTS[rule] + 1
				end
				assert.same({ closest = 1, toward = 4, advance = 1 }, COUNTS)
			end)
		end)

		it("takes the closest spot before the middle, none past it (order 87)", function()
			world.units[10].x, world.units[10].z = 900, 384
			PART[cell(4, 2)] = 0.5 -- the spot 4, the closest
			assert.is_true(builderstm:expanderMex(commander))
			assert.same({ 1000, 700 }, { commander.x, commander.z })
			world.ai.alliesam:Unpromise(10)
			for i = 1, world.grid.gridArea do
				PART[i] = 0.6
			end
			assert.is_false(builderstm:expanderMex(commander))
		end)

		it("takes another spot with an enemy tower on the closest; with none stays in the expansion", function()
			world.units[10].x, world.units[10].z = 900, 384
			world.threat[cell(4, 2)] = 85
			assert.is_true(builderstm:expanderMex(commander))
			assert.same({ 1000, 700 }, { commander.x, commander.z })
			world.ai.alliesam:Unpromise(10)
			for i = 1, world.grid.gridArea do
				world.threat[i] = 85
			end
			assert.is_false(builderstm:expanderMex(commander))
			assert.same({ 1, "none" }, { world.ai.commandertm:NextStep(10, world.frame) })
		end)

		it("takes only a spot of its lane, held or behind the line", function()
			world.lanes, world.held = {}, {}
			for i = 1, world.grid.gridArea do
				world.lanes[i] = 0 -- of an ally
			end
			assert.is_false(builderstm:expanderMex(commander))
			world.lanes[cell(4, 3)] = 1
			assert.is_true(builderstm:expanderMex(commander))
			assert.same({ 1000, 700 }, { commander.x, commander.z })
			world.ai.alliesam:Unpromise(10)
			world.held[cell(4, 3)] = false -- no line: not behind it
			assert.is_false(builderstm:expanderMex(commander))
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
			world.ai.managementtm.RoleEnergy = function()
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

		local function turn()
			world.frame = world.frame + 30
			commander:Turn(world.frame)
			return commander.CARD.step, commander.job == "follow" and commander.leaderID or 0
		end

		local function toFront() -- no rule leads there
			world.ai.commandertm:SetStep(10, world.frame, 2, "line")
			turn()
		end

		-- order 65 (pandaro): no more out of the expansion with the expanders all there
		it("stays in the expansion with all the expanders of level 1 out", function()
			for unitID = 21, 24 do -- eco, three expanders
				out(unitID)
			end
			assert.same({ 1, 0 }, { turn() })
			assert.equal(0, lines("commander unit=10 step=2"))
		end)

		-- order 65 (pandaro): it never leaves a job half done
		it("a tower not begun yet does not hold it", function()
			out(21)
			world.t3Seen = true
			commander.job, commander.need = "defence", "static:tower"
			assert.same({ 4, 0 }, { turn() })
		end)

		it("walking to an extractor not begun yet it changes step; once begun it finishes it", function()
			world.t3Seen = true
			commander.job, commander.need, commander.buildingID = "mex", "expansion", 950
			assert.same({ 1, 0 }, { turn() })
			assert.same({ "mex", 950 }, { commander.job, commander.buildingID })
			commander.buildingID = nil
			assert.same({ 4, 0 }, { turn() })
			assert.equal("intentJob", commander.job)
		end)

		-- order 87 (pandaro): home and the T2 of the extractors from the expansion too
		it("an enemy of level 3 seen: from the expansion home", function()
			world.t3Seen = true
			assert.same({ 4, 0 }, { turn() })
			assert.equal(1, lines("commander unit=10 step=4 name=home from=1 why=t3"))
		end)

		-- order 124 (pandaro)
		it(
			"from the first enemy of level 3 seen: behind the T2 of the economy, not the one of the extractors",
			function()
				local mex, eco, other = out(41, "armack"), out(42, "armack"), out(43, "armack")
				mex.waiting, mex.job, mex.post = false, "mex2", "mex"
				eco.post, other.post = "eco", "static"
				builderstm:leaders()
				assert.same({ 3, 41 }, { turn() })
				assert.is_true(world.ai.commandertm:HelpsT2(10))
				world.t3Seen = true
				assert.same({ 6, 42 }, { turn() })
				assert.equal("commander:t2eco", commander.need)
				assert.is_true(world.ai.commandertm:HelpsT2(10))
				local orders = #world.orders
				for n = 1, 6 do -- with a job or not, no order more
					eco.waiting = n % 2 == 0
					assert.same({ 6, 42 }, { turn() })
				end
				assert.equal(orders, #world.orders)
				assert.equal(1, lines("why=t3"))
				builderstm.t2Eco = other -- another one has the post
				assert.same({ 6, 43 }, { turn() })
				assert.equal(1, lines("why=t3"))
			end
		)

		it("an enemy of level 3 seen: home while there is no T2 of the economy, behind it once out", function()
			local mex = out(41, "armack")
			mex.waiting, mex.job, mex.post = false, "mex2", "mex"
			world.t3Seen = true
			assert.same({ 4, 0 }, { turn() })
			assert.same({ "intentJob", false }, { commander.job, world.ai.commandertm:HelpsT2(10) })
			local eco = out(42, "armack")
			eco.post = "eco"
			builderstm:leaders()
			assert.same({ 6, 42 }, { turn() })
			assert.equal(1, lines("commander unit=10 step=6 name=t2eco from=4 why=t3"))
			builderstm:Remove(eco) -- dead
			assert.same({ 4, 0 }, { turn() })
			assert.equal(1, lines("commander unit=10 step=4 name=home from=6 why=t3"))
		end)

		it(
			"the T2 of the extractors that leads: from the expansion after it; without it back to the expansion",
			function()
				local t2 = out(41, "armack")
				t2.waiting, t2.job, t2.post = false, "mex2", "mex"
				builderstm.t2Mex = t2
				assert.same({ 3, 41 }, { turn() })
				assert.equal(1, lines("commander unit=10 step=3 name=t2mex from=1 why=t2mex"))
				builderstm:Remove(t2) -- dead: the posts are made again at its next job (CommanderTM:Job looks at its step)
				assert.equal(1, (turn()))
				assert.equal(1, lines("commander unit=10 step=1 name=expansion from=3 why=none"))
			end
		)

		-- pandaro, 26 December 2026
		describe("our advanced lab, with no T2 of the extractors yet", function()
			local t1 ---@type table
			local LAB = 60

			before_each(function()
				t1 = out(21)
				world.ai.labstm.T2Lab = function()
					return world.ids.armalab
				end
				t1.job, t1.defID, t1.waiting = "lab", world.ids.armalab, false
			end)

			it("ordered: it guards who took it, from the expansion and from the front, and goes back there", function()
				assert.same({ 5, 21 }, { turn() })
				assert.equal(1, lines("commander unit=10 step=5 name=t2lab from=1 why=t2lab"))
				local orders = #world.orders
				assert.same({ 5, 21 }, { turn() })
				assert.equal(orders, #world.orders) -- the order it has holds
				t1.job = "mex" -- it left it before the yard
				assert.equal(1, (turn()))
				toFront()
				t1.job = "lab"
				assert.equal(5, (turn()))
				builderstm:Remove(t1)
				assert.equal(2, (turn()))
			end)

			it("a building of its own begun first; one that it helps is left", function()
				commander.job, commander.buildingID = "mex", 950
				assert.equal(1, (turn()))
				commander.job = "assist"
				assert.same({ 5, 21 }, { turn() })
			end)

			it("then the lab, till its first advanced builder is out; then that one", function()
				assert.equal(5, (turn()))
				SgoTeam.place(world, LAB, "armalab", 1, 640, 384)
				t1.job, t1.defID = "mex", nil
				turn()
				assert.same({ 5, "assist", LAB }, { commander.CARD.step, commander.job, commander.buildingID })
				local t2 = out(41, "armack")
				t2.waiting, t2.job, t2.post = false, "mex2", "mex"
				builderstm.t2Mex, builderstm.T2_OUT[1] = t2, 41
				assert.same({ 3, 41 }, { turn() })
				t1.job, t1.defID = "lab", world.ids.armalab -- another lab ordered: it stays with the T2
				assert.same({ 3, 41 }, { turn() })
			end)
		end)

		-- order 108 (pandaro): a breach open does not take it off the T2 of the extractors
		describe("a breach open, with a T2 of the extractors that leads", function()
			local t2 ---@type table
			local votes ---@type integer

			before_each(function()
				t2 = out(41, "armack")
				t2.waiting, t2.job, t2.post = false, "mex2", "mex"
				builderstm.t2Mex = t2
				world.breaches[cell(1, 1)] = { cell(4, 2) } -- a free path to our base: the breach is open
				votes = 0
				builderstm.frontTower = function(_, unit)
					votes = votes + 1
					unit:Build("defence", -9, world.ids.armllt, 900, 384)
					return true
				end
			end)

			it("it follows it, also while that one makes an antiair tower, and makes none of its own", function()
				assert.same({ 3, 41 }, { turn() })
				world.airThreat = 50
				t2.job, t2.antiair = "defence", true
				world.frame = world.frame + builderstm.HELP_RECHECK + 1
				assert.same({ 3, 41 }, { turn() })
				builderstm:assign(commander)
				assert.same({ "follow", 41, 0 }, { commander.job, commander.leaderID, votes })
				assert.equal(1, lines("commander unit=10 step="))
			end)

			-- block 2, item 7: no new swing between the T2 that waits and the one that leads
			it(
				"the T2 with no job: an expander again; the T2 leads again: its job taken first, then after it",
				function()
					assert.same({ 3, 41 }, { turn() })
					t2.waiting = true
					assert.same({ 1, "defence", 1 }, { (turn()), commander.job, votes })
					assert.equal(1, lines("commander unit=10 step=1 name=expansion from=3 why=none"))
					for n = 1, 6 do -- the T2 takes a job and loses it, turn after turn
						t2.waiting = n % 2 == 0
						world.frame = world.frame + builderstm.HELP_RECHECK
						assert.same({ 1, "defence", -9 }, { (turn()), commander.job, commander.key })
					end
					assert.same({ 2, 1 }, { lines("commander unit=10 step="), votes })
					t2.waiting = false
					builderstm:Ready(commander) -- its tower finished
					assert.same(
						{ 3, "follow", 41, 1 },
						{ commander.CARD.step, commander.job, commander.leaderID, votes }
					)
				end
			)

			it("an extractor taken as the T2 begins to lead: finished first; home at once for level 3", function()
				world.breaches = {}
				t2.waiting = true
				assert.same({ 1, 0 }, { turn() })
				commander:Build("mex", -9, world.ids.armmex, 500, 300)
				t2.waiting = false
				assert.same({ 1, "mex", -9 }, { turn(), commander.job, commander.key })
				world.t3Seen = true
				assert.same({ 4, "intentJob" }, { (turn()), commander.job })
				assert.equal(1, lines("commander unit=10 step="))
			end)
		end)

		-- block 2 (pandaro: S32 off): no more home for a lab of level 2 of ours under way
		it("a lab of level 2 of ours under way: it stays at its step, in its turn and at its next job", function()
			world.ai.labstm.Input = function(_, name)
				return name == "t2Building" and 1 or 0
			end
			assert.same({ 1, 0 }, { turn() })
			builderstm:release(commander)
			commander:Job()
			assert.same({ 1, "frontTower" }, { commander.CARD.step, commander.job })
			builderstm:release(commander)
			commander.CARD.step = 2
			assert.same({ 2, 0 }, { turn() })
			assert.equal(0, lines("commander unit=10 step="))
		end)

		it("helping, it does not wait", function()
			out(21)
			world.t3Seen = true
			commander.job, commander.buildingID = "assist", 950
			assert.same({ 4, 0 }, { turn() })
		end)

		it("is a point of the line as expander, not with the army nor dead", function()
			local signalsam = world.ai.signalsam
			out(21)
			turn()
			assert.same({ 384, 384 }, { signalsam.COMMANDER_X[SgoTeam.TEAM], signalsam.COMMANDER_Z[SgoTeam.TEAM] })
			local version = signalsam.commanderVersion
			world.units[10].x = 400 -- the same cell: no change
			turn()
			assert.equal(version, signalsam.commanderVersion)
			world.units[10].x = 700
			turn()
			assert.same({ 640, version + 1 }, { signalsam.COMMANDER_X[SgoTeam.TEAM], signalsam.commanderVersion })
			toFront()
			assert.same({ 2, nil }, { commander.CARD.step, signalsam.COMMANDER_X[SgoTeam.TEAM] })
			commander:OwnerDead()
			assert.is_nil(signalsam.COMMANDER_X[SgoTeam.TEAM])
		end)

		it("its card is there from its birth to its death, the line of the death with its step", function()
			local commandertm = world.ai.commandertm
			assert.same({ 1, nil }, { commandertm:Step(10), commandertm:Step(21) }) -- 21 is no commander
			toFront()
			assert.equal(2, commandertm:Step(10))
			commander:OwnerDead()
			local step ---@type string?
			for _, line in ipairs(world.echoes) do
				step = line:match("bdead unit=10 .* step=(%d)") or step
			end
			assert.equal("2", step)
			assert.is_nil(commandertm:Step(10))
		end)

		it("writes its step in the line posts", function()
			out(21)
			assert.equal("expansion", builderstm:commanderText())
			toFront()
			assert.equal("front", builderstm:commanderText())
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
			return world.ai.alliesam:Fled(10)
		end

		local function army(count) -- count armwar of ours (270 of metal each) by it
			local ALL = world.ai.alliesam.ALL
			for n = 1, count do
				SgoTeam.place(world, 800 + n, "armwar", 1, 450, 384)
				ALL[#ALL + 1] =
					{ id = 800 + n, team = SgoTeam.TEAM, UNIT = world.DEFS[world.ids.armwar], finished = true }
			end
		end

		local function heavy(metal, x, speed) -- one enemy only, of range 325 on the ground
			local UNIT = { metalCost = metal, mtype = "bot", speed = speed, RANGE = { G = 325 } }
			world.ai.enemyam.LIST[1] = { UNIT = UNIT, x = x or 500, z = 384 }
		end

		-- order 116 (pandaro): its metal x 2/3 x its health against the enemies near, it alone
		describe("by its strength", function()
			before_each(function()
				world.ai.armygm.UNITS.armcom.metalCost = 2700
			end)

			it("whole it stays with one raider beside it, another builder flees from it", function()
				enemies(1)
				SgoTeam.place(world, 21, "armck", 1, 384, 384)
				local builder = SgoTeam.behaviour(world, 21)
				builder.ready = true
				world.ai.alliesam.Base = function()
					return 1900, 1900 -- far: within FLEE_HOME a builder does not flee
				end
				assert.is_false(flee(100))
				assert.is_true(world.ai.alliesam:Fled(21))
			end)

			for _, case in ipairs({
				{ name = "whole it stays with 1799", health = 100, metal = 1799, flees = false },
				{ name = "whole it flees from 1800", health = 100, metal = 1800, flees = true },
				{ name = "at half its health it stays with 800", health = 50, metal = 800, flees = false },
				{ name = "at half its health it flees from 900", health = 50, metal = 900, flees = true },
			}) do
				it(case.name, function()
					heavy(case.metal)
					assert.equal(case.flees, flee(case.health))
				end)
			end

			it("under a third of its health it leaves with no enemy; at a third not", function()
				assert.is_false(flee(100 / 3))
				assert.is_true(flee(33))
				assert.equal(1, lines("event=leave health=0.33 to=home job=nil ratio=-1.00"))
				assert.equal(1, lines(" ours=594 foes=0 step=1 why=health"))
			end)

			it("CommanderTM says when and why, BuildersTM asks it", function()
				local commandertm = world.ai.commandertm
				heavy(1799)
				assert.is_nil((commandertm:Flees(10, 384, 384, 1)))
				assert.is_false((builderstm:fleesAt(commander, 384, 384)))
				heavy(1800)
				assert.same({ "enemy", 1, 1800, 1800 }, { commandertm:Flees(10, 384, 384, 1) })
				assert.same({ true, 1, 1800, 1800 }, { builderstm:fleesAt(commander, 384, 384) })
				world.ai.enemyam.LIST[1] = nil
				assert.is_nil((commandertm:Flees(10, 384, 384, 1 / 3)))
				assert.equal("health", (commandertm:Flees(10, 384, 384, 0.33)))
				commandertm.Flees = function()
					return "health"
				end
				assert.is_true(flee(100))
			end)

			it("the line: its strength, the enemies counted, its step and why", function()
				heavy(2000)
				assert.is_true(flee(100))
				assert.equal(1, lines("bflee unit=10 def=armcom event=leave health=1.00 to=home job=nil ratio=0.90"))
				assert.equal(1, lines(" ours=1800 foes=2000 step=1 why=enemy"))
			end)

			it("our army and our tower beside it change nothing", function()
				local ALL = world.ai.alliesam.ALL
				local TOWER = { category = "turret", isImmobile = true, metalCost = 3000, RANGE = { G = 430 } }
				ALL[#ALL + 1] = { id = 850, team = SgoTeam.TEAM, UNIT = TOWER, finished = true, x = 400, z = 384 }
				army(10)
				heavy(1799)
				assert.is_false(flee(100))
				heavy(1800)
				assert.is_true(flee(100))
			end)

			it("from an enemy 10 seconds from its range, not farther", function()
				local reach = (325 + 50 * 10) * 1.2 -- its range, its speed, and what fades past it
				heavy(1e6, 384 + reach + 2, 50)
				assert.is_false(flee(100))
				heavy(1e6, 384 + reach - 2, 50)
				assert.is_true(flee(100))
			end)

			-- order 132 (pandaro): the 10 seconds are only of an enemy that comes closer
			describe("and the way of an enemy", function()
				local function meets(vx, vz, x) -- of range 325 and speed 50, at 700 from it, or at x
					heavy(1e6, x or 384 + 700, 50)
					world.ai.enemyam.LIST[1].id = 950
					world.units[950].vx, world.units[950].vz = vx, vz
					return flee(100)
				end

				before_each(function()
					SgoTeam.place(world, 950, "armwar", 2, 384 + 700, 384)
				end)

				it("out of its range, still or going away it stays, coming askew it flees", function()
					assert.is_false(meets(0, 0))
					assert.is_false(meets(1, 0))
					assert.is_true(meets(-0.2, 1))
				end)

				it("still it flees only from one that may fire at it already", function()
					assert.is_false(meets(0, 0))
					assert.is_true(meets(0, 0, 600))
				end)
			end)

			it("goes on to its extractor with a raider there, leaves it to as much as its strength", function()
				local LIST = world.ai.enemyam.LIST
				commander.waiting = false
				local key, x, z = buildingstm:TakeSpot(3, world.ids.armmex, 10)
				commander:Build("mex", key, world.ids.armmex, x, z)
				world.units[10].x, world.units[10].z = 32, 32
				LIST[1] = { UNIT = world.DEFS[world.ids.armwar], x = 1000, z = 700 }
				assert.is_false(flee(100))
				assert.equal("mex", commander.job)
				LIST[1].UNIT = { metalCost = 1800, mtype = "bot", RANGE = { G = 325 } }
				assert.is_false(flee(100))
				assert.equal(1, lines("bdrop unit=10 job=mex ratio=1.00 ours=1800 foes=1800"))
			end)
		end)

		it("leaves its job half done only to flee (order 65)", function()
			commander.job, commander.need, commander.buildingID = "defence", "static:tower", 950
			enemies(4)
			assert.is_true(flee(100))
			assert.is_nil(commander.job)
		end)

		-- order 87 (pandaro): back only where we are at least as strong as the enemy
		it("with its health full it comes back only with the place it left ours, or with no enemy there", function()
			enemies(8)
			assert.is_true(flee(50))
			world.units[10].x, world.units[10].z = 32, 32 -- home, far from them
			assert.is_true(flee(90))
			assert.is_true(flee(100)) -- its health full, 667 over 2160 where it was
			enemies(0)
			heavy(600) -- r 1.11, under SAFE_ENTER
			assert.is_true(flee(100))
			enemies(2) -- r 1.23
			assert.is_false(flee(100))
			assert.is_true(commander.waiting)
			assert.equal(1, lines("bflee unit=10 def=armcom event=back to=home job=nil seconds=4 ratio=1.23"))
			world.units[10].x, world.units[10].z = 384, 384
			enemies(8)
			assert.is_true(flee(50))
			world.units[10].x, world.units[10].z = 32, 32
			enemies(0) -- none
			assert.is_false(flee(100))
			assert.equal(1, lines("event=back to=home job=nil seconds=1 ratio=-1.00"))
		end)

		-- order 87 (pandaro): to the army behind it, else home; stopped it hides
		describe("where", function()
			local CMD = SgoTeam.CMD
			local ARMY ---@type table the place of the only unit of the army
			local assigned ---@type integer the looks for a job of the base

			before_each(function()
				world.ai.alliesam.Base = function()
					return 100, 384 -- the commander at 384, 284 from it
				end
				ARMY = { x = 700, z = 384 }
				world.ai.militarytm.LINES = {
					[0] = {
						count = 1,
						MEMBERS = {
							{
								Position = function()
									return ARMY.x, ARMY.z
								end,
							},
						},
					},
				}
				assigned = 0
				builderstm.assign = function(_, unit)
					assigned = assigned + 1
					unit:Wait()
				end
				world.orders = {}
				world.ai.economytm.NOW.energy.income = 0
			end)

			local function given(command) -- the first parameters of the orders command given
				local OUT = {}
				for _, order in ipairs(world.orders) do
					if order.commands[1] == command then
						OUT[#OUT + 1] = order.params[1][1]
					end
				end
				return OUT
			end

			local function turns(count) -- the turns of BuildersTM: the flight, then the commander
				for _ = 1, count do
					flee(world.units[10].health)
					commander:Turn(world.frame)
				end
			end

			it("the army ahead: it goes home, and calls nobody (order 112)", function()
				enemies(4)
				assert.is_true(flee(90))
				assert.same({ "home", { 100 }, 1 }, { commander.fleeTo, given(CMD.MOVE), #world.orders })
				assert.equal(1, assigned)
				assert.equal(1, lines("bflee unit=10 def=armcom event=leave health=0.90 to=home"))
				enemies(0)
				assert.is_false(flee(100))
			end)

			it("the army behind: a MOVE to its middle, no job; after it while it goes back", function()
				ARMY.x = 300
				enemies(4)
				assert.is_true(flee(90))
				assert.same({ "army", { 300 } }, { commander.fleeTo, given(CMD.MOVE) })
				assert.equal(1, lines("event=leave health=0.90 to=army"))
				world.units[10].cmd = CMD.MOVE
				turns(1)
				ARMY.x = 140
				turns(1)
				ARMY.x = 900 -- ahead: not after it
				turns(1)
				assert.same({ { 300, 140 }, 0 }, { given(CMD.MOVE), assigned })
			end)

			it("to the army by the road with the least threat (order 95)", function()
				ARMY.x = 300
				world.threat[cell(1, 2)], world.threat[cell(2, 2)] = 1, 1
				world.threat[cell(2, 1)] = 1
				world.costPaths["300 384"] = { 384, 128 }
				world.units[10].x = 600
				enemies(4)
				assert.is_true(flee(90))
				local order = world.orders[#world.orders]
				assert.same({ CMD.MOVE, CMD.MOVE }, order.commands)
				assert.same({ 384, 300 }, { order.params[1][1], order.params[2][1] })
				assert.equal(300, commander.walkX)
			end)

			it("stopped in the army with no enemy that may fire there, not whole: home", function()
				ARMY.x = 300
				enemies(4)
				flee(90)
				world.units[10].x = 300
				world.units[10].cmd = nil
				turns(2) -- the enemy still there
				assert.equal(0, assigned)
				enemies(0)
				turns(1)
				assert.same({ 1, { 300, 100 } }, { assigned, given(CMD.MOVE) })
			end)

			-- order 132 (pandaro): under a third of its health always home
			it("under a third of its health it goes home, with the army behind it too", function()
				ARMY.x = 300
				enemies(4)
				assert.is_true(flee(33))
				assert.same({ "home", 1, { 100 } }, { commander.fleeTo, assigned, given(CMD.MOVE) })
				assert.equal(1, lines("event=leave health=0.33 to=home"))
			end)

			for _, case in ipairs({ { name = "in the army", x = 300 }, { name = "on its way to it", x = 384 } }) do
				it(case.name .. " it stays at half its health, under a third goes home, and on at 40%", function()
					ARMY.x = 300
					enemies(4)
					flee(90)
					world.units[10].x, world.units[10].health = case.x, 50
					world.units[10].cmd = case.x == 384 and CMD.MOVE or nil
					turns(2)
					assert.same({ 0, { 300 } }, { assigned, given(CMD.MOVE) })
					world.units[10].health = 33
					turns(1)
					assert.same({ 1, { 300, 100 } }, { assigned, given(CMD.MOVE) })
					world.units[10].health, world.units[10].cmd = 40, CMD.MOVE
					ARMY.x = 140
					turns(3)
					assert.same({ { 300, 100 }, true }, { given(CMD.MOVE), world.ai.alliesam:Fled(10) })
				end)
			end

			it("hidden in the army, under a third of its health: no more cloak, then home to hide", function()
				ARMY.x = 300
				enemies(4)
				world.ai.economytm.NOW.energy.income = 1000
				flee(90)
				world.units[10].x, world.units[10].cmd = 300, nil
				turns(3)
				assert.same({ 1 }, given(37382))
				world.units[10].health = 33
				world.orders = {}
				turns(1)
				assert.same({ 37382, CMD.MOVE }, { world.orders[1].commands[1], world.orders[2].commands[1] })
				assert.same({ { 0 }, { 100 } }, { given(37382), given(CMD.MOVE) })
				assert.equal(1, lines("event=uncloak why=home to=army"))
			end)

			it("stopped it hides with an income of 1000, not of 900; under it no more, once", function()
				ARMY.x = 300
				enemies(4)
				world.ai.economytm.NOW.energy.income = 900
				flee(90)
				world.units[10].cmd = nil
				turns(3)
				assert.same({}, given(37382))
				world.ai.economytm.NOW.energy.income = 1000
				world.units[10].cmd = CMD.MOVE -- it still walks
				turns(1)
				assert.same({}, given(37382))
				world.units[10].cmd = nil
				turns(3)
				assert.same({ 1 }, given(37382))
				assert.equal(1, lines("commander unit=10 event=cloak to=army income=1000"))
				world.ai.economytm.NOW.energy.income = 900
				turns(2)
				world.ai.economytm.NOW.energy.income = 1000 -- not again in this flight
				turns(2)
				assert.same({ 1, 0 }, given(37382))
				assert.equal(1, lines("commander unit=10 event=uncloak why=income to=army income=900"))
			end)

			it("stopped it hides with the marker of its last order in its queue too (order 124)", function()
				ARMY.x = 300
				enemies(4)
				world.ai.economytm.NOW.energy.income = 1000
				flee(90)
				world.units[10].cmd = nil
				world.units[10].mark = commander.orderFrame
				turns(3)
				assert.same({ 1 }, given(37382))
			end)

			it("hidden with no energy for a second of the cloak: no more, and not again in that flight", function()
				ARMY.x = 300
				enemies(4)
				world.ai.economytm.NOW.energy.income = 1000
				commander.cloakCost, world.energy = 100, 101
				flee(90)
				world.units[10].cmd = nil
				turns(3)
				assert.same({ 1 }, given(37382))
				world.energy = 100
				turns(1)
				assert.same({ 1, 0 }, given(37382))
				assert.equal(1, lines("commander unit=10 event=uncloak why=energy to=army income=1000 energy=100"))
				world.energy = 1000
				turns(2)
				assert.same({ 1, 0 }, given(37382))
				enemies(0)
				world.units[10].cmd = CMD.MOVE
				assert.is_false(flee(100)) -- back
				enemies(4)
				flee(90) -- the next flight
				world.units[10].cmd = nil
				turns(3)
				assert.same({ 1, 0, 1 }, given(37382))
			end)

			it("home to hide: no job, the middle of the base; no more hidden when it is back", function()
				world.ai.militarytm.LINES = {}
				enemies(4)
				world.ai.economytm.NOW.energy.income = 1200
				flee(90)
				assert.same({ "home", 0, { 100 } }, { commander.fleeTo, assigned, given(CMD.MOVE) })
				world.units[10].x, world.units[10].cmd = 100, nil
				turns(2)
				assert.same({ 1 }, given(37382))
				enemies(0)
				world.units[10].health = 100
				turns(1)
				assert.same({ { 1, 0 }, false }, { given(37382), world.ai.alliesam:Fled(10) })
				assert.equal(1, lines("event=uncloak why=end"))
			end)
		end)
	end)

	-- order 52: the dgun, at 250 of range, 18 of half width, 500 of energy a shot (as armcom)
	describe("its dgun", function()
		local CMD = SgoTeam.CMD

		before_each(function()
			local UNIT = world.ai.armygm.UNITS.armcom
			UNIT.dgunRange, UNIT.dgunHalf, UNIT.dgunCost = 250, 18, 500
			UNIT.dgunWeapon = 3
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
			world.ai.commandertm:LookDgun()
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

		it("its target is chosen by CommanderTM, that gives no order (order 95, 28e)", function()
			local commandertm = world.ai.commandertm
			local function target() -- its ID, then what dgunTarget tells of it
				local ENEMY, metal, allies, energy, near, why = commandertm:dgunTarget(commander.CARD)
				return { ENEMY and ENEMY.id or 0, metal, allies, energy, near, why }
			end
			assert.same({ 0, 0, 0, 501, 0, "look" }, target())
			enemy(901, "armpw", 584, 384) -- 54
			enemy(902, "armwar", 384, 584) -- 270
			ally(801, "armrock", 384, 484) -- 120: in the strip of the second
			assert.same({ 902, 270, 120, 501, 1 }, target())
			world.energy = 500
			assert.same({ 0, 0, 0, 500, 0, "energy" }, target())
			assert.same({}, world.orders)
			assert.is_nil(commander.dgunID)
		end)

		it("fires at an enemy within its range, not beyond it", function()
			enemy(901, "armwar", 384 + 251, 384)
			assert.is_nil(shot())
			world.units[901].x = 384 + 249
			assert.equal(901, shot())
		end)

		-- order 95, 6d: the places of EnemyAM are the ones of its last turn, up to 57 frames old
		it("by where the enemy is now, not at the last turn of EnemyAM", function()
			enemy(901, "armwar", 584, 384)
			world.units[901].x = 384 + 251 -- gone out of range since
			assert.is_nil(shot())
			world.ai.enemyam.LIST[1].x, world.units[901].x = 384 + 400, 584 -- come in range since
			assert.equal(901, shot())
			world.orders, commander.dgunID = {}, nil
			world.ai.enemyam.LIST[1].x, world.ai.enemyam.LIST[1].z = nil, nil -- seen since, no turn yet
			assert.equal(901, shot())
			world.orders, commander.dgunID = {}, nil
			world.units[901] = nil -- the engine gives no place
			assert.is_nil(shot())
		end)

		it("over the allies in the strip toward where the enemy is now", function()
			enemy(901, "armpw", 584, 384) -- 54
			ally(801, "armrock", 384, 484) -- 120: to the side
			world.units[901].x, world.units[901].z = 384, 584 -- behind the ally now
			assert.is_nil(shot())
			world.units[901].x, world.units[901].z = 584, 384
			world.ai.enemyam.LIST[1].x, world.ai.enemyam.LIST[1].z = 384, 584 -- it was behind it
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
			SgoTeam.fled(world, 10, true)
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

		-- order 95, 6e: a turn of its own every 8 frames, not the one of BuildersTM every 57
		it("fires at an enemy that comes in range between two turns of BuildersTM", function()
			enemy(901, "armwar", 384 + 300, 384)
			world.frame = 57
			builderstm:Update()
			world.orders = {}
			world.frame = 64
			world.ai.commandertm:LookDgun()
			assert.equal(0, #world.orders)
			world.units[901].x = 384 + 200
			world.frame = 72
			world.ai.commandertm:LookDgun()
			assert.equal(1, #world.orders)
			assert.equal(901, world.orders[1].params[1][4])
		end)

		it("gives no shot in the turn of BuildersTM", function()
			enemy(901, "armwar", 584, 384)
			commander:Turn(world.frame)
			for _, order in ipairs(world.orders) do
				assert.are_not.equal(CMD.INSERT, order.commands[1])
			end
			assert.is_nil(commander.dgunID)
		end)

		it("nothing near: neither the place of an enemy nor the allies are looked at", function()
			local enemyam, alliesam, asked, counted = world.ai.enemyam, world.ai.alliesam, 0, 0
			local where, near = enemyam.Where, alliesam.Near
			enemyam.Where = function(...)
				asked = asked + 1
				return where(...)
			end
			alliesam.Near = function(...)
				counted = counted + 1
				return near(...)
			end
			enemy(901, "armpw", 384 + 2000, 384)
			assert.is_nil(shot())
			assert.same({ 0, 0 }, { asked, counted })
			enemyam.LIST[1].x, world.units[901].x = 384 + 300, 384 + 300 -- near, out of range
			assert.is_nil(shot())
			assert.same({ 1, 0 }, { asked, counted })
			enemyam.LIST[1].x, world.units[901].x = 584, 584
			enemy(902, "armwar", 384, 584)
			assert.equal(902, shot())
			assert.same({ 3, 1 }, { asked, counted }) -- the allies once for the two in range
		end)

		it("no second shot while the first is on its way; its target dead, the next one at once", function()
			enemy(901, "armwar", 584, 384)
			enemy(902, "armpw", 384, 584)
			assert.equal(901, shot())
			world.units[10].cmd = CMD.MANUALFIRE
			world.frame = world.frame + 40
			assert.is_nil(shot()) -- firing, long after it was given
			world.units[10].cmd = nil
			world.frame = world.frame + 29
			assert.is_nil(shot()) -- 30 since it was last seen firing
			assert.equal(901, shot()) -- 31: it missed
			assert.equal(1, lines("dgun unit=10 target=901 def=armwar metal=270 allies=0 energy=501 given=1 hit=0"))
			world.units[10].cmd = CMD.MANUALFIRE
			assert.is_nil(shot())
			world.units[10].cmd = nil
			world.units[901].dying = true
			table.remove(world.ai.enemyam.LIST, 1)
			assert.equal(902, shot())
		end)

		-- order 95, 33c: its command may come and go between two looks: the dgun that loads again says that it fired
		it("no second shot while one that no look has seen is on its way", function()
			enemy(901, "armwar", 584, 384)
			assert.equal(901, shot())
			local given = world.frame
			world.units[10].RELOADS = { [3] = given + 25 + 27 } -- fired 25 frames after it was given
			world.frame = given + 30
			assert.is_nil(shot()) -- 31 since it was given
			world.frame = given + 60
			assert.is_nil(shot()) -- 30 since it was seen to load again
			assert.equal(0, lines("dgun unit=10"))
			assert.equal(901, shot()) -- 31: it missed
			assert.equal(1, lines("dgun unit=10 target=901 def=armwar metal=270 allies=0 energy=501 given=1 hit=0"))
		end)

		it("the target of a shot that no look has seen is dead: the next one at once", function()
			enemy(901, "armwar", 584, 384)
			enemy(902, "armpw", 384, 584)
			assert.equal(901, shot())
			world.units[10].RELOADS = { [3] = world.frame + 30 }
			world.units[901].dying = true
			table.remove(world.ai.enemyam.LIST, 1)
			world.frame = world.frame + 7
			assert.equal(902, shot())
			assert.equal(1, lines("dgun unit=10 target=901 def=armwar metal=270 allies=0 energy=501 given=1 hit=1"))
		end)

		it("a shot that has not fired is given again: the dgun loaded, or loading since before", function()
			enemy(901, "armwar", 584, 384)
			assert.equal(901, shot())
			world.units[10].RELOADS = { [1] = world.frame + 90, [3] = world.frame + 5 } -- another weapon; changed, past at the look
			world.frame = world.frame + 30
			assert.equal(901, shot())
			assert.equal(1, lines("target=901 def=armwar metal=270 allies=0 energy=501 given=0 hit=0"))
			commander.dgunID = nil
			world.units[10].RELOADS[3] = world.frame + 90 -- loading when it is given, and the same after
			assert.equal(901, shot())
			world.frame = world.frame + 30
			assert.equal(901, shot())
			assert.equal(2, lines("target=901 def=armwar metal=270 allies=0 energy=501 given=0 hit=0"))
		end)

		it("its walk does not take the shot away, but for another place or after a whole turn", function()
			commander:walkTo(700, 700, "place")
			enemy(901, "armwar", 584, 384)
			assert.equal(901, shot())
			world.units[10].cmd = CMD.MANUALFIRE
			world.orders = {}
			world.frame = world.frame + 56
			commander:walkTo(700, 700, "place")
			assert.equal(0, #world.orders)
			commander:walkTo(800, 700, "place")
			assert.same({ 1, CMD.MOVE }, { #world.orders, world.orders[1].commands[1] })
			world.frame = world.frame + 1
			commander:walkTo(800, 700, "place")
			assert.equal(2, #world.orders)
		end)

		it("its walk to the same place is given again while it shoots, if a job took the place of its MOVE", function()
			commander:walkTo(700, 700, "flee")
			world.frame = world.frame + 10
			commander:Build("solar", 0, world.ids.armsolar, 100, 700)
			world.frame = world.frame + 10
			enemy(901, "armwar", 584, 384)
			assert.equal(901, shot())
			world.units[10].cmd = CMD.MANUALFIRE
			world.orders = {}
			commander:walkTo(700, 700, "flee")
			assert.same({ 1, CMD.MOVE }, { #world.orders, world.orders[1].commands[1] })
			commander:walkTo(700, 700, "flee")
			assert.equal(1, #world.orders)
		end)

		-- order 147 (pandaro): the dgun does not fire under the water
		it("none while it is under the water", function()
			local depth = 21
			local UNIT = world.ai.armygm.UNITS.armcom
			UNIT.LAYER = "X"
			world.env.Spring.GetGroundHeight = function()
				return -depth
			end
			enemy(901, "armwar", 584, 384)
			assert.is_nil(shot())
			assert.equal("water", (select(6, world.ai.commandertm:dgunTarget(commander.CARD))))
			depth = 20
			assert.equal(901, shot())
			UNIT.LAYER = nil
		end)

		it("a shot that has not fired after a turn is taken away, fleeing too", function()
			enemy(901, "armwar", 584, 384)
			SgoTeam.fled(world, 10, true)
			assert.equal(901, shot())
			local given = world.frame
			world.units[10].cmd = CMD.MANUALFIRE
			world.orders = {}
			world.frame = given + 56
			world.ai.commandertm:LookDgun()
			assert.equal(0, #world.orders)
			world.frame = given + 57
			world.ai.commandertm:LookDgun()
			assert.equal(1, #world.orders)
			local ORDER = world.orders[1]
			assert.same(
				{ { CMD.REMOVE }, { { CMD.MANUALFIRE } }, { CMD.OPT_ALT } },
				{ ORDER.commands, ORDER.params, ORDER.options }
			)
			assert.is_nil(commander.dgunID)
			assert.equal(1, lines("dgun unit=10 target=901 def=armwar metal=270 allies=0 energy=501 given=1 hit=0"))
		end)

		it("none while it is not ready", function()
			enemy(901, "armwar", 584, 384)
			commander.ready = false
			assert.is_nil(shot())
			commander.ready = true
			assert.equal(901, shot())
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
			world.ai.commandertm:LookDgun()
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

		it("not known to EnemyAM: type; its place there out of range: a shot, no line", function()
			enemy(901, "armwar", 584, 384)
			turn()
			assert.equal(1, lines("target=901 def=armwar metal=270 distance=200 why=type allies=0 energy=501"))
			enemy(902, "armpw", 384, 584, true).x = 384 + 300 -- EnemyAM saw it farther
			turn()
			assert.equal(902, world.orders[1].params[1][4])
			assert.equal(0, lines("dgunno unit=10 target=902"))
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

	-- order 59 (pandaro): its job is to stay with its units
	-- order 64 (pandaro): the commander managed only by CommanderB. Its place with the army: behind the row of its
	-- units by 0.75 of its build distance (200: 150), in from the flanks by as much; the base at 0, 384
	describe("at the front (order 64)", function()
		local militarytm ---@type table
		local LINE ---@type table the army: units at UNITS_AT (x, z)
		local UNITS_AT ---@type number[][]
		local PASSED ---@type boolean? TacticTM:BehindLine of every place: nil without a line

		local function fightAt() -- x, z of its last FIGHT, nil if none
			for n = #world.orders, 1, -1 do
				local ORDER = world.orders[n]
				if ORDER.unit == 10 and ORDER.commands[1] == SgoTeam.CMD.FIGHT then
					return ORDER.params[1][1], ORDER.params[1][3]
				end
			end
		end

		local function member(n, category, range)
			return {
				UNIT = { category = category or "attack", RANGE = { A = range or 0 } },
				Position = function()
					local AT = UNITS_AT[n]
					if AT then
						return AT[1], AT[2]
					end
				end,
			}
		end

		local function army(...) -- the units of the army at these places, { x, z } each
			UNITS_AT = { ... }
			LINE.count = #UNITS_AT
			for n = 1, LINE.count do
				LINE.MEMBERS[n] = LINE.MEMBERS[n] or member(n)
			end
		end

		local function turn()
			world.frame = world.frame + 30
			commander:Turn(world.frame)
			return commander.CARD.step
		end

		before_each(function()
			world.ai.armygm.UNITS.armcom.buildDistance = 200
			world.ai.managementtm.OpeningOver = function()
				return true
			end
			world.ai.alliesam.Base = function()
				return 0, 384
			end
			PASSED = nil
			tactictm.BehindLine = function()
				return PASSED
			end
			militarytm = world.ai.militarytm
			LINE = { count = 0, MEMBERS = {} }
			militarytm.LINES = { [0] = LINE }
			army({ 900, 384 })
			SgoTeam.armyIs(tactictm, "line")
			statictm.LightVote = function()
				return 0
			end
			world.ai.placementtm.RadarPlaces = function()
				return {}
			end
			world.energy = 0 -- block 2, RAD-2: no limit of energy on a radar
			builderstm.frontNano = function()
				return false
			end
			world.ai.staticam.OpenBreach = function()
				return { count = 0 }
			end
			commander.CARD.step = 2
			world.orders = {}
		end)

		it("behind the army by FIGHT, 150 behind its row; again once it moved", function()
			local commandertm = world.ai.commandertm
			assert.same({ false, false }, { commandertm:WithArmy(10), commandertm:WithArmy(21) }) -- 21 is no commander
			commander:Job()
			assert.is_true(commandertm:WithArmy(10))
			assert.same({ 750, 384, "commander:army" }, { fightAt(), select(2, fightAt()), commander.need })
			local orders = #world.orders
			commander:Job() -- the same place: no order
			assert.equal(orders, #world.orders)
			army({ 1300, 384 })
			commander:Job()
			assert.same({ 1150, 384 }, { fightAt() })
		end)

		it("waits where it is while its place is lost to the enemies; not when it follows a push (order 95)", function()
			local LIST = world.ai.enemyam.LIST
			commander:Job()
			assert.same({ 750, 384 }, { fightAt() })
			world.units[10].cmd = SgoTeam.CMD.FIGHT -- on its way
			world.ai.armygm.UNITS.armcom.metalCost = 1500 -- its strength 1000
			local HEAVY = { metalCost = 900, mtype = "bot", RANGE = { G = 200 } } -- 1.1
			LIST[1] = { UNIT = HEAVY, x = 800, z = 384 }
			commander:Job()
			local order = world.orders[#world.orders]
			assert.same({ SgoTeam.CMD.MOVE, 384 }, { order.commands[1], order.params[1][1] })
			assert.same({ "commander:army", true }, { commander.need, commander.waiting })
			assert.is_false(world.ai.commandertm:WithArmy(10))
			world.units[10].cmd = nil
			local orders = #world.orders
			commander:Job()
			assert.equal(orders, #world.orders) -- stopped: no more orders
			HEAVY.metalCost = 800 -- 1.25
			commander:Job()
			assert.same({ orders + 1, 750 }, { #world.orders, (fightAt()) })
			HEAVY.metalCost, world.orders = 900, {}
			commander.CARD.armyX, commander.CARD.pushing = nil, true
			commander:Job()
			assert.same({ 750, 384 }, { fightAt() }) -- MayPush weighs it
		end)

		it("does not walk to a cell of the line that is lost (order 95)", function()
			army() -- no army
			tactictm.ClosestFront = function()
				return 900, 384
			end
			world.ai.armygm.UNITS.armcom.metalCost = 1500 -- its strength 1000
			local HEAVY = { metalCost = 900, mtype = "bot", RANGE = { G = 200 } }
			world.ai.enemyam.LIST[1] = { UNIT = HEAVY, x = 900, z = 384 }
			commander:Job()
			assert.same({ 0, "commander:wait" }, { #world.orders, commander.need })
			HEAVY.metalCost = 800
			commander:Job()
			assert.equal(900, world.orders[1].params[1][1])
		end)

		it(
			"on a stretch 150 behind a row of 5 units 1000 wide, 150 in from each flank; a narrow row its middle",
			function()
				world.ai.alliesam.Base = function()
					return 0, 500
				end
				army({ 1000, 0 }, { 1000, 250 }, { 1000, 500 }, { 1000, 750 }, { 1000, 1000 })
				local unit = world.units[10]
				local function place(z) -- the commander at 0, z
					unit.x, unit.z = 0, z
					local x, placeZ = world.ai.commandertm:ArmyPlace(10)
					return { x, placeZ }
				end
				assert.same({ 850, 150 }, place(0)) -- the stretch: from 150 to 850
				assert.same({ 850, 850 }, place(2000))
				assert.same({ 850, 600 }, place(600))
				army({ 1000, 450 }, { 1000, 500 }, { 1000, 550 }) -- 100 wide, under 2 x 150
				assert.same({ 850, 500 }, place(0))
				assert.same({ 850, 500 }, place(2000))
			end
		)

		it("with a mobile antiair in the army, within its range on the air (order 63)", function()
			army({ 900, 384 }, { 400, 384 })
			LINE.MEMBERS[2] = member(2, "antiair", 50)
			commander:Job() -- 150 behind the middle (650): 500, 100 from the antiair: 50 from it
			assert.same({ 450, 384 }, { fightAt() })
		end)

		it("an LLT by the vote, the nano of the line and the radar, only in its area", function()
			local far, near = world.grid.gridArea, world.grid:RawPosToIndex(750, 384) -- far: the last cell
			statictm.LightVote = function(self) -- as addCell: only the cells of the area
				local count = 0
				for _, i in ipairs({ far, near }) do
					local POS = world.grid.CELLS[i].POS
					if (POS.x - self.voteAreaX) ^ 2 + (POS.z - self.voteAreaZ) ^ 2 <= self.voteAreaR ^ 2 then
						count = count + 1
						self.VOTES[count] = { i = i, defID = world.ids.armllt, breach = 1 }
					end
				end
				return count
			end
			builderstm.mayDefend = function()
				return true
			end
			world.ai.controlam.SafeTo = function()
				return true
			end
			statictm.voteLine = function() end
			local placementtm = world.ai.placementtm
			placementtm.Taken = function() end
			local CELL ---@type integer?
			placementtm.PlaceInCell = function(_, _, _, _, _, i)
				CELL = i
				local POS = world.grid.CELLS[i].POS
				return 5, POS.x, POS.z
			end
			commander:Job()
			assert.same({ "defence", "commander:llt", near }, { commander.job, commander.need, CELL })
			statictm.LightVote = function()
				return 0
			end
			local AREA ---@type number[]?
			builderstm.frontNano = function(_, unit, x, z, radius)
				AREA = { x, z, radius }
				unit.job = "frontnano"
				return true
			end
			commander:Job()
			assert.same({ "frontnano", { 750, 384, 150 } }, { commander.job, AREA })
			builderstm.frontNano = function()
				return false
			end
			local RADARS = { { kind = "mex", x = 1900, z = 1900, distance = 4000 } } -- out of the area: no radar
			world.ai.placementtm.RadarPlaces = function()
				return RADARS
			end
			local TRIED = {}
			builderstm.tryOutpost = function(_, unit, _, x)
				TRIED[#TRIED + 1] = x
				if x == 800 then -- block 2, RAD-4: refused, the next
					return false, "place"
				end
				unit.job = "radar"
				return true
			end
			commander:Job()
			assert.equal("commander:army", commander.need)
			RADARS[2] = { kind = "mex", x = 800, z = 384, distance = 3000 } -- of the area, after the one out of it
			RADARS[3] = { kind = "mex", x = 850, z = 384, distance = 2000 }
			commander:Job()
			assert.same({ "radar", "commander:radar", { 800, 850 } }, { commander.job, commander.need, TRIED })
		end)

		it("on the line no job past it: neither a tower nor the radar", function()
			statictm.LightVote = function(self)
				self.VOTES[1] = { i = world.grid:RawPosToIndex(750, 384), breach = 1 }
				return 1
			end
			builderstm.mayDefend, world.ai.controlam.SafeTo =
				function()
					return true
				end, function()
					return true
				end
			world.ai.placementtm.PlaceInCell = function()
				return 5, 750, 384
			end
			world.ai.placementtm.RadarPlaces = function()
				return { { kind = "mex", x = 850, z = 384, distance = 2000 } }
			end
			builderstm.tryOutpost = function(_, unit)
				unit.job = "radar"
				return true
			end
			PASSED = false -- past the line
			commander:Job()
			assert.same({ nil, "commander:army" }, { commander.job, commander.need })
		end)

		-- order 60: the glitch
		it("free with the army still, one vote; the army moved or HELP_RECHECK later, a new one", function()
			local votes, AREA = 0, {}
			statictm.LightVote = function(self)
				votes, AREA = votes + 1, { self.voteAreaX, self.voteAreaZ, self.voteAreaR }
				return 0
			end
			commander:Job()
			commander:Job()
			assert.same({ 1, { 750, 384, 150 }, nil }, { votes, AREA, statictm.voteAreaR })
			army({ 1000, 384 }) -- moved 100: no vote
			commander:Job()
			assert.equal(1, votes)
			army({ 1100, 384 }) -- moved 200 from the vote
			commander:Job()
			commander:Job()
			assert.equal(2, votes)
			world.frame = world.frame + builderstm.HELP_RECHECK
			commander:Job()
			assert.equal(3, votes)
		end)

		it("follows a push in advantage, with no enemy of level 2 and safe; not with one of them", function()
			SgoTeam.armyIs(tactictm, "advance")
			tactictm.PUSH = { i = 812 }
			world.pushAdvantage = { 3, false } -- the estimate under the start
			assert.same({ 2, false }, { turn(), commander.CARD.pushing })
			commander:Job() -- a push it does not follow: at the line, no FIGHT with the army
			assert.same({ "commander:wait", nil }, { commander.need, fightAt() })
			world.pushAdvantage = { 3, true }
			world.armyLevel = 2
			turn()
			assert.is_false(commander.CARD.pushing)
			world.armyLevel = 1
			local ratio = 1.1 ---@type number ours over the enemies at its place (order 95)
			world.ai.controlam.StayRatio = function()
				return ratio
			end
			turn()
			assert.is_false(commander.CARD.pushing)
			ratio = 1.2
			turn()
			ratio = 1.1 -- it goes on until it would flee
			turn()
			assert.same({ true, true }, { commander.CARD.pushing, commander.waiting })
			assert.equal(1, lines("commanderpush unit=10 event=follow why=go cell=812 x=384 z=384 armyx=900 armyz=384"))
			commander:Job()
			assert.same({ 750, 384 }, { fightAt() })
			world.armyLevel = 2 -- an enemy of level 2 seen: it leaves the push
			turn()
			assert.is_false(commander.CARD.pushing)
			assert.equal(1, lines("commanderpush unit=10 event=leave why=t2"))
			world.armyLevel = 1
			ratio = 1.2
			turn()
			ratio = 1
			turn()
			assert.is_false(commander.CARD.pushing)
			assert.equal(1, lines("commanderpush unit=10 event=leave why=unsafe"))
			world.pushAdvantage = nil -- the push over: none to leave again
			turn()
			assert.equal(0, lines("why=nopush"))
		end)

		it(
			"following the push, its place and its jobs never farther from the base than the middle of the army",
			function()
				SgoTeam.armyIs(tactictm, "advance")
				world.pushAdvantage = { 3, true }
				army({ 1000, 300 }, { 1000, 468 }) -- the middle 1000, 384
				turn()
				local x, z = world.ai.commandertm:ArmyPlace(10)
				assert.same({ true, 850, 384 }, { commander.CARD.pushing, x, z })
				PASSED = false -- past the line: no matter in the push
				assert.is_true(world.ai.commandertm:MayWork(10, 990, 600))
				assert.is_false(world.ai.commandertm:MayWork(10, 1010, 384))
				army({ 1100, 600 }, { 900, 800 }) -- the middle 1000, 700
				world.ai.commandertm:ArmyPlace(10)
				assert.is_true(world.ai.commandertm:MayWork(10, 999, 700))
				assert.is_false(world.ai.commandertm:MayWork(10, 1001, 700))
			end
		)

		it("follows the T2 of the extractors while it has a job, with a breach open too", function()
			SgoTeam.place(world, 41, "armack", 1, 600, 384)
			local t2 = SgoTeam.behaviour(world, 41)
			t2.ready, t2.waiting, t2.job, t2.post = true, false, "mex2", "mex"
			builderstm.t2Mex = t2
			world.ai.staticam.OpenBreach = function()
				return { count = 1 }
			end
			assert.same({ 3, "follow", 41 }, { turn(), commander.job, commander.leaderID })
			assert.equal(1, lines("commander unit=10 step=3 name=t2mex from=2 why=t2mex"))
			t2.waiting = true -- with no job: not beside it, an expander again (block 2)
			assert.equal(1, turn())
			assert.equal(1, lines("step=1 name=expansion from=3 why=none"))
			t2.waiting = false
			builderstm:release(commander)
			assert.equal(3, turn())
		end)

		-- S8 (pandaro): with no lab at all it is of a builder, or of the opening open again
		it("out of the opening it makes the T1 lab only without an eco, never with no lab at all", function()
			local eco = true
			builderstm.EcoAlive = function()
				return eco
			end
			local function needAt(step, why)
				t1Again = why
				builderstm:release(commander)
				commander.CARD.step = step
				commander:Job()
				return commander.need
			end
			for step = 1, 4 do
				assert.are_not.equal("t1lab", needAt(step, "nolab"))
			end
			assert.are_not.equal("t1lab", needAt(2, "builders")) -- it is of the eco
			eco = false
			for step = 1, 4 do
				assert.are_not.equal("t1lab", needAt(step, "nolab"))
			end
			assert.are_not.equal("t1lab", needAt(1, "builders"))
			assert.equal("t1lab", needAt(2, "builders"))
		end)

		it("with no lab at all it goes on with the one it follows", function()
			SgoTeam.place(world, 41, "armack", 1, 600, 384)
			local t2 = SgoTeam.behaviour(world, 41)
			t2.ready, t2.waiting, t2.job, t2.post = true, false, "mex2", "mex"
			builderstm.t2Mex = t2
			assert.same({ 3, "follow" }, { turn(), commander.job })
			assert.same({ 3, "follow" }, { turn(), commander.job })
			t1Again = "nolab"
			assert.same({ 3, "follow", 41 }, { turn(), commander.job, commander.leaderID })
		end)

		-- order 68 (pandaro): no more home with the army back; order 88: an LLT on its line, once a retreat
		it(
			"the army back: at the front, an LLT once on the point of its line closest to it; then behind the army",
			function()
				SgoTeam.armyIs(tactictm, "back")
				tactictm.retreats = 1
				militarytm.backPoints = function()
					return { 2000, 600 }, { 2000, 384 }, 2
				end
				assert.equal(2, turn())
				assert.is_true(commander:Job())
				assert.same({ "llt", "commander:steptower" }, { commander.job, commander.need })
				local _, x, z = (function()
					local ORDER = world.orders[#world.orders]
					return ORDER.commands[1], ORDER.params[1][1], ORDER.params[1][3]
				end)()
				assert.is_true((x - 600) ^ 2 + (z - 384) ^ 2 <= 256 * 256)
				builderstm:release(commander)
				commander:Job() -- the same retreat: behind the army
				assert.equal("commander:army", commander.need)
				world.ai.buildingstm:LastChoice(2) -- it had one: no other for the last choice
				assert.is_false(world.ai.commandertm:stepTower(world.ai.commandertm.CARDS[10]))
				world.ai.buildingstm:LastChoice(0)
				tactictm.retreats = 2 -- the next one: another LLT
				builderstm:release(commander)
				commander:Job()
				assert.equal("commander:steptower", commander.need)
				assert.equal(0, lines("step=4"))
			end
		)

		it("with no place for the LLT of the retreat, or for the one of the vote: again for the last choice", function()
			local commandertm, statictm = world.ai.commandertm, world.ai.statictm
			local CARD, looks = commandertm.CARDS[10], 0
			local function none()
				looks = looks + 1
			end
			statictm.RetreatTower, statictm.AreaTower = none, none
			SgoTeam.armyIs(tactictm, "back")
			tactictm.retreats = 1
			for _, look in ipairs({
				function()
					return commandertm:stepTower(CARD)
				end,
				function()
					return commandertm:armyTower(CARD, 600, 384, 100, 100)
				end,
			}) do
				looks = 0
				local LOOKS = {}
				for n, choice in ipairs({ 0, 0, 1, 2, 2, 0 }) do
					world.ai.buildingstm:LastChoice(choice, {})
					assert.is_false(look())
					LOOKS[n] = looks
				end
				assert.same({ 1, 1, 2, 3, 3, 3 }, LOOKS)
			end
		end)

		it("home from the first enemy of level 3 seen, also with none in sight any more", function()
			local jobs = 0
			builderstm.intentJob = function(_, unit, noMex)
				jobs = jobs + 1
				unit:Clear()
				unit.job = "intent"
				return noMex
			end
			world.t3Seen = true
			assert.same({ 4, "intent", "home" }, { turn(), commander.job, builderstm:limitOf(commander) })
			assert.equal(1, lines("commander unit=10 step=4 name=home from=2 why=t3 x=384 z=384 armyx=900 armyz=384"))
			world.armyLevel = 2
			assert.equal(4, turn())
			assert.equal(1, lines("commander unit=10 step="))
			builderstm.intentJob = function()
				return false
			end
			builderstm.tryHelp = function()
				return false
			end
			builderstm:release(commander)
			world.units[10].x = 2000 -- out of the base
			commander:Job() -- nothing to do: to the middle of the base
			assert.same(
				{ "commander:home", SgoTeam.CMD.MOVE },
				{ commander.need, world.orders[#world.orders].commands[1] }
			)
		end)

		it("home for an enemy of level 3 it helps the lab that works, not the lab of level 2 under way", function()
			world.ai.labstm.Input = function(_, name)
				return name == "t2Building" and 1 or 0
			end
			builderstm.intentJob = function()
				return false
			end
			SgoTeam.place(world, 30, "armlab", 1, 200, 384) -- finished, it makes something, the closest
			SgoTeam.finished(world, 30)
			world.units[30].building = 31
			SgoTeam.place(world, 40, "armalab", 1, 200, 640).beingBuilt = true
			SgoTeam.place(world, 21, "armck", 1, 200, 600)
			local maker = SgoTeam.behaviour(world, 21)
			maker.job, maker.buildingID = "lab", 40 -- it works on it
			world.t3Seen = true
			assert.same({ 4, "assist", 30 }, { turn(), commander.job, commander.buildingID })
		end)

		-- order 95, after the close, 33b; block 2: no more home for the lab of level 2, so no lab is left to the others
		it("a lab of level 1 that nobody works on is taken by whoever is free, the commander too", function()
			world.ai.labstm.Input = function(_, name)
				return name == "t2Building" and 1 or 0
			end
			SgoTeam.place(world, 30, "armlab", 1, 200, 384).beingBuilt = true -- the first of the list
			SgoTeam.place(world, 40, "armalab", 1, 200, 640).beingBuilt = true
			SgoTeam.place(world, 21, "armck", 1, 200, 600)
			local maker = SgoTeam.behaviour(world, 21)
			maker.job, maker.buildingID = "lab", 40 -- it works on the one of level 2; nobody on the other
			local function takes(builder)
				builderstm:release(builder)
				return builderstm:resumeLab(builder) and builder.buildingID
			end
			assert.equal(30, takes(commander))
			builderstm:release(commander)
			SgoTeam.place(world, 22, "armck", 1, 200, 500)
			assert.equal(30, takes(SgoTeam.behaviour(world, 22)))
			assert.is_false(takes(commander)) -- one is on each
			builderstm:release(maker)
			assert.equal(40, takes(commander)) -- the one of level 2 left alone
		end)

		it("no other module gives it a job: not the vote past the line, not a leader", function()
			builderstm.FACTION = builderstm.FACTION or {}
			builderstm.helpJob = function()
				error("a leader for the commander")
			end
			builderstm:release(commander)
			builderstm:assign(commander)
			assert.equal("commander:army", commander.need)
			SgoTeam.armyIs(tactictm, "advance") -- the army pushes, the commander does not follow
			assert.is_false(commander.CARD.pushing)
			local free ---@type boolean?
			statictm.LightVote = function(self, builder)
				free = builder.isCommander and builder.CARD.pushing
				return 0
			end
			commander:Job()
			assert.is_nil(free) -- no vote at all out of the push it does not follow
		end)
	end)

	-- order 52: the builders of the push (order 59: by FIGHT), at 200 of build distance
	describe("the builders of the push", function()
		local CMD = SgoTeam.CMD
		local PUSH ---@type number[]? x, z, radius of the push; nil without one

		before_each(function()
			world.ai.armygm.UNITS.armcom.buildDistance = 200
			world.ai.managementtm.OpeningOver = function()
				return true
			end
			PUSH = nil
			world.ai.militarytm = world.ai.militarytm or {}
			world.ai.militarytm.PushRepair = function()
				if PUSH then
					return PUSH[1], PUSH[2], PUSH[3], 150
				end
			end
			world.ai.ecoam.WorkNear = function() -- order 59: nothing to do where it stands
				return false
			end
			commander.CARD.step = 2
			world.orders = {}
		end)

		local function pushes(ORDER, x, z) -- order 59: a FIGHT to the place
			assert.same({ CMD.FIGHT }, ORDER.commands)
			assert.same({ { x, 10, z } }, ORDER.params)
		end

		it(
			"the builders at the front with no job go with the push, a job takes them away; after it to the front",
			function()
				tactictm.InLane = function()
					return true
				end
				world.ai.alliesam.InBase = function(_, _, x)
					return x < 400
				end
				tactictm.ClosestFront = function()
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

		it("an expander does not go with the push (order 104): it expands", function()
			SgoTeam.place(world, 21, "armck", 1, 700, 384)
			local expander = SgoTeam.behaviour(world, 21)
			expander.ready, expander.waiting, expander.post = true, true, "expansion"
			PUSH = { 800, 384, 250 }
			builderstm:pushRepair()
			assert.equal(0, #world.orders)
		end)

		it("not sent behind the army where it would flee: no going back and forth under a tower (order 95)", function()
			SgoTeam.place(world, 21, "armck", 1, 384, 384)
			local builder, enemyam = SgoTeam.behaviour(world, 21), world.ai.enemyam
			builder.ready, builder.waiting = true, true
			tactictm.InLane = function()
				return true
			end
			world.ai.alliesam.InBase = function()
				return false
			end
			PUSH = { 1000, 640, 250 }
			enemyam.STATICS[801] = { UNIT = world.DEFS[world.ids.armllt], POS = { x = 1000, z = 700 } }
			world.threat[world.grid:RawPosToIndex(1000, 640)] = 85
			for _ = 1, 12 do
				world.frame = world.frame + 60
				builderstm:flee(world.frame)
				builderstm:pushRepair()
				local ORDER = world.orders[#world.orders]
				if ORDER then -- it is where it was sent
					local PLACE = ORDER.params[#ORDER.params]
					world.units[21].x, world.units[21].z = PLACE[1], PLACE[3]
				end
			end
			assert.equal(0, #world.orders) -- it waits
			enemyam.STATICS[801], world.threat = nil, {} -- the army destroyed it
			builderstm:flee(world.frame)
			builderstm:pushRepair()
			assert.equal(1, #world.orders)
			pushes(world.orders[1], 1000, 640, 250)
		end)
	end)
end)
