---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_engage.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local QUIET_FRAMES = 300
local MIN_ENGAGE = 150
local SIGHT = 429 -- of armpw: longer than its range (180), the reach of a contact of a squad of armpw
local HURT_FRAMES = 150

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

	-- the armed units seen of the blob, all at this speed, at these x (z 100)
	local function members(BLOB, speed, ...)
		M.members(BLOB, speed, 100, ...)
	end

	-- a squad of 12 armpw (648 metal: 1080 dps, 4440 hp, range 180) active on a mission made up to 3000, 3000, at 200,
	-- 100
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		militarytm.Circle = circle
		M.noAnchors()
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		list = M.army(12)
		SQUAD = M.squadOf(list[1])
		M.moveTo(list, 200, 100)
		militarytm:assign(SQUAD, M.mission(100, 3000, 3000), false)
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
		it("is (our force / theirs) squared, against the blobs within the circle and their radius", function()
			local BLOB = enemy(200 + CIRCLE + 50, 100, 324)
			assert.is_false(militarytm:inFight(BLOB, 200, 100, CIRCLE))
			assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil))
			BLOB.radius = 50
			assert.is_true(militarytm:inFight(BLOB, 200, 100, CIRCLE))
			assert.equal(4, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.same({ 1, 1, 0 }, { militarytm.FIGHT.blobs, militarytm.FIGHT.known, militarytm.FIGHT.turrets })
		end)

		describe("with the arrivals: a mobile blob counts for the part of it that can be in the fight", function()
			-- with 324 of the enemy at 400, 100: the estimate is 4, and the fight lasts 2220 / 1080 s
			it(
				"a wide blob that touches the fight with units far and slow counts little, whole without arrivals",
				function()
					enemy(400, 100, 324)
					local BLOB = enemy(1300, 100, 324)
					BLOB.radius = 350
					members(BLOB, 10, 950, 1300, 1500, 1600)
					assert.is_true(militarytm:inFight(BLOB, 200, 100, CIRCLE))
					assert.equal(1, militarytm:Estimate(SQUAD, 200, 100, nil, false))
					-- a quarter of it: 405 against 648
					assert.near(2.56, militarytm:Estimate(SQUAD, 200, 100, nil, true), 1e-9)
					assert.same({ 2, 0 }, { militarytm.FIGHT.blobs, militarytm.FIGHT.arriving })
				end
			)

			it("the same blob with fast units counts more: those that are there before the end of the fight", function()
				enemy(400, 100, 324)
				local BLOB = enemy(1300, 100, 324)
				BLOB.radius = 350
				members(BLOB, 200, 950, 1300, 1500, 1600)
				-- the quarter in it now: the fight lasts 2775 / 1080 s, in which 3 of the 4 are in it
				assert.near(64 / 49, militarytm:Estimate(SQUAD, 200, 100, nil, true), 1e-9)
				assert.near(2775 / 1080, militarytm.FIGHT.seconds, 1e-9)
			end)

			it("a blob out of the fight that can be in it before its end counts, one that cannot does not", function()
				enemy(400, 100, 324)
				local BLOB = enemy(1300, 100, 324)
				members(BLOB, 200, 1300) -- 1100 from it: in 2.06 s it is 411 closer
				assert.is_false(militarytm:inFight(BLOB, 200, 100, CIRCLE))
				assert.equal(4, militarytm:Estimate(SQUAD, 200, 100, nil, false))
				assert.equal(1, militarytm:Estimate(SQUAD, 200, 100, nil, true))
				assert.near(2220 / 1080, militarytm.FIGHT.seconds, 1e-9)
				assert.same({ 2, 1 }, { militarytm.FIGHT.blobs, militarytm.FIGHT.arriving })
				members(BLOB, 50, 1300) -- 103 closer
				assert.equal(4, militarytm:Estimate(SQUAD, 200, 100, nil, true))
				assert.same({ 1, 0 }, { militarytm.FIGHT.blobs, militarytm.FIGHT.arriving })
			end)

			it("the dots of the radar come at the speed of the squad (87: 179 closer in 2.06 s)", function()
				enemy(400, 100, 324)
				local BLOB = enemy(1150, 100, 0) -- 950 from it, only dots of the radar
				BLOB.KNOWN.count, BLOB.GUESS.metal = 0, 324
				assert.equal(4, militarytm:Estimate(SQUAD, 200, 100, nil, false))
				assert.equal(1, militarytm:Estimate(SQUAD, 200, 100, nil, true))
				BLOB.POS.x = 1200 -- 1000 from it
				assert.equal(4, militarytm:Estimate(SQUAD, 200, 100, nil, true))
			end)

			it("with nothing in the fight, the fight lasts nothing and nothing arrives", function()
				local BLOB = enemy(1300, 100, 324)
				members(BLOB, 1000, 1300)
				assert.equal(math.huge, militarytm:Estimate(SQUAD, 200, 100, nil, true))
				assert.same({ 0, 0 }, { militarytm.FIGHT.seconds, militarytm.FIGHT.blobs })
			end)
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

		it("NeedOfFight: the metal with which the estimate would be the ratio; 0 with no enemy", function()
			enemy(400, 100, 324)
			militarytm:Estimate(SQUAD, 200, 100, nil)
			assert.near(324 * math.sqrt(1.2), militarytm:NeedOfFight(SQUAD), 1e-6)
			assert.near(324, militarytm:NeedOfFight(SQUAD, 1), 1e-6)
			world.blobs.G = {}
			militarytm:Estimate(SQUAD, 200, 100, nil)
			assert.equal(0, militarytm:NeedOfFight(SQUAD))
		end)
	end)

	describe("the contact", function()
		it("Contact engages an active squad whose mission engages, once; not a forming one", function()
			world.frame = 50
			militarytm:Contact(SQUAD, 50)
			assert.same({ 50, 50 }, { SQUAD.engaged, SQUAD.contactFrame })
			militarytm:Contact(SQUAD, 60)
			assert.same({ 50, 60 }, { SQUAD.engaged, SQUAD.contactFrame })
			SQUAD.MISSION.ENGAGE = false
			assert.is_false(militarytm:engages(SQUAD))
			local OTHER = M.squadOf(M.unit("armpw"))
			militarytm:Contact(OTHER, 60)
			assert.is_false(OTHER.engaged)
		end)

		it("quiet after QUIET_FRAMES without contact; a blob within reach is a contact", function()
			militarytm:Contact(SQUAD, 0)
			assert.is_false(militarytm:quiet(SQUAD, QUIET_FRAMES - 1))
			assert.is_true(militarytm:quiet(SQUAD, QUIET_FRAMES))
			enemy(200 + SIGHT - 10, 100, 10)
			assert.is_true(militarytm:enemyNear(SQUAD))
			assert.is_false(militarytm:quiet(SQUAD, QUIET_FRAMES))
			assert.equal(QUIET_FRAMES, SQUAD.contactFrame)
		end)

		it("enemyNear: only a blob with units known; seenNear: the squads with the place in reach", function()
			local BLOB = enemy(200 + SIGHT - 10, 100, 10)
			BLOB.KNOWN.count = 0
			assert.is_false(militarytm:enemyNear(SQUAD))
			militarytm:seenNear(200 + SIGHT + 10, 100, 70)
			assert.is_false(SQUAD.engaged)
			militarytm:seenNear(200 + SIGHT - 10, 100, 70)
			assert.equal(70, SQUAD.engaged)
		end)

		it("contactReach: the longest sight of the squad, or its range if longer", function()
			assert.equal(SIGHT, militarytm:contactReach(SQUAD))
			assert.equal(SIGHT, militarytm:contactReach(SQUAD, 300))
			assert.equal(600, militarytm:contactReach(SQUAD, 600))
		end)

		it(
			"afterQuiet: no longer engaged; at the goal of a mission that engages on arrival, the mission is over",
			function()
				militarytm:Contact(SQUAD, 0)
				militarytm:afterQuiet(SQUAD, QUIET_FRAMES)
				assert.same({ false, "active" }, { SQUAD.engaged, SQUAD.state })
				militarytm:Contact(SQUAD, 0)
				SQUAD.arrived, SQUAD.MISSION.engagesOnArrival = true, true
				militarytm:afterQuiet(SQUAD, QUIET_FRAMES)
				assert.same({ false, "retreating" }, { SQUAD.MISSION, SQUAD.state })
			end
		)
	end)

	describe("the attacker not seen", function()
		it("is measured from the damage of this window and the one before, as good as the squad", function()
			militarytm:Contact(SQUAD, 0)
			assert.equal(math.huge, militarytm:EstimateEngaged(SQUAD, 10))
			militarytm:Hurt(SQUAD, 300, 10)
			local hurt = militarytm:HurtDps(SQUAD, 10)
			assert.near(300 * 30 / (10 - SQUAD.hurtStart + HURT_FRAMES), hurt, 1e-9)
			local estimate = militarytm:EstimateEngaged(SQUAD, 10)
			assert.is_true(militarytm.FIGHT.unseen)
			assert.near((1080 / hurt) ^ 2, estimate, 1e-6)
		end)

		it("forgets the damage two windows old", function()
			militarytm:Hurt(SQUAD, 300, 0)
			militarytm:Hurt(SQUAD, 0, HURT_FRAMES)
			assert.is_true(militarytm:HurtDps(SQUAD, HURT_FRAMES) > 0)
			assert.equal(0, militarytm:HurtDps(SQUAD, 3 * HURT_FRAMES))
		end)
	end)

	describe("the turn of an engaged squad", function()
		before_each(function()
			militarytm:Contact(SQUAD, 0)
		end)

		it("stays for MIN_ENGAGE whatever the estimate, then retreats under EXIT", function()
			enemy(400, 100, 800) -- 0.66
			assert.is_false(militarytm:turnEngaged(SQUAD, MIN_ENGAGE - 1))
			assert.is_true(militarytm:turnEngaged(SQUAD, MIN_ENGAGE))
			assert.same({ "retreating", false }, { SQUAD.state, SQUAD.MISSION })
		end)

		it(
			"does not retreat with its back to the wall: at a goal held, in the zone of the base, under turrets",
			function()
				enemy(400, 100, 800)
				SQUAD.MISSION.ENGAGE = { wallAtGoal = true, wallRadius = 500 }
				SQUAD.GOAL.hold, SQUAD.GOAL.x, SQUAD.GOAL.z = true, 300, 100
				assert.is_true(militarytm:atWall(SQUAD, 200, 100))
				assert.is_false(militarytm:turnEngaged(SQUAD, MIN_ENGAGE))
				SQUAD.GOAL.hold = false
				assert.is_false(militarytm:atWall(SQUAD, 200, 100))
				SgoTeam.zones(world, { { x = 0, z = 0 } }, {}, function()
					return 1
				end)
				militarytm.baseZone = 1
				assert.is_true(militarytm:atWall(SQUAD, 200, 100))
				militarytm.baseZone = 0
				world.cover[world.grid:RawPosToIndex(200, 100)] = 50
				assert.is_true(militarytm:UnderTurrets(SQUAD, 200, 100))
				assert.is_false(militarytm:mayRetreat(SQUAD))
			end
		)

		it("banzai: in overflow of metal, an army over BANZAI_ARMY times the one of an enemy team", function()
			world.ai.economytm.Now = function(_, _, what)
				return what == "excess" and 10 or 0
			end
			world.enemyArmy = 648 / 1.5
			assert.is_true(militarytm:banzai())
			world.enemyArmy = 648 / 1.5 + 1
			assert.is_false(militarytm:banzai())
		end)

		it("a mission that leaves on its own does not retreat here", function()
			enemy(400, 100, 800)
			SQUAD.MISSION.leaves = true
			assert.is_false(militarytm:turnEngaged(SQUAD, MIN_ENGAGE))
		end)

		it("against a faster enemy: to a turret of ours near, else it stands", function()
			local BLOB = enemy(400, 100, 800)
			BLOB.speed = 1000
			assert.is_true(militarytm:outrun(SQUAD))
			assert.is_false(militarytm:turnEngaged(SQUAD, MIN_ENGAGE))
			assert.equal(1, militarytm.counts.stood)
			SgoTeam.place(world, 500, "armllt", 1, 300, 300)
			world.turrets[1] = {
				id = 500,
				x = world.units[500].x,
				z = world.units[500].z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = M.cell(2, 2),
			}
			assert.same({ 300, 300 }, { militarytm:turretNear(SQUAD) })
			assert.is_true(militarytm:turnEngaged(SQUAD, MIN_ENGAGE))
			assert.same({ "retreating", "turret" }, { SQUAD.state, SQUAD.backKind })
		end)
	end)

	describe("the retreat", function()
		it("goes to the rally point when no place near is safe", function()
			enemy(400, 100, 800)
			militarytm:Estimate(SQUAD, 200, 100, nil)
			local x, z, kind = militarytm:RetreatPoint(SQUAD)
			assert.same({ militarytm.RALLY.bot.x, militarytm.RALLY.bot.z, "rally" }, { x, z, kind })
		end)

		it("safeAt: out of reach of the fight, and the estimate ENTER or more there", function()
			enemy(400, 100, 800)
			assert.is_false(militarytm:outOfReach(SQUAD, 300, 100))
			assert.is_true(militarytm:outOfReach(SQUAD, 3000, 3000))
			assert.is_true(militarytm:safeAt(SQUAD, 3000, 3000))
			assert.is_false(militarytm:safeAt(SQUAD, 300, 100))
		end)
	end)

	describe("the wall: a squad under EXIT gathers where it has cover", function()
		local A ---@type table a garrison of one armpw at 600, 400
		local WALL_COVER = 0.75

		-- a garrison of the defense of n armpw at its anchor x, z: a squad of its own (the one that forms stays), whose
		-- units picked no mission as they came
		local function garrison(n, x, z)
			local FORMING = militarytm.FORMING.bot
			militarytm.FORMING.bot = nil
			militarytm.pick = function() end
			local units = M.army(n)
			militarytm.pick = nil
			M.moveTo(units, x, z)
			local GARRISON = M.squadOf(units[1])
			militarytm.FORMING.bot = FORMING
			GARRISON.state, GARRISON.MISSION = "active", militarytm.MISSIONS.defense
			local GOAL = GARRISON.GOAL
			GOAL.hold, GOAL.x, GOAL.z, GOAL.anchor = true, x, z, "base"
			militarytm.squadstm:centre(GARRISON)
			return GARRISON
		end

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
			A = garrison(1, 600, 400)
			enemy(800, 400, 200) -- (54 / 200)^2 = 0.07
			militarytm:Contact(A, 0)
		end)

		it(
			"joins the closest squad of defense of its network in its fight, if together they estimate EXIT or more",
			function()
				local B = garrison(11, 300, 400) -- (648 / 200)^2 = 10.5
				assert.is_true(militarytm:turnEngaged(A, 10)) -- before MIN_ENGAGE: it does not wait to die alone
				assert.is_true(A.gone)
				assert.same({ 12, 1 }, { #B.MEMBERS, militarytm.counts.gathered })
			end
		)

		it("else goes to the closest place covered by a turret of ours farther from the enemy than it is", function()
			garrison(1, 300, 400) -- together, with the turret: 0.73
			turret(501, 200, 400)
			assert.is_true(militarytm:turnEngaged(A, 10))
			assert.same({ "retreating", "cover", false }, { A.state, A.backKind, A.MISSION })
			assert.near(200 + 430 * WALL_COVER, A.backX, 1e-6)
			assert.equal(400, A.backZ)
			assert.equal(1, militarytm.RETREATS.cover)
		end)

		it("goes to the turret itself if it is covered already where it is", function()
			turret(501, 500, 400) -- A within its cover, the turret farther from the enemy
			assert.is_true(militarytm:turnEngaged(A, 10))
			assert.same({ 500, 400 }, { A.backX, A.backZ })
		end)

		it("not to a turret nearer to the enemy: with nothing it stays and fights", function()
			turret(501, 900, 400)
			assert.is_false(militarytm:turnEngaged(A, 10))
			world.turrets[1] = nil
			assert.is_false(militarytm:turnEngaged(A, MIN_ENGAGE))
			assert.same({ "active", 0 }, { A.state, A.engaged })
			assert.equal(1, #A.MEMBERS)
		end)

		it("over EXIT it stays", function()
			world.blobs.G = {}
			enemy(800, 400, 10) -- (54 / 10)^2
			turret(501, 200, 400)
			assert.is_false(militarytm:turnEngaged(A, 10))
		end)

		describe("a squad that forms, attacked", function()
			local F ---@type table two armpw at the rally point, 100, 100

			before_each(function()
				world.blobs.G = {}
				M.moveTo(A.MEMBERS, 3000, 3000) -- out of the fight
				militarytm.squadstm:centre(A)
				F = M.squadOf(M.army(2)[1])
				militarytm.squadstm:centre(F)
				M.nextTurn()
			end)

			it("is hit and outmatched: it gathers where it has cover (it does not stay still)", function()
				enemy(300, 100, 200) -- (108 / 200)^2 = 0.29
				turret(501, 100, 600)
				militarytm:Contact(F, 20)
				world.frame = 20
				militarytm:turnSquad(F, 20)
				local MOVES = M.ordersOf(SgoTeam.CMD.MOVE)
				local LAST = MOVES[#MOVES].params[1]
				assert.same({ 100, "forming", 100 }, { LAST[1], F.state, F.rallyX })
				assert.near(600 - 430 * WALL_COVER, LAST[3], 1e-6)
				assert.near(600 - 430 * WALL_COVER, F.rallyZ, 1e-6)
				assert.equal(1, militarytm.RETREATS.cover)
			end)

			it(
				"with a blob in contact over EXIT and no mission, it FIGHTs to it; back once the contact is over",
				function()
					enemy(300, 100, 20) -- (108 / 20)^2
					militarytm.pick = function() end -- no mission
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
				end
			)

			it("joins a squad of defense near, if together they hold", function()
				enemy(300, 100, 200)
				local B = garrison(11, 100, 300)
				militarytm:Contact(F, 20)
				world.frame = 20
				militarytm:turnSquad(F, 20)
				assert.is_true(F.gone)
				assert.equal(13, #B.MEMBERS)
			end)
		end)
	end)
end)
