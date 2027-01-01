---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- the rez of MilitaryTM (order 30): how many, ALT, and the FIGHT behind the squad
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD

describe("SGO military_rez", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm, economytm ---@type table, table, table, table
	local NOW ---@type table<string, number> metal field -> value, for EconomyTM:Now
	local short ---@type boolean

	before_each(function()
		M = SgoTeam.military()
		world, militarytm, tactictm = M.world, M.militarytm, M.world.ai.tactictm
		economytm = world.ai.economytm
		NOW, short = { income = 0, excess = 0 }, false
		economytm.Now = function(_, resource, field)
			return resource == "metal" and NOW[field] or 0
		end
		economytm.EnergyShort = function()
			return short
		end
		world.DEFS[world.ids.armrectr].canResurrect = true
	end)

	it(
		"the line has the metal and the energy of the objects of the map, and of our cells and the contested (order 153)",
		function()
			world.objects = { [1] = { 10, 200 }, [2] = { 5, 0 }, [3] = { 100, 7 }, [4] = { 1000, 1000 } }
			local STATES = { "ours", "contested", "enemy", "neutral" }
			world.ai.controlam.TerritoryAt = function(_, class, i)
				return class == "G" and STATES[i] or "neutral"
			end
			assert.matches(" map_metal=1115 map_energy=1207 ours_metal=15 ours_energy=200$", militarytm:RezText())
		end
	)

	describe("how many", function()
		it("one every 7 units of the squads of the network with few wrecks and no income, every 5 with many", function()
			M.army(15)
			assert.equal(2, militarytm:RezWant("bot")) -- 15 / 7
			assert.equal(0, militarytm:RezWant("veh"))
			world.wreckRez, world.wreckReclaim, NOW.income = 2000, 1000, 40
			assert.equal(1, militarytm:RezSituation())
			assert.equal(3, militarytm:RezWant("bot")) -- 15 / 5
			world.wreckRez, world.wreckReclaim = 0, 0 -- half: one every 6
			assert.equal(2, militarytm:RezWant("bot"))
		end)

		-- order 153 (pandaro): the first one no more with a single unit
		it("none with few units: the first with seven, few wrecks and no income; the lab makes the rest", function()
			SgoTeam.place(world, 600, "armlab", M.cell(2, 2), 432, 432).beingBuilt = true -- it asks nothing on its own
			SgoTeam.arrived(world, 600, "LabsB")
			local rec = world.ai.labstm.LABS[600]
			rec.ready = true
			for id = 701, 703 do -- its first builders
				SgoTeam.place(world, id, "armck", M.cell(3, 3))
				SgoTeam.created(world, id)
			end
			for units = 1, 7 do
				M.army(1)
				assert.equal(units, militarytm.UNITS_OF.bot)
				local want = units == 7 and 1 or 0
				assert.same({ want, want }, { militarytm:RezWant("bot"), militarytm:RezLack(rec) })
			end
		end)

		it("10 at most", function()
			M.army(80)
			world.wreckRez, NOW.income = 3000, 40
			assert.equal(10, militarytm:RezWant("bot"))
		end)

		-- pandaro, 27 December
		it("none lacks to a lab that still owes its first builders; then the wanted less the ones there", function()
			M.army(15)
			local labstm = world.ai.labstm
			SgoTeam.place(world, 600, "armlab", M.cell(2, 2), 432, 432).beingBuilt = true -- it asks nothing on its own
			SgoTeam.arrived(world, 600, "LabsB")
			local rec = labstm.LABS[600]
			rec.ready = true
			assert.equal(2, militarytm:RezWant("bot"))
			for id = 701, 703 do
				assert.same({ 0, 0 }, { militarytm:RezLack(rec), militarytm:RezLack() })
				SgoTeam.place(world, id, "armck", M.cell(3, 3))
				SgoTeam.created(world, id)
			end
			assert.same({ 2, 2 }, { militarytm:RezLack(rec), militarytm:RezLack() })
		end)
	end)

	describe("ALT", function()
		it("is on with the metal in overflow, off under a threat or with the energy short", function()
			local rez = M.unit("armrectr")
			assert.same({ true, "on" }, { militarytm:RezAlt(rez, 100, 100) })
			short = true
			assert.same({ false, "energy" }, { militarytm:RezAlt(rez, 100, 100) })
			short = false
			world.threat[world.grid:RawPosToIndex(100, 100)] = 50
			assert.same({ false, "threat" }, { militarytm:RezAlt(rez, 100, 100) })
			NOW.excess = 1 -- in overflow
			assert.same({ true, "excess" }, { militarytm:RezAlt(rez, 100, 100) })
			world.DEFS[world.ids.armrectr].canResurrect = false -- a layer of mines: never
			assert.same({ false, "layer" }, { militarytm:RezAlt(rez, 100, 100) })
		end)
	end)

	describe("the support", function()
		it(
			"goes to the cell of wrecks closest to the base, one rez a cell, and leaves the one where it went idle",
			function()
				local A, B, C = M.cell(3, 2), M.cell(4, 3), M.cell(2, 2) -- the base at 384, 384: C its cell, A next to it
				world.wrecks = { [A] = { 100, 0 }, [B] = { 0, 50 }, [C] = { 10, 0 } }
				world.threat[C] = 5 -- the closest, with threat
				world.territory = { [A] = "ours", [B] = "contested", [C] = "ours" }
				local first, second = M.unit("armrectr"), M.unit("armrectr")
				militarytm:turnSupports()
				assert.same({ A, B }, { first.rezCell, second.rezCell })
				local RECLAIMS, FIGHTS = M.ordersOf(CMD.RECLAIM), M.ordersOf(CMD.FIGHT)
				assert.same({ 1, 1 }, { #RECLAIMS, #FIGHTS }) -- order 59: the first reclaims
				assert.same({ first.id, 640, 384, 0 }, {
					RECLAIMS[1].unit,
					RECLAIMS[1].params[1][1],
					RECLAIMS[1].params[1][3],
					RECLAIMS[1].options[1],
				})
				assert.is_true(RECLAIMS[1].params[1][4] >= world.grid.gridSize / math.sqrt(2))
				assert.same({ second.id, 896, 640 }, { FIGHTS[1].unit, FIGHTS[1].params[1][1], FIGHTS[1].params[1][3] })
				militarytm:turnSupports() -- the same cells: no order
				assert.same({ 1, 1 }, { #M.ordersOf(CMD.RECLAIM), #M.ordersOf(CMD.FIGHT) })
				militarytm:Idle(first) -- done there: it leaves the cell, and no other is free
				militarytm:turnSupports()
				assert.same({ false, A }, { first.rezCell or false, first.rezLeft })
				world.wrecks[B] = nil -- the second has no cell: it takes the one the first left
				militarytm:turnSupports()
				assert.equal(A, second.rezCell)
			end
		)

		-- order 59 (pandaro): only FIGHT, never REPAIR; one rez of the team only reclaims
		it(
			"one reclaims, the next when it dies; the others behind the army pushing, else the wrecks, else behind",
			function()
				local A, B = M.cell(3, 2), M.cell(4, 3)
				world.wrecks = { [A] = { 100, 0 }, [B] = { 0, 50 } }
				world.territory = { [A] = "ours", [B] = "ours" }
				local behindX = 500
				militarytm.Behind = function()
					return behindX, 300, 100, 150
				end
				SgoTeam.armyIs(tactictm, "advance")
				local first, second = M.unit("armrectr"), M.unit("armrectr")
				militarytm:turnSupports()
				local RECLAIMS, FIGHTS = M.ordersOf(CMD.RECLAIM), M.ordersOf(CMD.FIGHT)
				assert.same({ 1, first.id, A }, { #RECLAIMS, RECLAIMS[1].unit, first.reclaimCell })
				assert.same({ 1, second.id, 500, 300 }, {
					#FIGHTS,
					FIGHTS[#FIGHTS].unit,
					FIGHTS[#FIGHTS].params[1][1],
					FIGHTS[#FIGHTS].params[1][3],
				}) -- behind the push, not to the wrecks
				assert.equal(1, militarytm:pushRepairers())
				behindX = 600 -- moved under LINE_MOVE: no order
				militarytm:turnSupports()
				assert.equal(1, #M.ordersOf(CMD.FIGHT))
				world.units[second.id].cmd = nil -- it stands still with wrecks in its cell: again
				local ecoam = world.ai.ecoam
				local workNear = ecoam.WorkNear
				ecoam.WorkNear = function()
					return true
				end
				militarytm:turnSupports()
				assert.equal(2, #M.ordersOf(CMD.FIGHT))
				ecoam.WorkNear = workNear
				SgoTeam.armyIs(tactictm, "line") -- on the line: the wrecks first
				militarytm:turnSupports()
				assert.same({ B, 896 }, { second.rezCell, M.ordersOf(CMD.FIGHT)[3].params[1][1] })
				world.wrecks[B] = nil -- no cell: behind the army on the line
				militarytm:turnSupports()
				assert.equal(600, M.ordersOf(CMD.FIGHT)[4].params[1][1])
				militarytm:removeSupport(first) -- the one that reclaims dies: the next
				militarytm:turnSupports()
				RECLAIMS = M.ordersOf(CMD.RECLAIM)
				assert.same({ 2, second.id, A }, { #RECLAIMS, RECLAIMS[2].unit, second.reclaimCell })
				assert.equal(0, #M.ordersOf(CMD.REPAIR))
			end
		)

		it(
			"WorkNear: standing still with wrecks in its cell or another unit of ours wounded within its build distance",
			function()
				local rez = M.unit("armrectr")
				local x, z = rez:Position()
				local function near()
					return world.ai.ecoam:WorkNear(SgoTeam.TEAM, rez.id, rez.UNIT, x, z)
				end
				assert.is_false(near())
				world.wrecks = { [world.grid:RawPosToIndex(x, z)] = { 0, 10 } }
				assert.is_true(near())
				world.units[rez.id].cmd = CMD.FIGHT -- it goes: no
				assert.is_false(near())
				world.units[rez.id].cmd, world.wrecks = nil, {}
				world.DEFS[world.ids.armrectr].buildDistance = 100
				world.units[rez.id].health = 40 -- it cannot repair itself
				assert.is_false(near())
				local wounded = M.unit("armpw", x + 50, z)
				world.units[wounded.id].health = 40
				assert.is_true(near())
			end
		)

		it("behind the push it leaves its cell of wrecks to the others, and idle there it does not mark it", function()
			local A, B = M.cell(3, 2), M.cell(4, 3)
			world.wrecks = { [A] = { 100, 0 }, [B] = { 0, 50 } }
			world.territory = { [A] = "ours", [B] = "ours" }
			militarytm.Behind = function()
				return 500, 300, 100, 150
			end
			local first, second = M.unit("armrectr"), M.unit("armrectr")
			militarytm:turnSupports()
			assert.same({ B, true }, { second.rezCell, militarytm:rezCellTaken(first, B) })
			SgoTeam.armyIs(tactictm, "advance")
			militarytm:turnSupports()
			assert.is_false(militarytm:rezCellTaken(first, B))
			militarytm:Idle(second)
			assert.is_nil(second.rezLeft)
		end)

		it("leaves the cells of wrecks in the neutral territory (order 34)", function()
			local A = M.cell(3, 2)
			world.wrecks = { [A] = { 100, 0 } }
			world.territory = { [A] = "neutral" }
			local rez = M.unit("armrectr")
			assert.is_nil(militarytm:RezCell(rez))
			world.territory[A] = "contested"
			assert.equal(A, militarytm:RezCell(rez))
		end)
	end)

	-- order 95, step 23: out of a push a rez goes to the wounded of the line before the wrecks
	describe("the wounded of the line", function()
		local A ---@type integer a cell of wrecks, at 640, 384
		local first, second ---@type table, table the rez that reclaims, the one that heals

		-- the line of a post: its units, at x, 100 with the health given
		local function line(post, ...)
			local LINE = { MEMBERS = {}, count = 0, fighting = false, fightId = 1 }
			for n, UNIT in ipairs({ ... }) do
				local behaviour = M.unit("armpw", UNIT[1], 100)
				world.units[behaviour.id].health = UNIT[2]
				LINE.MEMBERS[n], LINE.count = behaviour, n
			end
			militarytm.LINES[post] = LINE
			return LINE
		end

		local function drop(LINE, n) -- the unit n is dead: out of the line, as turnLines does it
			table.remove(LINE.MEMBERS, n)
			LINE.count = LINE.count - 1
		end

		local function lastFight() -- the rez of the last FIGHT, and where
			local FIGHTS = M.ordersOf(CMD.FIGHT)
			local last = FIGHTS[#FIGHTS]
			return { last.unit, last.params[1][1], last.params[1][3] }
		end

		local function go(behaviour) -- it is on its way
			world.units[behaviour.id].cmd = CMD.FIGHT
		end

		before_each(function()
			A = M.cell(3, 2)
			local B = M.cell(4, 3)
			world.wrecks = { [A] = { 100, 0 }, [B] = { 0, 50 } }
			world.territory = { [A] = "ours", [B] = "ours" }
			militarytm.Behind = function()
				return 500, 300, 100, 150
			end
			militarytm.LINES = {}
			first, second = M.unit("armrectr"), M.unit("armrectr")
		end)

		it("comes before the wrecks, by FIGHT, while the first rez reclaims", function()
			line(0, { 900, 40 })
			militarytm:turnSupports()
			assert.same({ first.id, 1 }, { M.ordersOf(CMD.RECLAIM)[1].unit, #M.ordersOf(CMD.RECLAIM) })
			assert.same({ second.id, 900, 100 }, lastFight())
			assert.same({ 1, 0 }, { #M.ordersOf(CMD.FIGHT), #M.ordersOf(CMD.REPAIR) })
			assert.is_nil(second.rezCell)
			world.wrecks = {} -- no wrecks: the first is as the others, but the wounded unit is taken
			militarytm:turnSupports()
			assert.is_nil(first.heals)
			assert.equal(1, militarytm.counts.rezHeals)
			militarytm:removeSupport(second)
			militarytm:turnSupports()
			assert.same({ first.id, 900, 100 }, lastFight())
		end)

		it("is looked for only with a rez among the supports", function()
			line(0, { 900, 40 })
			local looks, look = 0, militarytm.lookLineWounded
			militarytm.lookLineWounded = function(tm)
				looks = looks + 1
				return look(tm)
			end
			local radar = M.unit("armmark")
			militarytm.SUPPORTS = { radar }
			militarytm:turnSupports()
			assert.equal(0, looks)
			militarytm.SUPPORTS = { radar, first, second }
			militarytm:turnSupports()
			assert.equal(1, looks)
		end)

		it("is taken under half of its health, and left at 90%", function()
			local LINE = line(0, { 900, 60 })
			local health = function(value)
				world.units[LINE.MEMBERS[1].id].health = value
				militarytm:turnSupports()
				return second.heals ~= nil
			end
			assert.is_false(health(60))
			assert.is_true(health(40))
			assert.is_true(health(80))
			assert.is_false(health(90))
			assert.same({ second.id, 896, 640 }, lastFight()) -- to its wrecks
		end)

		it("is on the posts of the line, or of the raiders that wait; not called to a fight nor on a leak", function()
			for post, healed in pairs({ [0] = true, [-1] = true, [-2] = true, [-3] = false, [-4] = true }) do
				-- -4 stands for the post of the group with no leak to go to
				M.raidertm.guardTarget, M.raidertm.LINE = post == -3 and {} or nil, nil
				militarytm.LINES = {}
				local LINE = line(post, { 900, 40 })
				if post <= -3 then
					M.raidertm.LINE, militarytm.LINES[post] = LINE, nil
				end
				militarytm:turnSupports()
				assert.equal(healed, second.heals ~= nil, "post " .. post)
			end
			M.raidertm.LINE = nil
			militarytm.LINES = {}
			local LINE = line(0, { 900, 40 })
			LINE.fighting, LINE.MEMBERS[1].called = true, 1
			militarytm:turnSupports()
			assert.is_nil(second.heals)
			LINE.MEMBERS[1].called = 0 -- of a fight before
			militarytm:turnSupports()
			assert.equal(LINE.MEMBERS[1], second.heals)
		end)

		it("is left where the rez has a threat, beyond the line, or not reached: the wrecks", function()
			line(0, { 900, 40 })
			local i = world.grid:RawPosToIndex(900, 100)
			world.threat[i] = 5
			militarytm:turnSupports()
			assert.same({ second.id, 896, 640 }, lastFight())
			world.threat[i] = nil
			local beyond = tactictm.Beyond
			tactictm.Beyond = function(_, x)
				return x == 900
			end
			militarytm:turnSupports()
			assert.is_nil(second.heals)
			tactictm.Beyond = beyond
			world.unreachable["900 100"] = true
			militarytm:turnSupports()
			assert.is_nil(second.heals)
			world.unreachable = {}
			militarytm:turnSupports()
			assert.same({ second.id, 900, 100 }, lastFight())
		end)

		it("has one rez, the closest free one; another when it dies", function()
			local third = M.unit("armrectr", 700, 100) -- born after, closer
			local LINE = line(0, { 900, 40 })
			local near = LINE.MEMBERS[1]
			militarytm:turnSupports()
			assert.same({ third.id, 900, 100 }, lastFight())
			militarytm:turnSupports()
			assert.same({ near, false }, { third.heals, second.heals or false })
			local far = line(-1, { 300, 40 }).MEMBERS[1]
			militarytm:turnSupports()
			assert.same({ near.id, far.id }, { third.heals.id, second.heals.id })
			drop(LINE, 1)
			militarytm:turnSupports()
			assert.same({ false, far.id }, { third.heals and true or false, second.heals.id })
		end)

		it("is not kept from the others by a closer free rez that cannot reach it (order 95)", function()
			local third = M.unit("armrectr", 700, 100) -- closer
			world.ai.mapgm.Reachable = function(_, _, x) -- from where the third is, nothing
				return x ~= 700
			end
			local wounded = line(0, { 900, 40 }).MEMBERS[1]
			militarytm:turnSupports()
			assert.is_nil(third.heals)
			assert.equal(wounded, second.heals)
			local FIGHT = M.ordersOf(CMD.FIGHT)[1] -- the second; the third goes behind the army
			assert.same({ second.id, 900, 100 }, { FIGHT.unit, FIGHT.params[1][1], FIGHT.params[1][3] })
		end)

		it("is another one near the first, dead: a new FIGHT with the rez on its way", function()
			local LINE = line(0, { 900, 40 }, { 950, 40 })
			militarytm:turnSupports()
			go(second)
			militarytm:turnSupports()
			assert.equal(1, #M.ordersOf(CMD.FIGHT))
			drop(LINE, 1)
			militarytm:turnSupports()
			assert.same({ second.id, 950, 100 }, lastFight())
			assert.same({ 2, 2 }, { #M.ordersOf(CMD.FIGHT), militarytm.counts.rezHeals })
		end)

		it("is followed once it moved more than LINE_MOVE, or with the rez standing still", function()
			local wounded = line(0, { 900, 40 }).MEMBERS[1]
			militarytm:turnSupports()
			go(second)
			world.units[wounded.id].x = 1000
			militarytm:turnSupports()
			assert.equal(1, #M.ordersOf(CMD.FIGHT))
			world.units[second.id].cmd = nil
			militarytm:turnSupports()
			assert.same({ second.id, 1000, 100 }, lastFight())
			go(second)
			world.units[wounded.id].x = 800
			militarytm:turnSupports()
			assert.same({ second.id, 800, 100 }, lastFight())
			assert.same({ 3, 1 }, { #M.ordersOf(CMD.FIGHT), militarytm.counts.rezHeals })
		end)

		it("waits during a push: the rez is behind it", function()
			line(0, { 900, 40 })
			militarytm:turnSupports()
			assert.is_not_nil(second.heals)
			SgoTeam.armyIs(tactictm, "advance")
			militarytm:turnSupports()
			assert.same({ second.id, 500, 300 }, lastFight())
			assert.is_nil(second.heals)
		end)
	end)
end)
