Schedule = {} --the calendar of the modules of SGO: which method of which module runs in which frame; out of the three
--roles, as Toolbox and Utility

--A module that splits its work in steps (a layer, a team, a nucleus a step) does a step every STEP frames, whatever
--the period of its turns: a turn does the steps owed since the last one, none or more. STEP is the turn of the 8v8 when
--the turns went one module a frame (9 modules of the ally team and 6 of every team, 8 teams), so the 8v8 keeps its pace
Schedule.STEP = 57 --frames
local MAX_STEPS = 20 --steps at most in a turn: after a long stop the clock starts again from the frame

--the steps owed at frame to the clock in the field key of object, a step every `every` frames (STEP if nil): the
--frames since the frame the clock reached, the rest kept for the next turn. The first turn owes one step
function Schedule.Steps(object, key, frame, every)
	every = every or Schedule.STEP
	local reached = object[key]
	if reached == nil then
		object[key] = frame
		return 1
	end
	local steps = math.floor((frame - reached) / every)
	if steps <= 0 then
		return 0
	elseif steps > MAX_STEPS then
		object[key] = frame
		return MAX_STEPS
	end
	object[key] = reached + steps * every
	return steps
end
