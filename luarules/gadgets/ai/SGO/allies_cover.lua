shard_include("toolbox")
shard_include("debug_gm")
shard_include("faction_lists")

--what our turrets cover, of AIs and humans, methods of AlliesAM: finish and remove tell which come and go; and whether a
--point is covered, or will be (Covered), or held by a tower finished (HoldsPlace), and the defence of a cell (CellDefence);
--how far the closest radar is (RadarDistance), and the closest tower of the ground (TowerDistance). The guns of LongGuns
--cover nothing. On the ground a torpedo launcher counts too, for the places in the water (Toolbox.Guards, order 147); not
--in COVER, that goes by the layers

local LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local CHANNEL = DebugGM.CHANNELS.alliesam ---@type integer of the drawings
local MAX_VERSION = Toolbox.MAX_VERSION
local RADAR_KEY = "radar" --the category of ArmyGM of a radar, and its key in the lists
local TOWER_KEY = "turret" --the same of a tower

function AlliesAM:initCover()
	self.COVER = Toolbox.NewThreat(self.ai.gridgm) --in metal, by the layer the turrets hit
	self.COVER_CHANGED = Toolbox.NewChanged() --the cells of COVER that came to or left 0, for ControlAM
	self.coverVersion = 0 ---@type integer another number when COVER changes, for StaticAM
end

function AlliesAM:AddTurret(TURRET) --UNIT in the cell INDEX
	Toolbox.AddThreat(self.ai.gridgm, self.COVER, TURRET.UNIT, TURRET.INDEX, self.COVER_CHANGED)
	self.coverVersion = self.coverVersion % MAX_VERSION + 1
	self.ai.controlam:Changed(self.COVER_CHANGED)
end

function AlliesAM:RemoveTurret(TURRET)
	Toolbox.RemoveThreat(self.ai.gridgm, self.COVER, TURRET.UNIT, TURRET.INDEX, self.COVER_CHANGED)
	self.coverVersion = self.coverVersion % MAX_VERSION + 1
	self.ai.controlam:Changed(self.COVER_CHANGED)
end

--x, z is covered on the layer by a tower of the team, built or under way (TeamCovers), with allied by one of any team of
--the alliance, or by one that a builder of the team goes to make (Planned), not one of another team
function AlliesAM:Covered(teamId, layer, x, z, allied)
	if self:TeamCovers(teamId, layer, x, z) or self:Planned(teamId, layer, x, z) then
		return true
	end
	if allied then
		for _, team in ipairs(self.TEAMS) do
			if team ~= teamId and self:TeamCovers(team, layer, x, z) then
				return true
			end
		end
	end
	return false
end

function AlliesAM:HoldsPlace(x, z) --a tower of the alliance finished covers x, z on the ground
	for _, team in ipairs(self.TEAMS) do
		if self:TeamCovers(team, "G", x, z, true) then
			return true
		end
	end
	return false
end

local function reaching(UNIT, x, z, POS) --the metal of a tower of the ground, no gun, at x, z if it reaches POS, else 0
	if not UNIT or not x or not UNIT.isImmobile or UNIT.category ~= TOWER_KEY or LongGuns[UNIT.name] then
		return 0
	end
	return Toolbox.Guards(UNIT, POS.x, POS.z, (x - POS.x) ^ 2 + (z - POS.z) ^ 2) and UNIT.metalCost or 0
end

--the defence of the ground of the cell i for the team (order 39): the metal of the towers of the ground that reach its
--centre: the finished ones of the alliance (not COVER, that goes by whole cells), the ones of the team under way, or that
--a builder of it goes to make (whatever its job), so that two statics do not pick the same hole
function AlliesAM:CellDefence(teamId, i)
	local POS = self.ai.gridgm.CELLS[i].POS
	local defence = 0
	for _, team in ipairs(self.TEAMS) do
		for _, CARD in ipairs(self:List(team, TOWER_KEY)) do
			if CARD.finished or team == teamId then
				defence = defence + reaching(CARD.UNIT, CARD.x, CARD.z, POS)
			end
		end
	end
	local DEFS = self.ai.armygm.DEFS
	for _, PROMISE in pairs(self.PROMISE_OF) do
		if PROMISE.team == teamId then
			defence = defence + reaching(DEFS[PROMISE.defID], PROMISE.x, PROMISE.z, POS)
		end
	end
	return defence
end

--elmos from x, z to the closest radar of the alliance (order 43), built or under way, or one that a builder of an AI of
--ours goes to make, as TowerDistance; huge if none (order 58)
function AlliesAM:RadarDistance(x, z)
	local least = math.huge
	for _, team in ipairs(self.TEAMS) do
		for _, CARD in ipairs(self:List(team, RADAR_KEY)) do
			if CARD.x then
				least = math.min(least, (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2)
			end
		end
	end
	local DEFS = self.ai.armygm.DEFS
	for _, PROMISE in pairs(self.PROMISE_OF) do
		local UNIT = DEFS[PROMISE.defID] ---@type table?
		if UNIT and UNIT.category == RADAR_KEY then
			least = math.min(least, (PROMISE.x - x) ^ 2 + (PROMISE.z - z) ^ 2)
		end
	end
	return math.sqrt(least)
end

--elmos from x, z to the closest tower of the ground of the alliance; with finished only the ones finished, else also the
--ones under way and the ones that a builder goes to make; huge if none
function AlliesAM:TowerDistance(x, z, finished)
	local least = math.huge
	for _, team in ipairs(self.TEAMS) do
		for _, CARD in ipairs(self:List(team, TOWER_KEY)) do
			if CARD.x and (CARD.finished or not finished) and Toolbox.GuardRange(CARD.UNIT) > 0 then
				least = math.min(least, (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2)
			end
		end
	end
	if not finished then
		local DEFS = self.ai.armygm.DEFS
		for _, PROMISE in pairs(self.PROMISE_OF) do
			if PROMISE.tower and Toolbox.GuardRange(DEFS[PROMISE.tower]) > 0 then
				least = math.min(least, (PROMISE.x - x) ^ 2 + (PROMISE.z - z) ^ 2)
			end
		end
	end
	return math.sqrt(least)
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function AlliesAM:drawCover() --the layer cover of AlliesAM:DrawDebug
	for i = 1, self.ai.gridgm.gridArea do
		local label, covered = "cover", false
		for _, layer in ipairs(LAYERS) do
			local cover = self.COVER[layer]:Get(i)
			covered = covered or cover > 0
			label = label .. " " .. layer .. math.floor(cover)
		end
		if covered then
			self.ai.gridgm:DrawCell(self.map, i, COLOURS.aquaGlass, label, CHANNEL)
		end
	end
end
