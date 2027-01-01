shard_include("front_line")

--the line of the enemy (order 150, pandaro), methods of ControlAM: the algorithm of ours (FrontLine), turned round: the points
--are the extractors and the towers of the ground of the enemy that we have seen (EnemyAM.STATICS), ahead is toward us
--(EnemyWay). None seen: one point, the middle of their bases. One for the alliance, made again when one of those buildings is
--seen or dies (EnemyAM.pointVersion) and, with none seen, when the middle of their bases is another; by who asks for it.
--No choice of the defence reads it: the black box does (ForecastTM:CrossTurn), and the raid (RaiderTM)

function ControlAM:initEnemyLine()
	self.THEIRS = { X = {}, Z = {}, ON = {}, ACROSS = {}, LX = {}, LZ = {} } ---@type table<string, number[]>
	self.theirPoints, self.theirCount = 0, 0 ---@type integer, integer the buildings seen, and the points of the line
	self.theirWayX, self.theirWayZ = -1, 0 ---@type number, number toward us, of length 1
	self.theirVersion = nil ---@type integer? the pointVersion it was made at
end

function ControlAM:enemyLineCheck()
	local version, THEIRS = self.ai.enemyam.pointVersion, self.THEIRS
	if version == self.theirVersion and self.theirPoints > 0 then
		return
	end
	local wayX, wayZ, enemyX, enemyZ = self:EnemyWay()
	if not wayX or version == self.theirVersion and THEIRS.X[1] == enemyX and THEIRS.Z[1] == enemyZ then
		return
	end
	self.theirVersion, self.theirWayX, self.theirWayZ = version, -wayX, -wayZ
	local XS, ZS, count = THEIRS.X, THEIRS.Z, 0
	for _, BUILDING in pairs(self.ai.enemyam.STATICS) do
		if FrontLine.IsPoint(BUILDING.UNIT) then
			count = count + 1
			XS[count], ZS[count] = BUILDING.POS.x, BUILDING.POS.z
		end
	end
	self.theirPoints = count
	if count == 0 then
		XS[1], ZS[1], count = enemyX, enemyZ, 1
	end
	Toolbox.ClearTail(XS, count)
	Toolbox.ClearTail(ZS, count)
	local on = FrontLine.On(XS, ZS, count, -wayX, -wayZ, THEIRS.ON, THEIRS.ACROSS)
	self.theirCount = FrontLine.Join(self.ai.gridgm, XS, ZS, THEIRS.ON, on, -wayX, -wayZ, THEIRS.LX, THEIRS.LZ)
end

--how far x, z is ahead of the line of the enemy, toward us; negative behind it, in their land; nil without a base of ours
function ControlAM:EnemyAhead(x, z)
	self:enemyLineCheck()
	if self.theirCount == 0 then
		return nil
	end
	local THEIRS = self.THEIRS
	return FrontLine.Ahead(THEIRS.LX, THEIRS.LZ, self.theirCount, self.theirWayX, self.theirWayZ, x, z)
end
