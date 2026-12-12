---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_hunt.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z
local HUNT_REACH = 3000
local HUNT_FRAMES = 450
local HUNT_ORDER_FRAMES = 60
local INTRUDER_FRAMES = 900

describe("SGO military_hunt", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, list ---@type table, table

	-- an enemy of this kind at x, z, seen (else on the radar only); UNIT: its own, else the one of the name
	local function prey(id, name, x, z, radar, UNIT)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		world.enemyUnits[id] = { set = radar and "radar" or "los", UNIT = UNIT or world.DEFS[world.ids[name]] }
	end

	-- a copy of the unit of the name, as slow as speed
	local function slow(name, speed)
		local UNIT = {}
		for key, value in pairs(world.DEFS[world.ids[name]]) do
			UNIT[key] = value
		end
		UNIT.speed = speed
		return UNIT
	end

	-- one more armpw in the squad that forms, at the base: one stays when two hunt
	local function third()
		local behaviour = M.unit("armpw")
		militarytm.squadstm:leave(behaviour, "test")
		militarytm.UNITS_OF.bot = militarytm.UNITS_OF.bot + 1
		militarytm.squadstm:addMember(SQUAD, behaviour)
		M.moveTo({ behaviour }, BASE_X, BASE_Z)
		list[#list + 1] = behaviour
	end

	-- a squad of 2 armpw (87 a second, 54 metal each) that forms, at its rally point at the base
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		world.ai.placementtm.leastGround = 100
		world.DEFS[world.ids.armpw].raider = true -- the hunters are raiders (order 14)
		list = M.army(2)
		M.atBase(list)
		M.turn()
		SQUAD = M.squadOf(list[1])
		SQUAD.rallyX, SQUAD.rallyZ = BASE_X, BASE_Z
	end)

	it("is a squad that forms at the base", function()
		assert.same({ "forming", false, 2 }, { SQUAD.state, SQUAD.MISSION, #SQUAD.MEMBERS })
	end)

	describe("the prey", function()
		it("addPrey: an intruder or the attacker of a builder, once, not one hunted already", function()
			militarytm:Intruder(900)
			militarytm:Intruder(900)
			militarytm:BuilderHit(nil)
			prey(901, "armpw", 384, 700)
			militarytm:BuilderHit(SgoTeam.engineUnit(world, 901))
			militarytm.HUNTED[902] = {}
			militarytm:Intruder(902)
			assert.same({ 900, 901 }, militarytm.INTRUDERS)
			assert.same({ "intruder", "builder" }, { militarytm.INTRUDER_WHY[900], militarytm.INTRUDER_WHY[901] })
			assert.equal(world.frame, militarytm.INTRUDER_FRAME[900])
		end)

		it("preyNow: its unit, seen or not, where; nil if not an enemy known, dying or gone", function()
			prey(900, "armpw", 384, 700, true)
			assert.same({ world.DEFS[world.ids.armpw], false, 384, 700 }, { militarytm:preyNow(900) })
			world.enemyUnits[900].set = "los"
			assert.is_true(select(2, militarytm:preyNow(900)))
			world.units[900].dying = true
			assert.is_nil(militarytm:preyNow(900))
			world.units[900] = nil
			assert.is_nil(militarytm:preyNow(900))
			assert.is_nil(militarytm:preyNow(901))
		end)

		it("preyLayer: the ground for a dot of the radar", function()
			assert.equal("G", militarytm:preyLayer(nil, 384, 700))
			assert.equal("G", militarytm:preyLayer(world.DEFS[world.ids.armpw], 384, 700))
		end)

		it("lookPrey: its velocity a second, the speed of its unit else the one measured, toward our base", function()
			prey(900, "armpw", 384, 700)
			world.units[900].vz = -2
			local PREY = militarytm:lookPrey(900, nil, 384, 700)
			assert.same({ 384, 700, 0, -60, 60 }, { PREY.x, PREY.z, PREY.vx, PREY.vz, PREY.speed })
			assert.is_true(PREY.toBase)
			world.units[900].vz = 2
			PREY = militarytm:lookPrey(900, world.DEFS[world.ids.armpw], 384, 700)
			assert.same({ 87, false }, { PREY.speed, PREY.toBase })
		end)
	end)

	describe("mayHunt", function()
		local PREY ---@type table

		before_each(function()
			PREY = { x = BASE_X, z = BASE_Z + 500, vx = 0, vz = 0, speed = 50, toBase = false }
		end)

		it("fast: armed for the layer, reached, HUNT_SPEED times as fast; with the distance squared", function()
			assert.same({ "fast", 500 * 500 }, { militarytm:mayHunt(list[1], "G", PREY) })
			assert.is_false(militarytm:mayHunt(list[1], "A", PREY)) -- it does not hit planes
			list[1].wounded = true
			assert.is_false(militarytm:mayHunt(list[1], "G", PREY))
			list[1].wounded = false
			world.unreachable[BASE_X .. " " .. BASE_Z + 500] = true
			assert.is_false(militarytm:mayHunt(list[1], "G", PREY))
			PREY.z = BASE_Z + HUNT_REACH + 1
			assert.is_false(militarytm:mayHunt(list[1], "G", PREY))
		end)

		it("only a raider, not a scout (order 14)", function()
			list[1].isScout = true
			assert.is_false(militarytm:mayHunt(list[1], "G", PREY))
			list[1].isScout = false
			world.DEFS[world.ids.armpw].raider = false
			assert.is_false(militarytm:mayHunt(list[1], "G", PREY))
		end)

		it("intercept: slower, the prey comes toward it or toward the base, met within HUNT_INTERCEPT", function()
			PREY.speed = 87 -- as fast as the hunter
			assert.is_false(militarytm:mayHunt(list[1], "G", PREY)) -- it stands
			PREY.vz = -87 -- toward it: they meet 250 away
			assert.same({ "intercept", 500 * 500 }, { militarytm:mayHunt(list[1], "G", PREY) })
			PREY.z = BASE_Z + 1500 -- they meet 750 away
			assert.is_false(militarytm:mayHunt(list[1], "G", PREY))
			PREY.z, PREY.vz, PREY.vx, PREY.toBase = BASE_Z + 500, 0, 87, true -- across, toward the base
			assert.is_false(militarytm:mayHunt(list[1], "G", PREY)) -- as fast: it never meets it
			PREY.vx = 40
			assert.equal("intercept", (militarytm:mayHunt(list[1], "G", PREY)))
		end)
	end)

	describe("startHunt", function()
		it("takes the two closest raiders of the squads that form (order 14)", function()
			third()
			M.moveTo(list, BASE_X, BASE_Z + 100, 2, 2)
			prey(900, "armrock", BASE_X, BASE_Z + 500) -- 120 metal, 50.7 a second
			assert.is_true(militarytm:startHunt(900, world.frame))
			local HUNT = militarytm.HUNTED[900]
			assert.same({ list[2], list[1] }, HUNT.HUNTERS)
			assert.same(
				{ 108, 120, 2, "fast", "intruder" },
				{ HUNT.metal, HUNT.preyMetal, HUNT.hunters, HUNT.reachable, HUNT.why }
			)
			assert.same({ HUNT, HUNT }, { list[1].hunt, list[2].hunt })
			assert.same({ list[3] }, SQUAD.MEMBERS)
			assert.equal(2, #M.ordersOf(CMD.ATTACK))
			assert.equal(world.frame + HUNT_FRAMES, M.ordersOf(CMD.ATTACK)[1].timeout)
			assert.equal(1, militarytm.counts.hunts)
		end)

		it("two hunters for a prey of less metal; none with one free; FIGHT to a dot of the radar", function()
			third()
			prey(901, "armpw", BASE_X, BASE_Z + 600, true, slow("armpw", 40))
			world.enemyUnits[901].UNIT = nil
			world.units[901].vz = -1 -- measured: 30 a second
			assert.is_true(militarytm:startHunt(901, world.frame))
			assert.same({ 2, 50 }, { militarytm.HUNTED[901].hunters, militarytm.HUNTED[901].preyMetal })
			assert.equal(2, M.fightsTo(BASE_X, BASE_Z + 600))
			prey(900, "armpw", BASE_X, BASE_Z + 500, false, slow("armpw", 40))
			assert.is_false(militarytm:startHunt(900, world.frame)) -- one left, and it stays
		end)

		it("no hunt of a plane, an object, a prey that nothing may hunt, or with no squad that forms free", function()
			prey(900, "armthund", BASE_X, BASE_Z + 500)
			assert.is_false(militarytm:startHunt(900, world.frame))
			prey(901, "armpw", BASE_X, BASE_Z + 500) -- as fast, standing
			assert.is_false(militarytm:startHunt(901, world.frame))
			prey(902, "armwar", BASE_X, BASE_Z + 500)
			SQUAD.state = "active"
			assert.is_false(militarytm:startHunt(902, world.frame))
			SQUAD.state, SQUAD.engaged = "forming", world.frame
			assert.is_false(militarytm:startHunt(902, world.frame))
			assert.equal(0, militarytm.counts.hunts)
		end)
	end)

	describe("the turn", function()
		it("Hunts: an intruder waits for hunters while it is known, then is forgotten after INTRUDER_FRAMES", function()
			SQUAD.state = "active"
			prey(900, "armwar", BASE_X, BASE_Z + 500)
			militarytm:Intruder(900)
			local frame = world.frame
			militarytm:Hunts(frame + INTRUDER_FRAMES - 1)
			assert.same({ 900 }, militarytm.INTRUDERS)
			militarytm:Hunts(frame + INTRUDER_FRAMES)
			assert.same({}, militarytm.INTRUDERS)
			assert.is_nil(militarytm.INTRUDER_FRAME[900])
			militarytm:Intruder(901) -- not known: forgotten at once
			militarytm:Hunts(frame)
			assert.same({}, militarytm.INTRUDERS)
		end)

		it("readIntruders: the intrusions of the team that EnemyAM published, once (SGO 3, task 3.5)", function()
			SQUAD.arrived = false
			local enemyam = world.ai.enemyam
			prey(900, "armwar", BASE_X, BASE_Z + 500)
			prey(901, "armwar", BASE_X, BASE_Z + 600)
			enemyam:intrusion(900, SgoTeam.TEAM, world.frame - 10)
			enemyam:intrusion(901, SgoTeam.TEAM + 1, world.frame) -- of another team
			militarytm:readIntruders()
			assert.same({ { 900 }, world.frame - 10 }, { militarytm.INTRUDERS, militarytm.INTRUDER_FRAME[900] })
			militarytm:readIntruders()
			assert.same({ 900 }, militarytm.INTRUDERS)
			assert.equal(2, militarytm.intrusionSeq)
		end)

		it("Hunts: an intruder with hunters leaves the list for its hunt", function()
			third()
			prey(900, "armwar", BASE_X, BASE_Z + 500)
			militarytm:Intruder(900)
			militarytm:Hunts(world.frame)
			assert.same({}, militarytm.INTRUDERS)
			assert.equal(900, militarytm.HUNTS[1].prey)
		end)

		it("turnHunt: orders again every HUNT_ORDER_FRAMES once the prey moved 100; ends at the timeout", function()
			third()
			prey(900, "armwar", BASE_X, BASE_Z + 500)
			local frame = world.frame
			militarytm:startHunt(900, frame)
			local HUNT = militarytm.HUNTS[1]
			world.units[900].z = BASE_Z + 601
			militarytm:turnHunt(HUNT, frame + HUNT_ORDER_FRAMES - 1)
			assert.equal(2, #M.ordersOf(CMD.ATTACK))
			world.units[900].z = BASE_Z + 600
			militarytm:turnHunt(HUNT, frame + HUNT_ORDER_FRAMES)
			assert.equal(2, #M.ordersOf(CMD.ATTACK)) -- 100: not more
			world.units[900].z = BASE_Z + 601
			militarytm:turnHunt(HUNT, frame + HUNT_ORDER_FRAMES)
			assert.equal(4, #M.ordersOf(CMD.ATTACK))
			militarytm:turnHunt(HUNT, frame + HUNT_FRAMES)
			assert.same({ 1, nil }, { militarytm.HUNT_ENDS.timeout, militarytm.HUNTED[900] })
		end)

		it("ends killed when the prey is gone, escaped when it is alive but neither seen nor on the radar", function()
			third()
			third()
			third()
			prey(900, "armpw", BASE_X, BASE_Z + 500, false, slow("armpw", 40)) -- two hunters each
			prey(901, "armpw", BASE_X, BASE_Z + 500, false, slow("armpw", 40))
			militarytm:startHunt(900, world.frame)
			militarytm:startHunt(901, world.frame)
			world.enemyUnits[900] = nil
			militarytm:turnHunt(militarytm.HUNTED[900], world.frame)
			world.units[901], world.enemyUnits[901] = nil, nil
			militarytm:turnHunt(militarytm.HUNTED[901], world.frame)
			assert.same({ 1, 1 }, { militarytm.HUNT_ENDS.escaped, militarytm.HUNT_ENDS.killed })
		end)

		it("ends with its last hunter dead; the line of the black box says how", function()
			world.env.DebugGM.BLACKBOX = true
			third()
			prey(900, "armwar", BASE_X, BASE_Z + 500)
			militarytm:startHunt(900, world.frame)
			assert.equal(1, #militarytm.HUNTS)
			list[1]:OwnerDead()
			assert.equal(1, #militarytm.HUNTS)
			list[2]:OwnerDead()
			assert.same({ 0, 1 }, { #militarytm.HUNTS, militarytm.HUNT_ENDS.hunter_dead })
			assert.equal(
				1,
				#M.lines(" hunt prey=900 why=intruder metal=270 hunters=2 left=0 metal_hunters=108 frames=0")
			)
		end)

		it("a hunt timed out (SGO 3, task 4): the squad it left does not hunt the prey again for as long", function()
			third()
			prey(900, "armwar", BASE_X, BASE_Z + 500)
			local frame = world.frame
			militarytm:startHunt(900, frame)
			militarytm:turnHunt(militarytm.HUNTS[1], frame + HUNT_FRAMES)
			assert.same({ 1, 3 }, { militarytm.HUNT_ENDS.timeout, #SQUAD.MEMBERS })
			SQUAD.engaged = false
			assert.same({ true, false }, {
				militarytm:Failed("hunt", 900, frame + HUNT_FRAMES, nil, nil, SQUAD.id),
				militarytm:Failed("hunt", 900, frame + HUNT_FRAMES, nil, nil, SQUAD.id + 1), -- another squad
			})
			assert.is_false(militarytm:startHunt(900, frame + 2 * HUNT_FRAMES - 1))
			assert.is_true(militarytm:startHunt(900, frame + 2 * HUNT_FRAMES))
		end)
	end)

	describe("the end of a hunt", function()
		it("the hunters go back to the squad that forms, MOVE to its rally point", function()
			third()
			prey(900, "armpw", BASE_X, BASE_Z + 500, false, slow("armpw", 40))
			militarytm:startHunt(900, world.frame)
			local HUNT = militarytm.HUNTED[900]
			local hunter = HUNT.HUNTERS[1]
			assert.equal(1, #SQUAD.MEMBERS)
			M.moveTo({ hunter }, BASE_X, BASE_Z + 1000)
			local mark = #world.orders
			militarytm:endHunt(HUNT, "killed", world.frame)
			assert.same({ false, SQUAD, 3 }, { hunter.hunt, hunter.squad, #SQUAD.MEMBERS })
			local order = world.orders[mark + 1]
			assert.same(
				{ hunter.id, CMD.MOVE, BASE_X, BASE_Z },
				{ order.unit, order.commands[1], order.params[1][1], order.params[1][3] }
			)
		end)

		it("one unit of the squad that forms stays (SGO 3, task 2): with two, no pair", function()
			prey(900, "armwar", BASE_X, BASE_Z + 500)
			assert.is_false(militarytm:startHunt(900, world.frame))
			third()
			militarytm:startHunt(900, world.frame)
			assert.same({ { list[1], list[2] }, { list[3] } }, { militarytm.HUNTED[900].HUNTERS, SQUAD.MEMBERS })
			assert.is_false(SQUAD.gone)
			prey(901, "armwar", BASE_X, BASE_Z + 600) -- the one left does not go
			assert.is_false(militarytm:startHunt(901, world.frame))
		end)

		it("its squad gone, the hunters join the squad that forms now", function()
			third()
			prey(900, "armwar", BASE_X, BASE_Z + 500)
			militarytm:startHunt(900, world.frame)
			local HUNT = militarytm.HUNTED[900]
			list[3]:OwnerDead() -- the squad they left is gone
			assert.is_true(SQUAD.gone)
			local NEW = M.army(2) -- another squad that forms
			M.atBase(NEW)
			local OTHER = NEW[1].squad
			assert.equal("forming", OTHER.state)
			militarytm:endHunt(HUNT, "killed", world.frame)
			assert.same({ OTHER, 4 }, { list[1].squad, #OTHER.MEMBERS })
		end)
	end)
end)
