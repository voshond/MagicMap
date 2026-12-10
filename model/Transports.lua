-- Transports: the timetables learned (saved.transports, types/saved.lua: account-wide), as Known("vessels") and
-- Model.Timetable(route). Nothing says when a boat leaves: a route's phase is learned by riding it.
--   ride     while a vessel carries you (your position moves RIDE yards a second or more, you stand still, not on
--            a flight), a sample of where you are each SAMPLE s, WINDOW s of them kept; from SPAN s on, they're
--            matched to the routes (Atlas.TransportMatch), and the one that fits sets its phase: the server time at
--            which its cycle began
--   forget   a phase learned on another game build, or more than MAX_AGE ago, isn't used (a patch moves the boats)
-- Known("vessels"): the vessels of the routes with a phase, where each is now, on Focus's instance (else yours);
-- laid out again each MOVE s at most (UI asks each frame its layer's rev moves).

local _, ns = ...
local Model, Atlas = ns.Model, ns.Atlas

local NONE = {}
local SAMPLE, WINDOW, SPAN = 1, 60, 5 -- s
local RIDE = 8 -- yd/s
local MOVE = 0.5 -- s
local MAX_AGE = 30 * 86400 -- s
local TILE_YARDS = Atlas.TILE_YARDS

Model.SAVED.defaults.transports = {}

local store = {} -- saved.transports: [route] = { phase, t, build }
local now, epoch -- the server's time (s, fractions too: obs.ride.now), and time() (obs.epoch)
local samples, matched = {}, false

local function Usable(s)
	if Model.build and s.build ~= Model.build then return false end
	return not (epoch and s.t and epoch - s.t > MAX_AGE)
end

-- Route id's cycle now (s into its loop), or nil while its timetable isn't known.
function Model.Timetable(id)
	local s = store[id]
	local r = s and now and Usable(s) and Atlas.Transport(id)
	if not r then return nil end
	return (now - s.phase) % r.rtt
end

local function Learn(id, cycle)
	store[id] = { phase = now - cycle, t = epoch, build = Model.build }
	matched = true
end

local function Sample(you)
	local last = samples[#samples]
	if last and now - last.t < SAMPLE then return end
	local s = { t = now, inst = you.inst, col = you.col, row = you.row }
	if last then
		local yd = last.inst == s.inst and math.sqrt((s.col - last.col) ^ 2 + (s.row - last.row) ^ 2) * TILE_YARDS
		if not yd or yd / (now - last.t) < RIDE then -- /: never 0 (SAMPLE s apart at least)
			samples, matched = { s }, false
			return
		end
	end
	samples[#samples + 1] = s
	while samples[1] and now - samples[1].t > WINDOW do table.remove(samples, 1) end
	if not matched and now - samples[1].t >= SPAN then
		local id, cycle = Atlas.TransportMatch(samples)
		if id then Learn(id, cycle) end
	end
end

Model.Part(function(obs)
	local ride = obs.ride
	if not ride then return end
	now, epoch = ride.now, obs.epoch
	local you = obs.you
	if ride.taxi or not you.col or (you.speed or 0) > 0 then
		if #samples > 0 then samples, matched = {}, false end
		return
	end
	Sample(you)
end, function(saved)
	store = saved.transports
end)

local list, rev, at, listInst, count = NONE, 0, nil, nil, -1
Model.Kind("vessels", function()
	local f = Model.focus
	local inst = f and f.inst or Model.you.inst
	local n = 0
	for _ in pairs(store) do n = n + 1 end
	if inst == listInst and n == count and (n == 0 or at and now and now - at < MOVE) then return list, rev end
	listInst, count, at, rev, list = inst, n, now, rev + 1, {}
	if n == 0 then return list, rev end
	for _, id in ipairs(Atlas.TransportIDs()) do
		local cycle = Model.Timetable(id)
		local r = cycle and Atlas.Transport(id)
		if r then
			local i, col, row, heading, loading = Atlas.TransportAt(r, cycle)
			if i == inst and not loading then
				list[#list + 1] = { key = "vessel:" .. id, kind = "vessels", name = r.vessel, live = false,
					pos = { inst = i, col = col, row = row }, route = id, vessel = r.kind, heading = heading }
			end
		end
	end
	return list, rev
end)
