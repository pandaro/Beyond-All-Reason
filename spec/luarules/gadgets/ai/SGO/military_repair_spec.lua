---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_repair.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z

describe("SGO military_repair", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, list ---@type table, table

	local function health(behaviour, value) -- of 100
		world.units[behaviour.id].health = value
	end

	-- the last order, as unit, command, x, z
	local function lastOrder()
		local order = world.orders[#world.orders]
		return { order.unit, order.commands[1], order.params[1][1], order.params[1][3] }
	end

	-- a squad of 2 armpw that forms, at its rally point at the base
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		list = M.army(2)
		M.atBase(list)
		M.turn()
		SQUAD = M.squadOf(list[1])
		SQUAD.rallyX, SQUAD.rallyZ = BASE_X, BASE_Z
	end)

	describe("a hit", function()
		it("the squad is hurt and in contact; the unit stays in it", function()
			health(list[1], 10)
			assert.same({ false, false }, { SQUAD.contact, SQUAD.hit })
			militarytm:Damaged(list[1], nil)
			assert.same({ true, true }, { SQUAD.contact, SQUAD.hit })
			assert.equal(2, #SQUAD.MEMBERS)
		end)
	end)

	-- order 61 (pandaro): a unit of a line hit by who it cannot reach steps back out of its range. armpw: range 180;
	-- LINE_SPACING 60
	describe("the step back (order 61)", function()
		local LINE, unit ---@type table, table

		-- a unit at x, z, of the enemy but with a team: the attacker of the framework
		local function attackerOf(name, x, z, team)
			local id = M.newID()
			SgoTeam.place(world, id, name, 1, x, z, team or SgoTeam.ENEMY_TEAM)
			return {
				ID = function()
					return id
				end,
				AllyTeam = function()
					return world.env.Spring.GetUnitAllyTeam(id)
				end,
			}
		end

		local function moves() -- how many MOVE
			return #M.ordersOf(CMD.MOVE)
		end

		before_each(function()
			unit = list[1]
			LINE = { anchor = 0, fighting = false, fightId = 0, count = 1, MEMBERS = { unit } }
			militarytm.LINES[0], unit.post = LINE, 0
			world.ai.alliesam.Base = function()
				return 100, 100
			end
			world.env.DebugGM.BLACKBOX = true
			world.orders = {}
		end)

		it("hit by a tower of a longer range: on the way from it, at its range + LINE_SPACING", function()
			militarytm:Damaged(unit, attackerOf("armhlt", BASE_X + 400, BASE_Z)) -- 620
			assert.same({ unit.id, CMD.MOVE, BASE_X + 400 - 680, BASE_Z }, lastOrder())
			assert.equal(
				1,
				#M.lines(
					" stepback def=armpw by=armhlt kind=building range=180 reach=620 before=400 after=680 moved=280"
				)
			)
		end)

		it("hit by our own side: nothing, no contact nor who hit it", function()
			militarytm:Damaged(unit, attackerOf("armhlt", BASE_X + 400, BASE_Z, SgoTeam.TEAM))
			assert.same({ 0, false, false, nil }, { moves(), SQUAD.contact, SQUAD.hit, unit.hitBy })
		end)

		it("hit by a tower of a shorter range: nothing", function()
			unit = M.unit("armrock") -- 475
			M.moveTo({ unit }, BASE_X, BASE_Z)
			LINE.MEMBERS[1], unit.post, world.orders = unit, 0, {}
			militarytm:Damaged(unit, attackerOf("armllt", BASE_X + 400, BASE_Z)) -- 430
			assert.equal(0, moves())
		end)

		it("hit by a mobile of a longer range: out while not called, nothing while called in the fight", function()
			LINE.fighting, LINE.fightId, unit.called = true, 7, 7
			local ROCK = attackerOf("armrock", BASE_X, BASE_Z + 300) -- 475
			militarytm:Damaged(unit, ROCK)
			assert.equal(0, moves())
			unit.called = 6
			militarytm:Damaged(unit, ROCK)
			assert.same({ unit.id, CMD.MOVE, BASE_X, BASE_Z + 300 - 535 }, lastOrder())
		end)

		it("hit by a mobile of a longer range within its own: it stays; farther, or by a tower there: out", function()
			unit.UNIT.maxRange = 400 -- on the air; on the ground 180
			militarytm:Damaged(unit, attackerOf("armrock", BASE_X, BASE_Z + 180))
			assert.equal(0, moves())
			militarytm:Damaged(unit, attackerOf("armrock", BASE_X, BASE_Z + 181))
			assert.same({ unit.id, CMD.MOVE, BASE_X, BASE_Z + 181 - 535 }, lastOrder())
			unit.stepUntil = 0
			militarytm:Damaged(unit, attackerOf("armhlt", BASE_X - 180, BASE_Z))
			assert.same({ unit.id, CMD.MOVE, BASE_X - 180 + 680, BASE_Z }, lastOrder())
		end)

		it("hit by a plane, in range or not, under known towers too: it stays", function()
			local ROCK = world.ai.armygm.UNITS.armrock
			ROCK.mtype = "air"
			world.threat[world.grid:RawPosToIndex(BASE_X, BASE_Z)] = 100
			militarytm:Damaged(unit, attackerOf("armrock", BASE_X, BASE_Z + 100))
			militarytm:Damaged(unit, attackerOf("armrock", BASE_X, BASE_Z + 300))
			assert.equal(0, moves())
		end)

		it("an attacker unknown: under known towers to the place of clearOfTowers, else nothing", function()
			M.moveTo({ unit }, 900, 600)
			militarytm:Damaged(unit, nil)
			assert.equal(0, moves())
			world.threat[world.grid:RawPosToIndex(900, 600)] = 100
			local x, z = militarytm:clearOfTowers(900, 600)
			militarytm:Damaged(unit, nil)
			assert.same({ unit.id, CMD.MOVE, x, z }, lastOrder())
			assert.is_true(world.grid:RawPosToIndex(x, z) ~= world.grid:RawPosToIndex(900, 600))
			assert.equal(
				1,
				#M.lines(" stepback def=armpw by=unknown kind=unknown range=180 reach=0 before=%-1 after=%-1")
			)
		end)

		it("clearOfTowers: all the map under towers, never a point out of it: the middle of the base", function()
			world.ai.alliesam.Base = function() -- out of the map too: the last points of the way are
				return 600, -900
			end
			for i = 1, world.grid.gridArea do
				world.threat[i] = 100
			end
			assert.same({ 600, -900 }, { militarytm:clearOfTowers(600, 100) })
			assert.same({ -50, 100 }, { militarytm:clearOfTowers(-50, 100) }) -- a place out of it stays
		end)

		-- order 95 (D9 a): pushing under the tower of the target, it stays. The circle of armpw is its sight; the edge of
		-- the estimate falls out of the small map, so underTowers is told
		local function targetCovered(tactictm)
			militarytm.underTowers = function()
				return tactictm:Out() and tactictm.PUSH or nil
			end
		end

		it(
			"arrived: not from a tower in the estimate of a target under towers; else, and from a mobile, as before",
			function()
				local tactictm, circle = world.ai.tactictm, unit.UNIT.engage
				local x = BASE_X + 400
				SgoTeam.armyIs(tactictm, "arrive")
				LINE.hitRange = 0
				tactictm.PUSH = { x = 900, z = 700 }
				local TOWER = attackerOf("armhlt", x, BASE_Z)
				militarytm:Damaged(unit, TOWER) -- no tower over the target: as before
				assert.equal(1, moves())
				unit.stepUntil = nil
				world.threat[world.grid:RawPosToIndex(900, 700)] = 100
				militarytm:Damaged(unit, TOWER)
				assert.equal(1, moves())
				targetCovered(tactictm)
				tactictm.PUSH.x, tactictm.PUSH.z = x + circle + 620, BASE_Z
				militarytm:Damaged(unit, TOWER)
				assert.equal(1, moves())
				militarytm:Damaged(unit, attackerOf("armrock", BASE_X, BASE_Z + 300))
				assert.equal(2, moves())
				unit.stepUntil = nil
				tactictm.PUSH.x = x + circle + 621
				militarytm:Damaged(unit, TOWER)
				assert.equal(3, moves())
				SgoTeam.armyIs(tactictm, "line")
				unit.stepUntil, tactictm.PUSH.x = nil, x
				militarytm:Damaged(unit, TOWER)
				assert.equal(4, moves())
			end
		)

		it("arrived, an attacker unknown: near the target it stays under the towers known", function()
			local tactictm, circle = world.ai.tactictm, unit.UNIT.engage
			M.moveTo({ unit }, 900, 600)
			world.threat[world.grid:RawPosToIndex(900, 600)] = 100
			SgoTeam.armyIs(tactictm, "arrive")
			LINE.hitRange = 0
			tactictm.PUSH = { x = 900, z = 600 + circle }
			targetCovered(tactictm)
			militarytm:Damaged(unit, nil)
			assert.equal(0, moves())
			tactictm.PUSH.z = 601 + circle
			militarytm:Damaged(unit, nil)
			assert.equal(1, moves())
		end)

		-- order 142, 7 (pandaro)
		describe("on the march", function()
			local tactictm ---@type table

			local function hit() -- by who fires from farther: a tower, a mobile, an unknown one under known towers; how many steps
				local count, x, z = moves(), unit:Position()
				for _, attacker in ipairs({
					attackerOf("armhlt", x + 400, z),
					attackerOf("armrock", x, z + 300),
					false,
				}) do
					world.threat[world.grid:RawPosToIndex(x, z)] = not attacker and 100 or nil
					militarytm:Damaged(unit, attacker or nil)
					unit.stepUntil = 0
				end
				return moves() - count
			end

			before_each(function()
				tactictm = world.ai.tactictm
				LINE.hitRange, LINE.x, LINE.z = 0, 900, 600
				M.moveTo({ unit }, 900, 600)
			end)

			it("no step, whoever hits it: the army in a push and back from it, the block; else as before", function()
				local JOIN, BLOCK = world.env.Toolbox.JOIN_KEY, world.env.Toolbox.BLOCK_KEY
				militarytm.LINES[JOIN], militarytm.LINES[BLOCK] = LINE, LINE
				for _, CASE in ipairs({
					{ "advance", 0, 0 },
					{ "retreat", 0, 0 },
					{ "advance", BLOCK, 0 },
					{ "arrive", BLOCK, 0 },
					{ "advance", JOIN, 3 },
					{ "arrive", 0, 3 },
					{ "line", 0, 3 },
					{ "back", 0, 3 },
					{ "gather", 0, 3 },
				}) do
					SgoTeam.armyIs(tactictm, CASE[1])
					unit.post = CASE[2]
					assert.same({ CASE[1], CASE[2], CASE[3] }, { CASE[1], CASE[2], hit() })
				end
				assert.equal(15, #M.lines(" stepback "))
				assert.equal(3, #M.lines(" stepback .* place=join$"))
				assert.equal(3, #M.lines(" stepback .* place=arrive$"))
			end)

			it("a step begun ends there: its place at once, and no step left when the army arrives", function()
				SgoTeam.armyIs(tactictm, "line")
				militarytm:Damaged(unit, attackerOf("armhlt", 1000, 600))
				local count = moves()
				militarytm:linePlace(unit, 700, 600, world.frame)
				assert.equal(count, moves())
				SgoTeam.armyIs(tactictm, "retreat")
				militarytm:linePlace(unit, 700, 600, world.frame)
				assert.same({ unit.id, CMD.MOVE, 700, 600 }, lastOrder())
				SgoTeam.armyIs(tactictm, "line")
				militarytm:linePlace(unit, 500, 600, world.frame)
				assert.same({ unit.id, CMD.MOVE, 500, 600 }, lastOrder())
			end)
		end)

		it("a second hit while it steps back: no new order; after its timeout, a new step", function()
			local TOWER = attackerOf("armhlt", BASE_X + 400, BASE_Z)
			militarytm:Damaged(unit, TOWER)
			M.moveTo({ unit }, BASE_X - 100, BASE_Z)
			militarytm:Damaged(unit, TOWER)
			assert.equal(1, moves())
			M.moveTo({ unit }, BASE_X, BASE_Z)
			world.frame = unit.stepUntil
			militarytm:Damaged(unit, TOWER)
			assert.equal(2, moves())
		end)

		it("linePlaces gives it no order while it steps back, then its place again", function()
			militarytm:Damaged(unit, attackerOf("armhlt", BASE_X + 400, BASE_Z))
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, world.frame)
			assert.equal(1, moves())
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, unit.stepUntil)
			assert.same({ unit.id, CMD.MOVE, BASE_X + 300, BASE_Z }, lastOrder())
		end)

		it("arrived, it takes its place at the next turn; idle elsewhere, not yet", function()
			militarytm:Damaged(unit, attackerOf("armhlt", BASE_X + 400, BASE_Z)) -- to BASE_X - 280
			unit:OwnerIdle() -- still where it was hit
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, world.frame)
			assert.equal(1, moves())
			M.moveTo({ unit }, BASE_X - 280, BASE_Z)
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, world.frame) -- there, its idle not come
			assert.equal(1, moves())
			unit:OwnerIdle()
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, world.frame)
			assert.same({ unit.id, CMD.MOVE, BASE_X + 300, BASE_Z }, lastOrder())
		end)

		it("of the group of raiders: nothing, from a tower, a mobile or an attacker unknown", function()
			unit.guard = true
			militarytm:Damaged(unit, attackerOf("armhlt", BASE_X + 400, BASE_Z))
			militarytm:Damaged(unit, attackerOf("armrock", BASE_X, BASE_Z + 300))
			world.threat[world.grid:RawPosToIndex(BASE_X, BASE_Z)] = 100
			militarytm:Damaged(unit, nil)
			assert.equal(0, moves())
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, world.frame) -- its next order at once
			assert.same({ unit.id, CMD.MOVE, BASE_X + 300, BASE_Z }, lastOrder())
		end)

		it("not in a line: nothing", function()
			local TOWER = attackerOf("armhlt", BASE_X + 400, BASE_Z)
			unit.post = nil
			militarytm:Damaged(unit, TOWER)
			assert.equal(0, moves())
		end)
	end)
end)
