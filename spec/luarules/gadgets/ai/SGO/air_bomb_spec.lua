---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of air_bomb.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BOMB_LOOK_FRAMES = 300
local BOMB_RISK_HALF = 300
local BOMB_ENERGY = 60
local FACTORY_WEIGHT = 0.5
local AIR_COST = 60
local AIR_LOOK_FRAMES = 90
local BOMBER_SPACING = 50
local STRIKE_GRACE = 30

describe("SGO air_bomb", function()
	local M ---@type table the military world of SgoTeam
	local world, airtm ---@type table, table

	-- a building of the enemy seen at x, z: its category, metal, energy, health and the explosion at its death
	local function building(id, name, x, z, category, metal, energy, hp, damage, radius)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		local UNIT = world.DEFS[world.ids[name]]
		UNIT.category, UNIT.metalCost, UNIT.energyCost, UNIT.hp = category, metal, energy, hp
		UNIT.boomDamage, UNIT.boomRadius, UNIT.boomEdge = damage, radius, 0
		world.statics[id] = { id = id, UNIT = UNIT, POS = { x = x, z = z } }
	end

	local function indexOf(id) -- of the building in BOOM
		for k = 1, airtm.boomCount do
			if airtm.BOOM.ID[k] == id then
				return k
			end
		end
	end

	local function look() -- the buildings looked at again
		world.frame = world.frame + BOMB_LOOK_FRAMES
		return airtm:Booms()
	end

	local BOMBER ---@type table armthund: 145 metal, 250 a second

	before_each(function()
		M = SgoTeam.military()
		world, airtm = M.world, M.airtm
		BOMBER = world.DEFS[world.ids.armthund]
		world.frame = world.frame + BOMB_LOOK_FRAMES -- the look of the frame of the units made is kept
	end)

	describe("the booms", function()
		it(
			"Booms: the buildings seen but objects, worth their metal and energy (a lab half), every BOMB_LOOK_FRAMES",
			function()
				building(800, "armmex", 800, 400, "mex", 50, 600, 100, 0, 0)
				building(801, "armlab", 300, 400, "factory", 600, 1200, 3000, 0, 0)
				building(802, "armrad", 500, 400, "object", 10, 0, 10, 0, 0)
				assert.equal(2, look())
				local BOOM = airtm.BOOM
				assert.same(
					{ 50 + 600 / BOMB_ENERGY, FACTORY_WEIGHT * (600 + 1200 / BOMB_ENERGY) },
					{ BOOM.VALUE[indexOf(800)], BOOM.VALUE[indexOf(801)] }
				)
				assert.same(
					{ "armmex", "mex", 100 },
					{ BOOM.NAME[indexOf(800)], BOOM.CATEGORY[indexOf(800)], BOOM.HP[indexOf(800)] }
				)
				world.statics[801] = nil
				assert.equal(2, airtm:Booms())
				assert.equal(1, look())
			end
		)

		it(
			"NEAR: the buildings within the radius of an explosion; boomAt: full at the centre, down to the edge",
			function()
				building(800, "armfus", 800, 400, "fusion", 3000, 0, 3800, 2000, 200)
				building(801, "armmakr", 900, 400, "converter", 50, 0, 160, 600, 100)
				building(802, "armmex", 1000, 400, "mex", 50, 0, 100, 0, 0)
				look()
				local fusion, converter, mex = indexOf(800), indexOf(801), indexOf(802)
				assert.same({ { converter }, {}, {} }, { -- the mex is at the radius of the converter: out
					airtm.BOOM.NEAR[fusion],
					airtm.BOOM.NEAR[converter],
					airtm.BOOM.NEAR[mex],
				})
				assert.equal(1000, airtm:boomAt(fusion, converter)) -- half way, edge 0
				airtm.BOOM.EDGE[fusion] = 0.5
				assert.near(2000 * 0.5 / 0.75, airtm:boomAt(fusion, converter), 1e-9)
				assert.equal(0, airtm:boomAt(fusion, mex))
			end
		)

		it("BoomValue: its own, and the chain of what its death kills; the damages add up", function()
			building(800, "armfus", 800, 400, "fusion", 3000, 0, 3800, 2000, 200)
			building(801, "armmakr", 900, 400, "converter", 50, 0, 1500, 600, 150)
			building(802, "armmex", 1000, 400, "mex", 50, 0, 100, 0, 0)
			look()
			local fusion = indexOf(800)
			assert.equal(3000, airtm:BoomValue(fusion)) -- 1000 on 1500: it lives
			world.DEFS[world.ids.armmakr].hp = 1000
			look()
			assert.equal(3000 + 50 + 50, airtm:BoomValue(indexOf(800))) -- the converter dies, its boom kills the mex
			assert.equal(50, airtm:BoomValue(indexOf(802)))
		end)
	end)

	describe("the choice", function()
		it("chooseBomb: none without bombers, nor without a target", function()
			assert.is_nil(airtm:chooseBomb(nil, 0, 145, 0, 100, 100))
			assert.is_nil(airtm:chooseBomb(BOMBER, 435, 145, 250, 100, 100))
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			look()
			assert.is_nil(airtm:chooseBomb(BOMBER, 100, 145, 250, 100, 100)) -- less than one bomber
		end)

		it("chooseBomb: the best value over the time of the straight line and BOMB_TIME; its risk", function()
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			building(801, "armlab", 300, 400, "factory", 600, 0, 3000, 0, 0)
			building(802, "armllt", 100, 200, "tower", 85, 0, 680, 0, 0) -- not a target
			look()
			local k, risk = airtm:chooseBomb(BOMBER, 435, 145, 250, 100, 100)
			assert.same({ 801, 0 }, { airtm.BOOM.ID[k], risk })
		end)

		it("chooseBomb: the antiair on the road worth less", function()
			building(800, "armmex", 800, 400, "mex", 250, 0, 100, 0, 0)
			building(801, "armlab", 300, 400, "factory", 600, 0, 3000, 0, 0)
			look()
			local k = airtm:chooseBomb(BOMBER, 435, 145, 250, 100, 100)
			assert.equal(801, airtm.BOOM.ID[k]) -- 300 / 31.4 over 250 / 33.0
			world.threat[world.grid:RawPosToIndex(300, 400)] = BOMB_RISK_HALF -- half
			k = airtm:chooseBomb(BOMBER, 435, 145, 250, 100, 100)
			assert.equal(800, airtm.BOOM.ID[k])
		end)

		it("a strike failed on its target (SGO 3, task 4): not again with its force; with twice; once over", function()
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			building(801, "armlab", 300, 400, "factory", 600, 0, 3000, 0, 0)
			look()
			airtm:Fail("bomb", 801, world.frame, BOMB_LOOK_FRAMES, 435, 300, 145)
			local k, risk = airtm:chooseBomb(BOMBER, 435, 145, 250, 100, 100)
			assert.equal(800, airtm.BOOM.ID[k]) -- the same force: not the factory
			k, risk = airtm:chooseBomb(BOMBER, 870, 145, 250, 100, 100)
			assert.same({ 801, 145 }, { airtm.BOOM.ID[k], risk }) -- the road that cost 145 is riskier
			world.frame = world.frame + BOMB_LOOK_FRAMES
			k, risk = airtm:chooseBomb(BOMBER, 435, 145, 250, 100, 100)
			assert.same({ 801, 0 }, { airtm.BOOM.ID[k], risk })
		end)
	end)

	describe("the strike", function()
		local fighters, scout, bombers ---@type table[], table, table[]

		-- the last order of the unit
		local function orderOf(unitID)
			for n = #world.orders, 1, -1 do
				if world.orders[n].unit == unitID then
					return world.orders[n]
				end
			end
		end

		local function strikeLook() -- the frames of a look of the air later, and the turn
			M.turn(AIR_LOOK_FRAMES)
		end

		-- an enemy start at 128, 128: the rally point at 896, 640; a group of 2 fighters, a scout, 2 bombers there
		before_each(function()
			world.ai.enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 128, z = 128 }
			world.env.DebugGM.BLACKBOX = true
			airtm.GROUP = { fighter = 2, scout = 1, bomber = 2 }
			fighters = { M.unit("armfig", 896, 640), M.unit("armfig", 896, 640) }
			scout = M.unit("armfig", 896, 640) -- a scout of the air: a fighter that scouts will do
			scout.isScout = true
			scout:Discharge()
			scout:Enlist()
			bombers = { M.unit("armthund", 896, 640), M.unit("armthund", 896, 640) }
			building(800, "armmex", 128, 128, "mex", 50, 0, 100, 0, 0)
		end)

		it("waits for the whole group at the rally point", function()
			bombers[2]:OwnerDead()
			strikeLook()
			assert.is_false(airtm.STRIKE.on)
			assert.same({ CMD.MOVE }, orderOf(bombers[1].id).commands)
		end)

		it("leaves all together on the same road, each to its side; ATTACK, PATROL, MOVE on the target", function()
			strikeLook()
			local STRIKE = airtm.STRIKE
			assert.same({ true, 800, "armmex" }, { STRIKE.on, STRIKE.id, STRIKE.name })
			local first, second = orderOf(bombers[1].id), orderOf(bombers[2].id)
			assert.same({ CMD.MOVE, CMD.ATTACK }, first.commands)
			assert.same({ 128, 128 }, { first.params[2][1], first.params[2][3] })
			-- the approach point, 400 before the target, BOMBER_SPACING apart across the way
			local dx = first.params[1][1] - second.params[1][1]
			local dz = first.params[1][3] - second.params[1][3]
			assert.near(BOMBER_SPACING, math.sqrt(dx * dx + dz * dz), 1e-6)
			assert.same({ CMD.MOVE, CMD.PATROL }, orderOf(fighters[1].id).commands)
			assert.same({ CMD.MOVE, CMD.MOVE }, orderOf(scout.id).commands)
			assert.equal(1, airtm.bombs)
			assert.equal(
				1,
				#M.lines(" airstrike event=start target=armmex id=800 value=50 risk=0 fighters=2 scouts=1 bombers=2 ")
			)
		end)

		it("ends once its target is dead: all back to the rally point; the line with killed and lost", function()
			strikeLook()
			bombers[1]:OwnerDead()
			world.statics[800] = nil
			SgoTeam.dead(world, 800)
			strikeLook()
			assert.is_false(airtm.STRIKE.on)
			assert.same({ CMD.MOVE, 896, 640 }, {
				orderOf(bombers[2].id).commands[1],
				orderOf(bombers[2].id).params[1][1],
				orderOf(bombers[2].id).params[1][3],
			})
			assert.equal(1, airtm.bombed)
			assert.equal(
				1,
				#M.lines(
					" airstrike event=end target=armmex id=800 how=killed dead=yes fighters=2 scouts=1"
						.. " bombers=2 killed=%d+ killed_metal=%d+ lost_fighters=0 lost_scouts=0 lost_bombers=1 frames=%d+$"
				)
			)
		end)

		it("ends once its bombers alive are idle after their run, or none is alive; a failure", function()
			strikeLook()
			for _, bomber in ipairs(bombers) do
				bomber:OwnerIdle()
			end
			assert.is_true(airtm.STRIKE.on) -- too soon: the order on its way
			world.frame = world.frame + STRIKE_GRACE
			for _, bomber in ipairs(bombers) do
				bomber:OwnerIdle()
			end
			strikeLook()
			assert.is_false(airtm.STRIKE.on)
			assert.equal(1, #M.lines(" airstrike event=end target=armmex id=800 how=done dead=no "))
			assert.is_not_nil(airtm.FAILED.bomb[800])
			strikeLook() -- all at the rally point again: the strike goes again (twice the force not needed: a failure
			-- holds BOMB_LOOK_FRAMES)
			assert.is_false(airtm.STRIKE.on)
		end)

		it("ends with the line mode: the bombers go back to the rally point", function()
			strikeLook()
			world.airThreat, world.airThreatWhy = 50, "plane"
			strikeLook()
			assert.is_false(airtm.STRIKE.on)
			assert.equal(1, #M.lines(" airstrike event=end target=armmex id=800 how=line "))
			assert.same({ CMD.MOVE, 896, 640 }, {
				orderOf(bombers[1].id).commands[1],
				orderOf(bombers[1].id).params[1][1],
				orderOf(bombers[1].id).params[1][3],
			})
		end)
	end)

	describe("the road of the air", function()
		it("airCosts: AIR_COST under the antiair, every BOMB_LOOK_FRAMES", function()
			local UNIT = world.DEFS[world.ids.armthund]
			local i = world.grid:RawPosToIndex(500, 400)
			assert.equal(0, airtm:airCosts(UNIT):Get(i))
			world.threat[i] = 10
			assert.equal(0, airtm:airCosts(UNIT):Get(i))
			world.frame = world.frame + BOMB_LOOK_FRAMES
			assert.equal(AIR_COST, airtm:airCosts(UNIT):Get(i))
		end)

		it("AirRoad: straight without a chain, the risk of the cells; none off the grid", function()
			local UNIT = world.DEFS[world.ids.armthund]
			world.threat[world.grid:RawPosToIndex(900, 400)] = 30
			assert.same({ 1, 30 }, { airtm:AirRoad(UNIT, 100, 100, 900, 400) })
			assert.same({ 900, 400 }, airtm.AIR_ROAD)
			assert.same({ 0, math.huge }, { airtm:AirRoad(UNIT, -10, 100, 900, 400) })
		end)
	end)
end)
