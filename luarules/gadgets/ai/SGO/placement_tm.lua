shard_include("toolbox")
shard_include("utility")
shard_include("debug_gm")

--where a building goes: the exact place, in the cells that BuildingsTM gives (placement_places.lua), and the metal spots
--(placement_spots.lua). Who builds it is for BuildersTM; whether to make an armed tower, which one and in what cell for
--StaticTM (order 91: the points to defend that were here are gone, the tag tolto/difesa-vecchia)
PlacementTM = class(Module)

local TOWER_KEY = "turret" --the category of ArmyGM of a tower, and its key in the lists of AlliesAM

function PlacementTM.IsTower(UNIT) --the towers are the buildings of the category TOWER_KEY of ArmyGM
	return UNIT.isImmobile and UNIT.category == TOWER_KEY
end

function PlacementTM:Name()
	return "PlacementTM"
end

function PlacementTM:internalName()
	return "placementtm"
end

function PlacementTM:Scope()
	return "team"
end

function PlacementTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("PlacementTM START")
	self.teamId = self.ai.id ---@type integer
	self:initPlaces()
	self:initSpots()
	self:EchoDebug("PlacementTM STOP")
end

function PlacementTM:groundCovered(x, z) --a tower of ours covers x, z on the ground, or a builder of ours goes to make one
	return self.ai.alliesam:TeamCovers(self.teamId, "G", x, z) or self.ai.builderstm:Planned("G", x, z)
end

shard_include("placement_places")
shard_include("placement_spots")
