shard_include("toolbox")
shard_include("debug_gm")

--the place that a builder goes to, before it goes (order 146, 5, pandaro), methods of BuildersTM: the black box only, no
--choice reads it. At every order for an extractor (job seemex too), a geothermal, or a tower out of the base
--(Toolbox.BASE_REACH, as AlliesAM), a line placelook: the metal that the alliance lost there lately (DamageAM:LostAt),
--the traffic of the enemy (StaticAM), what may fire there now, and the same losses on the cells of the road there.
--The road is the one that ControlAM:SafeRoad has just found for the order: safe, with no threat; least, the one of who
--flees; short, the shortest, with no threat already, where the order goes straight; line, the straight line, with
--no road to take from it

local spGetGameFrame = Spring.GetGameFrame

function BuildersTM:initForecast()
	self.CROSSED = {} ---@type table<integer, integer?> the cells on the road of the last look (crossed)
	self.looked = 0 ---@type integer how many looks so far
end

--on the way from x, z to toX, toZ, looked at every half cell as ControlAM:roadThreat: the cells not crossed before in this
--look are added to SUM: cells, lost, the worst of them and its cell; and the length
function BuildersTM:crossed(SUM, x, z, toX, toZ)
	local grid, damageam = self.ai.gridgm, self.ai.damageam
	local length = Toolbox.Distance(x, z, toX, toZ)
	SUM.length = SUM.length + length
	local steps = math.max(1, math.ceil(length / grid.gridSizeHalf))
	for s = 0, steps do
		local i = grid:RawPosToIndex(x + (toX - x) * s / steps, z + (toZ - z) * s / steps)
		if i and self.CROSSED[i] ~= self.looked then
			self.CROSSED[i] = self.looked
			local lost = damageam:LostAt(i)
			SUM.cells, SUM.lost = SUM.cells + 1, SUM.lost + lost
			if lost > SUM.worst then
				SUM.worst, SUM.worstCell = lost, i
			end
		end
	end
end

--"[SGO bb] <frame> <team> placelook unit=20 by=armck job=mex def=armmex cell=212 x=1000 z=700 base=2100 lostcell=40 lostnear=90
--traffic=0.3 trafficnear=0.5 tower=0 mobile=120 foes=130 ours=0 road=safe roadlost=60 worst=40 worstcell=198 cells=9
--length=2200 secs=48.1": of the builder unit the order for def at x, z; base: elmos from the middle of the base (-1 not
--known); the losses in the cell and with the ones around it; the traffic there and the most of the cells around; the
--threat of the enemy towers and of the mobile ones for the builder (EnemyAM:ThreatParts), the enemy that may fire there
--and ours (ControlAM:MetalAt: ours 0 with none of theirs); of the road (see the top), from where the builder stands: the losses on
--its cells, the most of a cell and which (-1 none), how many cells, elmos and seconds at its speed (-1 with no speed).
--From BuildersB:order, that gives its free exit (nil: none) and its road: safe and turns as it has them
function BuildersTM:placeLook(builder, x, z, freeX, freeZ, safe, turns)
	local ai = self.ai
	local toX, toZ, damageam = builder.x, builder.z, ai.damageam ---@type number, number, table?
	local DEF, UNIT = ai.armygm.DEFS[builder.defID], builder.UNIT ---@type table?, table
	local i = ai.gridgm:RawPosToIndex(toX, toZ)
	if not DEF or not i or not damageam then --none in some specs
		return
	end
	local baseX, baseZ = ai.alliesam:Base(self.teamId)
	local base = baseX and Toolbox.Distance(toX, toZ, baseX, baseZ) or -1
	local extractor = DEF.category == "mex" or DEF.category == "geo"
	if not extractor and not (StaticTM.IsTower(DEF) and base > Toolbox.BASE_REACH) then
		return
	end
	local ROAD, road = ai.controlam.ROAD, "line"
	if turns > 0 then
		road = safe and "safe" or "least"
	elseif safe == 0 and #ROAD > 0 then
		road, turns = "short", #ROAD / 2
	end
	self.looked = self.looked + 1
	local SUM = { cells = 0, lost = 0, worst = 0, worstCell = -1, length = 0 }
	local lastX, lastZ = x, z
	if freeX then
		self:crossed(SUM, lastX, lastZ, freeX, freeZ)
		lastX, lastZ = freeX, freeZ
	end
	for k = 1, turns - 1 do --the last turn is the place
		self:crossed(SUM, lastX, lastZ, ROAD[2 * k - 1], ROAD[2 * k])
		lastX, lastZ = ROAD[2 * k - 1], ROAD[2 * k]
	end
	self:crossed(SUM, lastX, lastZ, toX, toZ)
	local traffic = ai.staticam:Traffic(i)
	local most = traffic
	for _, j in ipairs(ai.gridgm.NEIGHBOURS[i]) do
		most = math.max(most, ai.staticam:Traffic(j))
	end
	local tower, mobile = ai.enemyam:ThreatParts(UNIT, i)
	local foes, ours = ai.controlam:MetalAt(toX, toZ)
	local text = "unit=%d by=%s job=%s def=%s cell=%d x=%d z=%d base=%d lostcell=%d lostnear=%d traffic=%.1f trafficnear=%.1f"
		.. " tower=%d mobile=%d foes=%d ours=%d road=%s roadlost=%d worst=%d worstcell=%d cells=%d length=%d secs=%.1f"
	text = string.format(
		text,
		builder.id,
		UNIT.name,
		builder.job,
		DEF.name,
		i,
		toX,
		toZ,
		base,
		damageam:LostAt(i),
		damageam:LostNear(i),
		traffic,
		most,
		tower,
		mobile,
		foes,
		ours,
		road,
		SUM.lost,
		SUM.worst,
		SUM.worstCell,
		SUM.cells,
		SUM.length,
		UNIT.speed > 0 and SUM.length / UNIT.speed or -1
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "placelook", text)
end
