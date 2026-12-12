--the reactions of StrategyAM (the user, 9 December 2026): a table, one row for every reaction, both ways: what an enemy
--did and we answer, and what we did or can do because an enemy did not. Two kinds of rows:
--EVENTS: an event of EnemyAM (from enemy) or AlliesAM (from ally) of a kind, with test, gives urgent orders (answer
--fills OUT with { team, kind, level, key, ... }); an order is not given again to a team while one with its key is open,
--and done (if any) closes it, read at every event.
--STATES: read for every team of SGO at every event; while holds, the row moves the flags of the team (flag, amount, taken
--from the others) or keeps an order open (ORDER), and when it stops holding the flags go back and the order closes.
--The levels of an order: urgent (everything else stops if needed), high, normal, hold (do not grow it over the least)
StrategyReactions = {}

--TEMPORARY, all the numbers
local ECO_BEHIND = 2 --@tune 1 4 tiers of energy of the best enemy known over ours that make our economy behind
local ECO_PUSH = 20 --@tune 10 40 the points of the flags each row moves
local AIR_PUSH = 20 --@tune 10 40
local FRONT_PUSH = 20 --@tune 10 40
local NO_AIR_MINUTES = 10 --@tune 5 20 without enemies in the air seen for so long, the antiair holds at its least
local RAID_DISTANCE = 0.26 --@tune 0.13 0.52 of the diagonal of the map from our closest start: an enemy economy closer is raided by land
local LONG_RANGE = 1100 --@tune 550 2200 elmos: an attacker that shoots this far is artillery, a plasma shield stops it

StrategyReactions.LEVEL_RANK = { urgent = 1, high = 2, normal = 3, hold = 4 } ---@type table<string, integer> the first first
StrategyReactions.NO_AIR_MINUTES = NO_AIR_MINUTES
StrategyReactions.RAID_DISTANCE = RAID_DISTANCE
StrategyReactions.LONG_RANGE = LONG_RANGE

local function add(OUT, ORDER)
	OUT[#OUT + 1] = ORDER
end

---@class StrategyReaction a row of EVENTS
---@field name string
---@field from string enemy or ally
---@field kind string of the event
---@field test fun(strategy: table, EVENT: table): boolean
---@field answer fun(strategy: table, EVENT: table, OUT: table[])
---@field done (fun(strategy: table, ORDER: table): boolean)?

---@class StrategyState a row of STATES
---@field name string
---@field flag string? the flag it moves
---@field amount integer? by so many points
---@field timed boolean? it changes with the time, not only at the events: looked at at every turn too
---@field ORDER table? the order it keeps open
---@field holds fun(strategy: table, team: integer): boolean

---@type StrategyReaction[]
StrategyReactions.EVENTS = {
	{ --planes that shoot and no air of ours: antiair at once to the team most exposed, light, then heavy (level 2 if it can)
		name = "enemyAir",
		from = "enemy",
		kind = "class",
		test = function(strategy, EVENT)
			local class = EVENT.DATA.class
			return (class == "armedAir" or class == "bomber") and not strategy:AllianceHasAir()
		end,
		answer = function(strategy, _, OUT)
			local team = strategy:Exposed()
			add(OUT, { team = team, kind = "antiair", level = "urgent", size = "light", key = "antiair:light" })
			add(OUT, { team = team, kind = "antiair", level = "high", size = "heavy", key = "antiair:heavy" })
		end,
	},
	{ --a nuclear silo seen or placed: an antinuke at once, a big project out of turn
		name = "nuke",
		from = "enemy",
		kind = "bigProject",
		test = function(_, EVENT)
			return EVENT.DATA.kind == "nuke"
		end,
		answer = function(strategy, _, OUT)
			add(OUT, {
				team = strategy:BigProjectTeam(),
				kind = "bigProject",
				project = "antinuke",
				level = "urgent",
				key = "bigProject:antinuke",
				alliance = true,
			})
		end,
		done = function(strategy)
			return strategy:AllianceBig("antinuke") > 0
		end,
	},
	{ --units that hide: the intrusion countermeasure (level 2), to the team closest to where it was seen
		name = "invisible",
		from = "enemy",
		kind = "class",
		test = function(_, EVENT)
			return EVENT.DATA.class == "cloak" or EVENT.DATA.class == "stealth"
		end,
		answer = function(strategy, EVENT, OUT)
			local team = strategy:Exposed(EVENT.DATA.x, EVENT.DATA.z)
			add(OUT, { team = team, kind = "intrusion", level = "high", key = "intrusion" })
		end,
	},
	{ --mines: small cheap units on the place, or scouts to lose
		name = "mines",
		from = "enemy",
		kind = "class",
		test = function(_, EVENT)
			return EVENT.DATA.class == "mine"
		end,
		answer = function(strategy, EVENT, OUT)
			local x, z = EVENT.DATA.x, EVENT.DATA.z
			add(OUT, { team = strategy:Exposed(x, z), kind = "sweep", level = "high", x = x, z = z, key = "sweep" })
		end,
	},
	{ --a concentration of the enemy economy: raid, bomb or a long range cannon, from how far and what we have
		name = "ecoCluster",
		from = "enemy",
		kind = "ecoCluster",
		test = function()
			return true
		end,
		answer = function(strategy, EVENT, OUT)
			local DATA = EVENT.DATA
			local kind, team = strategy:ClusterAnswer(DATA.x, DATA.z)
			local ORDER = { team = team, kind = kind, level = "normal", x = DATA.x, z = DATA.z, zone = DATA.zone }
			ORDER.key = "cluster:" .. DATA.zone
			add(OUT, ORDER)
		end,
		done = function(strategy, ORDER)
			return not strategy:ClusterAt(ORDER.zone)
		end,
	},
	{ --big damage to our units without weapons: the defence that stops the attacker
		name = "bigDamage",
		from = "ally",
		kind = "bigDamage",
		test = function(_, EVENT)
			return EVENT.DATA.direction == "received"
		end,
		answer = function(strategy, EVENT, OUT)
			StrategyReactions.Defence(strategy, EVENT.team, EVENT.DATA.attacker, EVENT.DATA.x, EVENT.DATA.z, OUT)
		end,
	},
	{ --hit by an enemy we did not know
		name = "unknownHit",
		from = "enemy",
		kind = "unknownHit",
		test = function(_, EVENT)
			return EVENT.DATA.hit ~= nil
		end,
		answer = function(strategy, EVENT, OUT)
			StrategyReactions.Defence(strategy, EVENT.DATA.hit, EVENT.DATA.name, EVENT.DATA.x, EVENT.DATA.z, OUT)
		end,
	},
}

--the defence against the type of the attacker, to the team hit if it is of SGO, else to the closest
function StrategyReactions.Defence(strategy, hit, attacker, x, z, OUT)
	local defence = strategy:DefenceType(attacker)
	local team = strategy:IsSGO(hit) and hit or strategy:Exposed(x, z)
	add(
		OUT,
		{ team = team, kind = "defence", type = defence, level = "high", x = x, z = z, key = "defence:" .. defence }
	)
end

--the type of defence that stops a type of unit: antiair against planes, a plasma shield against artillery and long range
--cannons, naval against ships and subs, ground else
function StrategyReactions.DefenceType(UNIT)
	if not UNIT then
		return "ground"
	elseif UNIT.mtype == "air" then
		return "antiair"
	elseif UNIT.isLRPC or UNIT.maxRange >= LONG_RANGE or UNIT.strikeRange >= LONG_RANGE then
		return "shield"
	elseif UNIT.mtype == "shp" or UNIT.mtype == "sub" or UNIT.RANGE.S > 0 and UNIT.RANGE.G == 0 then
		return "naval"
	end
	return "ground"
end

---@type StrategyState[]
StrategyReactions.STATES = {
	{ --our economy behind the best enemy known: eco up
		name = "ecoBehind",
		flag = "eco",
		amount = ECO_PUSH,
		holds = function(strategy, team)
			local behind = strategy:TiersBehind(team)
			return behind ~= nil and behind >= ECO_BEHIND
		end,
	},
	{ --no enemy antiair seen and we have air: air up
		name = "noEnemyAntiair",
		flag = "air",
		amount = AIR_PUSH,
		holds = function(strategy, team)
			return strategy:BaseFlag(team, "air") > 0 and not strategy:EnemyHas("antiair")
		end,
	},
	{ --the enemy without level 2 and we with it: front up
		name = "enemyNoT2",
		flag = "front",
		amount = FRONT_PUSH,
		holds = function(strategy, team)
			return strategy:Level(team) >= 2 and strategy:EnemyLevel() < 2
		end,
	},
	{ --no enemy in the air for NO_AIR_MINUTES: the antiair does not grow over its least
		name = "noEnemyAir",
		timed = true, --it changes with the time: StrategyAM looks at it at its turn too
		ORDER = { kind = "antiair", level = "hold", key = "antiair:hold" },
		holds = function(strategy)
			return strategy:Frame() - strategy:LastAir() >= NO_AIR_MINUTES * Toolbox.MINUTE
		end,
	},
}
