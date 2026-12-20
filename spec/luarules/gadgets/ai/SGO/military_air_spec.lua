---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_air.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z
local AA_LOOK_FRAMES = 150
local AIR_STOP_FROM = 1.5
local AIR_STOP_TO = 4
local AIR_STOP_LEAST = 300
local AIR_STOP_FRAMES = 300
local AA_MEMORY_HALF = 5400
local PATROL_RADIUS = 1500
local PATROL_SPAN = 2.5 * 256 -- 2.5 cells of 256 elmos
local INTERCEPT_RADIUS = 2500
local INTERCEPT_FRAMES = 900
local AIR_LOOK_FRAMES = 90

describe("SGO military_air", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, MISSION ---@type table, table, table
	local SQUAD, list ---@type table, table

	-- a copy of the unit of the name, of another category
	local function as(name, category)
		local UNIT = {}
		for key, value in pairs(world.DEFS[world.ids[name]]) do
			UNIT[key] = value
		end
		UNIT.category = category
		return UNIT
	end

	-- a unit of the enemy at x, z, in sight (else on the radar), of its UNIT (else of the name)
	local function enemy(id, name, x, z, radar, UNIT)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		local ENEMY = { id = id, UNIT = UNIT or world.DEFS[world.ids[name]], set = radar and "radar" or "los" }
		world.enemies[#world.enemies + 1] = ENEMY
		world.enemyUnits[id] = ENEMY
		return ENEMY
	end

	-- a squad of bombers made up, active on a bomb, of these unit IDs
	local function bombers(id, IDS)
		local MEMBERS = {}
		for n, unitID in ipairs(IDS) do
			MEMBERS[n] = { id = unitID }
		end
		local OTHER = {
			id = id,
			state = "active",
			MISSION = { name = "bomb", escorted = true },
			MEMBERS = MEMBERS,
			centreX = 600,
		}
		OTHER.centreZ, OTHER.force, OTHER.mtype = 500, 0, "air"
		militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
		return OTHER
	end

	local function next(frames)
		world.frame = world.frame + frames
	end

	-- 2 armfig (fighters, 73 metal) on patrol over the base
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		MISSION = militarytm.MISSIONS.airpatrol
		-- order 77: the planes are the mission air, alone; the missions of the squads of planes are tried without it
		militarytm.MISSIONS.air.Accepts = function()
			return false
		end
		list = M.army(2, "armfig")
		SQUAD = M.squadOf(list[1])
		next(1)
	end)

	it("is a patrol of the fighters over the base", function()
		assert.same({ "airpatrol", 2, BASE_X, BASE_Z, 0 }, {
			SQUAD.MISSION.name,
			#SQUAD.MEMBERS,
			SQUAD.GOAL.x,
			SQUAD.GOAL.z,
			SQUAD.GOAL.airEscort,
		})
	end)

	describe("the air of the enemy", function()
		it("EnemyAir: the planes in sight, their kind; once a frame", function()
			enemy(900, "armthund", 800, 400)
			enemy(901, "armfig", 800, 500)
			enemy(902, "armthund", 800, 600, true) -- on the radar
			enemy(903, "armpw", 800, 600)
			assert.equal(2, militarytm:EnemyAir())
			assert.same({ 900, "bomber", 901, "fighter" }, {
				militarytm.AIR_SEEN[1].id,
				militarytm.AIR_SEEN[1].kind,
				militarytm.AIR_SEEN[2].id,
				militarytm.AIR_SEEN[2].kind,
			})
			enemy(904, "armthund", 800, 400)
			assert.equal(2, militarytm:EnemyAir())
			next(1)
			assert.equal(3, militarytm:EnemyAir())
		end)

		it("AirRisk: the antiair at the place; 0 off the map", function()
			world.threat[world.grid:RawPosToIndex(800, 400)] = 70
			local UNIT = world.DEFS[world.ids.armfig]
			assert.same({ 70, 0 }, { militarytm:AirRisk(UNIT, 800, 400), militarytm:AirRisk(UNIT, -10, 400) })
		end)

		it("AirPressure: bombers and gunships in sight within PATROL_RADIUS, and the damage by planes", function()
			enemy(900, "armthund", BASE_X + PATROL_RADIUS, BASE_Z)
			enemy(901, "armthund", BASE_X, BASE_Z + PATROL_RADIUS + 1, false, as("armthund", "gunship"))
			enemy(902, "armfig", BASE_X, BASE_Z)
			assert.equal(145, militarytm:AirPressure(BASE_X, BASE_Z))
			world.ai.damageam = {
				AirDamage = function(_, x)
					return x and 10 or 1000
				end,
			}
			assert.equal(155, militarytm:AirPressure(BASE_X, BASE_Z))
		end)

		it("AAWant: a tenth of the gunships, 1% to 10% of the army of the ground, every AA_LOOK_FRAMES", function()
			local labstm = world.ai.labstm
			local gunships ---@type number
			world.ai.enemyam.GunshipMetal = function()
				return gunships
			end
			labstm.ArmyMetal = function()
				return 0, 41000
			end
			labstm.AirMetal = function()
				return 1000 -- the army of the ground: 40.000
			end
			local WANT = {}
			for _, metal in ipairs({ 0, 11400, 2000, 60000 }) do
				gunships = metal
				next(AA_LOOK_FRAMES)
				WANT[#WANT + 1] = militarytm:AAWant()
			end
			assert.same({ 0, 1140, 400, 4000 }, WANT)
			gunships = 0
			assert.equal(4000, militarytm:AAWant()) -- not again before AA_LOOK_FRAMES
		end)

		it("AAWant: the threat of the gunships seen, not of a fighter", function()
			next(AA_LOOK_FRAMES)
			enemy(900, "armthund", 800, 400)
			enemy(901, "armfig", 800, 500)
			militarytm:AAWant()
			assert.equal(145, militarytm.aaDemand)
		end)

		it("AirGo: 1 up to AIR_STOP_FROM antiair over our planes, 0 from AIR_STOP_TO, a line between", function()
			world.env.DebugGM.BLACKBOX = true
			next(AIR_STOP_FRAMES)
			assert.equal(1, militarytm:AirGo())
			SgoTeam.place(world, 800, "armrl", 1, 800, 400, SgoTeam.ENEMY_TEAM)
			world.statics[800] = { id = 800, UNIT = world.DEFS[world.ids.armrl], POS = { x = 800, z = 400 } }
			local mobile = as("armjeth", "antiair")
			enemy(900, "armjeth", 800, 500, false, mobile) -- 125 metal, it hits planes
			assert.equal(1, militarytm:AirGo()) -- every AIR_STOP_FRAMES
			next(AIR_STOP_FRAMES)
			assert.equal(1, militarytm:AirGo()) -- (80 + 125) / 300: under AIR_STOP_FROM
			assert.equal(205, militarytm.airAntiair)
			world.DEFS[world.ids.armrl].metalCost = 1000
			world.enemies = {} -- the mobile one out of sight: remembered
			world.ai.enemyam.LIST = world.enemies
			next(AA_MEMORY_HALF)
			assert.near((AIR_STOP_TO - (1000 + 62.5) / AIR_STOP_LEAST) / 2.5, militarytm:AirGo(), 1e-9)
			assert.equal(1, #M.lines(" airstop go=0%.18 antiair=1062 air=0 ratio=3%.54$"))
			world.units[900] = nil -- dead: forgotten
			next(AIR_STOP_FRAMES)
			assert.near((AIR_STOP_TO - 1000 / AIR_STOP_LEAST) / 2.5, militarytm:AirGo(), 1e-9)
		end)

		it("AirText: the line air", function()
			assert.matches(
				"^fighters=0 bombers=0 gunships=0 air_metal=0 .* intercepts=0 bombs=0 bombed=0$",
				militarytm:AirText()
			)
		end)
	end)

	describe("the mission", function()
		it("Accepts all but the scouts; Fits a fighter; Need: the metal of its fighters; FightersReady", function()
			assert.is_true(MISSION.Accepts(list[1]))
			assert.same({ true, false }, { MISSION.Fits(list[1]), MISSION.Fits(M.unit("armthund")) })
			assert.equal(146, MISSION.Need(militarytm, SQUAD))
			assert.same({ 1, 0 }, { militarytm:FightersReady(SQUAD), militarytm:FightersReady(nil) })
		end)

		it(
			"an escort: Over once its bombers no longer bomb; Units as many as its bombers, ESCORT_FIGHTERS at least",
			function()
				local BOMBERS = bombers(77, { 5, 6, 7 })
				local GOAL = { airEscort = 77 }
				assert.same(
					{ false, 3 },
					{ MISSION.Over(militarytm, SQUAD, GOAL), MISSION.Units(militarytm, SQUAD, GOAL) }
				)
				BOMBERS.MEMBERS = { { id = 5 } }
				assert.equal(2, MISSION.Units(militarytm, SQUAD, GOAL))
				BOMBERS.MISSION = { name = "attack" }
				assert.same(
					{ true, 2 },
					{ MISSION.Over(militarytm, SQUAD, GOAL), MISSION.Units(militarytm, SQUAD, GOAL) }
				)
				assert.same({ false, nil }, {
					MISSION.Over(militarytm, SQUAD, { airEscort = 0 }),
					MISSION.Units(militarytm, SQUAD, { airEscort = 0 }),
				})
			end
		)

		it(
			"bombersOf, bombersEscorted, escortLeader; chooseEscortOfBombers: one whose escort lacks fighters",
			function()
				local BOMBERS = bombers(77, { 5, 6, 7 })
				assert.same({ BOMBERS, 5 }, { militarytm:bombersOf(77), militarytm:escortLeader(77) })
				assert.same({ nil, 0 }, { militarytm:bombersOf(78), militarytm:escortLeader(78) })
				local GOAL = {}
				assert.is_true(militarytm:chooseEscortOfBombers(SQUAD, GOAL))
				assert.same({ 600, 500, 77, 0 }, { GOAL.x, GOAL.z, GOAL.airEscort, GOAL.airPressure })
				local ESCORT = { MISSION = MISSION, GOAL = { airEscort = 77 }, MEMBERS = { {}, {}, {} } }
				militarytm.SQUADS[#militarytm.SQUADS + 1] = ESCORT
				assert.equal(ESCORT, militarytm:bombersEscorted(77, SQUAD))
				assert.is_false(militarytm:chooseEscortOfBombers(SQUAD, {}))
				ESCORT.MEMBERS[3] = nil
				assert.is_true(militarytm:chooseEscortOfBombers(SQUAD, {}))
			end
		)

		it("choosePatrol: the base or a squad of the ground with the most pressure, out of the antiair", function()
			local GOAL = {}
			assert.is_true(militarytm:choosePatrol(SQUAD, GOAL))
			assert.same({ BASE_X, BASE_Z, 0, 0 }, { GOAL.x, GOAL.z, GOAL.airEscort, GOAL.airPressure })
			local ground = M.army(12)
			local GROUND = M.squadOf(ground[1])
			GROUND.state, GROUND.centreX, GROUND.centreZ = "active", BASE_X + 2000, BASE_Z
			enemy(900, "armthund", BASE_X + 2000, BASE_Z + 100)
			next(1)
			militarytm:choosePatrol(SQUAD, GOAL)
			assert.same({ BASE_X + 2000, 145 }, { GOAL.x, GOAL.airPressure })
		end)

		it("patrolCandidate: not a point under the antiair of the enemy", function()
			local BEST = militarytm.PATROL_BEST
			BEST.x, BEST.pressure = nil, -1
			world.threat[world.grid:RawPosToIndex(BASE_X, BASE_Z)] = 1
			militarytm:patrolCandidate(SQUAD, BASE_X, BASE_Z)
			assert.is_nil(BEST.x)
			militarytm:patrolCandidate(SQUAD, 900, 100)
			assert.same({ 900, 100, 0 }, { BEST.x, BEST.z, BEST.pressure })
		end)

		it("patrolAt: another patrol within REACHED of the point; none for an escort", function()
			local OTHER =
				{ MISSION = MISSION, GOAL = { airEscort = 0, x = BASE_X + 350, z = BASE_Z }, MEMBERS = { {} } }
			militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
			assert.equal(OTHER, militarytm:patrolAt(SQUAD))
			OTHER.GOAL.x = BASE_X + 351
			assert.is_nil(militarytm:patrolAt(SQUAD))
		end)
	end)

	describe("the way", function()
		it("airGo: MOVE to the point, PATROL toward the middle of the map, PATROL_SPAN at most; no timeout", function()
			local mark = #world.orders
			militarytm:airGo(SQUAD)
			local order = world.orders[mark + 1]
			local grid = world.grid
			local midX, midZ = grid.gridSideX * grid.gridSize / 2, grid.gridSideZ * grid.gridSize / 2
			assert.same(
				{ { CMD.MOVE, CMD.PATROL }, { 0, CMD.OPT_SHIFT }, nil, "2-1" },
				{ order.commands, order.options, order.timeout, order.method }
			)
			assert.same(
				{ BASE_X, BASE_Z, midX, midZ },
				{ order.params[1][1], order.params[1][3], order.params[2][1], order.params[2][3] }
			)
			assert.same({ "air", true, math.huge }, { SQUAD.phase, SQUAD.arrived, SQUAD.timeout })
			SQUAD.GOAL.x = midX - 2000
			SQUAD.GOAL.z = midZ
			militarytm:airGo(SQUAD)
			assert.equal(midX - 2000 + PATROL_SPAN, world.orders[#world.orders].params[2][1])
		end)

		it("airGo of an escort: GUARD the first bomber", function()
			bombers(77, { 5, 6, 7 })
			SQUAD.GOAL.airEscort = 77
			militarytm:airGo(SQUAD)
			assert.same({ CMD.GUARD, 5, 5 }, {
				world.orders[#world.orders].commands[1],
				world.orders[#world.orders].params[1][1],
				SQUAD.STATE.airpatrol.guarded,
			})
		end)
	end)

	describe("the intercept", function()
		it(
			"intercept: the closest bomber or gunship within INTERCEPT_RADIUS of the point, out of the antiair",
			function()
				enemy(901, "armfig", BASE_X, BASE_Z + 100) -- a fighter: left alone
				enemy(902, "armthund", BASE_X, BASE_Z + INTERCEPT_RADIUS + 1)
				assert.is_false(militarytm:intercept(SQUAD, world.frame))
				enemy(903, "armthund", 900, 600)
				enemy(904, "armthund", 600, 600) -- closer, under the antiair
				world.threat[world.grid:RawPosToIndex(600, 600)] = 1
				next(1)
				assert.is_true(militarytm:intercept(SQUAD, world.frame))
				local AIR, STATE = SQUAD.LOG.airpatrol, SQUAD.STATE.airpatrol
				assert.same({ 903, "armthund", world.frame, 145, 1, 1 }, {
					STATE.target,
					AIR.targetName,
					STATE.targetFrame,
					AIR.targetMetal,
					AIR.intercepts,
					militarytm.counts.intercepts,
				})
				local last = world.orders[#world.orders]
				assert.same(
					{ CMD.ATTACK, 903, world.frame + INTERCEPT_FRAMES },
					{ last.commands[1], last.params[1][1], last.timeout }
				)
			end
		)

		it("interceptOver: killed, gone out of sight, under the antiair, timeout; nil else", function()
			local ENEMY = enemy(903, "armthund", 700, 600)
			militarytm:intercept(SQUAD, world.frame)
			local frame = world.frame
			assert.is_nil(militarytm:interceptOver(SQUAD, frame + INTERCEPT_FRAMES - 1))
			assert.equal("timeout", militarytm:interceptOver(SQUAD, frame + INTERCEPT_FRAMES))
			world.threat[world.grid:RawPosToIndex(700, 600)] = 1
			assert.equal("antiair", militarytm:interceptOver(SQUAD, frame))
			ENEMY.set = "radar"
			assert.equal("gone", militarytm:interceptOver(SQUAD, frame))
			world.units[903].dying = true
			assert.equal("killed", militarytm:interceptOver(SQUAD, frame))
		end)

		it("Turn: the intercept over, its line, then the patrol again", function()
			world.env.DebugGM.BLACKBOX = true
			enemy(903, "armthund", 700, 600)
			militarytm:intercept(SQUAD, world.frame)
			world.units[903] = nil
			assert.is_true(MISSION.Turn(militarytm, SQUAD, world.frame + 30))
			assert.same({ 0, 1 }, { SQUAD.STATE.airpatrol.target, SQUAD.LOG.airpatrol.killed })
			assert.equal(1, #M.lines(" airpatrol squad=%d+ intercept=armthund metal=145 units=2 frames=30 how=killed$"))
			assert.equal(CMD.PATROL, world.orders[#world.orders].commands[2])
		end)

		it(
			"Turn of a patrol: looks every AIR_LOOK_FRAMES; moves to a point with AIR_MOVE times the pressure",
			function()
				local ground = M.army(12)
				local GROUND = M.squadOf(ground[1])
				GROUND.state, GROUND.centreX, GROUND.centreZ = "active", BASE_X + 3000, BASE_Z
				enemy(900, "armthund", BASE_X + 4000, BASE_Z) -- out of the reach of the intercept, near the squad
				M.nextTurn()
				local look = SQUAD.STATE.airpatrol.look
				assert.is_true(MISSION.Turn(militarytm, SQUAD, look + AIR_LOOK_FRAMES - 1))
				assert.equal(BASE_X, SQUAD.GOAL.x)
				next(1)
				assert.is_true(MISSION.Turn(militarytm, SQUAD, look + AIR_LOOK_FRAMES))
				assert.same({ BASE_X + 3000, 145 }, { SQUAD.GOAL.x, SQUAD.GOAL.airPressure })
			end
		)

		it("AirSeen: a patrol free to order intercepts now; else at its next look", function()
			enemy(903, "armthund", 700, 600)
			militarytm:AirSeen(world.frame) -- the patrol had its order in this turn
			assert.same({ 0, -AIR_LOOK_FRAMES }, { SQUAD.STATE.airpatrol.target, SQUAD.STATE.airpatrol.look })
			M.nextTurn()
			militarytm:AirSeen(world.frame)
			assert.equal(903, SQUAD.STATE.airpatrol.target)
		end)

		it("Started and Ended: the record and the line airpatrol; an intercept on ends over", function()
			world.env.DebugGM.BLACKBOX = true
			assert.same(
				{ true, "patrol", 1, 2 },
				{ SQUAD.LOG.airpatrol.on, SQUAD.LOG.airpatrol.kind, SQUAD.LOG.airpatrol.units, #SQUAD.MEMBERS }
			)
			enemy(903, "armthund", 700, 600)
			M.nextTurn()
			militarytm:intercept(SQUAD, world.frame)
			MISSION.Ended(militarytm, SQUAD, "timeout", world.frame)
			assert.same({ false, 0 }, { SQUAD.LOG.airpatrol.on, SQUAD.STATE.airpatrol.target })
			assert.equal(1, #M.lines(" airpatrol squad=%d+ intercept=armthund .* how=over$"))
			assert.equal(
				1,
				#M.lines(" airpatrol squad=%d+ mission=patrol units=2 intercepts=1 killed=0 frames=%d+ how=timeout$")
			) -- the second joined after the start: counted at the end (SGO 3, task 2)
		end)

		it("its units are the most it had: counted at its turns too, not only at its end", function()
			world.env.DebugGM.BLACKBOX = true
			M.nextTurn()
			MISSION.Turn(militarytm, SQUAD, world.frame)
			assert.equal(2, SQUAD.LOG.airpatrol.units)
			table.remove(SQUAD.MEMBERS) -- one lost
			MISSION.Ended(militarytm, SQUAD, "timeout", world.frame)
			assert.equal(1, #M.lines(" airpatrol squad=%d+ mission=patrol units=2 .* how=timeout$"))
		end)
	end)
end)

-- order 77: the air of the team, the mission air (alone)
describe("SGO the air of the team", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, enemyam ---@type table, table, table

	-- the frames of a look of the air later, and the turn
	local function look()
		M.turn(AIR_LOOK_FRAMES)
	end

	-- the last order of the unit: its command and its x, z
	local function orderOf(unitID)
		for n = #world.orders, 1, -1 do
			local order = world.orders[n]
			if order.unit == unitID then
				return order.commands[1], order.params[1][1], order.params[1][3]
			end
		end
	end

	-- an enemy start at the corner 128, 128 of the 4 x 3 cells: the farthest edge cell is 896, 640
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		enemyam = world.ai.enemyam
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 128, z = 128 }
		world.env.DebugGM.BLACKBOX = true
	end)

	it("takes our fighters, bombers and scouts of the air: no squad, MOVE to the rally point", function()
		local fighter, bomber = M.unit("armfig"), M.unit("armthund")
		local tank = M.unit("armpw")
		assert.same({ 2, nil, nil }, { #militarytm.PLANES, fighter.squad, bomber.squad })
		assert.is_not_nil(tank.squad)
		assert.same({ "fighter", "bomber" }, { fighter.airKind, bomber.airKind })
		assert.same({ 896, 640 }, { militarytm.rallyX, militarytm.rallyZ })
		assert.same({ CMD.MOVE, 896, 640 }, { orderOf(fighter.id) })
		assert.equal(1, #M.lines(" airmode mode=hidden why=start$"))
		fighter:OwnerDead()
		assert.equal(1, #militarytm.PLANES)
	end)

	it("moves the rally point only to a farther one; the planes there go to it", function()
		local fighter = M.unit("armfig")
		enemyam.MOBILE_CELLS.LIST = { M.cell(4, 3) } -- an enemy at the rally point
		look()
		-- 128, 640 and 896, 128 as far (512): the first
		assert.same({ 128, 640 }, { militarytm.rallyX, militarytm.rallyZ })
		assert.same({ CMD.MOVE, 128, 640 }, { orderOf(fighter.id) })
		enemyam.MOBILE_CELLS.LIST = {}
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 512, z = 128 } -- 128, 640 and 896, 640 as far: it stays
		look()
		assert.same({ 128, 640 }, { militarytm.rallyX, militarytm.rallyZ })
		enemyam.STARTS[SgoTeam.ENEMY_TEAM] = { x = 128, z = 128 } -- 896, 640 farther
		look()
		assert.same({ 896, 640 }, { militarytm.rallyX, militarytm.rallyZ })
	end)

	it("is hidden until the threat of the air is seen, then line for good", function()
		M.unit("armfig")
		assert.equal("hidden", militarytm:AirMode())
		world.airThreat, world.airThreatWhy = 50, "lab"
		look()
		assert.equal("line", militarytm:AirMode())
		world.airThreat = nil
		assert.equal("line", militarytm:AirMode())
		assert.equal(1, #M.lines(" airmode mode=line why=lab$"))
	end)

	it("wants 10 fighters, a scout, 10 bombers when hidden; fighters when line; none with AirGo at 0", function()
		local labstm = world.ai.labstm
		local made = { fighter = 0, bomber = 0, scout = 0 }
		militarytm.AirMade = function()
			return made.fighter, made.bomber, made.scout
		end
		assert.equal("fighter", militarytm:AirWant())
		made.fighter = 10
		assert.equal("scout", militarytm:AirWant())
		made.scout = 1
		assert.equal("bomber", militarytm:AirWant())
		made.bomber = 10
		assert.is_nil(militarytm:AirWant())
		world.airThreat = 50
		assert.equal("fighter", militarytm:AirWant())
		militarytm.AirGo = function()
			return 0
		end
		assert.is_nil(militarytm:AirWant())
		assert.is_table(labstm)
	end)

	it("AirMade: our fighters and bombers alive or in a lab, the scouts of the air", function()
		local labstm, ids = world.ai.labstm, world.ids
		labstm.ARMY_METAL = { [ids.armfig] = 3 * 73, [ids.armthund] = 145, [ids.armpw] = 540 }
		labstm.Scouts = function(_, kind)
			return kind == "air" and 1 or 0
		end
		assert.same({ 3, 1, 1 }, { militarytm:AirMade() })
	end)
end)
