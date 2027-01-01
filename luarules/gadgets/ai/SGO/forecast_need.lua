--how much metal of raiders the leaks of our section will ask for (order 150, pandaro), methods of ForecastTM. Every leak of our
--section counts for what it was worth when it started (LEAK.born). The forecast is the most of the leaks open now and half of
--the sum of the mean of the leaks so far and of the biggest one. RaiderTM makes its quota of it (guardWants).
--The correction, that only the black box tells (order 151, pandaro): at every finished minute, the most metal of leaks open together in it, without the two raiders that are always
--there, over the forecast at its start, half with the correction before (Corrected), never under 1. Worked out with
--RaiderTM.LEAK_QUOTA, with RAIDS for the leaks open, and for the black box: a line leakneed a minute

function ForecastTM:initNeed()
	self.NEED = {
		count = 0, ---@type integer the leaks of our section so far
		sum = 0, ---@type number their metal
		most = 0, ---@type number that of the biggest
		open = 0, ---@type number that of the ones open now
		fix = 1, ---@type number the correction, for the black box
		lost = 0, ---@type number the metal that they destroyed in this minute, with the black box
		start = nil, ---@type integer? the frame this minute started at; nil before the first turn
		--what was foretold at the start of this minute, and the most of it: peak, the most open together, and the raiders then
		forecast = 0, ---@type number
		pair = 0, ---@type number
		quota = 0, ---@type number
		metal = 0, ---@type number
		making = 0, ---@type number
		peak = 0, ---@type number
		had = 0, ---@type number
	}
end

function ForecastTM:LeakForecast() --the metal of the leaks to come in our section, and of the ones open now
	local NEED = self.NEED
	local mean = NEED.count > 0 and NEED.sum / NEED.count or 0
	return math.max(NEED.open, (mean + NEED.most) / 2), NEED.open
end

--at every turn of RaiderTM, once the leaks are looked at
function ForecastTM:NeedTurn(frame)
	local raidertm, tactictm, NEED = self.ai.raidertm, self.ai.tactictm, self.NEED
	if not (raidertm.RAIDS or raidertm.LEAK_QUOTA or DebugGM.BLACKBOX) then
		return
	end
	local open = 0
	for _, LEAK in ipairs(tactictm.LEAKS) do
		if tactictm:InPart(LEAK.blobX, LEAK.blobZ) then
			open = open + LEAK.born
			if not LEAK.ours then --the first time it is in our section
				LEAK.ours = true
				NEED.count, NEED.sum, NEED.most = NEED.count + 1, NEED.sum + LEAK.born, math.max(NEED.most, LEAK.born)
			end
		end
		self:leakTolls(LEAK)
	end
	NEED.open = open
	if NEED.start and frame >= NEED.start + Toolbox.MINUTE then
		self:needMinute(frame)
		NEED.start = nil
	end
	if not NEED.start then
		NEED.start, NEED.lost, NEED.peak, NEED.had = frame, 0, 0, (raidertm:RaidersAlive())
		NEED.forecast, NEED.pair, NEED.quota = self:LeakForecast(), raidertm:Pair(), raidertm:ForecastQuota()
		NEED.metal, NEED.making = NEED.had, (self.ai.labstm:RaidersMade())
	end
	if open > NEED.peak then
		NEED.peak, NEED.had = open, (raidertm:RaidersAlive())
	end
end

function ForecastTM:leakTolls(LEAK) --the black box: what a leak that was of our section destroyed since it was last asked
	if DebugGM.BLACKBOX and LEAK.ours then
		local _, metal = self.ai.tactictm:leakDestroyed(LEAK)
		self.NEED.lost, LEAK.told = self.NEED.lost + metal - (LEAK.told or 0), metal
	end
end

--a minute is over: the correction, and "[SGO bb] <frame> <team> leakneed forecast=430 fix=1.20 pair=108 quota=538 metal=540
--making=54 need=700 had=594 enough=no alive=no over=-162 aliveover=-106 lost=310 newfix=1.28 leaks=7 mean=160 most=700 income=218
--used=yes": what was foretold at its start, the correction (the quota is without it), the two raiders, the quota, the metal of the raiders alive and of the ones made
--then; the most metal of leaks open together in it and of the raiders alive at that moment; if the quota and if those were
--enough, and what was over (under 0: short); the metal that the leaks destroyed in it; the correction of now, the leaks so
--far, their mean and the biggest; the quota by the income of now (RaiderTM:incomeWants); if the quota of the game is the forecast
function ForecastTM:needMinute(frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local NEED, raidertm = self.NEED, self.ai.raidertm
	local before = NEED.fix
	if NEED.forecast > 0 then
		NEED.fix = math.max(1, ForecastTM.Corrected(before, math.max(0, NEED.peak - NEED.pair) / NEED.forecast))
	end
	local text = "forecast=%d fix=%.2f pair=%d quota=%d metal=%d making=%d need=%d had=%d enough=%s alive=%s over=%d"
		.. " aliveover=%d lost=%d newfix=%.2f leaks=%d mean=%d most=%d income=%d used=%s"
	text = string.format(
		text,
		NEED.forecast,
		before,
		NEED.pair,
		NEED.quota,
		NEED.metal,
		NEED.making,
		NEED.peak,
		NEED.had,
		NEED.quota >= NEED.peak and "yes" or "no",
		NEED.had >= NEED.peak and "yes" or "no",
		NEED.quota - NEED.peak,
		NEED.had - NEED.peak,
		NEED.lost,
		NEED.fix,
		NEED.count,
		NEED.count > 0 and NEED.sum / NEED.count or 0,
		NEED.most,
		(raidertm:incomeWants()),
		raidertm.LEAK_QUOTA and "yes" or "no"
	)
	DebugGM.BB(frame, self.teamId, "leakneed", text)
end
