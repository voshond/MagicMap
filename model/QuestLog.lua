-- Your quest log as the big map's sidebar lists it (obs.questlog: game/parts/QuestLog.lua): Model.questlog, its rows
-- handed on with each quest's colour (the quest log's difficulty colours: model/Quests.lua's, as its pin has it)
-- and rev, one more each time the log, your level, your zone or the maps' level ranges changed (UI lays the sidebar
-- out again only then); a row the same as before (Game kept it) is the same table, coloured, while your level is.
-- nil until Game first read it (the big map first up).
-- Its zones are sorted: the one you're in first, then by level range, lowest first. A header carries its range,
-- lo and hi: the client's for the zone's map of that name (Model.levels), else its quests' levels'; and the range's
-- colour for your level (Model.ZoneColor, as the zone's level line on the map). A header neither gives keeps its
-- place at the end.

local _, ns = ...
local Model, Atlas = ns.Model, ns.Atlas

local log, level, zone, levels
local rev = 0
local built = setmetatable({}, { __mode = "k" }) -- Game's row -> its coloured copy, for the level it was made at

local WHITE = { 1, 1, 1 }
local ZONE = 3 -- Enum.UIMapType.Zone: a name's zone map before any other of that name

-- Game's quest row r with its colour: the last made for it if your level is the same.
local function Row(r)
	local b = built[r]
	if b and b.atLevel == level then return b end
	b = { atLevel = level }
	for k, v in pairs(r) do b[k] = v end
	b.color = r.level and Model.LogQuestColor(r.level, r.trivial) or WHITE
	built[r] = b
	return b
end

local named -- map name -> its uiMapIDs, zones first
local function Maps(name)
	if not named then
		named = {}
		for _, id in ipairs(Atlas.UiMapIDs()) do
			local m = Atlas.UiMap(id)
			local list = named[m.name] or {}
			named[m.name] = list
			table.insert(list, m.mapType == ZONE and 1 or #list + 1, id)
		end
	end
	return named[name]
end

-- A header's level range: the client's for the first map of its name that has one, else its quests'.
local function Range(title, quests)
	for _, id in ipairs(Maps(title) or {}) do
		local l = levels[id]
		if l then return l[1], l[2] end
	end
	local lo, hi
	for _, r in ipairs(quests) do
		if r.level then lo, hi = math.min(lo or r.level, r.level), math.max(hi or r.level, r.level) end
	end
	return lo, hi
end

-- The section first in the list: quests under no header (they'd look under the one above), yours, then the lowest
-- range (lo, then hi), then the log's order.
local function Before(a, b)
	if (a.head == nil) ~= (b.head == nil) then return a.head == nil end
	if a.here ~= b.here then return a.here end
	if (a.lo == nil) ~= (b.lo == nil) then return a.lo ~= nil end
	if a.lo and a.lo ~= b.lo then return a.lo < b.lo end
	if a.hi and a.hi ~= b.hi then return a.hi < b.hi end
	return a.at < b.at
end

local function Build(raw)
	local sections, s = {}, nil
	for _, r in ipairs(raw) do
		if r.header or not s then
			s = { quests = {}, at = #sections + 1, here = r.header == true and r.title == zone }
			sections[s.at] = s
		end
		if r.header then s.head = r else s.quests[#s.quests + 1] = Row(r) end
	end
	for _, x in ipairs(sections) do
		if x.head then x.lo, x.hi = Range(x.head.title, x.quests) end
	end
	table.sort(sections, Before)
	local out = { quests = raw.quests, max = raw.max, rev = rev }
	for _, x in ipairs(sections) do
		if x.head then
			out[#out + 1] = { header = true, title = x.head.title, lo = x.lo, hi = x.hi, here = x.here,
				color = x.lo and Model.ZoneColor(x.lo, x.hi) or WHITE }
		end
		for _, r in ipairs(x.quests) do out[#out + 1] = r end
	end
	return out
end

Model.Part(function(obs)
	local raw, lvl, where = obs.questlog, obs.you.level or level, obs.you.zone
	if not raw or raw == log and lvl == level and where == zone and Model.levels == levels then return end
	log, level, zone, levels, rev = raw, lvl, where, Model.levels, rev + 1
	Model.questlog = Build(raw)
end)
