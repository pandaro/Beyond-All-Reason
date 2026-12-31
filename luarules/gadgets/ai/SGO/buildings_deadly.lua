--the places where a building of ours was destroyed before it was finished (order 148, pandaro), methods of BuildingsTM: such a place
--is skipped, by every builder and by the commander, and even as the last choice, while who destroyed it may still hit
--it. Who destroyed it is the last enemy that hit it; it may hit the place while it is where its weapons reach it, as far as
--we know (EnemyAM:PlaceOf: seen, or remembered). Once it is dead, or nothing is known of it any more, or it has gone out of
--reach, the place is as the others again (deadlyTurn, at every turn of BuildersTM).
--A spot is skipped by its key (isFailed, TakeSpot, TakeUpgrade, TakeGeo), a place in a cell by where it is (allowed): any
--building that would stand on it, even in part

local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGroundHeight = Spring.GetGroundHeight
local spGetGameFrame = Spring.GetGameFrame

function BuildingsTM:initDeadly()
	--unit ID of a building of ours under way -> the last enemy that hit it: its unit ID and its unit of ArmyGM
	self.HITTER, self.HITTER_UNIT = {}, {} ---@type table<integer, integer?>, table<integer, table?>
	--place -> x, z, halfX, halfZ (elmos), id of who destroyed the building there, its name, reach, frame, skips
	self.DEADLY = {} ---@type table<integer, table?>
end

function BuildingsTM:UnitDamaged(unit, attacker, damage)
	local unitID = unit:ID()
	if not self.BY_UNIT[unitID] or self.FINISHED[unitID] or not self.ai.damageam:isHit(attacker, damage) then
		return
	end
	local UNIT = attacker and self.ai.armygm.DEFS[spGetUnitDefID(attacker:ID()) or 0] ---@type table?
	if attacker and UNIT then --else it died before its shot arrived
		self.HITTER[unitID], self.HITTER_UNIT[unitID] = attacker:ID(), UNIT
	end
end

--how far the weapons of ENEMY reach a building of type UNIT at x, z: under the water, on it, or on the land
local function rangeAt(ENEMY, UNIT, x, z)
	if UNIT.LAYER == "S" then
		return ENEMY.RANGE.S or 0
	end
	return spGetGroundHeight(x, z) < 0 and ENEMY.RANGE.W or ENEMY.RANGE.G or 0
end

--"[SGO bb] <frame> <team> deadplace event=dead key=-12 x=3000 z=2500 by=armllt byid=812 reach=430 skips=0 secs=0.0": the place
--of key is skipped from now on; event=skip, the first time that it is; event=free, why=gone (dead, or not known any more)
--or away, it is not any more: in how many frames it was skipped, and after how many seconds
function BuildingsTM:deadlyLine(event, key, PLACE)
	if DebugGM.BLACKBOX then
		local frame = spGetGameFrame()
		local text = "event=%s key=%d x=%d z=%d by=%s byid=%d reach=%d skips=%d secs=%.1f"
		local seconds = (frame - PLACE.frame) / Toolbox.SECOND
		text =
			string.format(text, event, key, PLACE.x, PLACE.z, PLACE.name, PLACE.id, PLACE.reach, PLACE.skips, seconds)
		DebugGM.BB(frame, self.teamId, "deadplace", text)
	end
end

function BuildingsTM:diedUnderWay(unitID, key) --from UnitDead: the building of ours on the place of key
	local id, ENEMY = self.HITTER[unitID], self.HITTER_UNIT[unitID]
	self.HITTER[unitID], self.HITTER_UNIT[unitID] = nil, nil
	local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unitID) or 0] ---@type table?
	local x, _, z = spGetUnitPosition(unitID)
	local atX, atZ ---@type number?, number?
	if id then
		atX, atZ = self.ai.enemyam:PlaceOf(id)
	end
	if not id or not ENEMY or not UNIT or not x or not atX then
		return
	end
	local halfX, halfZ = self.ai.placesgm:HalfOf(UNIT.defId, Spring.GetUnitBuildFacing(unitID) or 0)
	local PLACE = { x = x, z = z, halfX = halfX, halfZ = halfZ, id = id, name = ENEMY.name, skips = 0 }
	PLACE.reach = math.max(rangeAt(ENEMY, UNIT, x, z), Toolbox.Distance(atX, atZ, x, z)) --it has hit it from there
	PLACE.frame = spGetGameFrame()
	self.DEADLY[key] = PLACE
	self:deadlyLine("dead", key, PLACE)
end

function BuildingsTM:deadlyTurn() --the places that may not be hit any more are as the others again
	for key, PLACE in pairs(self.DEADLY) do
		local x, z = self.ai.enemyam:PlaceOf(PLACE.id)
		if not x or Toolbox.Distance(x, z, PLACE.x, PLACE.z) > PLACE.reach then
			self.DEADLY[key], self.forgiven = nil, self.forgiven + 1
			self:deadlyLine(x and "free why=away" or "free why=gone", key, PLACE)
		end
	end
end

function BuildingsTM:skipped(key, PLACE)
	local frame = spGetGameFrame()
	if PLACE.skipFrame ~= frame then
		PLACE.skipFrame, PLACE.skips = frame, PLACE.skips + 1
		if PLACE.skips == 1 then
			self:deadlyLine("skip", key, PLACE)
		end
	end
	return true
end

function BuildingsTM:isDeadly(key) --the place of key, of a spot or of a geo spot, is skipped
	local PLACE = self.DEADLY[key]
	return PLACE ~= nil and self:skipped(key, PLACE)
end

function BuildingsTM:onDeadly(x, z, defID, facing) --defID at x, z would stand on a place skipped
	if not next(self.DEADLY) then
		return false
	end
	local halfX, halfZ = self.ai.placesgm:HalfOf(defID, facing)
	for key, PLACE in pairs(self.DEADLY) do
		if math.abs(PLACE.x - x) < halfX + PLACE.halfX and math.abs(PLACE.z - z) < halfZ + PLACE.halfZ then
			return self:skipped(key, PLACE)
		end
	end
	return false
end
