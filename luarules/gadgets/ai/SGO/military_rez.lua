--the rez of MilitaryTM (order 30, the user, 10 and 14 December 2026): the rez and the layers of mines (LotsGM: the
--purpose rez; a squad of vehicles takes the layers, one of bots the rez) are counted with the army (RezWant). By areas
--(order 32, the user: from the line behind toward the front): a rez goes to the cell of wrecks closest to the base
--(RezCell: metal in the wrecks of EcoAM, no threat for it, reached, no other rez of ours there) with one FIGHT to its
--middle (MilitaryTM:rezArea); the cell where it went idle it leaves for another. Before the wrecks it goes to a wounded
--unit of the line (order 95, MilitaryTM:rezHeal). Without one, nor such a cell, it goes behind the
--army (rezBehind), or to the rally point. The engine repairs, then resurrects (only with ALT), then reclaims (with ALT
--only what cannot be resurrected). It is not in the force of the squad. The layers lay no mine for now: they repair and
--reclaim the same way.
--How many (RezWant, for the option batch:rez of LabsTM): of every network, one
--every so many units of its squads (every), none for fewer (order 153, pandaro), from REZ_EVERY_FEW (few wrecks, tight economy) to REZ_EVERY_MANY
--(many wrecks, rich economy); REZ_MOST at most for the team. The situation s, from 0 to 1, is the simplest curve of the
--two numbers: the average of min(1, the metal in the wrecks of the map / WRECKS_FULL) (EcoAM:WreckMetal, both kinds)
--and min(1, our income of metal / INCOME_FULL) (EconomyTM);
--every = REZ_EVERY_FEW - (REZ_EVERY_FEW - REZ_EVERY_MANY) * s.
--ALT (RezAlt; never for a layer of mines, that does not resurrect): on with the metal in overflow; else off where the threat for the rez is not 0 (EnemyAM), with the
--energy short (EconomyTM:EnergyShort); else on.
--The black box has a line rez every minute (RezText): the rez alive,
--wanted, ALT on or off and why, the metal in the wrecks, the FIGHTs given and the metal of the units resurrected (the
--UnitCreated of a unit whose builder is a rez of ours: a rez builds nothing else); order 153, the metal and the energy of
--the other objects of the map (EcoAM:Ground), of all of it and of the cells ours or contested now. What a rez reclaims the engine does
--not tell: only the rate of a unit now (GetUnitResources), no total

--TEMPORARY, the numbers of the rez (the user: 1 every 7 to 1 every 5 units of the army, 10 at most)
local REZ_EVERY_FEW = 7 --@tune 5 10 units of the army for a rez with few wrecks and a tight economy
local REZ_EVERY_MANY = 5 --@tune 3 7 and with many wrecks and a rich economy
local REZ_MOST = 10 --@tune 5 15 rez of the team at most
--the scales of the situation (the executor, order 30): a first guess, to be measured
local WRECKS_FULL = 3000 --@tune 1500 6000 metal in the wrecks of the map over which the wrecks are many
local INCOME_FULL = 40 --@tune 20 80 metal a second of income over which the economy is rich

local CMD_OPT_ALT = CMD.OPT_ALT

--from 0 (few wrecks, tight economy) to 1 (many wrecks, rich economy)
function MilitaryTM:RezSituation()
	local rez, reclaim = self.ai.ecoam:WreckMetal()
	local wrecks = math.min(1, (rez + reclaim) / WRECKS_FULL)
	local income = math.min(1, self.ai.economytm:Now("metal", "income") / INCOME_FULL)
	return (wrecks + income) / 2
end

--the rez wanted for the network mtype: one every so many units of it (every), the group of raiders too; REZ_MOST at most
function MilitaryTM:RezWant(mtype)
	local units = self.UNITS_OF[mtype] or 0
	local every = REZ_EVERY_FEW - (REZ_EVERY_FEW - REZ_EVERY_MANY) * self:RezSituation()
	return math.min(REZ_MOST, math.floor(units / every))
end

--the rez that the lab (rec) lacks: of the network of the rez it makes, the wanted less the ones there (LabsTM:Rez),
--and no more than REZ_MOST less all the rez of the team; 0 for a lab without rez, or that still owes its first builders
--(LabsTM:RezWaits). Of the team (no lab): the most of its
--labs that are ready
function MilitaryTM:RezLack(rec)
	local labstm = self.ai.labstm
	if not rec then
		local most = 0
		for _, LAB in pairs(labstm:Labs()) do
			if LAB.ready then
				most = math.max(most, self:RezLack(LAB))
			end
		end
		return most
	end
	local defId = labstm:Builder(rec.UNIT.defId, "rez")
	if not defId or labstm:RezWaits(rec) then
		return 0
	end
	local mtype = self.ai.armygm.DEFS[defId].mtype
	local team = REZ_MOST - self.ai.alliesam:Alive(self.teamId, "rez") - labstm:Queued("rez")
	return math.min(self:RezWant(mtype) - labstm:Rez(mtype), team)
end

--the options of the FIGHT of a rez at x, z: ALT (resurrect) or not, and why (layer, excess, threat, energy, on)
function MilitaryTM:RezAlt(support, x, z)
	local economytm = self.ai.economytm
	if not support.UNIT.canResurrect then --a layer of mines: with ALT it would leave what can be resurrected
		return false, "layer"
	elseif economytm:Now("metal", "excess") > 0 then
		return true, "excess"
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if i and self.ai.enemyam:ThreatFor(support.UNIT, i) > 0 then
		return false, "threat"
	elseif economytm:EnergyShort() then
		return false, "energy"
	end
	return true, "on"
end

function MilitaryTM:groundOurs() --the metal and the energy of the objects of the map in the cells ours or contested now
	local ecoam, controlam = self.ai.ecoam, self.ai.controlam
	local oursMetal, oursEnergy = 0, 0
	for i = 1, self.ai.gridgm.gridArea do
		local metal, energy = ecoam:Ground(i)
		if metal > 0 or energy > 0 then
			local territory = controlam:TerritoryAt("G", i)
			if territory == "ours" or territory == "contested" then
				oursMetal, oursEnergy = oursMetal + metal, oursEnergy + energy
			end
		end
	end
	return oursMetal, oursEnergy
end

--the line rez of the black box (planEnd, every minute): the rez alive (the layers too) and wanted (RezWant of the
--networks of the rez of our labs), by the why of their last ALT, the metal in the wrecks of the map (EcoAM), the FIGHTs
--given since the last line and the metal resurrected since the start; order 59: the rez that reclaims (0 or 1) and its
--RECLAIMs given since the last line (what it reclaimed the engine does not tell); order 95: heals, the wounded of the
--line taken since the start; order 153: map_, of all the map, and ours_ (groundOurs)
function MilitaryTM:RezText()
	local WHY = self.REZ_WHY
	for why in pairs(WHY) do
		WHY[why] = 0
	end
	local alive = 0
	for _, support in ipairs(self.SUPPORTS) do
		if support.rez then
			alive = alive + 1
			local why = support.rezWhy or "none"
			WHY[why] = (WHY[why] or 0) + 1
		end
	end
	local want, MTYPES = 0, {}
	local labstm, DEFS = self.ai.labstm, self.ai.armygm.DEFS
	for _, LAB in pairs(labstm:Labs()) do
		local defId = labstm:Builder(LAB.UNIT.defId, "rez")
		local mtype = defId and DEFS[defId].mtype
		if mtype and not MTYPES[mtype] then
			MTYPES[mtype] = true
			want = want + self:RezWant(mtype)
		end
	end
	local rez, reclaim = self.ai.ecoam:WreckMetal()
	local mapMetal, mapEnergy = self.ai.ecoam:GroundSum()
	local oursMetal, oursEnergy = self:groundOurs()
	local counts = self.counts
	local fights, reclaims = counts.rezFights - self.rezFightsLine, counts.reclaims - self.reclaimsLine
	self.rezFightsLine, self.reclaimsLine = counts.rezFights, counts.reclaims
	return string.format(
		"alive=%d want=%d on=%d excess=%d threat=%d energy=%d layer=%d none=%d wreck_rez=%d wreck_reclaim=%d fights=%d resurrected=%d reclaimer=%d reclaims=%d heals=%d map_metal=%d map_energy=%d ours_metal=%d ours_energy=%d",
		alive,
		want,
		WHY.on or 0,
		WHY.excess or 0,
		WHY.threat or 0,
		WHY.energy or 0,
		WHY.layer or 0,
		WHY.none or 0,
		rez,
		reclaim,
		fights,
		self.rezMetal,
		self:Reclaimer() and 1 or 0,
		reclaims,
		counts.rezHeals,
		mapMetal,
		mapEnergy,
		oursMetal,
		oursEnergy
	)
end

--a unit of ours whose builder is a rez of ours was resurrected (black box only): its metal
function MilitaryTM:UnitCreated(unit, unitDefId, teamId, builderId)
	if not DebugGM.BLACKBOX or teamId ~= self.teamId or not builderId then
		return
	end
	local DEFS = self.ai.armygm.DEFS
	local BUILDER = DEFS[Spring.GetUnitDefID(builderId) or 0] ---@type table?
	if BUILDER and BUILDER.canResurrect and Spring.GetUnitTeam(builderId) == self.teamId then
		self.rezMetal = self.rezMetal + (DEFS[unitDefId].metalCost or 0)
	end
end

--the cell of wrecks of the rez (support): its own while it is good, else the good one closest to the base centre that no
--other rez of ours has and that is not the one it left idle (rezLeft); nil if none, or without a base. Good: metal in the
--wrecks (EcoAM:Wrecks), no threat for it (EnemyAM), reached from where it is (MapGM), in our territory or contested
--(ControlAM, G; order 34, pandaro: the rez work from the back line toward the front), not beyond the line for a rez
--(order 90: TacticTM:Beyond; an engineer goes by the rules of the builders)
function MilitaryTM:RezCell(support)
	local x, z = support:Position()
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if not x or not baseX then
		return nil
	end
	local own = support.rezCell
	if own and own ~= support.rezLeft and self:rezCellGood(support, own, x, z) then
		return own
	end
	local CELLS, best, least = self.ai.gridgm.CELLS, nil, math.huge ---@type table[], integer?, number
	for i = 1, self.ai.gridgm.gridArea do
		local POS = CELLS[i].POS
		local far = Toolbox.DistanceSquared(POS.x, POS.z, baseX, baseZ)
		local free = far < least and i ~= support.rezLeft
		if free and self:rezCellGood(support, i, x, z) and not self:rezCellTaken(support, i) then
			best, least = i, far
		end
	end
	return best
end

function MilitaryTM:rezCellGood(support, i, x, z)
	local territory = self.ai.controlam:TerritoryAt("G", i)
	if territory ~= "ours" and territory ~= "contested" then
		return false
	end
	local rez, reclaim = self.ai.ecoam:Wrecks(i)
	if rez + reclaim <= 0 or self.ai.enemyam:ThreatFor(support.UNIT, i) > 0 then
		return false
	end
	local POS = self.ai.gridgm.CELLS[i].POS
	if support.rez and self.ai.tactictm:Beyond(POS.x, POS.z) then
		return false
	end
	return self.ai.mapgm:Reachable(support.UNIT.mtype, x, z, POS.x, POS.z)
end

function MilitaryTM:rezCellTaken(support, i) --another rez of ours has the cell, or an engineer (order 60)
	for _, OTHER in ipairs(self.SUPPORTS) do
		if OTHER ~= support and OTHER.rezCell == i then
			return true
		end
	end
	for _, OTHER in ipairs(self.ai.builderstm.LIST) do
		if OTHER ~= support and OTHER.rezCell == i then
			return true
		end
	end
	return false
end

function MilitaryTM.RezOptions(alt) --the options of the FIGHT: ALT or none
	return alt and CMD_OPT_ALT or 0
end

LabsTM.AddInput("rezLack", function(labstm, rec) --the rez that the lab lacks (RezLack)
	return labstm.ai.militarytm:RezLack(rec)
end, true)

LabsTM.AddOption({
	name = "batch:rez",
	family = "batch",
	type = "rez",
	CONSIDERATIONS = {
		{ input = "rezLack", curve = "linear", from = 0, to = 1 },
	},
})
