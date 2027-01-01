shard_include("toolbox")
shard_include("utility")
shard_include("debug_gm")

--where a building goes: the exact place, in the cells that BuildingsTM gives (placement_places.lua), the metal spots
--(placement_spots.lua), the free place of a lab (placement_lab.lua), the places of the opening by the road
--(placement_road.lua) and the next radar (placement_radar.lua). BuildingsTM is of the same family: the register of the
--places, that says which are free, promised or taken. Who builds it is for BuildersTM; whether to make an
--armed tower, which one, in what cell and with how much room from the others (TowerRoom) for StaticTM (order 91: the
--points to defend that were here are gone, the tag tolto/difesa-vecchia)
PlacementTM = class(Module)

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
	self.teamId = self.ai.id ---@type integer
	self:initPlaces()
	self:initRoad()
	self:initSpots()
end

shard_include("placement_places")
shard_include("placement_lab")
shard_include("placement_road")
shard_include("placement_spots")
shard_include("placement_radar")
shard_include("placement_left")
