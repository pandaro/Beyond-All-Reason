--what each way of moving can take of the map and what it has not taken (order 149 bis, pandaro), methods of FrontsAM: the black box only,
--no choice reads it. It is a measure, to know what a lab chosen by the areas would be worth. The spots due are the ones closer to
--the middle of our bases than to the middle of theirs. A class reaches a spot if it is on the ground of the bases of the
--alliance: on the component of a base, or, where it does not stand on a base (the ships), on one of the cells within
--Toolbox.BASE_REACH of it

local CLASSES = { "bot", "veh", "spider", "amp", "hov", "shp" } ---@type string[]
local COMPONENTS = {} ---@type integer[] of MapGM:ComponentsIn, reused

--the components of mtype by the bases alive of the alliance
function FrontsAM:areaComponents(mtype)
	local FOUND, mapgm, grid, alliesam = {}, self.ai.mapgm, self.ai.gridgm, self.ai.alliesam ---@type table<integer, boolean>, table, table, table
	for team in pairs(alliesam.STARTS) do
		local x, z = alliesam:Base(team)
		local component = x and not alliesam.DEAD[team] and mapgm:ComponentAt(mtype, x, z) or -1
		if component > 0 then
			FOUND[component] = true
		elseif component == 0 then
			for i = 1, grid.gridArea do
				local POS = grid.CELLS[i].POS
				if Toolbox.DistanceSquared(POS.x, POS.z, x, z) <= Toolbox.BASE_REACH * Toolbox.BASE_REACH then
					for n = 1, 2 * mapgm:ComponentsIn(mtype, i, COMPONENTS), 2 do
						FOUND[COMPONENTS[n]] = true
					end
				end
			end
		end
	end
	return FOUND
end

function FrontsAM:areasOf(enemyX, enemyZ) --AREA_DUE, by spot, and AREA_REACH and AREA_COMPONENTS, by class
	local mapgm = self.ai.mapgm
	local baseX, baseZ = self.ai.alliesam:MiddleBase()
	self.AREA_DUE, self.AREA_REACH, self.AREA_COMPONENTS = {}, {}, {}
	for n, spot in ipairs(mapgm.METALS) do
		self.AREA_DUE[n] = Toolbox.DistanceSquared(spot.x, spot.z, baseX, baseZ)
			< Toolbox.DistanceSquared(spot.x, spot.z, enemyX, enemyZ)
	end
	for _, mtype in ipairs(CLASSES) do
		local FOUND, REACH = mapgm.CLASSES[mtype] and self:areaComponents(mtype) or {}, {}
		for n, spot in ipairs(next(FOUND) and mapgm.METALS or {}) do
			REACH[n] = FOUND[mapgm:ComponentAt(mtype, spot.x, spot.z)] == true
		end
		self.AREA_REACH[mtype], self.AREA_COMPONENTS[mtype] = REACH, FOUND
	end
end

--the metal of the army of the alliance by mtype, and the part of it on a component where no known building of the enemy is
function FrontsAM:areaArmy()
	local ai, ARMY, STUCK, THERE = self.ai, {}, {}, {} ---@type table, table<string, number>, table<string, number>, table<string, table<integer, boolean>>
	for _, CARD in ipairs(ai.alliesam.ALL) do
		local UNIT = CARD.UNIT
		if CARD.finished and not CARD.dead and FrontsAM.IsArmy(UNIT) and UNIT.mtype then
			local mtype = UNIT.mtype
			local ON = THERE[mtype]
			if not ON then
				ON = {}
				THERE[mtype] = ON
				for _, BUILDING in pairs(ai.enemyam.STATICS) do
					ON[ai.mapgm:ComponentAt(mtype, BUILDING.POS.x, BUILDING.POS.z)] = true
				end
			end
			local x, _, z = Spring.GetUnitPosition(CARD.id)
			local component = x and ai.mapgm:ComponentAt(mtype, x, z) or 0
			ARMY[mtype] = (ARMY[mtype] or 0) + UNIT.metalCost
			STUCK[mtype] = (STUCK[mtype] or 0) + (component > 0 and not ON[component] and next(ON) and UNIT.metalCost or 0)
		end
	end
	return ARMY, STUCK
end

--every five minutes: "[SGO bb] <frame> <team> areas minute=10 spots=80 due=40 held=25 lack=15 bot=60:32:9:0.70 veh=... spider=...
--amp=... hov=... shp=... army=bot:3000,veh:1200 stuck=bot:0,veh:0 lackout=3 best=hov bestlack=3": the spots, the ones due, the ones due that
--we hold and the ones we do not; of each class the spots it reaches, the ones due, the ones due that we lack, and the part of the metal of the
--known buildings of the enemy that is where it gets; the metal of our army by class, and of who can get to no known building of the enemy; the
--spots due and lacking where no class of our army gets, the class that would get to most of them, and to how many
function FrontsAM:AreasLook(team, minute, frame)
	local wayX, _, enemyX, enemyZ = self.ai.controlam:EnemyWay()
	if not wayX or minute % 5 ~= 0 or minute == self.areaMinute then
		return
	end
	self.areaMinute = minute
	self:areasOf(enemyX, enemyZ)
	local ai, DUE = self.ai, self.AREA_DUE
	local ARMY, STUCK = self:areaArmy()
	local due, held, lack, lackout, LACK = 0, 0, 0, 0, {} ---@type integer, integer, integer, integer, table<integer, boolean>
	for n, spot in ipairs(ai.mapgm.METALS) do
		if DUE[n] then
			local state = ai.ecoam:SpotState(spot)
			local ours = state == "ours" or state == "ally"
			due, held, lack = due + 1, held + (ours and 1 or 0), lack + (ours and 0 or 1)
			LACK[n] = not ours
		end
	end
	local OUT, count = {}, 0
	for n in pairs(LACK) do
		local out = LACK[n]
		for mtype, metal in pairs(ARMY) do
			out = out and not (metal > 0 and self.AREA_REACH[mtype] and self.AREA_REACH[mtype][n])
		end
		OUT[n], lackout = out, lackout + (out and 1 or 0)
	end
	local PARTS, best, most = {}, "-", 0 ---@type string[], string, integer
	for _, mtype in ipairs(CLASSES) do
		local REACH, all, ofDue, ofLack, ofOut = self.AREA_REACH[mtype], 0, 0, 0, 0
		for n = 1, #ai.mapgm.METALS do
			if REACH[n] then
				all, ofDue = all + 1, ofDue + (DUE[n] and 1 or 0)
				ofLack, ofOut = ofLack + (LACK[n] and 1 or 0), ofOut + (OUT[n] and 1 or 0)
			end
		end
		if ofOut > most then
			best, most = mtype, ofOut
		end
		local there, metal = 0, 0
		for _, BUILDING in pairs(ai.enemyam.STATICS) do
			local component = ai.mapgm:ComponentAt(mtype, BUILDING.POS.x, BUILDING.POS.z)
			metal = metal + BUILDING.UNIT.metalCost
			there = there + (self.AREA_COMPONENTS[mtype][component] and BUILDING.UNIT.metalCost or 0)
		end
		count = count + 1
		PARTS[count] = string.format("%s=%d:%d:%d:%.2f", mtype, all, ofDue, ofLack, metal > 0 and there / metal or -1)
	end
	local text = "minute=%d spots=%d due=%d held=%d lack=%d %s army=%s stuck=%s lackout=%d best=%s bestlack=%d"
	text = string.format(
		text,
		minute,
		#ai.mapgm.METALS,
		due,
		held,
		lack,
		table.concat(PARTS, " "),
		self.areaText(ARMY),
		self.areaText(STUCK),
		lackout,
		best,
		most
	)
	DebugGM.BB(frame, team, "areas", text)
end

function FrontsAM.areaText(METAL) --"bot:3000,veh:1200", by name; - with none
	local PARTS = {} ---@type string[]
	for mtype, metal in pairs(METAL) do
		PARTS[#PARTS + 1] = string.format("%s:%d", mtype, metal)
	end
	table.sort(PARTS)
	return #PARTS > 0 and table.concat(PARTS, ",") or "-"
end
