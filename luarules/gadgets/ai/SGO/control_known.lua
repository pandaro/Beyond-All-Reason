shard_include("toolbox")

--how much we know of the enemy (order 95), methods of ControlAM: what was seen of the ground (ScoutedAM) and who was
--seen (EnemyAM). How many scouts to make of it, and how heavy the army, is for who asks
--  area = the part of the cells that our scouts reach from the base without danger ever seen (ScoutedAM:SafeSeenShare:
--  from the base through the cells where the threat for the scout is SAFE_THREAT or less; T80, the user: "if you have
--  scouted all the area you can reach, do not insist too much"): the raiders and everything else of the alliance see
--  too; sight = the commanders and labs of the enemy teams alive seen, over two for each of them (EnemyAM:SightedShare)
--  known = (min(1, area / AREA_ENOUGH) + min(1, sight / SIGHT_ENOUGH)) / 2

local AREA_ENOUGH = 0.8 --@tune 0.6 0.95 part of the cells reached ever seen from which the area is known
local SIGHT_ENOUGH = 0.9 --@tune 0.6 1 part of the commanders and labs of the enemies alive seen from which they are known
local SAFE_THREAT = 0 --@tune 0 100 the threat for a scout in a cell (EnemyAM) over which the cell is a danger for the area

function ControlAM:initKnown()
	self.knownUnit = nil ---@type table? the type of the scout whose threat makes a cell a danger, for the area
	--the cell i is not a danger for knownUnit (SafeSeenShare)
	---@param i integer
	self.SAFE = function(i)
		return self.ai.enemyam:ThreatFor(self.knownUnit, i) <= SAFE_THREAT
	end
end

--how much we know, the area and the sight, each 0 to 1. UNIT is the type of the scouts, x, z the middle of the base: the
--cells that UNIT reaches from there without danger (SAFE); with UNIT nil all the cells that a bot reaches; without x,
--or with x under 0 (no start), the area is 0
function ControlAM:KnownPart(UNIT, x, z)
	local scoutedam, area = self.ai.scoutedam, 0 ---@type table, number
	if x and x >= 0 then
		self.knownUnit = UNIT
		area = UNIT and scoutedam:SafeSeenShare(UNIT.mtype, x, z, self.SAFE) or scoutedam:SeenShare("bot", x, z)
	end
	local sight = self.ai.enemyam:SightedShare()
	return (math.min(1, area / AREA_ENOUGH) + math.min(1, sight / SIGHT_ENOUGH)) / 2, area, sight
end
