-- Transports (Data/Transports.lua): the boats', zeppelins' and trams' piers, and the routes their vessels
-- run, each a loop of rtt seconds: where a vessel is at a time in its cycle, when it's at a stop, and
-- which route (and when in its cycle) a ride you're on matches.

local _, ns = ...
local Atlas = ns.Atlas or {}; ns.Atlas = Atlas
local Data = ns.Data -- the generated datasets (Data/*.lua; atlas/Coords.lua)

local NONE = {}
local TILE_YARDS = Atlas.TILE_YARDS
local JUMP, ZONING = 1, 2 -- a point's flags (gen_transports.py)
local STRIDE = 6 -- inst, col, row, t, heading, flags
local function Transports() return Data.Transports or NONE end

-- The piers, a harbour one: a harbour's piers of a kind (the same name, within HARBOUR tiles: Menethil's two, Auberdine's
-- three) one pier in their middle, each pier's destinations one of its ways, every route calling at any of them its
-- links. { id, name, kind, faction (nil: both sides'), inst, col, row, ways = { { destination, ... }, ... },
-- links = { { route, stop }, ... } }.
local HARBOUR = 1 -- tile
local piers -- inst -> { pier, ... }
function Atlas.Piers(inst)
	if not piers then
		piers = {}
		for id, r in ipairs(Transports().piers or NONE) do
			local list = piers[r[4]] or {}
			piers[r[4]] = list
			local p
			for _, q in ipairs(list) do
				if q.name == r[1] and q.kind == r[2] and math.abs(q.col - r[5]) < HARBOUR and math.abs(q.row - r[6]) < HARBOUR then p = q end
			end
			if not p then
				p = { id = id, name = r[1], kind = r[2], faction = r[3], inst = r[4], col = 0, row = 0, n = 0, ways = {}, links = {} }
				list[#list + 1] = p
			elseif p.faction ~= r[3] then
				p.faction = nil
			end
			p.col, p.row, p.n = (p.col * p.n + r[5]) / (p.n + 1), (p.row * p.n + r[6]) / (p.n + 1), p.n + 1 -- /: never 0 (n + 1 >= 1)
			p.ways[#p.ways + 1] = r[7]
			for i = 1, #r[8], 2 do p.links[#p.links + 1] = { route = r[8][i], stop = r[8][i + 1] } end
		end
	end
	return piers[inst] or NONE
end

local routes = {} -- id -> decoded | false
function Atlas.Transport(id)
	local d = routes[id]
	if d == nil then
		local r = (Transports().routes or NONE)[id]
		d = false
		if r then
			local p = r[7]
			d = { id = id, vessel = r[1], kind = r[2], faction = r[3], rtt = r[4], stops = r[5], at = r[6],
				n = #p / STRIDE, inst = {}, col = {}, row = {}, t = {}, heading = {}, flags = {} } -- /: never 0 (a constant)
			for i = 1, d.n do
				local k = (i - 1) * STRIDE
				d.inst[i], d.col[i], d.row[i], d.t[i], d.heading[i], d.flags[i] = p[k + 1], p[k + 2], p[k + 3], p[k + 4], p[k + 5], p[k + 6]
			end
			if d.n > 0 then d.t[d.n] = d.rtt end -- (the loop's end, whatever the rounding: TransportAt's legs reach it)
		end
		routes[id] = d
	end
	return d or nil
end

local ids
function Atlas.TransportIDs()
	if not ids then
		ids = {}
		for id in pairs(Transports().routes or NONE) do ids[#ids + 1] = id end
		table.sort(ids)
	end
	return ids
end

-- The point index whose leg holds cycle: the first point after it (the leg from the one before).
local function Leg(r, cycle)
	for i = 2, r.n do
		if r.t[i] > cycle then return i end
	end
	return r.n
end

-- Where r's vessel is at cycle (seconds into its loop): inst, col, row, heading (degrees, 0 north,
-- counter-clockwise, as the client's facing), loading (a loading screen's leg: it's between maps); nil while
-- it's out of sight (a leg it jumps).
function Atlas.TransportAt(r, cycle)
	if r.n < 2 then return nil end
	cycle = cycle % r.rtt
	local i = Leg(r, cycle)
	if r.flags[i] % 2 == JUMP then return nil end
	local dt = r.t[i] - r.t[i - 1]
	local f = dt > 0 and math.min(1, math.max(0, (cycle - r.t[i - 1]) / dt)) or 1 -- /: never 0 (dt > 0 here)
	if r.inst[i] ~= r.inst[i - 1] then f = f < 0.5 and 0 or 1 end -- (one end each side of a map change)
	local a = f < 1 and i - 1 or i
	local h0, h1 = r.heading[i - 1], r.heading[i]
	local dh = (h1 - h0 + 180) % 360 - 180
	return r.inst[a], r.col[i - 1] + (r.col[i] - r.col[i - 1]) * f, r.row[i - 1] + (r.row[i] - r.row[i - 1]) * f,
		(h0 + dh * f) % 360, r.flags[i] >= ZONING
end

-- Stop n of r at cycle: docked (the vessel is there now), wait (s: till it leaves while docked, else till it
-- comes in), stay (s it stays).
function Atlas.TransportStop(r, n, cycle)
	local i = r.at[n]
	if not i then return nil end
	cycle = cycle % r.rtt
	local arrive, leave = r.t[i - 1] or 0, r.t[i]
	local docked = cycle >= arrive and cycle < leave
	local wait = docked and leave - cycle or (arrive - cycle) % r.rtt
	return docked, wait, leave - arrive
end

-- The yards between a point (inst, col, row) and r's leg into i, and the time along it nearest that point.
local function Near(r, i, inst, col, row)
	if r.inst[i] ~= inst or r.inst[i - 1] ~= inst or r.flags[i] ~= 0 then return nil end
	local dt = r.t[i] - r.t[i - 1]
	if dt <= 0 then return nil end
	local ax, ay = r.col[i - 1], r.row[i - 1]
	local dx, dy = r.col[i] - ax, r.row[i] - ay
	local len = dx * dx + dy * dy
	local f = 0
	if len > 0 then f = math.min(1, math.max(0, ((col - ax) * dx + (row - ay) * dy) / len)) end -- /: never 0 (len > 0 here)
	local ex, ey = ax + dx * f - col, ay + dy * f - row
	return math.sqrt(ex * ex + ey * ey) * TILE_YARDS, r.t[i - 1] + dt * f
end

local MATCH_YARDS = 30 -- a sample this far off the route still rides it (you walk the deck)

-- The route a ride's samples (oldest first: { t, inst, col, row }, t in seconds) run along, and where in its cycle
-- the last one is: id, cycle; nil when none fits all of them, or two routes fit at once (two harbours' boats
-- on one water: wait for more).
function Atlas.TransportMatch(samples)
	local first, last = samples[1], samples[#samples]
	if not first or first == last then return nil end
	local best, bestCycle, bestErr, other
	for _, id in ipairs(Atlas.TransportIDs()) do
		local r = Atlas.Transport(id)
		for i = 2, r.n do
			local d, t0 = Near(r, i, first.inst, first.col, first.row)
			if d and d <= MATCH_YARDS then
				local err = d
				for k = 2, #samples do
					local s = samples[k]
					local inst, col, row = Atlas.TransportAt(r, t0 + s.t - first.t)
					if inst ~= s.inst then
						err = nil
						break
					end
					local e = math.sqrt((col - s.col) ^ 2 + (row - s.row) ^ 2) * TILE_YARDS
					if e > MATCH_YARDS then
						err = nil
						break
					end
					err = err + e
				end
				if err and (not bestErr or err < bestErr) then
					if best and best ~= id then other = best end
					best, bestCycle, bestErr = id, (t0 + last.t - first.t) % r.rtt, err
				elseif err and best ~= id then
					other = id
				end
			end
		end
	end
	if not best or other then return nil end
	return best, bestCycle
end
