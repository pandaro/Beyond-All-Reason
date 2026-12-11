Trace = {} --the trace of the jobs that failed: who decides a job reads it before it gives the job there again. Out of the three roles, as Utility

--a trace is a table kind -> key -> the frame until which the failure holds (math.huge: until Clear). Each decider
--has one: BuildingsTM the places where an order of a builder failed (place), PlacementTM the points where no tower
--could be placed (point), TacticTM the orders with no place (order) and the zones with no place for their first tower
--(zone). The outcome of a job, as SquadsTM:Outcome for a trip: success, blocked (no place: the kind says where),
--dead (the builder), refused (the engine dropped the order), expired. Only blocked and refused are written: they keep
--the same job from being given in the same place again

function Trace.New(...) --a trace with these kinds
	local TRACE = {}
	for n = 1, select("#", ...) do
		TRACE[select(n, ...)] = {}
	end
	return TRACE
end

function Trace.Fail(TRACE, kind, key, till) --the job of kind failed on key: it holds until the frame till
	TRACE[kind][key] = till
end

--a failure of kind on key holds at frame. One past its frame is removed: the trace does not grow
function Trace.Failed(TRACE, kind, key, frame)
	local KIND = TRACE[kind]
	local till = KIND[key]
	if till == nil then
		return false
	elseif frame < till then
		return true
	end
	KIND[key] = nil
	return false
end

function Trace.Forget(TRACE, kind, key) --the failure of kind on key is over
	TRACE[kind][key] = nil
end

function Trace.Clear(TRACE, kind) --every failure of kind is over: true if there was one
	local KIND, any = TRACE[kind], false
	for key in pairs(KIND) do
		KIND[key], any = nil, true
	end
	return any
end
