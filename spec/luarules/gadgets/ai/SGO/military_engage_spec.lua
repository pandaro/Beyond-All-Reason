---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_engage.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local QUIET_FRAMES = 300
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

		it("reaches the range of the enemy that hit it, within QUIET_FRAMES", function()
			world.frame = 1000
			militarytm:hitFrom(SQUAD, world.DEFS[world.ids.armhlt], 1000)
			assert.equal(620, militarytm:Circle(SQUAD))
			militarytm:hitFrom(SQUAD, world.DEFS[world.ids.armllt], 1000) -- a shorter one keeps the longer
			assert.equal(620, militarytm:Circle(SQUAD))
			world.frame = 1300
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
			assert.is_false(militarytm:inFight(BLOB, 200, 100, CIRCLE))
			assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil))
			BLOB.radius = 50
			assert.is_true(militarytm:inFight(BLOB, 200, 100, CIRCLE))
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

		it("adds the metal of our turrets in the circle that hit the layer: not an antiair", function()
			enemy(400, 100, 324)
			turret(500, "armllt", 300, 300)
			turret(501, "armrl", 300, 300)
			turret(502, "armhlt", 200 + CIRCLE + 100, 100) -- out of the circle
			assert.equal((648 + 85) / 324, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.same({ 85, 648 }, { militarytm.FIGHT.turrets, militarytm.FIGHT.squad })
		end)

		it("counts the target wherever it is, and the squad with it", function()
			local TARGET = enemy(200 + 3 * CIRCLE, 100, 324)
			assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.equal(2, militarytm:Estimate(SQUAD, 200, 100, TARGET))
		end)

		it("is held against the one of ControlAM, and counts if they differ (order 94, 3A)", function()
			enemy(400, 100, 324)
			militarytm:Estimate(SQUAD, 200, 100, nil)
			assert.same({}, M.lines("SGO probe"))
			world.ai.controlam.Estimate = function(_, FIGHT, force) -- one that sees no enemy
				FIGHT.squad, FIGHT.ours, FIGHT.radius, FIGHT.estimate = force, force, CIRCLE, math.huge
				FIGHT.enemy, FIGHT.blobs, FIGHT.known = 0, 0, 0
				return math.huge
			end
			assert.equal(2, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.equal(324, militarytm.FIGHT.enemy)
			local LINES = M.lines("SGO probe")
			assert.equal(1, #LINES)
			local text =
				" value=2.000/99.000 estimate=2.000/99.000 enemy=324.000/0.000 blobs=1.000/0.000 known=1.000/0.000"
			assert.is_truthy(LINES[1]:find("DIFF name=estimate team=", 1, true))
			assert.is_truthy(LINES[1]:find(text, 1, true))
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

		it("NeedOfFight: the ratio times their metal, less our turrets; never under 0", function()
			enemy(400, 100, 400)
			turret(500, "armllt", 300, 300)
			world.DEFS[world.ids.armllt].THREAT.G = 100
			militarytm:Estimate(SQUAD, 200, 100, nil)
			assert.equal(500, militarytm:NeedOfFight(1.5))
			assert.equal(400 * 3 - 100, militarytm:NeedOfFight())
			world.DEFS[world.ids.armllt].THREAT.G = 85
			world.blobs.G = {}
			militarytm:Estimate(SQUAD, 200, 100, nil)
			assert.equal(0, militarytm:NeedOfFight())
		end)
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
		end)
	end)

	describe("the enemy that hit the squad", function()
		it(
			"makes the circle reach the longest range of who hit it within QUIET_FRAMES, and is worth no metal",
			function()
				militarytm:hitFrom(SQUAD, { maxRange = 300, metalCost = 250 }, 10)
				militarytm:hitFrom(SQUAD, { maxRange = 100, metalCost = 50 }, 20) -- a shorter one keeps the longer
				assert.same({ 300, 20 }, { SQUAD.hitRange, SQUAD.hitFrame })
				assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil)) -- nothing there: EnemyAM puts it there
				militarytm:hitFrom(SQUAD, { maxRange = 100, metalCost = 50 }, 20 + QUIET_FRAMES)
				assert.equal(100, SQUAD.hitRange)
			end
		)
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
				F.contactFrame = 20 -- hit
				world.frame = 20
				militarytm:turnSquad(F, 20)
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
				F.formFight, F.contactFrame = true, 20
				world.frame = 20
				local before = #M.ordersOf(SgoTeam.CMD.MOVE)
				militarytm:turnSquad(F, 20)
				local MOVES = M.ordersOf(SgoTeam.CMD.MOVE)
				assert.same({ before + 2, false }, { #MOVES, F.formFight }) -- an order for each unit
				assert.same({ 100, 100 }, { MOVES[#MOVES].params[1][1], MOVES[#MOVES].params[1][3] })
				assert.same({ 100, 100, 0 }, { F.rallyX, F.rallyZ, militarytm.gathers })
				local orders = #world.orders
				M.nextTurn()
				militarytm:turnSquad(F, 40) -- on its way: no new order
				assert.same({ orders, false }, { #world.orders, F.formFight })
			end)

			it("with a blob in contact over EXIT, it FIGHTs to it; back once the contact is over", function()
				enemy(300, 100, 20) -- 108 / 20
				world.frame = 20
				militarytm:turnSquad(F, 20)
				assert.equal(2, M.fightsTo(300, 100)) -- an order for each unit
				M.nextTurn()
				militarytm:turnSquad(F, 40) -- still in contact: no new order
				assert.equal(2, M.fightsTo(300, 100))
				world.blobs.G = {}
				M.nextTurn()
				world.frame = 40 + QUIET_FRAMES
				local before = #M.ordersOf(SgoTeam.CMD.MOVE)
				militarytm:turnSquad(F, 40 + QUIET_FRAMES)
				local MOVES = M.ordersOf(SgoTeam.CMD.MOVE)
				assert.equal(before + 2, #MOVES)
				assert.same({ F.rallyX, F.rallyZ }, { MOVES[#MOVES].params[1][1], MOVES[#MOVES].params[1][3] })
			end)
		end)
	end)
end)
