---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_engage.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local SIGHT = 429 -- of armpw: longer than its range (180), the reach of a contact of a squad of armpw

describe("SGO military_engage", function()
	local CIRCLE = 800 -- the circle of every squad here (MilitaryTM:Circle), but where a test sets another
	local function circle()
		return CIRCLE
	end
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, list ---@type table, table

	-- an enemy blob of this threat (as armpw) at x, z
	local function enemy(x, z, threat)
		local BLOB = M.newBlob(#world.blobs.G + 1, x, z, threat)
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	-- an enemy unit in our sight at x, z, that is in no blob
	local function hitter(id, name, x, z)
		SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		world.enemyUnits[id] = { set = "los", UNIT = world.DEFS[world.ids[name]] }
		return world.DEFS[world.ids[name]]
	end

	-- a squad of 12 armpw (648 metal: 1080 dps, 4440 hp, range 180) that forms, at 200, 100
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		militarytm.Circle = circle
		list = M.army(12)
		SQUAD = M.squadOf(list[1])
		M.moveTo(list, 200, 100)
		militarytm:centre(SQUAD)
		M.nextTurn()
	end)

	describe("the circle", function()
		before_each(function()
			militarytm.Circle = nil -- the one of MilitaryTM
		end)

		it("is the farthest of the range, the sight and the radar of its armed units", function()
			assert.equal(429, militarytm:Circle(SQUAD)) -- armpw: range 180, sight 429
			world.DEFS[world.ids.armpw].engage = 0 -- unarmed: they count for nothing
			assert.equal(0, militarytm:Circle(SQUAD))
		end)

		it("reaches the range of the enemy that hit it, while it is there", function()
			militarytm:hitFrom(SQUAD, hitter(900, "armhlt", 800, 100), 900)
			militarytm:lookContact(SQUAD)
			assert.equal(620, militarytm:Circle(SQUAD))
			militarytm:hitFrom(SQUAD, world.DEFS[world.ids.armllt], 901) -- a shorter one keeps the longer
			assert.equal(620, militarytm:Circle(SQUAD))
			world.enemyUnits[900] = nil
			militarytm:lookContact(SQUAD)
			assert.equal(429, militarytm:Circle(SQUAD))
		end)
	end)

	describe("the estimate", function()
		-- a turret of ours of this type at x, z
		local function turret(id, name, x, z)
			world.turrets[#world.turrets + 1] = { id = id, x = x, z = z, UNIT = world.DEFS[world.ids[name]] }
		end

		it("is our metal over theirs, against the blobs within the circle and their radius", function()
			SQUAD.force = 300
			local BLOB = enemy(200 + CIRCLE + 50, 100, 100)
			assert.is_false(world.env.ControlAM.InFight(BLOB, 200, 100, CIRCLE))
			assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil))
			BLOB.radius = 50
			assert.is_true(world.env.ControlAM.InFight(BLOB, 200, 100, CIRCLE))
			assert.equal(3, militarytm:Estimate(SQUAD, 200, 100, nil))
			local FIGHT = militarytm.FIGHT
			assert.same({ 300, 300, 0, 100 }, { FIGHT.ours, FIGHT.squad, FIGHT.turrets, FIGHT.enemy })
			assert.same({ 1, 1 }, { FIGHT.blobs, FIGHT.known })
		end)

		it("counts the dots of the radar of a blob that hit the layer of the squad: two on the ground, 240", function()
			local BLOB = enemy(400, 100, 0)
			BLOB.KNOWN.count, BLOB.GUESS.metal, BLOB.GUESS.THREAT.G = 0, 240, 240
			assert.equal(648 / 240, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.same({ 240, 1, 0 }, { militarytm.FIGHT.enemy, militarytm.FIGHT.blobs, militarytm.FIGHT.known })
			BLOB.GUESS.THREAT.G, BLOB.GUESS.THREAT.A = 0, 240 -- dots in the air: they do not hit the ground
			assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil))
		end)

		it("does not count a blob that hits only the air, nor buildings that do not shoot", function()
			local BLOB = enemy(400, 100, 0)
			BLOB.KNOWN.armed, BLOB.KNOWN.THREAT.A = 300, 300
			local BUILDINGS = enemy(500, 100, 0)
			BUILDINGS.KNOWN.armed, BUILDINGS.KNOWN.unarmed, BUILDINGS.metal = 0, 2000, 2000
			assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.equal(2, militarytm.FIGHT.blobs)
		end)

		it("adds the metal of our turrets that reach the fight and hit the layer: not an antiair", function()
			enemy(400, 100, 324)
			turret(500, "armllt", 300, 300)
			turret(501, "armrl", 300, 300)
			turret(502, "armhlt", 200 + CIRCLE + 100, 100) -- out of its reach
			assert.equal((648 + 85) / 324, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.same({ 85, 648 }, { militarytm.FIGHT.turrets, militarytm.FIGHT.squad })
		end)

		it("does not count our antiair, that is still of the squad (order 95)", function()
			enemy(400, 100, 324)
			list[1].UNIT = setmetatable({ category = "antiair" }, { __index = list[1].UNIT })
			assert.equal((648 - 54) / 324, militarytm:Estimate(SQUAD, 200, 100, nil))
			world.DEFS[world.ids.armpw].category = "antiair" -- all
			assert.equal(0, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.same({ 0, 648 }, { militarytm.FIGHT.squad, SQUAD.force })
		end)

		it("a tower under way in our sight weighs nothing for a squad, whole for the commander (order 136)", function()
			local enemyam, i = world.ai.enemyam, world.grid:RawPosToIndex(400, 100)
			local LLT = world.DEFS[world.ids.armllt]
			local TOWER = { id = 900, UNIT = LLT, INDEX = i, POS = { x = 400, y = 0, z = 100 } }
			SgoTeam.place(world, 900, "armllt", i, 400, 100, SgoTeam.ENEMY_TEAM)
			local BLOB = M.newBlob(1, 400, 100, LLT.THREAT.G + 100) -- with a finished one of 100
			BLOB.kind, BLOB.CELLS, world.blobs.STATIC[1] = "STATIC", { i }, BLOB
			enemyam.ENEMY_STATIC.GetMarked = function(_, j)
				return j == i and { BUILDINGS = { TOWER } } or nil
			end
			local tactictm, whole = world.ai.tactictm, 648 / (LLT.THREAT.G + 100)
			tactictm.banzai = function()
				return false
			end
			local LINE = setmetatable({ anchor = "front", x = 200, z = 100 }, { __index = SQUAD })
			local function counted() -- the squad that forms, and if it leaves; the commander
				local estimate = militarytm:Estimate(SQUAD, 200, 100, nil)
				return { estimate, tactictm:formLeaves(SQUAD), tactictm:pushEstimate(LINE, 200, 100) }
			end
			SQUAD.force = 648
			world.units[900].beingBuilt = true
			assert.same({ 6.48, false, whole }, counted())
			world.units[900].hidden = true
			assert.same({ whole, whole < world.env.MilitaryTM.EXIT, whole }, counted())
			world.units[900].hidden, world.units[900].beingBuilt = nil, nil
			assert.same({ whole, whole < world.env.MilitaryTM.EXIT, whole }, counted())
		end)

		it("counts the target wherever it is, and the squad with it", function()
			local TARGET = enemy(200 + 3 * CIRCLE, 100, 324)
			assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.equal(2, militarytm:Estimate(SQUAD, 200, 100, TARGET))
		end)

		it("does not change with the enemies alive in the field", function()
			enemy(400, 100, 324)
			assert.equal(2, militarytm:Estimate(SQUAD, 200, 100, nil))
			world.enemyArmy = 1e5
			assert.equal(2, militarytm:Estimate(SQUAD, 200, 100, nil))
		end)

		it(
			"arriving (for the outrun): a mobile blob that comes toward it within ARRIVE_FRAMES at its velocity",
			function()
				local BLOB = enemy(200 + CIRCLE + 300, 100, 324)
				BLOB.VELOCITY = { x = -100, z = 0 } -- 5 s at most: it gets 500 closer
				assert.is_true(militarytm:arriving(BLOB, 200, 100, CIRCLE))
				BLOB.VELOCITY.x = 100 -- it goes away
				assert.is_false(militarytm:arriving(BLOB, 200, 100, CIRCLE))
				BLOB.VELOCITY = nil
				assert.is_false(militarytm:arriving(BLOB, 200, 100, CIRCLE))
			end
		)

	end)

	describe("the contact", function()
		it("enemyNear: only a blob with units known, within its reach", function()
			local BLOB = enemy(200 + SIGHT - 10, 100, 10)
			BLOB.KNOWN.count = 0
			assert.is_false(militarytm:enemyNear(SQUAD))
			BLOB.KNOWN.count = 1
			assert.is_true(militarytm:enemyNear(SQUAD))
			BLOB.POS.x = 200 + SIGHT + 10
			assert.is_false(militarytm:enemyNear(SQUAD))
		end)

		it("contactReach: the longest sight of the squad, or its range if longer", function()
			assert.equal(SIGHT, militarytm:contactReach(SQUAD))
			world.DEFS[world.ids.armpw].maxRange = 600
			assert.equal(600, militarytm:contactReach(SQUAD))
			world.DEFS[world.ids.armpw].artillery = true -- it makes no contact wider
			assert.equal(SIGHT, militarytm:contactReach(SQUAD))
		end)
	end)

	describe("the enemy that hit the squad", function()
		it("is the one with the longest range, and is worth no metal", function()
			militarytm:hitFrom(SQUAD, { maxRange = 300, metalCost = 250 }, 900)
			militarytm:hitFrom(SQUAD, { maxRange = 100, metalCost = 50 }, 901) -- a shorter one keeps the longer
			assert.same({ 300, 900 }, { SQUAD.hitRange, SQUAD.hitID })
			assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil)) -- nothing there: EnemyAM puts it there
		end)

		it("known and with the squad in its range: in contact, however long; else not, and forgotten", function()
			local function look() -- a turn: the contact, and the range of who hit it
				militarytm:lookContact(SQUAD)
				return { SQUAD.contact, SQUAD.hitRange }
			end
			local function hit() -- by an armhlt (620) at 800, 100, more than a turn ago
				militarytm:hitFrom(SQUAD, hitter(900, "armhlt", 800, 100), 900)
				SQUAD.hit = true
				militarytm:lookContact(SQUAD)
				world.frame = world.frame + 1000
				assert.same({ true, 620 }, look())
			end
			hit()
			world.units[900].x = 200 + 621 -- far
			assert.same({ false, 0 }, look())
			hit()
			world.enemyUnits[900] = nil -- dead
			assert.same({ false, 0 }, look())
			hit()
			world.enemyUnits[900], world.ai.enemyam.MEMORY[900] = nil, { x = 800, z = 100 } -- remembered
			assert.same({ false, 0 }, look())
		end)

		it("not known: in contact for one turn", function()
			SQUAD.hit = true
			militarytm:lookContact(SQUAD)
			assert.is_true(militarytm:inContact(SQUAD))
			militarytm:lookContact(SQUAD)
			assert.is_false(militarytm:inContact(SQUAD))
		end)
	end)

	describe("a squad under EXIT gathers where it has cover", function()
		local WALL_COVER = 0.75

		-- a turret of ours (armllt: range 430 on the ground) at x, z, of the team
		local function turret(id, x, z, teamId)
			SgoTeam.place(world, id, "armllt", 1, x, z, teamId)
			world.turrets[#world.turrets + 1] = {
				id = id,
				team = teamId or SgoTeam.TEAM,
				x = x,
				z = z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = world.grid:RawPosToIndex(x, z),
			}
		end

		before_each(function()
			SgoTeam.zones(world, { { x = 0, z = 0 } }, {}, function()
				return 1
			end)
			militarytm.baseZone = 1 -- the base everywhere: every place is at the wall
		end)

		describe("a squad that forms, attacked", function()
			local F ---@type table two armpw at the rally point, 100, 100

			before_each(function()
				militarytm.FORMING.bot = nil -- a squad of its own, the one of 12 far
				M.moveTo(list, 3000, 3000)
				F = M.squadOf(M.army(2)[1])
				militarytm:centre(F)
				M.nextTurn()
			end)

			it("is hit and outmatched: it gathers where it has cover (it does not stay still)", function()
				enemy(300, 100, 500) -- with the turret 193 / 500 = 0.39
				turret(501, 100, 600)
				F.hit, F.contact = true, true
				world.frame = 20
				militarytm:turnSquad(F)
				local MOVES = M.ordersOf(SgoTeam.CMD.MOVE)
				local LAST = MOVES[#MOVES].params[1]
				assert.same({ 100, 100 }, { LAST[1], F.rallyX })
				assert.near(600 - 430 * WALL_COVER, LAST[3], 1e-6)
				assert.near(600 - 430 * WALL_COVER, F.rallyZ, 1e-6)
				assert.equal(1, militarytm.gathers)
			end)

			it("that FIGHTs, with cover in the cell where it forms: it goes back there, once", function()
				M.moveTo(F.MEMBERS, 200, 100) -- toward the enemy
				enemy(300, 100, 1000)
				turret(501, 100, 110) -- the cover: the cell of its rally point
				F.formFight, F.hit, F.contact = true, true, true
				world.frame = 20
				local before = #M.ordersOf(SgoTeam.CMD.MOVE)
				militarytm:turnSquad(F)
				local MOVES = M.ordersOf(SgoTeam.CMD.MOVE)
				assert.same({ before + 2, false }, { #MOVES, F.formFight }) -- an order for each unit
				assert.same({ 100, 100 }, { MOVES[#MOVES].params[1][1], MOVES[#MOVES].params[1][3] })
				assert.same({ 100, 100, 0 }, { F.rallyX, F.rallyZ, militarytm.gathers })
				local orders = #world.orders
				M.nextTurn()
				militarytm:turnSquad(F) -- on its way: no new order
				assert.same({ orders, false }, { #world.orders, F.formFight })
			end)

			it("with a blob in contact over EXIT, it FIGHTs to it; back at the first turn without", function()
				enemy(300, 100, 20) -- 108 / 20
				world.frame = 20
				militarytm:turnSquad(F)
				assert.equal(2, M.fightsTo(300, 100)) -- an order for each unit
				M.nextTurn()
				militarytm:turnSquad(F) -- still in contact: no new order
				assert.equal(2, M.fightsTo(300, 100))
				world.blobs.G = {}
				M.nextTurn()
				world.frame = 60
				local before = #M.ordersOf(SgoTeam.CMD.MOVE)
				militarytm:turnSquad(F)
				local MOVES = M.ordersOf(SgoTeam.CMD.MOVE)
				assert.equal(before + 2, #MOVES)
				assert.same({ F.rallyX, F.rallyZ }, { MOVES[#MOVES].params[1][1], MOVES[#MOVES].params[1][3] })
			end)

			it("dots of the radar only: one FIGHT, no MOVE back while they are there", function()
				local BLOB = enemy(300, 100, 0)
				BLOB.KNOWN.count, BLOB.GUESS.count, BLOB.GUESS.metal, BLOB.GUESS.THREAT.G = 0, 1, 20, 20
				local before = #M.ordersOf(SgoTeam.CMD.MOVE)
				for turn = 1, 6 do
					world.frame = 20 * turn
					militarytm:turnSquad(F)
					M.nextTurn()
				end
				assert.same({ 2, before }, { M.fightsTo(300, 100), #M.ordersOf(SgoTeam.CMD.MOVE) }) -- one a unit
				world.blobs.G = {}
				militarytm:turnSquad(F)
				assert.equal(before + 2, #M.ordersOf(SgoTeam.CMD.MOVE))
			end)

			it("under EXIT, an enemy that goes in and out of the sight: no FIGHT to it", function()
				turret(501, 100, 110) -- the cover: the cell of its rally point
				local BLOB = enemy(300, 100, 1000)
				BLOB.GUESS.count, BLOB.GUESS.metal, BLOB.GUESS.THREAT.G = 1, 1000, 1000
				for turn = 1, 6 do
					BLOB.KNOWN.count = turn % 2 == 0 and 1 or 0
					world.frame = 20 * turn
					militarytm:turnSquad(F)
					M.nextTurn()
				end
				assert.same({ 0, false }, { M.fightsTo(300, 100), F.formFight })
			end)
		end)
	end)
end)
