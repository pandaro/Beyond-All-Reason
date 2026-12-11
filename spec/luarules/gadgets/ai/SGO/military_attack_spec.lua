---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_attack.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local ROOT = math.sqrt(1.2) -- a blob alone needs ROOT times its threat: the estimate there is ENTER
local SPLIT = 1.5
local ATTACK_PART = 0.5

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
		M.noAnchors()
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		militarytm.ENGAGE_RADIUS = 100
		list = M.army(12)
		SQUAD = M.squadOf(list[1])
		SQUAD.force = 648
	end)

	describe("the mission", function()
		it("Accepts the units of the army, not the scouts; Fits all but fighters and bombers", function()
			assert.is_false(MISSION.Accepts(nil))
			assert.is_true(MISSION.Accepts(list[1]))
			list[1].isScout = true
			assert.is_false(MISSION.Accepts(list[1]))
			assert.equal(militarytm.NotAirMission, MISSION.Fits)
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
		it("is ATTACK_TARGETS without StrategyAM, 1 + (1 - c) x 3 rounded with it, once a frame", function()
			assert.equal(4, militarytm:TargetLimit())
			concentration(0.5)
			assert.equal(4, militarytm:TargetLimit()) -- the same frame
			world.frame = world.frame + 1
			assert.equal(3, militarytm:TargetLimit())
			concentration(0.9)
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
			assert.near(100 * ROOT / 648, ratio, 1e-6)
			assert.near(100 * ROOT, need, 1e-6)
			assert.near(100 * ROOT, lacks, 1e-6)
			assert.is_nil(LEAD)
		end)

		it("is not a blob over the limit, nor one that the network does not reach", function()
			local BLOB = enemy(1, 900, 600, 500) -- 0.85
			assert.is_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 0.8, false))
			assert.is_not_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 0.9, false))
			world.unreachable["900 600"] = true
			assert.is_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false))
		end)

		it("lacks what the attacks there do not have, and joins them; not if they have SPLIT times the need", function()
			local BLOB = enemy(1, 900, 600, 100)
			local cell = world.grid:RawPosToIndex(900, 600)
			local OTHER = attack(1, cell, 50, false)
			local ratio, need, lacks, LEAD = militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)
			assert.near(100 * ROOT, need, 1e-6)
			assert.near(100 * ROOT - 50, lacks, 1e-6)
			assert.near((100 * ROOT - 50) / 648, ratio, 1e-6)
			assert.equal(OTHER, LEAD)
			OTHER.force = SPLIT * 1000 -- the least of the ground is 1000 here
			assert.is_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false))
			assert.is_not_nil(militarytm:candidate(SQUAD, BLOB, 100, 100, 1, true)) -- at the limit it joins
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
				assert.near(300 * ROOT, need, 1e-6)
				assert.near(300 * ROOT, lacks, 1e-6) -- it goes alone till it joins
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
				attack(1, nil, 900, false) -- more than 300 * ROOT, less than SPLIT times the least of the ground
				local _, need, lacks, LEAD = militarytm:candidate(SQUAD, BLOB, 100, 100, 1, false)
				assert.near(300 * ROOT, need, 1e-6)
				assert.near(300 * ROOT, lacks, 1e-6)
				assert.is_not_nil(LEAD) -- it joins them there
			end
		)
	end)

	describe("BestRatio", function()
		it("is huge without a blob, without a member, or with no force", function()
			assert.equal(math.huge, militarytm:BestRatio(SQUAD))
			enemy(1, 900, 600, 100)
			assert.near(100 * ROOT / 648, militarytm:BestRatio(SQUAD), 1e-6)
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
			assert.near(1000 * ROOT / 648, militarytm:BestRatio(SQUAD), 1e-6)
			enemy(2, 100, 700, 200, "STATIC")
			assert.near(200 * ROOT / 648, militarytm:BestRatio(SQUAD), 1e-6)
		end)

		it("of the team is the lowest of the squads that form, as they got it last", function()
			enemy(1, 900, 600, 100)
			assert.equal(math.huge, militarytm:FormingRatio())
			militarytm:BestRatio(SQUAD)
			assert.near(100 * ROOT / 648, militarytm:FormingRatio(), 1e-6)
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

		it("fills the goal: where, the blob, its kind and cell, the need there, what it lacks, the road", function()
			enemy(1, 900, 100, 100)
			local GOAL = {}
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.same(
				{ 900, 100, 1, false, false, "G", world.grid:RawPosToIndex(900, 100), 800 },
				{ GOAL.x, GOAL.z, GOAL.blobId, GOAL.POINT, GOAL.hold, GOAL.blobKind, GOAL.cell, GOAL.road }
			)
			assert.near(100 * ROOT, GOAL.threat, 1e-6)
			assert.near(100 * ROOT, GOAL.need, 1e-6)
			assert.same({ false, false }, { militarytm.LEAD, militarytm.joinWhole })
		end)

		it("joins the attack there, whole at the limit of the targets", function()
			enemy(1, 900, 100, 100)
			local OTHER = attack(1, nil, 50, false)
			local GOAL = {}
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.same({ OTHER, false }, { militarytm.LEAD, militarytm.joinWhole })
			assert.near(100 * ROOT - 50, GOAL.need, 1e-6)
			concentration(1)
			world.frame = world.frame + 1
			assert.is_true(militarytm:chooseAttack(SQUAD, 100, 100, GOAL))
			assert.same({ OTHER, true }, { militarytm.LEAD, militarytm.joinWhole })
		end)

		it(
			"of the blobs within RATIO_TIE of the best, takes the closest by road of the ROAD_CHOICES closest",
			function()
				enemy(1, 300, 100, 100) -- the closest in a straight line, round by road
				enemy(2, 900, 100, 110)
				enemy(3, 100, 900, 100) -- 800 too, but measured after the blob 2 and not shorter
				world.paths["300 100"] = { 100, 900, 300, 900, 300, 100 }
				local GOAL = {}
				militarytm:chooseAttack(SQUAD, 100, 100, GOAL)
				assert.same({ 2, 800 }, { GOAL.blobId, GOAL.road })
				enemy(4, 150, 150, 300) -- out of the tie
				militarytm:chooseAttack(SQUAD, 100, 100, GOAL)
				assert.equal(2, GOAL.blobId)
			end
		)
	end)
	describe("the army of an enemy team", function()
		it("EnemyArmyPerTeam: the army of the enemy known over its teams", function()
			world.enemyArmy = 900
			world.ai.enemyam.ENEMY_TEAMS = { [5] = true, [6] = true, [7] = true }
			assert.equal(300, militarytm:EnemyArmyPerTeam())
			world.ai.enemyam.ENEMY_TEAMS = {}
			assert.equal(900, militarytm:EnemyArmyPerTeam())
		end)

		it("departs whole, beyond SPLIT times its need", function()
			world.ai.placementtm.leastGround = 40 -- the least need of a split
			enemy(1, 900, 100, 40)
			assert.is_true(militarytm:assign(SQUAD, MISSION, false))
			assert.is_true(SQUAD.GOAL.need * SPLIT < SQUAD.force)
			assert.same({ "attack", 12, 0 }, { SQUAD.MISSION.name, #SQUAD.MEMBERS, militarytm.counts.split })
		end)

		it("waits for ATTACK_PART of the army known of an enemy team; none without one known", function()
			enemy(1, 900, 100, 40)
			world.enemyArmy = math.floor(648 / ATTACK_PART) + 1
			assert.is_false(militarytm:assign(SQUAD, MISSION, false))
			assert.equal("forming", SQUAD.state)
			world.enemyArmy = math.floor(648 / ATTACK_PART)
			assert.is_true(militarytm:assign(SQUAD, MISSION, false))
		end)

		it("does not leave while an anchor that it reaches lacks garrison (SGO 3, task 7)", function()
			enemy(1, 900, 100, 40)
			world.ai.placementtm.Held = function() -- the base, with no garrison
				return {}, 0, 300, 300
			end
			militarytm.anchorsFrame = -1
			world.ai.placementtm.leastGround = 100 -- the need of the base
			militarytm.lacking = 0
			assert.is_false(militarytm:assign(SQUAD, MISSION, false))
			assert.same({ "forming", math.huge }, { SQUAD.state, militarytm.lacking }) -- no wait for it
			world.ai.placementtm.leastGround = 0 -- the base needs nothing
			assert.is_true(militarytm:assign(SQUAD, MISSION, false))
		end)

		it("urgent skips the threshold", function()
			enemy(1, 900, 100, 40)
			world.enemyArmy = 100000
			assert.is_true(militarytm:assign(SQUAD, MISSION, true))
			assert.equal(12, #SQUAD.MEMBERS)
		end)
	end)
end)
