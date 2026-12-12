---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_route.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local ROOT = math.sqrt(1.2) -- a blob alone needs ROOT times its threat: the estimate there is ENTER
local REACHED = 350
local NEEDS_FRAMES = 30
local AVOID_FRAMES = 90
local AVOID_COST = 60
local WAIT_FRAMES = 1800

describe("SGO military_route", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, list, MISSION ---@type table, table, table

	-- an enemy blob of this threat (as armpw) at x, z, of the kind (G by default)
	local function enemy(x, z, threat, kind)
		local LIST = world.blobs[kind or "G"]
		local BLOB = M.newBlob(100 + #LIST, x, z, threat)
		LIST[#LIST + 1] = BLOB
		return BLOB
	end

	-- the blob as if it had this threat (the estimate reads its dps and health)
	local function strength(BLOB, threat)
		BLOB.KNOWN = M.newBlob(BLOB.id, 0, 0, threat).KNOWN
	end

	-- the points of ROUTE, x, z in a row
	local function route(count)
		local LIST = {}
		for k = 1, 2 * count do
			LIST[k] = militarytm.ROUTE[k]
		end
		return LIST
	end

	-- a squad of 12 armpw (648 metal) at 100, 100; a mission made up to 900, 100 that avoids; every blob in the fight
	-- of the points within 100 of it
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		M.noAnchors()
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		militarytm.Circle = function()
			return 100
		end
		list = M.army(12)
		SQUAD = M.squadOf(list[1])
		SQUAD.force = 648
		MISSION = M.mission(100, 900, 100)
		MISSION.avoids = true
	end)

	describe("the road", function()
		it("RoutePoints: every turn and every ROUTE_STEP between them, the last at the goal", function()
			assert.equal(2, militarytm:RoutePoints("bot", 100, 100, 900, 100))
			assert.same({ 500, 100, 900, 100 }, route(2))
			world.paths["900 100"] = { 500, 400 }
			assert.equal(4, militarytm:RoutePoints("bot", 100, 100, 900, 100))
			assert.same({ 300, 250, 500, 400, 700, 250, 900, 100 }, route(4))
			world.paths["900 100"] = nil
			assert.equal(2, militarytm:RoutePoints("bot", 100, 100, 900, 100))
			assert.is_nil(militarytm.ROUTE[5]) -- the points of before are gone
		end)

		it("routeOf: along the waypoints first to last; a short step is one point; none, an empty road", function()
			local PATH = { 900, 100, 150, 100 }
			assert.equal(1, militarytm:routeOf(100, 100, PATH, 2, 2))
			assert.same({ 150, 100 }, route(1))
			assert.equal(0, militarytm:routeOf(100, 100, PATH, 3, 2))
			assert.is_nil(militarytm.ROUTE[1])
		end)

		it("blobInFight: a blob of the ground, the sea or a building, not a plane nor the one left out", function()
			local BLOB = enemy(500, 150, 10)
			assert.is_true(militarytm:blobInFight(500, 100, nil, 100))
			assert.is_false(militarytm:blobInFight(500, 100, BLOB, 100))
			world.blobs.G = {}
			enemy(500, 150, 10, "A")
			assert.is_false(militarytm:blobInFight(500, 100, nil, 100))
			enemy(500, 150, 10, "S")
			assert.is_true(militarytm:blobInFight(500, 100, nil, 100))
		end)

		it("routeNeed: the highest need of the fights on the road, but the target's; 0 without", function()
			local TARGET = enemy(900, 100, 50)
			militarytm:RoutePoints("bot", 100, 100, 900, 100)
			assert.equal(0, militarytm:routeNeed(SQUAD, TARGET, 2))
			enemy(500, 150, 300)
			assert.near(300 * ROOT, militarytm:routeNeed(SQUAD, TARGET, 2), 1e-6)
			assert.equal(0, militarytm:routeNeed(SQUAD, TARGET, 0))
		end)

		it("routeNeed: the need at a point is kept for the frame and the force of the squad, for any road", function()
			local TARGET = enemy(900, 100, 50)
			local BLOB = enemy(500, 150, 300)
			militarytm:RoutePoints("bot", 100, 100, 900, 100)
			assert.near(300 * ROOT, militarytm:routeNeed(SQUAD, TARGET, 2), 1e-6)
			strength(BLOB, 400)
			assert.near(300 * ROOT, militarytm:routeNeed(SQUAD, nil, 2), 1e-6) -- the same points, another road
			world.frame = world.frame + 1
			assert.near(400 * ROOT, militarytm:routeNeed(SQUAD, TARGET, 2), 1e-6)
			strength(BLOB, 500)
			SQUAD.force = SQUAD.force + 1
			assert.is_true(militarytm:routeNeed(SQUAD, TARGET, 2) > 400 * ROOT)
		end)
	end)

	describe("the needs kept", function()
		it("are kept for NEEDS_FRAMES within REACHED of where they were measured, then forgotten", function()
			local BLOB = enemy(900, 100, 100)
			assert.near(100 * ROOT, militarytm:targetNeed(SQUAD, BLOB, 100, 100), 1e-6)
			strength(BLOB, 200)
			assert.near(100 * ROOT, militarytm:targetNeed(SQUAD, BLOB, 100 + REACHED, 100), 1e-6)
			world.frame = world.frame + NEEDS_FRAMES - 1
			assert.near(100 * ROOT, militarytm:targetNeed(SQUAD, BLOB, 100, 100), 1e-6)
			world.frame = world.frame + 1
			assert.near(200 * ROOT, militarytm:targetNeed(SQUAD, BLOB, 100, 100), 1e-6)
			strength(BLOB, 300)
			assert.near(300 * ROOT, militarytm:targetNeed(SQUAD, BLOB, 101 + REACHED, 100), 1e-6) -- moved
			strength(BLOB, 400)
			assert.near(400 * ROOT, militarytm:targetNeed(SQUAD, BLOB), 1e-6) -- without a place: measured, not kept
			assert.near(300 * ROOT, militarytm:targetNeed(SQUAD, BLOB, 101 + REACHED, 100), 1e-6)
		end)

		it("blobNeed: the highest of the target and the road, and the road; both kept", function()
			local BLOB = enemy(900, 100, 100)
			local ROAD = enemy(500, 150, 300)
			local need, road = militarytm:blobNeed(SQUAD, BLOB, 100, 100)
			assert.near(300 * ROOT, need, 1e-6)
			assert.near(300 * ROOT, road, 1e-6)
			strength(ROAD, 10)
			assert.same({ need, road }, { militarytm:blobNeed(SQUAD, BLOB, 100, 100) })
			world.frame = world.frame + NEEDS_FRAMES
			need, road = militarytm:blobNeed(SQUAD, BLOB, 100, 100)
			assert.near(100 * ROOT, need, 1e-6)
			assert.near(10 * ROOT, road, 1e-6)
		end)
	end)

	describe("the contacts on the way", function()
		before_each(function()
			militarytm:assign(SQUAD, MISSION, false)
		end)

		it("badContact: a point of the road near a blob, out of the fight at the goal, under EXIT", function()
			militarytm:RoutePoints("bot", 100, 100, 900, 100)
			enemy(900, 150, 5000) -- in the fight at the goal
			assert.is_nil(militarytm:badContact(SQUAD, 2))
			enemy(500, 150, 600) -- (648 / 600)^2 over EXIT
			assert.is_nil(militarytm:badContact(SQUAD, 2))
			strength(world.blobs.G[2], 800)
			assert.same({ 500, 100 }, { militarytm:badContact(SQUAD, 2) })
		end)

		it("blobWithin: within the reach and the radius of the blob", function()
			local BLOB = enemy(500, 400, 10)
			assert.is_false(militarytm:blobWithin(world.ai.blobsam, 500, 100, 299))
			BLOB.radius = 1
			assert.is_true(militarytm:blobWithin(world.ai.blobsam, 500, 100, 299))
		end)

		it("avoidCosts: AVOID_COST in the cells within AVOID_RADIUS of the blobs of a bad contact", function()
			militarytm:RoutePoints("bot", 100, 100, 900, 100)
			enemy(500, 150, 800)
			militarytm.AVOID_RADIUS = 100
			local COSTS = militarytm:avoidCosts(SQUAD, 2)
			local near, far = world.grid:RawPosToIndex(500, 150), world.grid:RawPosToIndex(100, 700)
			assert.same({ AVOID_COST, 0 }, { COSTS:Get(near), COSTS:Get(far) })
			strength(world.blobs.G[1], 10) -- no bad contact: no cost
			assert.equal(0, militarytm:avoidCosts(SQUAD, 2):Get(near))
		end)
	end)

	describe("TurnOnTheRoad", function()
		local start ---@type integer the frame of the mission

		before_each(function()
			militarytm:assign(SQUAD, MISSION, false)
			start = world.frame
			M.nextTurn()
		end)

		it("is nothing for a mission that does not avoid, at the goal, or between two looks", function()
			MISSION.avoids = false
			assert.is_false(militarytm:TurnOnTheRoad(SQUAD, start + AVOID_FRAMES))
			MISSION.avoids, SQUAD.arrived = true, true
			assert.is_false(militarytm:TurnOnTheRoad(SQUAD, start + AVOID_FRAMES))
			SQUAD.arrived = false
			assert.is_false(militarytm:TurnOnTheRoad(SQUAD, start + AVOID_FRAMES - 1))
			assert.is_false(militarytm:TurnOnTheRoad(SQUAD, start + AVOID_FRAMES)) -- no contact
			assert.equal(start + AVOID_FRAMES, SQUAD.avoidFrame)
		end)

		it("avoids a bad contact by a road that has none, as steps", function()
			enemy(500, 150, 800)
			world.costPaths["900 100"] = { 500, 700 }
			local mark = #world.orders
			assert.is_true(militarytm:TurnOnTheRoad(SQUAD, start + AVOID_FRAMES))
			assert.same({ "steps", true, false, 1, 1, 1 }, {
				SQUAD.phase,
				SQUAD.avoiding,
				SQUAD.waiting,
				militarytm.counts.avoided,
				SQUAD.LOG.TRIP.avoided,
				SQUAD.steps,
			})
			assert.same({ 500, 10, 700 }, world.orders[mark + 1].params[1])
			-- the next look follows the steps left
			militarytm:routeOf(100, 100, SQUAD.STEPS, 1, 2)
			assert.is_false(militarytm:TurnOnTheRoad(SQUAD, start + 2 * AVOID_FRAMES))
		end)

		it(
			"waits where it is (the rally point) without such a road; goes on when it can; gives up after WAIT_FRAMES",
			function()
				enemy(500, 150, 800)
				local mark = #world.orders
				local frame = start + AVOID_FRAMES
				assert.is_true(militarytm:TurnOnTheRoad(SQUAD, frame))
				assert.same({ frame, 100, 100, "wait", false }, {
					SQUAD.waiting,
					SQUAD.waitX,
					SQUAD.waitZ,
					SQUAD.phase,
					SQUAD.avoiding,
				})
				assert.same({ 1, 1 }, { militarytm.counts.waited, SQUAD.LOG.TRIP.waited })
				assert.same(
					{ CMD.MOVE, { 100, 10, 100 } },
					{ world.orders[mark + 1].commands[1], world.orders[mark + 1].params[1] }
				)
				assert.is_true(militarytm:TurnOnTheRoad(SQUAD, frame + 1)) -- it waits between two looks
				M.nextTurn()
				strength(world.blobs.G[1], 10)
				assert.is_true(militarytm:TurnOnTheRoad(SQUAD, frame + AVOID_FRAMES))
				assert.same({ false, "" }, { SQUAD.waiting, SQUAD.phase })
				assert.equal(24, M.fightsTo(900, 100)) -- 12 at the start, 12 now
				strength(world.blobs.G[1], 800)
				M.nextTurn()
				militarytm:TurnOnTheRoad(SQUAD, frame + 2 * AVOID_FRAMES)
				assert.equal(frame + 2 * AVOID_FRAMES, SQUAD.waiting)
				assert.is_true(militarytm:TurnOnTheRoad(SQUAD, frame + 2 * AVOID_FRAMES + WAIT_FRAMES - 1))
				assert.equal(MISSION, SQUAD.MISSION)
				assert.is_true(militarytm:TurnOnTheRoad(SQUAD, frame + 3 * AVOID_FRAMES + WAIT_FRAMES))
				assert.equal(1, militarytm.ENDED.timeout)
			end
		)
	end)
end)
