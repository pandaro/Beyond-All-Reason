shard_include("toolbox")

CoverAM = class(Module) --what our turrets cover, of AIs and humans: AlliesAM tells which come and go

local LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local CHANNEL = 16 --CAUTION: the keys of the widget reach 9, but it starts on the first channel drawn

function CoverAM:Name()
	return "CoverAM"
end

function CoverAM:internalName()
	return "coveram"
end

function CoverAM:Scope()
	return "ally"
end

function CoverAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self.drawChannels = { CHANNEL } ---@type integer[] what DebugGM erases when the drawings go off
	self:EchoDebug("CoverAM START")
	self.COVER = Toolbox.NewThreat(self.ai.gridgm) --in metal, by the layer the turrets hit
	self.CHANGED = Toolbox.NewChanged() --the cells of COVER that came to or left 0, for TerritoryAM
	self:EchoDebug("CoverAM STOP")
end

function CoverAM:AddTurret(TURRET) --UNIT in the cell INDEX
	self:EchoDebug("add", TURRET.UNIT.name, TURRET.INDEX)
	Toolbox.AddThreat(self.ai.gridgm, self.COVER, TURRET.UNIT, TURRET.INDEX, self.CHANGED)
	self.ai.territoryam:Changed(self.CHANGED)
	self:DrawDebug()
end

function CoverAM:RemoveTurret(TURRET)
	self:EchoDebug("remove", TURRET.UNIT.name, TURRET.INDEX)
	Toolbox.RemoveThreat(self.ai.gridgm, self.COVER, TURRET.UNIT, TURRET.INDEX, self.CHANGED)
	self.ai.territoryam:Changed(self.CHANGED)
	self:DrawDebug()
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

function CoverAM:DrawDebug()
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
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
