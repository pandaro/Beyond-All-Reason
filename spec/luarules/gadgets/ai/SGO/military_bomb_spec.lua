---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_bomb.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BOMB_LOOK_FRAMES = 300
local BOMB_ORDER_BOOST = 2
local BOMB_RISK_HALF = 300
local BOMB_TIME = 30
local BOMB_ENERGY = 60
local FACTORY_WEIGHT = 0.5
local AIR_COST = 60

describe("SGO military_bomb", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, MISSION ---@type table, table, table
	local SQUAD, list ---@type table, table

	-- a building of the enemy seen at x, z: its category, metal, energy, health and the explosion at its death
	local function building(id, name, x, z, category, metal, energy, hp, damage, radius)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		local UNIT = world.DEFS[world.ids[name]]
		UNIT.category, UNIT.metalCost, UNIT.energyCost, UNIT.hp = category, metal, energy, hp
		UNIT.boomDamage, UNIT.boomRadius, UNIT.boomEdge = damage, radius, 0
		world.statics[id] = { id = id, UNIT = UNIT, POS = { x = x, z = z } }
	end

	local function indexOf(id) -- of the building in BOOM
		for k = 1, militarytm.boomCount do
			if militarytm.BOOM.ID[k] == id then
				return k
			end
		end
	end

	local function look() -- the buildings looked at again
		world.frame = world.frame + BOMB_LOOK_FRAMES
		return militarytm:Booms()
	end

	-- a squad of 3 armthund (bombers, 145 metal, 250 a second) at 100, 100, no target yet
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		MISSION = militarytm.MISSIONS.bomb
		M.noAnchors()
		list = M.army(3, "armthund")
		SQUAD = M.squadOf(list[1])
		world.frame = world.frame + BOMB_LOOK_FRAMES -- the look of the frame of the units made is kept
	end)

	describe("the mission", function()
		it("Accepts all but the scouts; Fits a bomber of the kind of the squad; BombersReady", function()
			assert.is_true(MISSION.Accepts(list[1]))
			assert.same({ true, true }, { MISSION.Fits(list[1], nil), MISSION.Fits(list[1], SQUAD) })
			assert.is_false(MISSION.Fits(M.unit("armfig"), nil))
			assert.same({ 1, 0 }, { militarytm:BombersReady(SQUAD), militarytm:BombersReady(nil) })
			local ground = M.squadOf(M.unit("armpw"))
			assert.equal(0, militarytm:BombersReady(ground))
		end)

		it("Need is the need of the goal; Over once the target is no longer known", function()
			assert.equal(7, MISSION.Need(militarytm, SQUAD, { need = 7 }))
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			assert.is_false(MISSION.Over(militarytm, SQUAD, { bombId = 800 }))
			world.statics[800] = nil
			assert.is_true(MISSION.Over(militarytm, SQUAD, { bombId = 800 }))
			assert.is_false(militarytm:bombAlive(0))
		end)

		it("bombOrder: the open order bomb of the highest level", function()
			assert.is_nil(militarytm:bombOrder())
			local HIGH = { kind = "bomb", level = "high" }
			world.ai.strategyam = {
				Orders = function()
					return { { kind = "bomb", level = "normal" }, HIGH, { kind = "raid", level = "urgent" } }
				end,
			}
			assert.equal(HIGH, militarytm:bombOrder())
		end)
	end)

	describe("the booms", function()
		it(
			"Booms: the buildings seen but objects, worth their metal and energy (a lab half), every BOMB_LOOK_FRAMES",
			function()
				building(800, "armmex", 800, 400, "mex", 50, 600, 100, 0, 0)
				building(801, "armlab", 300, 400, "factory", 600, 1200, 3000, 0, 0)
				building(802, "armrad", 500, 400, "object", 10, 0, 10, 0, 0)
				assert.equal(2, look())
				local BOOM = militarytm.BOOM
				assert.same(
					{ 50 + 600 / BOMB_ENERGY, FACTORY_WEIGHT * (600 + 1200 / BOMB_ENERGY) },
					{ BOOM.VALUE[indexOf(800)], BOOM.VALUE[indexOf(801)] }
				)
				assert.same(
					{ "armmex", "mex", 100 },
					{ BOOM.NAME[indexOf(800)], BOOM.CATEGORY[indexOf(800)], BOOM.HP[indexOf(800)] }
				)
				world.statics[801] = nil
				assert.equal(2, militarytm:Booms())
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
					militarytm.BOOM.NEAR[fusion],
					militarytm.BOOM.NEAR[converter],
					militarytm.BOOM.NEAR[mex],
				})
				assert.equal(1000, militarytm:boomAt(fusion, converter)) -- half way, edge 0
				militarytm.BOOM.EDGE[fusion] = 0.5
				assert.near(2000 * 0.5 / 0.75, militarytm:boomAt(fusion, converter), 1e-9)
				assert.equal(0, militarytm:boomAt(fusion, mex))
			end
		)

		it("BoomValue: its own, and the chain of what its death kills; the damages add up", function()
			building(800, "armfus", 800, 400, "fusion", 3000, 0, 3800, 2000, 200)
			building(801, "armmakr", 900, 400, "converter", 50, 0, 1500, 600, 150)
			building(802, "armmex", 1000, 400, "mex", 50, 0, 100, 0, 0)
			look()
			local fusion = indexOf(800)
			assert.equal(3000, militarytm:BoomValue(fusion)) -- 1000 on 1500: it lives
			world.DEFS[world.ids.armmakr].hp = 1000
			look()
			assert.equal(3000 + 50 + 50, militarytm:BoomValue(indexOf(800))) -- the converter dies, its boom kills the mex
			assert.equal(50, militarytm:BoomValue(indexOf(802)))
		end)
	end)

	describe("the choice", function()
		it("chooseBomb: none under BOMB_UNITS bombers, nor without a target", function()
			assert.is_false(militarytm:chooseBomb(SQUAD, 100, 100, {}))
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			look()
			list[1]:OwnerDead()
			assert.is_false(militarytm:chooseBomb(SQUAD, 100, 100, {}))
		end)

		it("chooseBomb: the best value over the time of the straight line and BOMB_TIME; the goal", function()
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			building(801, "armlab", 300, 400, "factory", 600, 0, 3000, 0, 0)
			building(802, "armllt", 100, 200, "tower", 85, 0, 680, 0, 0) -- not a target
			look()
			local GOAL = {}
			assert.is_true(militarytm:chooseBomb(SQUAD, 100, 100, GOAL))
			assert.same(
				{ 300, 400, 801, "armlab", 300, 3 * 145, 0, "" },
				{ GOAL.x, GOAL.z, GOAL.bombId, GOAL.bombName, GOAL.bombValue, GOAL.need, GOAL.threat, GOAL.raidOrder }
			)
		end)

		it("chooseBomb: BOMB_ORDER_BOOST within the radius of an order; the antiair on the road worth less", function()
			building(800, "armmex", 800, 400, "mex", 250, 0, 100, 0, 0)
			building(801, "armlab", 300, 400, "factory", 600, 0, 3000, 0, 0)
			look()
			local GOAL = {}
			militarytm:chooseBomb(SQUAD, 100, 100, GOAL)
			assert.same({ 801, "" }, { GOAL.bombId, GOAL.raidOrder }) -- 300 / 31.4 over 250 / 33.0
			world.ai.strategyam = {
				Orders = function()
					return { { kind = "bomb", level = "normal", x = 2000, z = 400, key = "eco:3" } }
				end,
			}
			militarytm:chooseBomb(SQUAD, 100, 100, GOAL)
			assert.same({ 800, "eco:3" }, { GOAL.bombId, GOAL.raidOrder })
			world.threat[world.grid:RawPosToIndex(800, 400)] = BOMB_RISK_HALF -- half
			militarytm:chooseBomb(SQUAD, 100, 100, GOAL)
			assert.same({ 801, 0 }, { GOAL.bombId, GOAL.threat })
		end)

		it("a bombing failed on its target (SGO 3, task 4): not again with its force; with twice; once over", function()
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			building(801, "armlab", 300, 400, "factory", 600, 0, 3000, 0, 0)
			look()
			militarytm:assign(SQUAD, MISSION, false)
			assert.equal(801, SQUAD.GOAL.bombId)
			SQUAD.LOG.TRIP.lost = 145
			militarytm:endTrip(SQUAD, "retreat", world.frame) -- held BOMB_LOOK_FRAMES at least
			assert.same({ 1, 435, 300 }, {
				militarytm.OUTCOMES.retreat,
				militarytm.FAILED.bomb[801].force,
				militarytm.FAILED.bomb[801].known,
			})
			local GOAL = {}
			assert.is_true(militarytm:chooseBomb(SQUAD, 100, 100, GOAL))
			assert.equal(800, GOAL.bombId) -- the same force: not the factory
			local more = M.army(6, "armthund") -- 870 in one squad: twice the force
			local TWICE = M.squadOf(more[1])
			for k = 2, 6 do
				if more[k].squad ~= TWICE then
					militarytm.squadstm:leave(more[k], "test")
					militarytm.UNITS_OF[TWICE.mtype] = militarytm.UNITS_OF[TWICE.mtype] + 1
					militarytm.squadstm:addMember(TWICE, more[k])
				end
			end
			assert.same({ false, 870 }, { TWICE == SQUAD, (militarytm:fitForce(TWICE, MISSION.Fits)) })
			assert.is_true(militarytm:chooseBomb(TWICE, 100, 100, GOAL))
			assert.same({ 801, 145 }, { GOAL.bombId, GOAL.threat }) -- the road that cost 145 is riskier
			world.frame = world.frame + BOMB_LOOK_FRAMES
			assert.is_true(militarytm:chooseBomb(SQUAD, 100, 100, GOAL))
			assert.same({ 801, 0 }, { GOAL.bombId, GOAL.threat })
		end)
	end)

	describe("the road of the air", function()
		it("airCosts: AIR_COST under the antiair, every BOMB_LOOK_FRAMES", function()
			local UNIT = world.DEFS[world.ids.armthund]
			local i = world.grid:RawPosToIndex(500, 400)
			assert.equal(0, militarytm:airCosts(UNIT):Get(i))
			world.threat[i] = 10
			assert.equal(0, militarytm:airCosts(UNIT):Get(i))
			world.frame = world.frame + BOMB_LOOK_FRAMES
			assert.equal(AIR_COST, militarytm:airCosts(UNIT):Get(i))
		end)

		it("AirRoad: straight without a chain, the risk of the cells; none off the grid", function()
			local UNIT = world.DEFS[world.ids.armthund]
			world.threat[world.grid:RawPosToIndex(900, 400)] = 30
			assert.same({ 1, 30 }, { militarytm:AirRoad(UNIT, 100, 100, 900, 400) })
			assert.same({ 900, 400 }, militarytm.AIR_ROAD)
			assert.same({ 0, math.huge }, { militarytm:AirRoad(UNIT, -10, 100, 900, 400) })
		end)

		it("bombRoad: the road in the queue of every bomber, ATTACK on the place at the end; Join the same", function()
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			look()
			militarytm:assign(SQUAD, MISSION, false)
			assert.same({ "bomb", "bomb" }, { SQUAD.MISSION.name, SQUAD.phase })
			local last = world.orders[#world.orders]
			assert.same(
				{ { CMD.ATTACK }, 800, 400, "2-1" },
				{ last.commands, last.params[1][1], last.params[1][3], last.method }
			)
			local mark = #world.orders
			assert.is_true(MISSION.Join(militarytm, SQUAD, list[1]))
			assert.equal(mark + 3, #world.orders)
		end)

		it("Started and Ended: the record and the line bomb; a target dead is counted", function()
			world.env.DebugGM.BLACKBOX = true
			building(800, "armmex", 800, 400, "mex", 50, 0, 100, 0, 0)
			look()
			militarytm:assign(SQUAD, MISSION, false)
			local BOMB = SQUAD.LOG.bomb
			assert.same(
				{ true, "armmex", 50, "-", "armthund", 3, 435 },
				{ BOMB.on, BOMB.target, BOMB.value, BOMB.order, BOMB.def, BOMB.units, BOMB.force }
			)
			assert.equal(1, militarytm.counts.bombs)
			world.units[800], world.statics[800] = nil, nil
			M.nextTurn()
			M.turn()
			assert.equal(1, militarytm.counts.bombed)
			assert.equal(
				1,
				#M.lines(
					" bomb squad=%d+ target=armmex value=50 order=%- def=armthund units=3 force=435 risk=0 killed=yes "
				)
			)
		end)
	end)
end)
