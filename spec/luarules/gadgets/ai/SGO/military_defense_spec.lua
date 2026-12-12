---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_defense.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local REACHED = 350
local ANCHOR_RADIUS = 700
local EXIT = 0.8
local LEAST = 40 -- the least of the ground in the world of SgoTeam: a raider of the enemy

describe("SGO military_defense", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, MISSION ---@type table, table, table
	local SQUAD, list ---@type table, table
	local HELD, EXTRA, base ---@type table, table, table? what PlacementTM holds, the anchors of military_anchors.lua

	-- an enemy blob of this threat (as armpw) at x, z
	local function enemy(x, z, threat)
		local BLOB = M.newBlob(#world.blobs.G + 1, x, z, threat)
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	-- another squad of the network of SQUAD, of this force, on a defense of the anchor (hold) or of the point x, z
	local function defense(x, z, force, hold)
		local OTHER = { MISSION = MISSION, mtype = SQUAD.mtype, GOAL = { x = x, z = z, hold = hold }, force = force }
		militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
		return OTHER
	end

	-- the squad holds the anchor at x, z (of this kind), arrived there
	local function garrison(x, z, kind)
		SQUAD.MISSION, SQUAD.state, SQUAD.arrived = MISSION, "active", true
		SQUAD.GOAL = { x = x, z = z, hold = true, anchor = kind or "held" }
		SQUAD.centreX, SQUAD.centreZ = x, z
		M.moveTo(list, x, z)
	end

	-- a squad of 12 armpw (648 metal) forming at 100, 100; PlacementTM holds what HELD says, with the base at base
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		MISSION = militarytm.MISSIONS.defense
		M.noAnchors()
		HELD, EXTRA, base = {}, {}, nil
		world.ai.placementtm.Held = function()
			return HELD, #HELD, base and base.x, base and base.z
		end
		function militarytm.extraAnchors()
			return EXTRA, #EXTRA
		end
		militarytm.blobCount, militarytm.blobMetal = 0, 0 -- MinForce 0
		militarytm.Circle = function()
			return 100
		end
		list = M.army(12)
		SQUAD = M.squadOf(list[1])
		SQUAD.force = 648
		world.frame = world.frame + 1 -- the anchors and the threshold of the frame of the units made are kept
	end)

	describe("the mission", function()
		it("Accepts the units of the army, not the scouts; Fits all but fighters and bombers", function()
			assert.is_false(MISSION.Accepts(nil))
			assert.is_true(MISSION.Accepts(list[1]))
			list[1].isScout = true
			assert.is_false(MISSION.Accepts(list[1]))
			assert.equal(militarytm.NotAirMission, MISSION.Fits)
		end)

		it("Need is the one of the anchor (hold), else the one of the point", function()
			assert.equal(300, MISSION.Need(militarytm, SQUAD, { hold = true, threat = 300 }))
			assert.equal(LEAST, MISSION.Need(militarytm, SQUAD, { hold = true, threat = 0 }))
			enemy(900, 600, 500)
			assert.near(500 * math.sqrt(EXIT), MISSION.Need(militarytm, SQUAD, { x = 900, z = 600 }), 1e-6)
		end)

		it("Choose takes a point to defend before an anchor", function()
			base = { x = 300, z = 300 }
			local GOAL = {}
			assert.is_true(MISSION.Choose(militarytm, SQUAD, 100, 100, GOAL))
			assert.same({ true, "base" }, { GOAL.hold, GOAL.anchor })
			local POINT = M.point(900, 600, 300)
			GOAL = {}
			assert.is_true(MISSION.Choose(militarytm, SQUAD, 100, 100, GOAL))
			assert.same({ false, POINT }, { GOAL.hold, GOAL.POINT })
		end)

		it("is Over for an anchor no longer there, for a point under the threshold or without threat", function()
			base = { x = 300, z = 300 }
			assert.is_false(MISSION.Over(militarytm, SQUAD, { hold = true, x = 300 + REACHED, z = 300 }))
			world.frame = world.frame + 1
			base = nil
			assert.is_true(MISSION.Over(militarytm, SQUAD, { hold = true, x = 300, z = 300 }))
			local POINT = { threat = 100 } -- over DEFEND_SHARE of the army
			assert.is_false(MISSION.Over(militarytm, SQUAD, { POINT = POINT }))
			world.ai.enemyam.leastArmed = 101
			world.frame = world.frame + 1
			assert.is_true(MISSION.Over(militarytm, SQUAD, { POINT = POINT }))
			world.ai.enemyam.leastArmed = math.huge
			POINT.threat = 0
			assert.is_true(MISSION.Over(militarytm, SQUAD, { POINT = POINT }))
		end)
	end)

	describe("the threshold", function()
		it("is the smallest armed enemy seen, at least DEFEND_SHARE of our squads, once a frame", function()
			assert.equal(0.1 * 648, militarytm:DefendThreat())
			world.ai.enemyam.leastArmed = 100
			assert.equal(0.1 * 648, militarytm:DefendThreat()) -- the same frame
			world.frame = world.frame + 1
			assert.equal(100, militarytm:DefendThreat())
			defense(0, 0, 2000, true)
			world.frame = world.frame + 1
			assert.equal(0.1 * 2648, militarytm:DefendThreat())
		end)
	end)

	describe("the anchors", function()
		it("are the base, the held points apart from it, then the extra ones apart from these, once a frame", function()
			base = { x = 300, z = 300 }
			HELD[1] = { x = 300 + REACHED, z = 300, threat = 70 } -- at the base: its threat goes to the base
			HELD[2] = { x = 1000, z = 300, threat = 20 }
			EXTRA[1] = { x = 1000 + REACHED, z = 300, threat = 5, kind = "zone" } -- at a held point
			EXTRA[2] = { x = 300, z = 1000, threat = 5, kind = "radial" }
			assert.equal(3, militarytm:Anchors())
			local A = militarytm.ANCHORS
			assert.same({ 300, 300, 70, "base" }, { A[1].x, A[1].z, A[1].threat, A[1].kind })
			assert.same({ 1000, 300, 20, "held" }, { A[2].x, A[2].z, A[2].threat, A[2].kind })
			assert.same({ 300, 1000, 5, "radial" }, { A[3].x, A[3].z, A[3].threat, A[3].kind })
			base = nil
			assert.equal(3, militarytm:Anchors()) -- the same frame
			world.frame = world.frame + 1
			assert.equal(3, militarytm:Anchors()) -- the point near the base is an anchor of its own
			assert.same({ 300 + REACHED, "held" }, { militarytm.ANCHORS[1].x, militarytm.ANCHORS[1].kind })
		end)

		it("take as many extra ones as the army fills, each with the least of the ground and MinForce", function()
			for k = 1, 20 do
				EXTRA[k] = { x = 400 * k, z = 2000, threat = 0, kind = "zone" }
			end
			assert.equal(math.floor(648 / LEAST), militarytm:Anchors())
			militarytm.blobCount, militarytm.blobMetal = 2, 400 -- MinForce 200 x sqrt(EXIT x courage)
			world.frame = world.frame + 1
			local least = 200 * math.sqrt(EXIT * militarytm:Courage())
			assert.equal(math.floor(648 / least), militarytm:Anchors())
		end)

		it("look at the zone of the base again when the base centre moves", function()
			local asked = 0
			world.ai.zonesgm = {
				BaseZone = function()
					asked = asked + 1
					return 3
				end,
			}
			base = { x = 300, z = 300 }
			militarytm:Anchors()
			world.frame = world.frame + 1
			militarytm:Anchors()
			assert.same({ 1, 3 }, { asked, militarytm.baseZone })
			base.x = 400
			world.frame = world.frame + 1
			militarytm:Anchors()
			assert.equal(2, asked)
		end)

		it("anchorAt is the anchor within REACHED; anchorNeed its threat, at least the least and MinForce", function()
			base = { x = 300, z = 300 }
			assert.equal("base", militarytm:anchorAt(300 + REACHED, 300).kind)
			assert.is_nil(militarytm:anchorAt(301 + REACHED, 300))
			local ANCHOR = { threat = 10 }
			assert.equal(LEAST, militarytm:anchorNeed(ANCHOR, LEAST))
			ANCHOR.threat = 90
			assert.equal(90, militarytm:anchorNeed(ANCHOR, LEAST))
			militarytm.blobCount, militarytm.blobMetal = 1, 1000
			assert.near(1000 * math.sqrt(EXIT * militarytm:Courage()), militarytm:anchorNeed(ANCHOR, LEAST), 1e-6)
		end)

		it("garrison sums the defenses that hold the anchor within REACHED, of the network, but the squad", function()
			defense(300, 300, 100, true)
			defense(300 + REACHED, 300, 50, true)
			defense(300, 300, 1000, false) -- a point, not an anchor
			defense(300, 300 + REACHED + 1, 1000, true) -- too far
			local OTHER = defense(300, 300, 1000, true)
			OTHER.mtype = "hover"
			assert.equal(150, militarytm:garrison(SQUAD, 300, 300))
			assert.equal(1000, militarytm:garrisonOf("hover", 300, 300, nil))
			assert.equal(0, militarytm:garrisonOf("hover", 300, 300, OTHER))
		end)
	end)

	describe("chooseAnchor", function()
		it("takes the anchor that lacks the most garrison; of two that lack as much, the closest", function()
			HELD[1] = { x = 2000, z = 300, threat = 300 }
			HELD[2] = { x = 300, z = 2000, threat = 300 }
			HELD[3] = { x = 1000, z = 1000, threat = 100 }
			local GOAL = {}
			assert.is_true(militarytm:chooseAnchor(SQUAD, 100, 1000, GOAL))
			assert.same(
				{ 300, 2000, 0, false, true, "held", 300, 0 },
				{ GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.hold, GOAL.anchor, GOAL.threat, GOAL.road }
			)
			defense(300, 2000, 250, true)
			assert.is_true(militarytm:chooseAnchor(SQUAD, 100, 1000, GOAL))
			assert.same({ 2000, 300 }, { GOAL.x, GOAL.z })
			world.unreachable["2000 300"] = true
			assert.is_true(militarytm:chooseAnchor(SQUAD, 100, 1000, GOAL))
			assert.same({ 1000, 1000 }, { GOAL.x, GOAL.z })
		end)

		it("takes none whose garrison has its need", function()
			HELD[1] = { x = 2000, z = 300, threat = 300 }
			defense(2000, 300, 300, true)
			local GOAL = { x = 5 }
			assert.is_false(militarytm:chooseAnchor(SQUAD, 100, 100, GOAL))
			assert.same({ x = 5 }, GOAL)
		end)

		it("after a point not held, only the anchors under our turrets; without one, the base", function()
			base = { x = 300, z = 300 }
			HELD[1] = { x = 900, z = 300, threat = 300 }
			HELD[2] = { x = 300, z = 700, threat = 200 }
			militarytm.outmatched = true
			local GOAL = {}
			assert.is_true(militarytm:chooseAnchor(SQUAD, 100, 100, GOAL))
			assert.equal("base", GOAL.anchor)
			world.cover[world.grid:RawPosToIndex(300, 700)] = 50
			assert.equal(1, militarytm:coveredAnchors(SQUAD))
			assert.is_true(militarytm:chooseAnchor(SQUAD, 100, 100, GOAL))
			assert.same({ 300, 700 }, { GOAL.x, GOAL.z })
			militarytm.outmatched = false
			assert.is_true(militarytm:chooseAnchor(SQUAD, 100, 100, GOAL))
			assert.same({ 900, 300 }, { GOAL.x, GOAL.z })
		end)
	end)

	describe("chooseDefence", function()
		it(
			"takes the point of ours (or contested) with the most threat at the threshold or over, that it reaches",
			function()
				M.point(900, 600, 100)
				M.point(600, 900, 200, "contested")
				M.point(1200, 200, 900, "neutral")
				local FAR = M.point(200, 1200, 300)
				world.unreachable["200 1200"] = true
				local GOAL = {}
				assert.is_true(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
				assert.same(
					{ 600, 900, 0, world.points[2], false, 200, 0 },
					{ GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.hold, GOAL.threat, GOAL.road }
				)
				assert.is_false(militarytm.outmatched)
				FAR.threat = 0
				world.ai.enemyam.leastArmed = 250
				world.frame = world.frame + 1
				assert.is_false(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
			end
		)

		it("does not take a point that it does not hold: the choice is outmatched", function()
			M.point(900, 600, 100)
			enemy(900, 600, 800) -- (648 / 800)^2 under EXIT
			local GOAL = {}
			assert.is_false(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
			assert.is_true(militarytm.outmatched)
			M.point(600, 900, 70)
			assert.is_true(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
			assert.same({ 600, 900, true }, { GOAL.x, GOAL.z, militarytm.outmatched })
		end)

		it("holds under our turrets, or at EXIT with the squads that defend the point already", function()
			enemy(900, 600, 800)
			assert.is_false(militarytm:holds(SQUAD, 900, 600))
			defense(900 + REACHED, 600, 200, false)
			defense(900, 600, 5000, true) -- a garrison of an anchor there does not count
			assert.equal(200, militarytm:defendersAt(SQUAD, 900, 600))
			assert.is_true(militarytm:holds(SQUAD, 900, 600)) -- (848 / 800)^2
			world.blobs.G[1].KNOWN.THREAT.G = 5000
			world.cover[world.grid:RawPosToIndex(900, 600)] = 50
			assert.is_true(militarytm:holds(SQUAD, 900, 600))
		end)

		it("pointNeed: what the estimate needs to be EXIT, at least the least; the least under our turrets", function()
			enemy(900, 600, 500)
			assert.near(500 * math.sqrt(EXIT), militarytm:pointNeed(SQUAD, { x = 900, z = 600 }, LEAST), 1e-6)
			assert.equal(1000, militarytm:pointNeed(SQUAD, { x = 900, z = 600 }, 1000))
			world.cover[world.grid:RawPosToIndex(900, 600)] = 50
			assert.equal(LEAST, militarytm:pointNeed(SQUAD, { x = 900, z = 600 }, LEAST))
		end)
	end)

	describe("the garrison that sees an enemy", function()
		it(
			"chases it within the circle of the garrison from its anchor, once a turn; then goes back to the anchor",
			function()
				militarytm.Circle = function()
					return ANCHOR_RADIUS
				end
				garrison(1000, 1000)
				M.seen(900, "armpw", 1000 + ANCHOR_RADIUS + 10, 1000)
				assert.is_falsy(SQUAD.chase)
				M.seen(901, "armpw", 1000 + ANCHOR_RADIUS, 1000)
				assert.same({ true, 1000 + ANCHOR_RADIUS, 1000 }, { SQUAD.chase, SQUAD.chaseX, SQUAD.chaseZ })
				assert.equal(12, M.fightsTo(1000 + ANCHOR_RADIUS, 1000))
				assert.equal(1, militarytm.counts.chases)
				SQUAD.chase = false
				M.seen(902, "armpw", 1100, 1000) -- the same turn: no second order
				assert.is_false(SQUAD.chase)
				M.nextTurn()
				M.seen(903, "armpw", 1100, 1000)
				assert.is_true(SQUAD.chase)
				M.seen(904, "armpw", 1200, 1000)
				assert.equal(0, M.fightsTo(1200, 1000)) -- it chases already
				M.nextTurn()
				militarytm:endChase(SQUAD)
				assert.is_false(SQUAD.chase)
				assert.equal(12, M.fightsTo(1000, 1000))
			end
		)

		it(
			"chases nothing before it arrives, on interpose, nor a plane nor an enemy seen by another ally team",
			function()
				garrison(1000, 1000)
				SQUAD.arrived = false
				M.seen(900, "armpw", 1100, 1000)
				SQUAD.arrived, SQUAD.interpose = true, true
				M.seen(901, "armpw", 1100, 1000)
				SQUAD.interpose = nil
				M.seen(902, "armpw", 1100, 1000, SgoTeam.ALLY + 1)
				M.seen(903, "armfig", 1100, 1000)
				assert.is_falsy(SQUAD.chase)
				assert.equal(0, #M.ordersOf(SgoTeam.CMD.FIGHT))
			end
		)

		it("of the base chases an enemy in the zone of the base, however far", function()
			garrison(300, 300, "base")
			SgoTeam.zones(world, { { x = 0, z = 0 }, { x = 2000, z = 2000 } }, {}, function(x)
				return x < 3000 and 1 or 2
			end)
			M.seen(900, "armpw", 3500, 300)
			assert.is_falsy(SQUAD.chase)
			militarytm.baseZone = 1
			M.seen(901, "armpw", 2500, 300)
			assert.is_true(SQUAD.chase)
		end)
	end)
end)
