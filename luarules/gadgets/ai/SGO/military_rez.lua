--the rez of MilitaryTM (order 30, the user, 10 and 14 December 2026): the rez and the layers of mines (LotsGM: the
--purpose rez; a squad of vehicles takes the layers, one of bots the rez) are always with the army, never free on the
--fields of battle. A rez is a support of a squad (squads_supports.lua): it follows the closest active squad of its
--network, with one order, FIGHT, behind it (SquadsTM:rezFight); the engine repairs, then resurrects (only with ALT), then
--reclaims (with ALT only what cannot be resurrected). It is not in the force of the squad; with the squad not active
--(it retreats) it goes to the rally point first. The layers lay no mine for now: they repair and reclaim the same way.
--How many (RezWant, for the option batch:rez of TacticTM): of every network, one for every squad with units at least,
--and one every REZ_EVERY units of its squads, REZ_EVERY from REZ_EVERY_FEW (few wrecks, tight economy) to REZ_EVERY_MANY
--(many wrecks, rich economy); REZ_MOST at most for the team. The situation s, from 0 to 1, is the simplest curve of the
--two numbers: the average of min(1, the metal in the wrecks of the map / WRECKS_FULL) (EcoAM:WreckMetal, both kinds)
--and min(1, our income of metal / INCOME_FULL) (EconomyTM); REZ_EVERY = REZ_EVERY_FEW - (REZ_EVERY_FEW - REZ_EVERY_MANY) * s.
--ALT (RezAlt; never for a layer of mines, that does not resurrect): on with the metal in overflow; else off where the threat for the rez is not 0 (ThreatAM), with the
--energy short (EconomyTM:EnergyShort) or while an urgent building is not funded (EconomyTM:Blocked); else on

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

--the rez wanted for the network mtype: one for every squad with units of it, and one every REZ_EVERY of their units;
--REZ_MOST at most
function MilitaryTM:RezWant(mtype)
	local squads, units = 0, 0
	for _, SQUAD in ipairs(self.SQUADS) do
		if SQUAD.mtype == mtype and not SQUAD.gone and #SQUAD.MEMBERS > 0 then
			squads, units = squads + 1, units + #SQUAD.MEMBERS
		end
	end
	local every = REZ_EVERY_FEW - (REZ_EVERY_FEW - REZ_EVERY_MANY) * self:RezSituation()
	return math.min(REZ_MOST, math.max(squads, math.floor(units / every)))
end

--the rez that the lab (rec) lacks: of the network of the rez it makes, the wanted less the ones there (LabsTM:Rez),
--and no more than REZ_MOST less all the rez of the team; 0 for a lab without rez. Of the team (no lab): the most of its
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
	local defId = self.ai.compositiontm:Builder(rec.UNIT.defId, "rez")
	if not defId then
		return 0
	end
	local mtype = self.ai.armygm.DEFS[defId].mtype
	local team = REZ_MOST - labstm:Alive("rez") - labstm:Queued("rez")
	return math.min(self:RezWant(mtype) - labstm:Rez(mtype), team)
end

--the options of the FIGHT of a rez at x, z: ALT (resurrect) or not
function MilitaryTM:RezAlt(support, x, z)
	local economytm = self.ai.economytm
	if not support.UNIT.canResurrect then --a layer of mines: with ALT it would leave what can be resurrected
		return false
	elseif economytm:Now("metal", "excess") > 0 then
		return true
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if i and self.ai.threatam:ThreatFor(support.UNIT, i) > 0 then
		return false
	end
	return not (economytm:EnergyShort() or economytm:Blocked())
end

function MilitaryTM.RezOptions(alt) --the options of the FIGHT: ALT or none
	return alt and CMD_OPT_ALT or 0
end

TacticTM.AddInput("rezLack", function(tactic, rec) --the rez that the lab lacks (RezLack)
	return tactic.ai.militarytm:RezLack(rec)
end, true)

TacticTM.AddOption({
	name = "batch:rez",
	family = "batch",
	type = "rez",
	CONSIDERATIONS = {
		{ input = "rezLack", curve = "linear", from = 0, to = 1 },
	},
})
