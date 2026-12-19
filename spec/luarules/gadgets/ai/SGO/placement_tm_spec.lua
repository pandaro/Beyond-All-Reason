---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO PlacementTM", function()
	local world ---@type table
	local placementtm ---@type table
	local ids ---@type table<string, integer>
	local METALS ---@type table[] the metal spots that a tower covers, apart from the ones of the team

	before_each(function()
		world = SgoTeam.new({
			{ x = 300, y = 10, z = 300 },
			{ x = 500, y = 10, z = 300 },
			{ x = 1000, y = 10, z = 700 },
		})
		ids = world.ids
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		placementtm = world.ai.placementtm
		SgoTeam.place(world, 20, "armck", 1)
		SgoTeam.behaviour(world, 20) -- the side of the team
		METALS = {}
		world.ai.mapgm.METALS = METALS
	end)

	-- the points are looked at again at the frame, in a turn of EconomyTM and of TacticTM
	local function lookAt(frame)
		placementtm:Taken()
		world.frame = frame
		world.ai.economytm:Update()
		placementtm:Update()
		world.ai.tactictm:Update()
	end

	local function choke(x, z, ratio)
		local POINT = SgoTeam.point(world, x, z, { kind = "choke", value = 0.04, COUNT = { ours = 0 }, spots = 0 })
		POINT.SCORES.bot.position = 0.9
		world.ratios[POINT.INDEX] = ratio
		return POINT
	end

	-- order 73 (pandaro): the economy on the free place closest to a nano turret of ours finished
	describe("the economy near the nano turrets (order 73)", function()
		local UNIT, buildingstm, first

		local function nano(unitID, X, Z) -- finished in the cell X, Z of the grid
			SgoTeam.place(world, unitID, "armnanotc", world.grid:GridToIndex(X, Z))
			SgoTeam.finished(world, unitID)
		end

		before_each(function()
			UNIT = world.ai.armygm.UNITS.armck
			buildingstm = world.ai.buildingstm
			assert.is_truthy(placementtm:Place("lab", ids.armlab, 99, UNIT)) -- the first cell of the base
			first = buildingstm:firstCell()
		end)

		it("none without a nano turret finished: nil, nothing taken; no distance", function()
			assert.is_nil(placementtm:EcoPlace("solar", ids.armsolar, 98, UNIT, true))
			assert.equal(-1, placementtm:NanoDistance(500, 500))
		end)

		for _, step in ipairs({ { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } }) do
			it(
				string.format(
					"a nano turret %d, %d cells away: the cell that opens is the closest to it",
					step[1],
					step[2]
				),
				function()
					local X, Z = world.grid:IndexToGrid(first)
					if not world.grid:IsCellInGrid(X + step[1], Z + step[2]) then
						return
					end
					nano(701, X + step[1], Z + step[2])
					local NANO = world.units[701]
					local function away(i) -- the distance from the middle of the cell i to the nano turret
						local POS = world.grid.CELLS[i].POS
						return math.sqrt((POS.x - NANO.x) ^ 2 + (POS.z - NANO.z) ^ 2)
					end
					local least = math.huge
					for k = 1, buildingstm:candidates("solar") do
						local i = buildingstm.CANDIDATES[k]
						if buildingstm:canOpen(i, "solar", ids.armsolar, UNIT) then
							least = math.min(least, away(i))
						end
					end
					local key, x, z = placementtm:EcoPlace("solar", ids.armsolar, 98, UNIT, true)
					assert.is_truthy(key)
					local i = math.floor(key / 256)
					assert.equal("solar", buildingstm.OPEN:Get(i).role)
					assert.near(least, away(i), 1e-9)
					assert.near(math.sqrt((x - NANO.x) ^ 2 + (z - NANO.z) ^ 2), placementtm:NanoDistance(x, z), 1e-9)
				end
			)
		end
	end)

	describe("the road of a builder (order 31)", function()
		local function threatAt(x, z)
			world.threat[world.grid:RawPosToIndex(x, z)] = 10
		end

		it("goes straight without threat, else by the road of the costs if it has none, else there is none", function()
			local UNIT = world.ai.armygm.UNITS.armck
			local x, z = world.units[20].x, world.units[20].z
			assert.equal(0, placementtm:SafeRoad(UNIT, x, z, 900, 650))
			threatAt((x + 900) / 2, (z + 650) / 2)
			world.costPaths["900 650"] = { 900, 128 }
			assert.equal(2, placementtm:SafeRoad(UNIT, x, z, 900, 650))
			assert.same({ 900, 128, 900, 650 }, placementtm.SAFE_ROAD)
			threatAt(900, 128)
			assert.is_nil(placementtm:SafeRoad(UNIT, x, z, 900, 650))
			-- the cell where it stands does not count
			world.threat = {}
			threatAt(x, z)
			assert.equal(0, placementtm:SafeRoad(UNIT, x, z, 900, 650))
		end)

		it("leaves a spot that it reaches only through a threat", function()
			local x, z = world.units[20].x, world.units[20].z
			local builder = world.ai.builderstm.BUILDERS[20]
			assert.is_true(placementtm:safeSpot(builder, x, z, 3))
			threatAt((x + 1000) / 2, (z + 700) / 2)
			assert.is_false(placementtm:safeSpot(builder, x, z, 3))
		end)
	end)

	describe("the least threat", function()
		it("on the ground is the one of a raider of the enemy: of every side when theirs are not known", function()
			lookAt(0)
			assert.are.equal(54, placementtm.LEAST.G) -- armpw: armflea is a scout
			assert.are.equal("armpw", placementtm.raiderName)
		end)

		it("of the air is 0 without planes seen, the income for them, or a base of the enemy not seen", function()
			lookAt(0)
			assert.are.equal(0, placementtm.LEAST.A)
			assert.is_nil(placementtm.air)
		end)

		it("of the air is the air threat seen once planes or their lab were seen, at least a raider", function()
			world.ai.enemyam.AirSeen = function()
				return 300, "lab:armap"
			end
			world.frame = 300
			lookAt(400)
			assert.same({ 54, "seen", 400, "seen:lab:armap" }, {
				placementtm.LEAST.A,
				placementtm.air,
				placementtm.airFirst,
				placementtm.airFirstWhy,
			})
			world.enemyAir = 200
			lookAt(401)
			assert.are.equal(200, placementtm.LEAST.A)
			world.enemyAir = 30
			lookAt(402)
			assert.are.equal(54, placementtm.LEAST.A) -- AIR_SEEN_LEAST of the raider
		end)

		it("of the air is AIR_LEAST of the ground with an enemy income that may afford planes", function()
			local extractors = 6 -- 6 x 2 + 2: 14
			world.ai.enemyam.Extractors = function()
				return extractors
			end
			lookAt(0)
			assert.is_nil(placementtm.air)
			extractors = 7
			lookAt(1)
			assert.same({ "income", 27 }, { placementtm.air, placementtm.LEAST.A })
		end)

		it("of the air is on with a lower income, AIR_INCOME_UNSEEN, with a start of the enemy not seen", function()
			local enemyStart = world.ai.ecoam:StartOf(SgoTeam.ENEMY_TEAM)
			local age, extractors = 9001, 0
			world.ai.scoutedam.Age = function(_, i)
				return i == enemyStart and age or 0
			end
			world.ai.enemyam.Extractors = function()
				return extractors
			end
			lookAt(0)
			assert.is_nil(placementtm.air) -- not seen alone is not enough
			extractors = 4 -- 4 x 2 + 2: 10, under AIR_INCOME
			lookAt(1)
			assert.same({ "income+unseen", 27 }, { placementtm.air, placementtm.LEAST.A })
			age = 9000
			lookAt(2)
			assert.is_nil(placementtm.air)
			extractors = 7
			lookAt(3)
			assert.are.equal("income", placementtm.air)
		end)

		it("of the air is 0 with an ally of the air, whatever is seen", function()
			world.ai.enemyam.AirSeen = function()
				return 300, "plane:armfig"
			end
			world.airAlly = true
			lookAt(0)
			assert.are.equal(0, placementtm.LEAST.A)
		end)
	end)

	describe("the point", function()
		it("is the base without other points: the least threat of the ground over 0", function()
			lookAt(0)
			local TARGET = placementtm:Target()
			assert.same({ "base", "G", 0, 54 }, { TARGET.kind, TARGET.layer, TARGET.seen, TARGET.least })
			assert.near(1 * 0.4 * 0.3 * 1 * 0.6 * 0.8, TARGET.score, 1e-9)
			assert.near(1 * 0.4 * 0.3 * 1, placementtm:Need(), 1e-9) -- StaticAM says where, not how much
		end)

		it("has these scores, to the last digit, and the need of the defence", function()
			lookAt(0)
			assert.same({ 0.057599999999999998, 0.12 }, { placementtm:Target().score, placementtm:Need() })
			local POINT = SgoTeam.point(world, 1000, 700, { threat = 108 })
			world.resources[POINT.INDEX] = 0.5
			lookAt(1)
			assert.same(
				{ 0.099120000000000014, 0.20650000000000002 },
				{ placementtm:Target().score, placementtm:Need() }
			)
		end)

		it("is a choke on our side before a group of ours, and a group before the base", function()
			SgoTeam.point(world, 1000, 700, { threat = 20 })
			choke(200, 650, 1.2) -- on the side of the enemy
			lookAt(0)
			assert.are.equal("group", placementtm:Target().kind)
			choke(600, 300, 0.9)
			lookAt(1)
			local TARGET = placementtm:Target()
			assert.same({ "choke", 600, 300 }, { TARGET.kind, TARGET.x, TARGET.z })
		end)

		it("is a choke for the builders of the land only, by the ratio of its cell", function()
			local POINT = choke(600, 300, 0.9)
			local list = {}
			for _, mtype in ipairs({ "veh", "bot", "amp", "spider", "hov", "shp", "sub", "air" }) do
				list[#list + 1] = placementtm:isDefended(POINT, mtype)
			end
			assert.same({ true, true, true, true, true, false, false, false }, list)
			world.ratios[POINT.INDEX] = 1.2
			assert.is_false(placementtm:isDefended(POINT, "bot"))
		end)

		it("weighs the threat seen over the least, the richness and the place on the frontier", function()
			local POINT = SgoTeam.point(world, 1000, 700, { threat = 108 })
			world.resources[POINT.INDEX] = 0.5
			lookAt(0)
			local TARGET = placementtm:Target()
			assert.same({ 2, 0, 0.5, 0.5, 0, 0 }, TARGET.VALUES)
			assert.near(1 * 0.4 * (0.3 + 0.7 * 0.625) * 0.7 * 0.6 * 0.8, TARGET.score, 1e-9)
		end)

		it("is never one of the enemy, without our extractors, or that the builders do not reach", function()
			SgoTeam.point(world, 1000, 700, { territory = "enemy" })
			SgoTeam.point(world, 200, 700, { COUNT = { ours = 0 } })
			SgoTeam.point(world, 600, 700)
			world.unreachable["600 700"] = true
			lookAt(0)
			assert.are.equal("base", placementtm:Target().kind)
		end)

		it("is vetoed on a layer where a tower of its type covers it: the ground by a beam laser (order 35)", function()
			SgoTeam.point(world, 1000, 700)
			SgoTeam.place(world, 900, "armbeamer", 1, 1000, 900) -- the tower of the ground of CompositionTM here
			lookAt(0)
			assert.is_true(placementtm:Covered("G", 1000, 700))
			assert.are.equal("base", placementtm:Target().kind)
			world.ai.enemyam.AirSeen = function()
				return 1, "plane:armfig"
			end
			lookAt(1)
			local TARGET = placementtm:Target()
			assert.same({ "group", "A" }, { TARGET.kind, TARGET.layer })
		end)

		it("is on the air where planes hit us, and the towers of the orders of antiair go there too", function()
			SgoTeam.point(world, 1000, 700)
			SgoTeam.place(world, 900, "armbeamer", 1, 1000, 900)
			local damage = 0
			world.ai.damageam = {
				AirDamage = function(_, x, z, radius)
					if not x or (x - 1000) ^ 2 + (z - 700) ^ 2 <= radius * radius then
						return damage
					end
					return 0
				end,
			}
			lookAt(0)
			assert.are.equal("base", placementtm:Target().kind) -- no planes, no damage: no air
			damage = 300
			lookAt(1) -- the damage changed: a look again
			local TARGET = placementtm:Target()
			assert.same({ "group", "A", 300 }, { TARGET.kind, TARGET.layer, TARGET.seen })
			assert.same({ 1000, 700, "outpost" }, { placementtm:OrderPlace("antiair") })
		end)

		it("is not vetoed by a tower of ours of another type (order 35)", function()
			SgoTeam.point(world, 1000, 700)
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			lookAt(0)
			assert.same({ "group", "G" }, { placementtm:Target().kind, placementtm:Target().layer })
		end)

		it("is not vetoed by a turret of an ally that covers it (order 34: only ours)", function()
			SgoTeam.point(world, 1000, 700)
			SgoTeam.place(world, 901, "armllt", 1, 1000, 800, 2)
			world.turrets[1] =
				{ id = 901, x = world.units[901].x, z = world.units[901].z, UNIT = world.DEFS[ids.armllt] }
			lookAt(0)
			assert.are.equal("group", placementtm:Target().kind)
		end)

		it("is left out, when no tower could be placed for it, until the territory changes", function()
			SgoTeam.point(world, 1000, 700)
			lookAt(0)
			placementtm:Failed(placementtm:Target())
			lookAt(1)
			assert.are.equal("base", placementtm:Target().kind)
			lookAt(100000)
			assert.are.equal("base", placementtm:Target().kind) -- no clock
			world.ai.controlam.VERSION.G = 1
			lookAt(100001)
			assert.are.equal("group", placementtm:Target().kind)
		end)

		it("is left out until a building of ours is lost", function()
			SgoTeam.point(world, 1000, 700)
			SgoTeam.place(world, 960, "armsolar", 1, 500, 500)
			SgoTeam.created(world, 960)
			lookAt(0)
			placementtm:Failed(placementtm:Target())
			lookAt(1)
			SgoTeam.dead(world, 960)
			lookAt(2)
			assert.are.equal("group", placementtm:Target().kind)
		end)

		it("is the one on a path to a target of ours before one off it", function()
			SgoTeam.point(world, 1000, 700)
			local POINT = SgoTeam.point(world, 200, 700)
			lookAt(0)
			assert.are.equal(1000, placementtm:Target().x)
			world.breaches[POINT.INDEX] = { POINT.INDEX }
			lookAt(1)
			local TARGET = placementtm:Target()
			assert.same({ 200, 1 }, { TARGET.x, TARGET.VALUES[6] })
		end)

		it("weighs the paths through it over the most", function()
			local POINT = SgoTeam.point(world, 1000, 700)
			local OTHER = SgoTeam.point(world, 200, 700)
			world.weak = { { INDEX = OTHER.INDEX, paths = 4 }, { INDEX = POINT.INDEX, paths = 1 } }
			lookAt(0)
			local TARGET = placementtm:Target()
			assert.same({ 200, 1 }, { TARGET.x, TARGET.VALUES[5] })
		end)

		it("is a choke with no tower before a second tower, of no more vulnerability", function()
			world.ai.enemyam.AirSeen = function()
				return 1, "plane:armfig"
			end
			world.enemyAir = 200
			local GROUP = SgoTeam.point(world, 1000, 700)
			SgoTeam.place(world, 900, "armbeamer", 1, 1000, 900)
			local NECK = choke(200, 650, 0.9)
			world.resources[NECK.INDEX], NECK.SCORES.bot.position = 0, 0.1
			lookAt(0)
			local TARGET = placementtm:Target()
			assert.same({ "choke", "G" }, { TARGET.kind, TARGET.layer })
			assert.is_true(placementtm.BARE.second and placementtm.BARE.score > TARGET.score) -- the second tower scores more
			world.weak[1] = { INDEX = GROUP.INDEX, paths = 1 }
			lookAt(1)
			TARGET = placementtm:Target()
			assert.same({ "group", "A" }, { TARGET.kind, TARGET.layer }) -- more vulnerable
		end)

		it("is worth a tower with one metal spot too (order 34: no count of the spots)", function()
			SgoTeam.point(world, 1000, 700, { spots = 1, threat = 108 })
			lookAt(0)
			assert.are.equal("group", placementtm:Target().kind)
		end)

		it(
			"has room for a tower only out of half the range of the new one from our towers of its type (orders 34, 45)",
			function()
				local range = world.DEFS[ids.armllt].RANGE.G * 0.5 -- SAME_APART on the ground
				SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
				assert.is_false(placementtm:TowerRoom(ids.armllt, "G", 1000, 900 - range))
				assert.is_true(placementtm:TowerRoom(ids.armllt, "G", 1000, 900 - range - 1))
				local LIST = world.ai.builderstm.LIST
				local planned = { id = 77, job = "defence", x = 200, z = 700, defID = ids.armllt } -- on its way to make one
				LIST[#LIST + 1] = planned
				assert.is_false(placementtm:TowerRoom(ids.armllt, "G", 200, 700))
				assert.is_true(placementtm:TowerRoom(ids.armllt, "G", 200, 700, 77)) -- its own
				LIST[#LIST] = nil
			end
		)

		it("has room for a tower of another type only out of TOWER_APART, 130 (order 44)", function()
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			assert.is_false(placementtm:TowerRoom(ids.armrl, "A", 1000, 900 - 130))
			assert.is_true(placementtm:TowerRoom(ids.armrl, "A", 1000, 900 - 131))
			assert.is_false(placementtm:TowerRoom(ids.armbeamer, "G", 1130, 900))
			assert.is_true(placementtm:TowerRoom(ids.armbeamer, "G", 1131, 900))
			local LIST = world.ai.builderstm.LIST
			LIST[#LIST + 1] = { id = 77, job = "defence", x = 200, z = 700, defID = ids.armllt }
			assert.is_false(placementtm:TowerRoom(ids.armbeamer, "G", 300, 700)) -- promised to another builder
			assert.is_true(placementtm:TowerRoom(ids.armbeamer, "G", 331, 700))
			LIST[#LIST] = nil
		end)

		it("keeps two light laser towers 215 apart, two antiair towers their whole range (order 45)", function()
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			SgoTeam.place(world, 901, "armrl", 1, 3000, 900)
			assert.is_false(placementtm:TowerRoom(ids.armllt, "G", 1200, 900))
			assert.is_true(placementtm:TowerRoom(ids.armllt, "G", 1230, 900))
			assert.is_false(placementtm:TowerRoom(ids.armrl, "A", 3230, 900))
		end)
	end)

	describe("the looks", function()
		it("are made only when something changed", function()
			SgoTeam.point(world, 1000, 700)
			lookAt(0)
			local looks = placementtm.looks
			world.frame = 100000
			placementtm:Update()
			placementtm:Need()
			placementtm:Update()
			assert.are.equal(looks, placementtm.looks)
			local EVENTS = {
				function()
					world.ai.coveram.version = 1
				end,
				function()
					world.ai.staticam.version = 1
				end,
				function()
					world.ai.controlam.VERSION.G = 1
				end,
				function()
					world.ai.controlam.pointsVersion = 1
				end,
				function()
					world.ai.enemyam.AirSeen = function()
						return 1, "plane:armfig"
					end
				end,
				function()
					placementtm:Taken()
				end,
				function()
					placementtm:Dropped()
				end,
			}
			for n, event in ipairs(EVENTS) do
				event()
				placementtm:Update()
				placementtm:Update()
				assert.are.equal(looks + n, placementtm.looks)
			end
		end)
	end)

	it(
		"has for towers the ones of the team in the register, built or under way, and looks again when one comes or dies",
		function()
			SgoTeam.place(world, 951, "armllt", 1, 700, 500, SgoTeam.TEAM + 1) -- of an ally
			SgoTeam.place(world, 952, "armmex", 1, 900, 500)
			lookAt(0)
			assert.is_false(placementtm:changed())
			SgoTeam.place(world, 950, "armllt", 1, 500, 500).beingBuilt = true -- no event: the register has it
			assert.is_true(placementtm:changed())
			local TOWERS = world.ai.alliesam:List(SgoTeam.TEAM, "turret")
			assert.same({ 1, 950, 500, 500 }, { #TOWERS, TOWERS[1].id, TOWERS[1].x, TOWERS[1].z })
			lookAt(1)
			SgoTeam.dead(world, 950)
			assert.is_true(placementtm.dirty)
			assert.equal(0, #world.ai.alliesam:List(SgoTeam.TEAM, "turret"))
		end
	)

	it(
		"lets a point where no tower had a place be looked at again when a building of ours dies, not one of an ally",
		function()
			placementtm:Failed({})
			SgoTeam.place(world, 951, "armmex", 1, 700, 500, SgoTeam.TEAM + 1)
			SgoTeam.dead(world, 951)
			assert.are.equal(math.huge, placementtm.FAILED.point.base)
			SgoTeam.place(world, 952, "armmex", 1, 900, 500)
			SgoTeam.dead(world, 952)
			assert.is_nil(placementtm.FAILED.point.base)
		end
	)

	it("has a line for the tower that a builder takes: the point, the threats, why, the tower and the share", function()
		SgoTeam.point(world, 1000, 700)
		lookAt(0)
		local builder = world.ai.builderstm.BUILDERS[20]
		assert.are.equal(
			"[SGO defence] team=1 frame=0 who=20:armck chose=group:1000,700 score=0.14 top="
				.. " why=threat:1.00>1.00,choke:0.00>0.40,position:0.50>0.74,resources:1.00>1.00,"
				.. "vulnerability:0.00>0.60,breach:0.00>0.80 layer=G seen=0 least=G:54,A:0 raider=armpw"
				.. " tower=armllt tower_score=0.76 distance=800 share=0.20/0.20 air=off advantage=1.00",
			placementtm:DefenceText(builder, ids.armllt, { score = 0.76 }, placementtm:Target(), 800)
		)
	end)
end)
