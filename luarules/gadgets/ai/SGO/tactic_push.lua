--who may pass the line (order 90), methods of TacticTM. Pandaro: "no unit but a scout that goes to scout may go out of
--the line, for no reason. In the push the army goes beyond the line: only then. That is the way to advance, one does not
--go out for anything else". For the army, all that goes by MilitaryB, the rez too; not the builders and the commander
--(by the boldness), nor the planes (the reviewer: the line is on the ground)

local FRONT_KEY = 0 --the post of the army (military_escort.lua)

--the unit may go beyond the line to x, z: a plane; a scout that scouts (not one in a hunt); the army that pushes, of one
--unit too; a rez behind it (rezBehind); who comes back from a push, only to a point no farther ahead than where it is
--(waitPlace: all together). Never a wounded unit
function TacticTM:mayPass(behaviour, x, z)
	local militarytm, buildingstm = self.ai.militarytm, self.ai.buildingstm
	local push = militarytm.army == "push"
	if behaviour.UNIT.mtype == "air" or behaviour.isScout and not behaviour.hunt then
		return true
	elseif behaviour.wounded then
		return false
	elseif push then
		return behaviour.post == FRONT_KEY or behaviour.rez and behaviour.pushX ~= nil
	elseif not militarytm.returning or behaviour.post ~= FRONT_KEY then
		return false
	end
	local unitX, unitZ = behaviour:Position()
	--1: the rounding
	return unitX ~= nil and (x - unitX) * buildingstm.wayX + (z - unitZ) * buildingstm.wayZ <= 1
end

--where the unit may go that wants to go to x, z: there, and true; beyond the line (BuildingsTM:Beyond), if it may not
--pass (mayPass), the same point brought back onto the line along its way, and false. Nobody (nil: the post of a hunt)
--never passes. LINE: x, z is a place of its line on the arc of a fight: beyond the line only in the push, and there (1b,
--the reviewer: who runs away is not followed) no farther from the target of the push than the middle of the army, or
--than the reach of the line. The last who asks is MilitaryB, before it gives an order (gate)
function TacticTM:MayGo(behaviour, x, z, LINE)
	local militarytm, buildingstm = self.ai.militarytm, self.ai.buildingstm
	local T = LINE and LINE.anchor == FRONT_KEY and militarytm.army == "push" and militarytm.PUSH
	local far = false
	if T then
		local most = math.max(Toolbox.Distance(LINE.x, LINE.z, T.x, T.z), LINE.reach)
		far = Toolbox.Distance(x, z, T.x, T.z) > most
	end
	if not buildingstm:Beyond(x, z) then
		return x, z, not far
	elseif T and not far or not LINE and behaviour and self:mayPass(behaviour, x, z) then
		return x, z, true
	end
	local ahead = buildingstm:Ahead(x, z)
	return x - ahead * buildingstm.wayX, z - ahead * buildingstm.wayZ, false
end
