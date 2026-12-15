---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_attack.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local ENTER = 1.5 -- a blob alone needs ENTER times its threat: the estimate there is ENTER

describe("SGO military_attack", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, MISSION ---@type table, table, table
	local SQUAD, list ---@type table, table

	-- an enemy blob of this threat (as armpw) at x, z, of the kind (G by default)
	local function enemy(id, x, z, threat, kind)
		local LIST = world.blobs[kind or "G"]
		local BLOB = M.newBlob(id, x, z, threat)
		LIST[#LIST + 1] = BLOB
		return BLOB
	end

	-- another squad of attack to the blob (or the cell), of this force, joining another or not
	local function attack(blobId, cell, force, joining)
		local OTHER = { MISSION = MISSION, GOAL = { blobId = blobId, cell = cell }, force = force, joining = joining }
		militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
		return OTHER
	end

	-- StrategyAM with this concentration for the team
	local function concentration(value)
		world.ai.strategyam = {
			Concentration = function()
				return value
			end,
		}
	end

	-- a squad of 12 armpw (648 metal) forming at 100, 100; every blob alone in its fight
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		MISSION = militarytm.MISSIONS.attack
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		militarytm.Circle = function()
			return 100
		end
		list = M.army(12)
		SQUAD = M.squadOf(list[1])
		SQUAD.force = 648
	end)

	describe("the switch (order 42)", function()
		it("off, the option attack is not offered: no squad takes the mission", function()
			SgoTeam.PINNED["military_attack.lua"].ATTACKS_ON = false
			local OFF = SgoTeam.military()
			SgoTeam.PINNED["military_attack.lua"].ATTACKS_ON = true
			local names = {}
			for _, RECORD in ipairs(OFF.world.ai.tactictm.FAMILIES.military) do
				names[#names + 1] = RECORD.name
			end
			table.sort(names)
			assert.is_false(OFF.militarytm.ATTACKS_ON)
			assert.same({ "military:airpatrol", "military:bomb", "military:defense" }, names)
		end)
	end)

	describe("the mission", function()
		it("Accepts the units of the army, not the scouts; Fits all but fighters and bombers", function()
			assert.is_false(MISSION.Accepts(nil))
			assert.is_true(MISSION.Accepts(list[1]))
			list[1].isScout = true
			assert.is_false(MISSION.Accepts(list[1]))
			assert.equal(militarytm.NotAirMission, MISSION.Fits)
		end)

		it("is Gone when over and the squad neither fought its blob nor arrived: its outcome is gone", function()
			local BLOB = enemy(1, 900, 100, 100)
			SQUAD.MISSION, SQUAD.state = MISSION, "active"
			SQUAD.GOAL.blobId, SQUAD.GOAL.blobKind = 1, "G"
			SQUAD.GOAL.cell = world.grid:RawPosToIndex(900, 100)
			militarytm:startTrip(SQUAD, 0)
			local squadstm = militarytm.squadstm
			assert.equal("gone", squadstm:Outcome(SQUAD, "over"))
			SQUAD.LOG.TRIP.arrived = 300 -- it arrived
			assert.equal("success", squadstm:Outcome(SQUAD, "over"))
			SQUAD.LOG.TRIP.arrived = -1
			SQUAD.centreX, SQUAD.centreZ = 1500, 100 -- engaged, its blob out of the fight
			militarytm:Estimate(SQUAD, 1500, 100, BLOB)
			militarytm:noteTarget(SQUAD)
			assert.equal("gone", squadstm:Outcome(SQUAD, "over"))
			SQUAD.centreX = 900 -- engaged with its blob
			militarytm:Estimate(SQUAD, 900, 100, BLOB)
			militarytm:noteTarget(SQUAD)
			assert.equal("success", squadstm:Outcome(SQUAD, "over"))
		end)

		it("Need is the need of the goal, what the squad lacks there", function()
			assert.equal(77, MISSION.Need(militarytm, SQUAD, { need = 77 }))
		end)

		it("is Over when neither the blob nor a blob of its kind holds the cell of the goal", function()
			local BLOB = enemy(1, 900, 100, 100)
			local cell = world.grid:RawPosToIndex(900, 100)
			local GOAL = { blobId = 1, blobKind = "G", cell = cell }
			assert.is_false(MISSION.Over(militarytm, SQUAD, GOAL))
			BLOB.id = 2 -- it joined another: a new id, the same cell
			assert.is_false(MISSION.Over(militarytm, SQUAD, GOAL))
			BLOB.POS.x = 100 -- it left the cell
			assert.is_true(MISSION.Over(militarytm, SQUAD, GOAL))
			GOAL.blobId = 2 -- the blob is still known, wherever it is
			assert.is_false(MISSION.Over(militarytm, SQUAD, GOAL))
			GOAL.blobId, GOAL.blobKind = 1, "STATIC"
			BLOB.POS.x = 900 -- a blob of another kind in the cell is not it
			assert.is_true(MISSION.Over(militarytm, SQUAD, GOAL))
		end)
	end)

	describe("the limit of the targets", function()
		-- order 23 (decision 84): one attack; ATTACK_TARGETS and the concentration of StrategyAM are gone
		it("is 1, whatever the concentration", function()
			assert.equal(1, militarytm:TargetLimit())
			concentration(0.1)
			world.frame = world.frame + 1
			assert.equal(1, militarytm:TargetLimit())
		end)

		it("targetCount counts the different targets of the other attacks, by blob or by cell", function()
			assert.equal(0, militarytm:targetCount(SQUAD))
			attack(1, 5, 100)
			attack(1, 6, 100) -- the same blob
			attack(2, 5, 100) -- the same cell
			assert.equal(1, militarytm:targetCount(SQUAD))
			attack(3, 7, 100)
			local OWN = attack(4, 8, 100)
			assert.equal(3, militarytm:targetCount(SQUAD))
			assert.equal(2, militarytm:targetCount(OWN)) -- not its own
			OWN.MISSION = militarytm.MISSIONS.defense
			assert.equal(2, militarytm:targetCount(SQUAD)) -- not another mission
		end)

		it("attackThere sums the force there; the one to join leads (joins no other), else the strongest", function()
			assert.same({ 0 }, { militarytm:attackThere(SQUAD, 1, 5) })
			local STRONG = attack(1, 5, 300, {})
			local LEADS = attack(1, 6, 100, false)
			attack(2, 5, 50, false)
			local force, LEAD = militarytm:attackThere(SQUAD, 1, 5)
			assert.same({ 450, LEADS }, { force, LEAD })
			LEADS.joining = {}
			force, LEAD = militarytm:attackThere(SQUAD, 1, 5)
			assert.equal(450, force)
			assert.is_false(LEAD.joining) -- the weak one that joins no other
			assert.equal(50, LEAD.force)
			LEAD.joining = {}
			assert.equal(STRONG, select(2, militarytm:attackThere(SQUAD, 1, 5))) -- all join: the strongest
			assert.equal(0, (militarytm:attackThere(SQUAD, 3, nil))) -- a cell nil matches none
		end)
	end)

	describe("a candidate", function()
		it("is the need over the force, with the need at the blob alone and what it lacks", function()
			local BLOB = enemy(1, 900, 600, 100)
			local ratio, need, lacks, LEAD = militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)
			assert.near(100 * ENTER / 648, ratio, 1e-6)
			assert.near(100 * ENTER, need, 1e-6)
			assert.near(100 * ENTER, lacks, 1e-6)
			assert.is_nil(LEAD)
		end)

		it("is not a blob over the limit, nor one that the network does not reach", function()
			local BLOB = enemy(1, 900, 600, 500) -- 1.16
			assert.is_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 1.1, false))
			assert.is_not_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 1.2, false))
			world.unreachable["900 600"] = true
			assert.is_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 1.2, false))
		end)

		it("lacks what the attacks there do not have, and joins them, whatever they have", function()
			local BLOB = enemy(1, 900, 600, 100)
			local cell = world.grid:RawPosToIndex(900, 600)
			local OTHER = attack(1, cell, 50, false)
			local ratio, need, lacks, LEAD = militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)
			assert.near(100 * ENTER, need, 1e-6)
			assert.near(100 * ENTER - 50, lacks, 1e-6)
			assert.near((100 * ENTER - 50) / 648, ratio, 1e-6)
			assert.equal(OTHER, LEAD)
			OTHER.force = 5000
			assert.same({ 0, OTHER }, { select(3, militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)) })
		end)

		it("at the limit of the targets is only a blob that an attack goes to", function()
			local BLOB = enemy(1, 900, 600, 100)
			assert.is_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 1, true))
			attack(1, nil, 10, false)
			assert.is_not_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 1, true))
		end)

		it(
			"needs the road when it needs more than the blob: it lacks all the road, the attack there not counted",
			function()
				local BLOB = enemy(1, 900, 100, 10)
				enemy(2, 500, 100, 300) -- on the road
				attack(1, nil, 200, false)
				local ratio, need, lacks = militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)
				assert.near(300 * ENTER, need, 1e-6)
				assert.near(300 * ENTER, lacks, 1e-6) -- it goes alone till it joins
				assert.near(lacks / 648, ratio, 1e-6)
			end
		)

		it(
			"lacks all the road even if the attacks there have more than the road needs: wanted (SGO 3, task 2)",
			function()
				-- the attacks there may have gone by another road, or be at the target already: the squad crosses
				-- its road alone, and needs what that road needs
				local BLOB = enemy(1, 900, 100, 10)
				enemy(2, 500, 100, 300) -- on the road
				attack(1, nil, 900, false) -- more than 300 * ENTER
				local _, need, lacks, LEAD = militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)
				assert.near(300 * ENTER, need, 1e-6)
				assert.near(300 * ENTER, lacks, 1e-6)
				assert.is_not_nil(LEAD) -- it joins them there
			end
		)
	end)

	describe("the size of a group", function()
		local function income(value)
			world.ai.economytm.NOW.metal.income = value
		end

		it("is ATTACK_SECONDS (100) seconds of our income of metal", function()
			income(3)
			assert.equal(300, militarytm:AttackSize())
			income(10)
			assert.equal(1000, militarytm:AttackSize())
		end)

		it("is the least that a candidate lacks: the most of the size and of the need", function()
			income(20)
			SQUAD.force = 5000
			local BLOB = enemy(1, 900, 600, 2000) -- known 2000: the need is 3000
			local ratio, need, lacks = militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)
			assert.near(3000, need, 1e-6)
			assert.near(3000, lacks, 1e-6)
			assert.near(3000 / 5000, ratio, 1e-6)
			BLOB.KNOWN.THREAT.G = 100 -- the need is 150: the size is more
			world.frame = world.frame + 31 -- the needs are kept for 30 frames
			local sizeRatio, blobNeed, sizeLacks = militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)
			assert.near(150, blobNeed, 1e-6)
			assert.near(2000, sizeLacks, 1e-6)
			assert.near(2000 / 5000, sizeRatio, 1e-6)
		end)

		it(
			"with an income of 10, a group of 900 does not go, one of 1000 does, even with nothing known there",
			function()
				income(10)
				local BLOB = enemy(1, 900, 100, 0, "STATIC") -- nothing armed known at the target
				BLOB.KNOWN.armed = 0
				SQUAD.force = 900
				assert.is_false(militarytm:chooseAttack(SQUAD, 100, 100, {}))
				assert.near(1000 / 900, militarytm:BestRatio(SQUAD), 1e-6)
				SQUAD.force = 1000
				local GOAL = {}
				assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
				assert.near(1000, GOAL.need, 1e-6)
			end
		)

		it("is not shared with the attacks going there: the group needs it alone", function()
			income(10)
			SQUAD.force = 900
			enemy(1, 900, 100, 100)
			attack(1, nil, 5000, false)
			assert.is_false(militarytm:chooseAttack(SQUAD, 100, 100, {}))
		end)
	end)

	describe("the cap in units of a group", function()
		it("is 15 with no attack out, 1.2 more for every one (18, 22), 25 at most; then the size is 0", function()
			world.ai.economytm.NOW.metal.income = 10
			assert.equal(15, militarytm:GroupUnits(SQUAD))
			for n = 1, 4 do
				attack(n, nil, 100, false).state = "active"
				assert.equal(({ 18, 22, 25, 25 })[n], militarytm:GroupUnits(SQUAD))
			end
			militarytm.SQUADS[4].gone = true
			assert.equal(25, militarytm:GroupUnits(SQUAD)) -- 15 x 1.2 ^ 3 = 25.9
			militarytm.SQUADS[3].MISSION = false
			assert.equal(22, militarytm:GroupUnits(SQUAD))
			assert.equal(1000, militarytm:AttackSize(SQUAD)) -- 12 members
			for n = 1, 10 do
				SQUAD.MEMBERS[#SQUAD.MEMBERS + 1] = { isScout = false, n = n }
			end
			assert.equal(0, militarytm:AttackSize(SQUAD)) -- 22 members
			assert.equal(1000, militarytm:AttackSize())
		end)
	end)

	describe("BestRatio", function()
		it("is huge without a blob, without a member, or with no force", function()
			assert.equal(math.huge, militarytm:BestRatio(SQUAD))
			enemy(1, 900, 600, 100)
			assert.near(100 * ENTER / 648, militarytm:BestRatio(SQUAD), 1e-6)
			SQUAD.force = 0
			assert.equal(math.huge, militarytm:BestRatio(SQUAD))
			SQUAD.force = 648
			local MEMBERS = SQUAD.MEMBERS
			SQUAD.MEMBERS = {}
			assert.equal(math.huge, militarytm:BestRatio(SQUAD))
			SQUAD.MEMBERS = MEMBERS
		end)

		it("is the lowest ratio of the blobs of both kinds, even over 1", function()
			enemy(1, 900, 600, 1000)
			assert.near(1000 * ENTER / 648, militarytm:BestRatio(SQUAD), 1e-6)
			enemy(2, 100, 700, 200, "STATIC")
			assert.near(200 * ENTER / 648, militarytm:BestRatio(SQUAD), 1e-6)
		end)

		it("of the team is the lowest of the squads that form, as they got it last", function()
			enemy(1, 900, 600, 100)
			assert.equal(math.huge, militarytm:FormingRatio())
			militarytm:BestRatio(SQUAD)
			assert.near(100 * ENTER / 648, militarytm:FormingRatio(), 1e-6)
			SQUAD.state = "active"
			assert.equal(math.huge, militarytm:FormingRatio())
		end)
	end)

	describe("chooseAttack", function()
		it("chooses nothing over 1, and leaves the goal as it is", function()
			enemy(1, 900, 600, 600) -- needs 657
			local GOAL = { need = 5 }
			assert.is_false(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.same({ need = 5 }, GOAL)
		end)

		it("chooses nothing while the front stands back (order 41)", function()
			enemy(1, 900, 100, 100)
			SQUAD.state = "forming"
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, {}))
			militarytm.backX = 300 -- the front line stands back: no attack
			assert.is_false(militarytm:chooseAttack(SQUAD, 100, 100, {}))
		end)

		it("fills the goal: where, the blob, its kind and cell, the need there, what it lacks, the road", function()
			enemy(1, 900, 100, 100)
			local GOAL = {}
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.same(
				{ 900, 100, 1, false, "G", world.grid:RawPosToIndex(900, 100), 0 }, -- the road: from the squad, later
				{ GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.blobKind, GOAL.cell, GOAL.road }
			)
			assert.near(100 * ENTER, GOAL.threat, 1e-6)
			assert.near(100 * ENTER, GOAL.need, 1e-6)
			assert.is_false(militarytm.LEAD)
		end)

		it("joins the attack there, at the limit of the targets too", function()
			enemy(1, 900, 100, 100)
			local OTHER = attack(1, nil, 50, false)
			local GOAL = {}
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.equal(OTHER, militarytm.LEAD)
			assert.near(100 * ENTER - 50, GOAL.need, 1e-6)
			concentration(1)
			world.frame = world.frame + 1
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.equal(OTHER, militarytm.LEAD)
		end)

		it(
			"of the blobs that it beats, takes the closest to the base by road of the ROAD_CHOICES closest to it",
			function()
				-- the base at 384, 384 (SgoTeam.BASE_X, BASE_Z); the squad at 100, 100
				enemy(1, 500, 384, 100) -- the closest to the base in a straight line, round by road from it
				enemy(2, 384, 700, 110)
				enemy(3, 150, 150, 100) -- the closest to the squad, farther from the base than the blob 2
				enemy(4, 1500, 384, 100) -- not among the ROAD_CHOICES
				enemy(5, 384, 500, 700) -- the closest, but it needs more than the squad
				world.paths["500 384"] = { 384, 900, 500, 900 }
				local GOAL = {}
				assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
				assert.equal(2, GOAL.blobId)
			end
		)

		-- order 35: a blob faster than the slowest unit of the squad stays to the defence; a line attack
		it("never takes a mobile blob faster than the slowest unit of the squad", function()
			world.env.DebugGM.BLACKBOX = true
			local slowest = world.ai.squadstm:slowestSpeed(SQUAD)
			enemy(1, 500, 384, 100).speed = slowest + 1 -- the closest to the base
			enemy(2, 900, 900, 100).speed = slowest
			local GOAL = {}
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.equal(2, GOAL.blobId)
			assert.equal(1, #M.lines("attack squad=%d+ units=12 kind=G speed=%d+ slowest=%d+ faster=1"))
		end)

		-- order 36 (pandaro): with a line, a blob no farther from the line than the line from the middle of the base
		it("never takes a blob past the line, as far from the line as the line from the base", function()
			world.env.DebugGM.BLACKBOX = true
			enemy(1, 384, 900, 100) -- the closest to the base, 663 from the front point that is 416 from the base
			enemy(2, 1000, 384, 100) -- 200 from the front point
			local GOAL = {}
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.equal(1, GOAL.blobId) -- no line: as before
			local XS, ZS = { 800 }, { 384 }
			world.ai.buildingstm.Line = function()
				return XS, ZS, 1
			end
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.equal(2, GOAL.blobId)
			assert.equal(1, #M.lines("attack squad=%d+ units=12 kind=G speed=%d+ slowest=%d+ faster=0 far=1"))
		end)
	end)
	describe("the army of an enemy team", function()
		it("EnemyArmyPerTeam: the army of the enemy known over its teams", function()
			world.enemyArmy = 900
			world.ai.enemyam.ENEMY_LIST = { 5, 6, 7 }
			assert.equal(300, militarytm:EnemyArmyPerTeam())
			world.ai.enemyam.ENEMY_LIST = {}
			assert.equal(900, militarytm:EnemyArmyPerTeam())
		end)
	end)

	describe("the recall", function()
		local HOME ---@type table the squad that forms
		local home ---@type number its estimate at the threat
		local TURNED ---@type table[] the squad, the mission and recalled, at every assign

		-- an attack on the way from 1000, 100 to the target at 3000, 100; the base at 0, 100; a threat at 800, 100
		before_each(function()
			SQUAD.state, SQUAD.MISSION, SQUAD.engaged, SQUAD.arrived = "active", MISSION, false, false
			SQUAD.GOAL.x, SQUAD.GOAL.z = 3000, 100
			SQUAD.centreX, SQUAD.centreZ = 1000, 100
			world.ai.buildingstm.BaseCentre = function()
				return 0, 100
			end
			HOME = { id = 99, mtype = SQUAD.mtype, force = 100, MEMBERS = {} }
			militarytm.FORMING[SQUAD.mtype] = HOME
			home = 0.5
			militarytm.Estimate = function(_, OTHER)
				return OTHER == HOME and home or 99
			end
			TURNED = {}
			militarytm.assign = function(_, OTHER, NEXT)
				TURNED[#TURNED + 1] = { OTHER, NEXT.name, OTHER.recalled }
				return true
			end
			M.point(800, 100, 300)
		end)

		it("goes on when the squad is closer to its target than to the threat", function()
			SQUAD.centreX = 2500
			assert.is_false(MISSION.Turn(militarytm, SQUAD, world.frame))
			assert.same({}, TURNED)
		end)

		it("turns to defend: closer to the threat and to the base than to the target, the home under EXIT", function()
			assert.is_true(MISSION.Turn(militarytm, SQUAD, world.frame))
			assert.same({ { SQUAD, "defense", true } }, TURNED)
			assert.is_false(SQUAD.recalled)
		end)

		it("goes on when the squad that forms holds the threat (EXIT or more)", function()
			home = 0.9
			assert.is_false(militarytm:Recall(SQUAD, world.frame))
			assert.same({}, TURNED)
		end)

		it("goes on past half the way: closer to the target than to the base", function()
			SQUAD.GOAL.x = 1500
			SQUAD.centreX = 900
			assert.is_false(militarytm:Recall(SQUAD, world.frame))
			assert.same({}, TURNED)
		end)

		it("does not turn engaged, nor without a threat over the threshold", function()
			---@diagnostic disable-next-line: assign-type-mismatch
			SQUAD.engaged = 5 -- the frame it was engaged
			assert.is_false(militarytm:Recall(SQUAD, world.frame))
			SQUAD.engaged = false
			world.points[1].threat = 0
			assert.is_false(militarytm:Recall(SQUAD, world.frame))
			assert.same({}, TURNED)
		end)

		it("asks the squad that defends the point once the one that formed went there", function()
			local DEFENDER = { mtype = SQUAD.mtype, MISSION = militarytm.MISSIONS.defense, force = 500 }
			DEFENDER.GOAL = { POINT = world.points[1] }
			militarytm.SQUADS[#militarytm.SQUADS + 1] = DEFENDER
			assert.is_false(militarytm:Recall(SQUAD, world.frame)) -- it holds (99)
			militarytm.Estimate = function(_, OTHER)
				return OTHER == DEFENDER and 0.5 or 99
			end
			assert.is_true(militarytm:Recall(SQUAD, world.frame))
		end)

		it("goes for the threat closest to the base", function()
			M.point(3100, 100, 400) -- more threat, closer to the target than to the squad
			assert.is_true(militarytm:Recall(SQUAD, world.frame))
			world.points[1].threat = 0
			assert.is_false(militarytm:Recall(SQUAD, world.frame))
		end)
	end)
end)
