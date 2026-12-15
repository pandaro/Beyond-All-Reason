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
				assert.is_false(MISSION.Fits(list[2], SQUAD)) -- no point to defend
				M.point(900, 600, 300) -- farther from the base than the squad: it is behind
				world.frame = world.frame + 1 -- who goes is looked at once a frame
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
			world.ai.alliesam.TEAMS = { militarytm.teamId, 7, 8 }
			world.ai.alliesam.STARTS = { [7] = { x = 500, z = 1300 }, [8] = { x = 2000, z = 2000 } }
			world.ai.alliesam.DEAD = DEAD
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

	-- order 40, the pincer: the base at 384, 384, the squad at 100, 100 (401 from it)
	describe("who goes", function()
		local function seenAt(id, name, x, z) -- an enemy seen at x, z
			world.enemies[#world.enemies + 1] = { id = id, set = "los", UNIT = world.ai.armygm.UNITS[name] }
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		end

		it("from behind every unit closer to the base than the point; from the front the fast ones; a line", function()
			M.point(500, 600, 300) -- 245 from the base: the squad is at the front
			enemy(500, 600, 300)
			world.frame = world.frame + 1
			assert.is_nil(militarytm:DefendKind(list[1])) -- no enemy seen: none from the front
			seenAt(9001, "armpw", 500, 600)
			world.frame = world.frame + 1
			assert.equal("front", militarytm:DefendKind(list[1])) -- as fast as the enemy
			local late = M.unit("armpw", 384, 384) -- just out of the lab, at the base
			assert.equal("behind", militarytm:DefendKind(late))
			seenAt(9002, "armflea", 480, 600) -- 132 the fastest: armpw (87) is under 0.95 of it, the front stays
			world.frame = world.frame + 1
			assert.is_nil(militarytm:DefendKind(list[1]))
			world.env.DebugGM.BLACKBOX = true
			local FORMING = M.squadOf(late)
			FORMING.state = "forming" -- the blob made it take an attack: here it forms
			MISSION.Need(militarytm, FORMING, { x = 500, z = 600 })
			local LINE = world.echoes[#world.echoes]
			assert.truthy(string.find(LINE, "defend x=500 z=600 enemies=1 metal=300", 1, true), LINE)
			assert.truthy(string.find(LINE, "speed=132 behind=1 front=0 sent=54 stay=12", 1, true), LINE)
		end)

		-- order 41: a line along z = 700 (the enemy toward +z), a point past it at 600 and one not at 800
		it("the squad that forms goes only if the enemy got past the line; passed in the line defend", function()
			local buildingstm = world.ai.buildingstm
			buildingstm.lineCheck = function() end
			buildingstm.frontCount, buildingstm.lineCount = 1, 2
			buildingstm.LINE_X, buildingstm.LINE_Z = { 2000, 0 }, { 700, 700 }
			buildingstm.wayX, buildingstm.wayZ = 0, 1
			assert.same({ true, false, false }, {
				buildingstm:Passed(500, 600),
				buildingstm:Passed(500, 800),
				buildingstm:Passed(500, 700),
			})
			world.env.DebugGM.BLACKBOX = true
			M.point(500, 800, 300)
			world.frame = world.frame + 1
			assert.is_false(militarytm:chooseDefence(SQUAD, 100, 100, {}))
			assert.truthy(string.find(world.echoes[#world.echoes], "go=yes passed=no", 1, true))
			SQUAD.state = "active"
			SQUAD.recalled = true -- an attack recalled goes as before
			assert.is_true(militarytm:chooseDefence(SQUAD, 100, 100, {}))
			SQUAD.state = "forming"
			buildingstm.frontCount = 0 -- the opening: as before
			assert.is_true(militarytm:chooseDefence(SQUAD, 100, 100, {}))
		end)

		it("sends only the units that go; the rest stays forming, and joins later ones to the defense there", function()
			M.point(900, 600, 300)
			world.frame = world.frame + 1
			local front = M.unit("armpw", 900, 900) -- farther from the base than the point, and no enemy seen
			if SQUAD.state == "forming" then -- a unit that comes makes the squad pick
				assert.is_true(militarytm:Accept({ mode = "defense" }, SQUAD))
			end
			assert.same({ "active", "defense", 12 }, { SQUAD.state, SQUAD.MISSION.name, #SQUAD.MEMBERS })
			local REST = M.squadOf(front)
			assert.same({ "forming", 1 }, { REST.state, #REST.MEMBERS })
			assert.equal(REST, militarytm.FORMING.bot)
			local late = M.unit("armpw", 384, 384) -- out of the lab: it joins the defense, the front stays
			if M.squadOf(late) == REST then
				assert.is_true(militarytm:Accept({ mode = "defense" }, REST))
			end
			local STAY = M.squadOf(front) -- a squad of its own, forming at the front
			assert.same({ SQUAD, 13, "forming", STAY }, { M.squadOf(late), #SQUAD.MEMBERS, STAY.state, militarytm.FORMING.bot })
		end)
	end)
end)
