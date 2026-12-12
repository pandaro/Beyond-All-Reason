---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_anchors.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local EXIT = 0.8
local EXTRA_FRAMES = 150
local RADIAL_DISTANCE = 4.5 * 256 -- 4.5 cells of 256 elmos
local ANCHOR_SPACING = 3 * 256 -- 3 cells
local RADIAL_SPREAD = 0.6
local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z

describe("SGO military_anchors", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm ---@type table, table, table
	local HELD ---@type table the points that PlacementTM holds

	-- the zones: 1 west of x = 512 (the base), 2 east; ours as OURS says
	local function zones(OURS)
		SgoTeam.zones(world, { { x = 256, z = 384 }, { x = 768, z = 384 } }, {
			{ x = 512, z = 384, a = 1, b = 2 },
		}, function(x)
			return x < 512 and 1 or 2
		end)
		tactictm.OURS, tactictm.OUR_LIST = {}, {}
		for _, zone in ipairs(OURS) do
			tactictm.OURS[zone] = true
			tactictm.OUR_LIST[#tactictm.OUR_LIST + 1] = zone
		end
		militarytm.baseZone = 1
		-- as TacticTM and MilitaryTM tell ControlAM
		world.ai.controlam:TeamZones(SgoTeam.TEAM, tactictm.OURS)
		world.ai.controlam:TeamBase(SgoTeam.TEAM, 1)
	end

	local function cellPos(X, Z)
		local POS = world.grid.CELLS[M.cell(X, Z)].POS
		return POS.x, POS.z
	end

	-- the anchors of EXTRA, as x, z, kind
	local function extras()
		local LIST = {}
		for n = 1, militarytm.extraCount do
			local EXTRA = militarytm.EXTRA[n]
			LIST[n] = { EXTRA.x, EXTRA.z, EXTRA.kind }
		end
		return LIST
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		tactictm = world.ai.tactictm
		M.noAnchors()
		HELD = {}
		world.ai.placementtm.Held = function()
			return HELD, #HELD, BASE_X, BASE_Z
		end
		world.frame = world.frame + 1
	end)

	describe("the least force of a garrison", function()
		it(
			"lookBlobs adds the blobs of the ground with metal in our zones; MinForce is their mean x root of EXIT",
			function()
				zones({ 1 })
				world.blobs.G =
					{ M.newBlob(1, 300, 300, 100), M.newBlob(2, 400, 300, 300), M.newBlob(3, 800, 300, 900) }
				world.blobs.G[4] = M.newBlob(4, 300, 400, 50)
				world.blobs.G[4].metal = 0
				world.blobs.A = { M.newBlob(5, 300, 300, 1000) }
				assert.equal(0, militarytm:MinForce())
				militarytm:lookBlobs()
				assert.same({ 400, 2 }, { militarytm.blobMetal, militarytm.blobCount })
				assert.near(200 * math.sqrt(EXIT * militarytm:Courage()), militarytm:MinForce(), 1e-6)
				militarytm:lookBlobs() -- every look adds
				assert.same({ 800, 4 }, { militarytm.blobMetal, militarytm.blobCount })
			end
		)

		it(
			"extraRoom: what the army fills with the higher of MinForce and the least, beyond the fixed; huge at 0",
			function()
				world.ai.placementtm.leastGround = 0
				assert.equal(math.huge, militarytm:extraRoom(1))
				world.ai.placementtm.leastGround = 100
				assert.equal(0, militarytm:extraRoom(1))
				M.army(10) -- 540
				assert.equal(4, militarytm:extraRoom(1))
				assert.equal(0, militarytm:extraRoom(9))
				militarytm.blobMetal, militarytm.blobCount = 300, 1 -- MinForce 268
				assert.equal(1, militarytm:extraRoom(1))
			end
		)
	end)

	describe("EXTRA", function()
		it("addExtra reuses its tables; apartFromExtra: farther than ANCHOR_SPACING from all", function()
			militarytm:addExtra(100, 100, 5, "zone")
			local FIRST = militarytm.EXTRA[1]
			assert.is_true(militarytm:apartFromExtra(100 + ANCHOR_SPACING, 100))
			assert.is_false(militarytm:apartFromExtra(100 + ANCHOR_SPACING - 1, 100))
			militarytm.extraCount = 0
			militarytm:addExtra(300, 100, 0, "radial")
			assert.equal(FIRST, militarytm.EXTRA[1])
			assert.same({ { 300, 100, "radial" } }, extras())
		end)

		it("cellThreat: what a builder of ours risks there, 0 without one", function()
			world.threat[M.cell(2, 2)] = 7
			assert.equal(0, militarytm:cellThreat(M.cell(2, 2)))
			world.ai.placementtm.BUILDER = {}
			assert.equal(7, militarytm:cellThreat(M.cell(2, 2)))
		end)

		it("extraAnchors looks again after EXTRA_FRAMES, or when the paths of StaticAM change", function()
			zones({ 1, 2 })
			local looks = 0
			militarytm.lookBlobs = function()
				looks = looks + 1
			end
			militarytm:extraAnchors(BASE_X, BASE_Z)
			militarytm:extraAnchors(BASE_X, BASE_Z)
			world.frame = world.frame + EXTRA_FRAMES - 1
			militarytm:extraAnchors(BASE_X, BASE_Z)
			assert.equal(1, looks)
			world.ai.staticam.version = 1
			militarytm:extraAnchors(BASE_X, BASE_Z)
			world.frame = world.frame + EXTRA_FRAMES
			militarytm:extraAnchors(BASE_X, BASE_Z)
			assert.equal(3, looks)
		end)
	end)

	describe("the holes", function()
		it(
			"the busiest cell of a path to a thing of ours, from ANCHOR_TRAFFIC, not covered; busiest first, apart",
			function()
				zones({ 1, 2 })
				world.breaches[M.cell(4, 1)] = { M.cell(1, 1), M.cell(2, 1), M.cell(4, 1) }
				world.breaches[M.cell(4, 3)] = { M.cell(4, 3) }
				world.breaches[M.cell(3, 3)] = { M.cell(3, 3) } -- near the hole of 4, 3
				world.traffic[M.cell(1, 1)], world.traffic[M.cell(2, 1)] = 0.5, 0.29
				world.traffic[M.cell(4, 3)], world.traffic[M.cell(3, 3)] = 0.9, 0.8
				militarytm:breachAnchors(world.ai.staticam)
				local X1, Z1 = cellPos(4, 3)
				local X2, Z2 = cellPos(1, 1)
				assert.same({ { X1, Z1, "breach" }, { X2, Z2, "breach" } }, extras())
				assert.same({}, militarytm.CANDIDATE_TRAFFIC)
				militarytm.extraCount = 0
				world.cover[M.cell(4, 3)] = 1
				militarytm:breachAnchors(world.ai.staticam)
				local X3, Z3 = cellPos(3, 3)
				assert.same({ { X3, Z3, "breach" } }, { extras()[1] })
			end
		)

		it("none for a thing out of our zones", function()
			zones({ 1 })
			world.breaches[M.cell(4, 3)] = { M.cell(4, 3) }
			world.traffic[M.cell(4, 3)] = 0.9
			militarytm:breachAnchors(world.ai.staticam)
			assert.equal(0, militarytm.extraCount)
		end)
	end)

	describe("the zones", function()
		it("of ours but the base's: the busiest choke to a zone not ours, else the zone's point", function()
			zones({ 1, 2 })
			militarytm:zoneAnchors()
			assert.same({ { 768, 384, "zone" } }, extras())
			militarytm.extraCount = 0
			tactictm.OURS[1] = nil -- the choke goes to a zone not ours now
			world.traffic[world.grid:RawPosToIndex(512, 384)] = 0.2
			militarytm:zoneAnchors()
			assert.same({ { 512, 384, "zone" } }, extras())
		end)
	end)

	describe("the radial anchors", function()
		it("enemyDirection: toward the lane of StrategyAM, else the mean start of the enemies; nil if none", function()
			assert.is_nil(militarytm:enemyDirection(BASE_X, BASE_Z))
			world.ai.zonesgm = {
				TEAM_STARTS = {
					{ team = SgoTeam.ENEMY_TEAM, x = BASE_X + 300, z = BASE_Z + 100 },
					{ team = SgoTeam.ENEMY_TEAM, x = BASE_X + 300, z = BASE_Z - 100 },
					{ team = 0, x = 0, z = BASE_Z },
				},
			}
			assert.same({ 1, 0 }, { militarytm:enemyDirection(BASE_X, BASE_Z) })
			world.ai.strategyam = {
				Facing = function()
					return SgoTeam.ENEMY_TEAM, BASE_X, BASE_Z + 50
				end,
			}
			assert.same({ 0, 1 }, { militarytm:enemyDirection(BASE_X, BASE_Z) })
			assert.is_nil(militarytm:enemyDirection(BASE_X, BASE_Z + 50))
		end)

		it("the middle one, toward the enemy, enters first; a side one only ANCHOR_SPACING apart from it", function()
			world.grid.elmoMapSizeX, world.grid.elmoMapSizeZ = 10000, 10000
			world.ai.strategyam = {
				Facing = function()
					return SgoTeam.ENEMY_TEAM, 5000, 5000
				end,
			}
			local x0 = 5000 - RADIAL_DISTANCE * 2
			militarytm:radialAnchors(x0, 5000)
			local LIST = extras()
			assert.equal(1, #LIST) -- 2 x 1152 x sin(0.3) = 681 from the sides, under 768: they are not apart
			assert.same({ x0 + RADIAL_DISTANCE, 5000 }, { LIST[1][1], LIST[1][2] })
			-- the middle one where the ground does not reach, nor half as far: the sides enter
			world.unreachable[(x0 + RADIAL_DISTANCE) .. " 5000"] = true
			world.unreachable[(x0 + RADIAL_DISTANCE / 2) .. " 5000"] = true
			militarytm.extraCount = 0
			militarytm:radialAnchors(x0, 5000)
			LIST = extras()
			assert.equal(2, #LIST)
			assert.near(x0 + math.cos(-RADIAL_SPREAD) * RADIAL_DISTANCE, LIST[1][1], 1e-6)
			assert.near(5000 + math.sin(RADIAL_SPREAD) * RADIAL_DISTANCE, LIST[2][2], 1e-6)
		end)

		it("half as far where the ground does not reach; none without a base or a direction", function()
			world.grid.elmoMapSizeX, world.grid.elmoMapSizeZ = 10000, 10000
			militarytm:radialAnchors(nil, nil)
			militarytm:radialAnchors(5000, 5000)
			assert.equal(0, militarytm.extraCount)
			world.ai.strategyam = {
				Facing = function()
					return SgoTeam.ENEMY_TEAM, 9000, 5000
				end,
			}
			world.unreachable[(5000 + RADIAL_DISTANCE) .. " 5000"] = true
			militarytm:radialAnchors(5000, 5000)
			assert.same({ 5000 + RADIAL_DISTANCE / 2, 5000 }, { extras()[1][1], extras()[1][2] })
		end)

		it("only while no hole has traffic", function()
			zones({ 1 })
			world.ai.strategyam = {
				Facing = function()
					return SgoTeam.ENEMY_TEAM, 1000, BASE_Z
				end,
			}
			militarytm:extraAnchors(BASE_X, BASE_Z)
			assert.equal("radial", extras()[1][3])
			world.breaches[M.cell(1, 1)] = { M.cell(1, 1) }
			world.traffic[M.cell(1, 1)] = 1
			world.frame = world.frame + EXTRA_FRAMES
			militarytm:extraAnchors(BASE_X, BASE_Z)
			assert.same({ "breach", 1 }, { extras()[1][3], militarytm.extraCount })
		end)
	end)

	describe("the squads that form", function()
		before_each(function()
			militarytm.extraAnchors = function()
				return {}, 0
			end
			world.ai.placementtm.leastGround = 10
		end)

		it("lackingAnchor: the one that lacks the most garrison, the closest of two; nil if none lacks", function()
			HELD[1] = { x = 900, z = 100, threat = 300 }
			HELD[2] = { x = 900, z = 700, threat = 300 }
			assert.same({ 900, 100 }, { militarytm:lackingAnchor("bot", 900, 300, nil, false).x, 100 })
			assert.equal(700, militarytm:lackingAnchor("bot", 900, 500, nil, false).z)
			world.unreachable["900 700"] = true
			assert.equal(100, militarytm:lackingAnchor("bot", 900, 500, nil, false).z)
			HELD[1].threat, HELD[2].threat = 0, 0
			world.frame = world.frame + 1
			local ANCHOR = militarytm:lackingAnchor("bot", 900, 500, nil, false) -- all lack the least: the closest reached
			assert.same({ "held", 100 }, { ANCHOR.kind, ANCHOR.z })
			world.ai.placementtm.leastGround = 0
			world.frame = world.frame + 1
			assert.is_nil(militarytm:lackingAnchor("bot", 900, 500, nil, false))
		end)

		it("formingRally: the anchor, else the rally point of the lab", function()
			local list = M.army(1)
			local SQUAD = M.squadOf(list[1])
			assert.same({ true, BASE_X, BASE_Z }, { SQUAD.formAnchor, SQUAD.rallyX, SQUAD.rallyZ })
			world.ai.placementtm.leastGround = 0
			world.frame = world.frame + 1
			militarytm.RALLY.bot = { x = 700, z = 600 }
			militarytm:formingRally(SQUAD)
			assert.same({ false, 700, 600 }, { SQUAD.formAnchor, SQUAD.rallyX, SQUAD.rallyZ })
		end)

		it("formingRally with no anchor: the place covered by a turret of the team closest to the door", function()
			local SQUAD = M.squadOf(M.army(1)[1])
			world.ai.placementtm.leastGround = 0
			world.frame = world.frame + 1
			militarytm.RALLY.bot = { x = 100, z = 100 }
			local function turret(x, z, teamId) -- an armllt (range 430 on the ground)
				world.turrets[#world.turrets + 1] = {
					id = 500 + #world.turrets,
					team = teamId,
					x = x,
					z = z,
					UNIT = world.DEFS[world.ids.armllt],
					INDEX = world.grid:RawPosToIndex(x, z),
				}
			end
			turret(600, 100, SgoTeam.TEAM + 1) -- of an ally: not where the squad of the team forms
			militarytm:formingRally(SQUAD)
			assert.same({ false, 100, 100 }, { SQUAD.formAnchor, SQUAD.rallyX, SQUAD.rallyZ })
			turret(600, 100, SgoTeam.TEAM)
			militarytm:formingRally(SQUAD)
			assert.near(600 - 430 * militarytm.WALL_COVER, SQUAD.rallyX, 1e-6)
			assert.equal(100, SQUAD.rallyZ)
			-- that place on the footprint of a lab: the turret itself
			world.labList[1] = { x = 300, z = 100, halfX = 48, halfZ = 48 }
			militarytm:formingRally(SQUAD)
			assert.same({ 600, 100 }, { SQUAD.rallyX, SQUAD.rallyZ })
		end)

		it("garrisonAll: the garrisons of every network at the anchor", function()
			local DEFENSE = militarytm.MISSIONS.defense
			militarytm.SQUADS[#militarytm.SQUADS + 1] =
				{ MISSION = DEFENSE, mtype = "bot", force = 100, GOAL = { hold = true, x = 500, z = 500 } }
			militarytm.SQUADS[#militarytm.SQUADS + 1] =
				{ MISSION = DEFENSE, mtype = "hover", force = 50, GOAL = { hold = true, x = 600, z = 500 } }
			militarytm.SQUADS[#militarytm.SQUADS + 1] =
				{ MISSION = DEFENSE, mtype = "bot", force = 1000, GOAL = { hold = false, x = 500, z = 500 } }
			assert.equal(150, militarytm:garrisonAll(500, 500))
		end)

		it("AnchorLines: a line when an anchor comes or goes, at most every EXTRA_FRAMES", function()
			HELD[1] = { x = 900, z = 100, threat = 300 }
			militarytm:AnchorLines(world.frame)
			assert.equal(2, #M.lines("anchor kind=%a+ .* event=new"))
			assert.equal(1, #M.lines("anchor kind=held x=900 z=100 need=300 garrison=0 event=new"))
			HELD[1] = nil
			world.frame = world.frame + 1
			militarytm:AnchorLines(world.frame)
			assert.equal(0, #M.lines("event=gone"))
			world.frame = world.frame + EXTRA_FRAMES
			militarytm:AnchorLines(world.frame)
			-- the place of a gone one is the one it had when it came
			local gone = #M.lines("anchor kind=held x=900 z=100 need=0 garrison=0 event=gone")
			assert.same({ 1, 2 }, { gone, #M.lines("event=new") })
		end)
	end)
end)
