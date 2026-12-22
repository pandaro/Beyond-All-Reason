Trace = {} --the trace of the jobs that failed: who decides a job reads it before it gives the job there again. Out of the three roles, as Utility

--a trace is a table kind -> key -> the frame until which the failure holds. BuildingsTM has one (kind place): the
--places where an order of a builder failed (dropped by the engine, refused, or the builder stuck). Only failures are
--written: they keep the same place from being given again until that frame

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
