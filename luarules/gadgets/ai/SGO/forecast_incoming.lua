--the enemy groups that come to our line, foretold (order 146, 6, pandaro), methods of ForecastTM: the black box only, no choice
--reads it. A group is a blob of the ground of EnemyAM that hits the ground. It comes when it is ahead of the line and, at
--its velocity of now, crosses our section of it, at two turns of the army in a row and closer at the second: its trip
--starts, if it is not on our line already (onOurLine: it would arrive at once), a line incoming event=start, with where and when it gets there, what we have there by then and whether we
--hold by the count of the line (TacticTM:fallenLook: ControlAM:LocalRatio over holdAt). It ends, a line event=end, when the group:
--  arrive: is behind the line, or a cell from a cell of our section, its radius less;
--  back: goes away, a cell farther from the line than it had come;
--  joined, gone: is no more, with another group on its last cell or with none; noline: there is no line of ours.
--A group is taken as one unit (order 148, pandaro): from its centre, in the direction of its velocity, at the speed halfway
--from that of its velocity and that of the fastest unit seen in it (EnemyAM:Speed). How long it takes is counted again at every
--turn of the trip (foretell): at its end, what was foretold AGES seconds before. Beside it the seconds till its edge is
--there, as at its arrival, not its centre (edgeReach; order 149, pandaro)
--A group is believed (order 149 bis, pandaro) from the first turn when it has been coming for at least as long as its edge still
--needs to be there: the line comes, at the end of the trip, tells whether that is better than believing every one at its start.
--The same group again only once it has been as far from the line as at the start of its trip.
--The line of TacticTM is read as it is: asking for it (Line, Ahead) may make it again

local NONE = {} ---@type table[]
local AGES = { 15, 30 } ---@type integer[] seconds before the end (pandaro)

function ForecastTM:initIncoming()
	self.TRIPS = {} ---@type table<integer, table?> blob id of a group -> its trip, or what is known before it and after it
	self.tripTurn = 0 ---@type integer
end

--where who is at x, z with the velocity vx, vz crosses our section of the line, and after how many seconds; nil if it does not
function ForecastTM:crossing(x, z, vx, vz)
	local tactictm = self.ai.tactictm
	local LX, LZ, first, atX, atZ = tactictm.LINE_X, tactictm.LINE_Z, math.huge, nil, nil
	for n = 1, tactictm.lineCount - 1 do
		local alongX, alongZ, fromX, fromZ = LX[n + 1] - LX[n], LZ[n + 1] - LZ[n], LX[n] - x, LZ[n] - z
		local cross = vx * alongZ - vz * alongX --0: along it
		local t = cross ~= 0 and (fromX * alongZ - fromZ * alongX) / cross or -1
		local s = cross ~= 0 and (fromX * vz - fromZ * vx) / cross or -1
		if t > 0 and t < first and s >= 0 and s <= 1 then
			local crossX, crossZ = x + vx * t, z + vz * t
			local across = crossZ * tactictm.cutWayX - crossX * tactictm.cutWayZ
			if across >= tactictm.cutLow and across <= tactictm.cutHigh then
				first, atX, atZ = t, crossX, crossZ
			end
		end
	end
	return atX, atZ, first
end

function ForecastTM:edgeReach(BLOB) --elmos: a group whose centre is this far from the line is on it
	return BLOB.radius + self.ai.gridgm.gridSize
end

--of a trip, at a turn: the seconds to the line, with the speed of its velocity alone, and of its edge (-1: it does not cross
--it now), in TOLD, the last one first in time
function ForecastTM:foretell(BLOB, TRIP, seconds, frame)
	local mean = Toolbox.Distance(0, 0, BLOB.VELOCITY.x, BLOB.VELOCITY.z)
	TRIP.pace = (mean + math.max(mean, self.ai.enemyam:Speed(BLOB))) / 2
	local told = seconds >= 0 and mean > 0
	TRIP.TOLD[#TRIP.TOLD + 1] = {
		frame = frame,
		seconds = told and seconds * mean / TRIP.pace or -1,
		mean = told and seconds or -1,
		edge = told and math.max(0, seconds * mean - self:edgeReach(BLOB)) / TRIP.pace or -1,
	}
	local edge = TRIP.TOLD[#TRIP.TOLD].edge
	if not TRIP.SURE and edge >= 0 and (frame - TRIP.since) / Toolbox.SECOND >= edge then
		TRIP.SURE = { frame = frame, edge = edge, metal = BLOB.metal }
	end
end

function ForecastTM:onOurLine(BLOB, ahead) --see arrive at the top
	if ahead <= 0 then
		return true
	end
	local tactictm = self.ai.tactictm
	local POS, reach = BLOB.POS, self:edgeReach(BLOB)
	for n = 1, tactictm.frontCount do
		if Toolbox.DistanceSquared(POS.x, POS.z, tactictm.FRONT_X[n], tactictm.FRONT_Z[n]) <= reach * reach then
			return true
		end
	end
	return false
end

--at the end of the turn of the army (TacticTM:armyTurn)
function ForecastTM:IncomingTurn(frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local TRIPS, grid, turn = self.TRIPS, self.ai.gridgm, self.tripTurn + 1
	local tactictm = self.ai.tactictm
	self.tripTurn = turn
	local noLine = tactictm.frontCount == 0
	for _, BLOB in ipairs(noLine and NONE or self.ai.enemyam:Blobs("G")) do
		local POS, VELOCITY = BLOB.POS, BLOB.VELOCITY
		if EnemyAM.BlobThreat(BLOB, "G") > 0 and tactictm:OnFront(POS.x, POS.z) then
			local TRIP = TRIPS[BLOB.id] or { state = "far", farthest = 0 }
			TRIPS[BLOB.id] = TRIP
			local ahead = tactictm:aheadOfLine(POS.x, POS.z)
			TRIP.turn, TRIP.cell = turn, grid:RawPosToIndex(POS.x, POS.z) or -1
			TRIP.x, TRIP.z, TRIP.metal = POS.x, POS.z, BLOB.metal
			if TRIP.state == "coming" then
				local away = VELOCITY.x * tactictm.wayX + VELOCITY.z * tactictm.wayZ > 0
				TRIP.least = math.min(TRIP.least, ahead)
				if self:onOurLine(BLOB, ahead) then
					self:tripEnd(BLOB.id, TRIP, "arrive", frame)
				elseif away and ahead > TRIP.least + grid.gridSize then
					self:tripEnd(BLOB.id, TRIP, "back", frame)
				else
					local toX, _, seconds = self:crossing(POS.x, POS.z, VELOCITY.x, VELOCITY.z)
					self:foretell(BLOB, TRIP, toX and seconds or -1, frame)
				end
			elseif ahead > 0 and ahead >= TRIP.farthest then
				local toX, toZ, seconds = nil, nil, 0 ---@type number?, number?, number
				if not self:onOurLine(BLOB, ahead) then
					toX, toZ, seconds = self:crossing(POS.x, POS.z, VELOCITY.x, VELOCITY.z)
				end
				if toX and TRIP.state ~= "seen" then
					TRIP.since = frame --of its coming
				end
				if toX and TRIP.state == "seen" and ahead < TRIP.last then
					self:tripStart(BLOB, TRIP, ahead, toX, toZ, seconds, frame)
				else
					TRIP.state = toX and "seen" or "far"
				end
			end
			TRIP.last = ahead
		end
	end
	for id, TRIP in pairs(TRIPS) do
		if TRIP.turn ~= turn then
			if TRIP.state == "coming" then
				local joined = not noLine and self.ai.enemyam:BlobAt("G", TRIP.cell)
				self:tripEnd(id, TRIP, noLine and "noline" or joined and "joined" or "gone", frame)
			end
			TRIPS[id] = nil
		end
	end
end

--"[SGO bb] <frame> <team> incoming event=start group=812 metal=1500 threat=1400 units=9 fromcell=212 cell=198 x=3000 z=2500
--secs=24.0 meansecs=30.0 ahead=1300 speed=55 pace=69 state=line ours=2000 intime=1500 theirs=1600 ratio=1.25 holdratio=0.80 holds=yes edgesecs=17.2": the group (the id of its
--blob), its metal, what of it hits the ground and its units (seen, or guessed), its cell; the cell and the
--place where it crosses the line and after how many seconds, and with the speed of its velocity alone; how far ahead of the
--line it is, elmos, that speed and the one it is taken to go at; the state of the army (TacticTM:State); there, after those seconds, ours, theirs and their ratio as the line counts them (99 at
--most), and of our army the metal that gets there by then; holdRatio there and if the ratio is not under it; after how
--many seconds its edge is there
function ForecastTM:tripStart(BLOB, TRIP, ahead, toX, toZ, seconds, frame)
	local grid, ARMY = self.ai.gridgm, self.ai.militarytm.LINES[Toolbox.FRONT_KEY] ---@type table, table?
	TRIP.state, TRIP.frame, TRIP.farthest, TRIP.least = "coming", frame, ahead, ahead
	TRIP.TOLD, TRIP.SURE = {}, nil
	self:foretell(BLOB, TRIP, seconds, frame)
	local meanSeconds = seconds
	seconds, TRIP.edge = TRIP.TOLD[1].seconds, TRIP.TOLD[1].edge
	TRIP.toCell, TRIP.seconds = grid:RawPosToIndex(toX, toZ) or -1, seconds
	local force, inTime = ARMY and MilitaryTM.LineMetal(ARMY) or 0, 0
	for n = 1, ARMY and ARMY.count or 0 do
		local behaviour = ARMY.MEMBERS[n]
		local x, z = behaviour:Position()
		if x and Toolbox.Distance(x, z, toX, toZ) <= behaviour.UNIT.speed * seconds then
			inTime = inTime + MilitaryTM.FightMetal(behaviour.UNIT)
		end
	end
	local ratio, ours, theirs = self.ai.controlam:LocalRatio(toX, toZ, self.teamId, force, seconds, true)
	local holdRatio = self.ai.tactictm:holdAt(toX, toZ)
	local text = "event=start group=%d metal=%d threat=%d units=%d fromcell=%d cell=%d x=%d z=%d secs=%.1f meansecs=%.1f"
		.. " ahead=%d speed=%d pace=%d"
		.. " state=%s ours=%d intime=%d theirs=%d ratio=%.2f holdratio=%.2f holds=%s edgesecs=%.1f"
	text = string.format(
		text,
		BLOB.id,
		BLOB.metal,
		EnemyAM.BlobThreat(BLOB, "G"),
		BLOB.KNOWN.count + BLOB.GUESS.count,
		TRIP.cell,
		TRIP.toCell,
		toX,
		toZ,
		seconds,
		meanSeconds,
		ahead,
		Toolbox.Distance(0, 0, BLOB.VELOCITY.x, BLOB.VELOCITY.z),
		TRIP.pace,
		self.ai.tactictm:State(),
		ours,
		inTime,
		theirs,
		math.min(ratio, 99),
		holdRatio,
		ratio >= holdRatio and "yes" or "no",
		TRIP.edge
	)
	DebugGM.BB(frame, self.teamId, "incoming", text)
end

--"[SGO bb] <frame> <team> incoming event=end group=812 metal=1450 cell=199 x=3050 z=2480 secs=26.0 end=arrive tocell=198 tosecs=24.0
--age15=16.0 told15=15.2 mean15=19.0 age30=-1.0 told30=-1.0 mean30=-1.0 toedge=17.2 edge15=8.4 edge30=-1.0": how
--it ended (see the top), where the group is or was last, its metal then, the seconds from the start of the trip; and the
--cell and the seconds foretold; of the last turn at least 15 and 30 seconds before: how many before, the seconds to the line
--foretold then, and with the speed of its velocity alone (-1: no such turn, or it did not cross the line then);
--last the same for its edge, at the start and at those turns
function ForecastTM:tripEnd(id, TRIP, why, frame)
	TRIP.state = "far"
	local text = "event=end group=%d metal=%d cell=%d x=%d z=%d secs=%.1f end=%s tocell=%d tosecs=%.1f"
	local seconds = (frame - TRIP.frame) / Toolbox.SECOND
	text = string.format(text, id, TRIP.metal, TRIP.cell, TRIP.x, TRIP.z, seconds, why, TRIP.toCell, TRIP.seconds)
	local edges = string.format(" toedge=%.1f", TRIP.edge)
	for _, age in ipairs(AGES) do
		local FOUND = nil ---@type table?
		for n = #TRIP.TOLD, 1, -1 do
			if not FOUND and frame - TRIP.TOLD[n].frame >= age * Toolbox.SECOND then
				FOUND = TRIP.TOLD[n]
			end
		end
		local before = FOUND and (frame - FOUND.frame) / Toolbox.SECOND or -1
		local told, mean = FOUND and FOUND.seconds or -1, FOUND and FOUND.mean or -1
		text = text .. string.format(" age%d=%.1f told%d=%.1f mean%d=%.1f", age, before, age, told, age, mean)
		edges = edges .. string.format(" edge%d=%.1f", age, FOUND and FOUND.edge or -1)
	end
	DebugGM.BB(frame, self.teamId, "incoming", text .. edges)
	self:comesLine(id, TRIP, why, frame)
end

--"[SGO bb] <frame> <team> comes group=812 end=arrive metal=1450 secs=26.0 sure=yes surefor=9.0 sureedge=8.0 suremetal=1400": how the
--trip ended, the metal of the group then, the seconds of the trip; if it was believed (see the top), how many seconds before the
--end, how many its edge had to do then, and its metal then (-1: never believed)
function ForecastTM:comesLine(id, TRIP, why, frame)
	local SURE = TRIP.SURE
	local text = "group=%d end=%s metal=%d secs=%.1f sure=%s surefor=%.1f sureedge=%.1f suremetal=%d"
	text = string.format(
		text,
		id,
		why,
		TRIP.metal,
		(frame - TRIP.frame) / Toolbox.SECOND,
		SURE and "yes" or "no",
		SURE and (frame - SURE.frame) / Toolbox.SECOND or -1,
		SURE and SURE.edge or -1,
		SURE and SURE.metal or -1
	)
	DebugGM.BB(frame, self.teamId, "comes", text)
end
