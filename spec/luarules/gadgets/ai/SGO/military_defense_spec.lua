---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_defense.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local REACHED = 350
local EXIT = 0.9
local LEAST = 40 -- the least of the ground in the world of SgoTeam: a raider of the enemy

describe("SGO military_defense", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, MISSION ---@type table, table, table
	local SQUAD, list ---@type table, table

	-- an enemy blob of this threat (as armpw) at x, z
	local function enemy(x, z, threat)
		local BLOB = M.newBlob(#world.blobs.G + 1, x, z, threat)
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	-- another squad of the network of SQUAD, of this force, on a defense of the point x, z
	local function defense(x, z, force)
		local OTHER = { MISSION = MISSION, mtype = SQUAD.mtype, GOAL = { x = x, z = z }, force = force }
		militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
		return OTHER
	end

	-- a squad of 12 armpw (648 metal) forming at 100, 100
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		MISSION = militarytm.MISSIONS.defense
		militarytm.Circle = function()
			return 100
		end
		list = M.army(12)
		SQUAD = M.squadOf(list[1])
		SQUAD.force = 648
		world.frame = world.frame + 1 -- the threshold of the frame of the units made is kept
	end)

	describe("the mission", function()
		it(
			"Accepts the units of the army, not the scouts; Fits the squad that forms, but fighters and bombers",
			function()
				assert.is_false(MISSION.Accepts(nil))
				assert.is_true(MISSION.Accepts(list[1]))
				list[1].isScout = true
				assert.is_false(MISSION.Accepts(list[1]))
				assert.is_true(MISSION.Fits(list[2], SQUAD))
				assert.is_false(MISSION.Fits(M.unit("armfig"), SQUAD))
				SQUAD.state = "active"
				assert.is_false(MISSION.Fits(list[2], SQUAD))
				SQUAD.recalled = true -- an attack recalled
				assert.is_true(MISSION.Fits(list[2], SQUAD))
			end
		)

		it("Need is what the estimate at the point needs, at least the least", function()
			assert.equal(LEAST, MISSION.Need(militarytm, SQUAD, { x = 900, z = 600 }))
			enemy(900, 600, 500)
			assert.near(500 * EXIT, MISSION.Need(militarytm, SQUAD, { x = 900, z = 600 }), 1e-6)
		end)

		it("Choose takes a point to defend; none without one", function()
			local GOAL = {}
			assert.is_false(MISSION.Choose(militarytm, SQUAD, 100, 100, GOAL))
			local POINT = M.point(900, 600, 300)
			assert.is_true(MISSION.Choose(militarytm, SQUAD, 100, 100, GOAL))
			assert.same({ 900, 600, POINT }, { GOAL.x, GOAL.z, GOAL.POINT })
		end)

		it("is Over for a point under the threshold or without threat", function()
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
			defense(0, 0, 2000)
			world.frame = world.frame + 1
			assert.equal(0.1 * 2648, militarytm:DefendThreat())
		end)
	end)

	describe("the zone of the base", function()
		it("is looked at again when the base centre moves", function()
			local asked = 0
			world.ai.zonesgm = {
				BaseZone = function()
					asked = asked + 1
					return 3
				end,
			}
			militarytm:baseZoneAt(300, 300)
			militarytm:baseZoneAt(300, 300)
			assert.same({ 1, 3 }, { asked, militarytm.baseZone })
			militarytm:baseZoneAt(400, 300)
			assert.equal(2, asked)
		end)
	end)

	describe("chooseDefence", function()
		it(
			"takes the point of ours (or contested) closest to the base, at the threshold or over, that it reaches",
			function()
				M.point(1200, 600, 100)
				M.point(600, 900, 200, "contested")
				M.point(500, 300, 900, "neutral")
				local FAR = M.point(384, 700, 300) -- the closest, not reached
				world.unreachable["384 700"] = true
				local GOAL = {}
				assert.is_true(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
				assert.same(
					{ 600, 900, 0, world.points[2], 200, 0 },
					{ GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.threat, GOAL.road }
				)
				FAR.threat = 0
				world.ai.enemyam.leastArmed = 250
				world.frame = world.frame + 1
				assert.is_false(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
			end
		)

		it("takes only the points of the team: closer to its base than to the start of every ally alive", function()
			local DEAD = {}
			world.ai.strategyam = {
				ALLY_LIST = { militarytm.teamId, 7, 8 },
				STARTS = { [7] = { x = 500, z = 1300 }, [8] = { x = 2000, z = 2000 } },
				alive = function(_, team)
					return not DEAD[team]
				end,
			}
			M.point(1200, 600, 100)
			M.point(600, 900, 200) -- closer to the start of the ally 7
			local GOAL = {}
			assert.is_true(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
			assert.same({ 1200, 600 }, { GOAL.x, GOAL.z })
			assert.equal(world.points[1], militarytm:Threat())
			DEAD[7] = true
			assert.is_true(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
			assert.same({ 600, 900 }, { GOAL.x, GOAL.z })
			assert.equal(world.points[2], militarytm:Threat())
		end)

		it("does not take a point that it does not hold", function()
			M.point(900, 600, 100)
			enemy(900, 600, 800) -- (648 / 800)^2 under EXIT
			local GOAL = {}
			assert.is_false(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
			M.point(600, 900, 70)
			assert.is_true(militarytm:chooseDefence(SQUAD, 100, 100, GOAL))
			assert.same({ 600, 900 }, { GOAL.x, GOAL.z })
		end)

		it("holds under our turrets, or at EXIT with the squads that defend the point already", function()
			enemy(900, 600, 800)
			assert.is_false(militarytm:holds(SQUAD, 900, 600))
			defense(900 + REACHED, 600, 100)
			assert.equal(100, militarytm:defendersAt(SQUAD, 900, 600))
			assert.is_true(militarytm:holds(SQUAD, 900, 600)) -- 748 / 800: as the metal, not its square (0.87)
			world.blobs.G[1].KNOWN.THREAT.G = 5000
			world.cover[world.grid:RawPosToIndex(900, 600)] = 50
			assert.is_true(militarytm:holds(SQUAD, 900, 600))
		end)

		it("pointNeed: what the estimate needs to be EXIT, at least the least; the least under our turrets", function()
			enemy(900, 600, 500)
			assert.near(500 * EXIT, militarytm:pointNeed(SQUAD, { x = 900, z = 600 }, LEAST), 1e-6)
			assert.equal(1000, militarytm:pointNeed(SQUAD, { x = 900, z = 600 }, 1000))
			world.cover[world.grid:RawPosToIndex(900, 600)] = 50
			assert.equal(LEAST, militarytm:pointNeed(SQUAD, { x = 900, z = 600 }, LEAST))
		end)
	end)
end)
