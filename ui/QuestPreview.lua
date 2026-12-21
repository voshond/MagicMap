-- A quest not in your log, shown on the map while its details are open (ui/QuestDetails.lua: a chain box's chevron,
-- ui/QuestChain.lua): from what Atlas knows of it (QuestieDB), a "!" where each giver stands, a "?" where it's turned
-- in, and a dot where each objective can be done (MAX_SPOTS at most), as pins on the places layer
-- (ui/Places.lua draws QuestPreview.List(), as Markers'). Shown, the big map flies to fit them on the map with the
-- most (the givers' first); closed, they go and the map stays where it is.
-- QuestPreview.Details(id): its details page's table (MM.ObsQuestDetails' shape, from Atlas: no description or
-- rewards, which QuestieDB hasn't; who gives it and who takes it in instead), nil for a quest Atlas lacks.

local _, ns = ...
local UI, Atlas = ns.UI, ns.Atlas
local Motion = UI.Motion

local NONE = {}
local MAX_SPOTS = 40 -- objective dots at most
local MIN_SPAN = 1.5 -- tiles: the fitted rect's least side (a lone giver isn't zoomed in to its doorstep)

local QuestPreview = { rev = 0 }
UI.QuestPreview = QuestPreview

local GIVER = { size = 20, icon = { atlas = "questnormal" }, type = "preview" }
local TAKER = { size = 20, icon = { atlas = "questturnin" }, type = "preview" }
local SPOT = { size = 12, icon = { texture = 135274 }, type = "preview" } -- (model/Quests.lua's monster icon)
QuestPreview.LOOKS = { giver = GIVER, taker = TAKER, spot = SPOT }
UI.PinTypes.Add({ id = "preview", family = "quests", name = "Previewed quest", look = GIVER, big = "always",
	tip = "A quest not in your log, shown while its details are open (the chain's chevron): who gives it, where it's done, who takes it in." })

local list, shown = {}, nil -- the pins; the quest they're for

function QuestPreview.List() return list end
function QuestPreview.Shown() return shown end

-- Each spawn of an npc or object (Atlas.Npc, Atlas.Object): fn(inst, col, row).
local function Spawns(e, fn)
	for inst, pts in pairs(e and e.spawns or NONE) do
		for i = 1, #pts, 2 do fn(inst, pts[i], pts[i + 1]) end
	end
end

-- Npcs and objects by id lists: their entries.
local function Who(npcs, objects)
	local out = {}
	for _, id in ipairs(npcs or NONE) do out[#out + 1] = Atlas.Npc(id) end
	for _, id in ipairs(objects or NONE) do out[#out + 1] = Atlas.Object(id) end
	return out
end

local function Names(list)
	local out = {}
	for _, e in ipairs(list) do out[#out + 1] = e.name end
	return table.concat(out, ", ")
end

function QuestPreview.Details(id)
	local q = Atlas.Quest(id)
	if not q then return nil end
	local objectives = {}
	for _, o in ipairs(Atlas.QuestSources(id)) do
		local text = o.text or o.name
		if text then objectives[#objectives + 1] = { text = text, finished = false } end
	end
	local s, f = q.startedBy or NONE, q.finishedBy or NONE
	local givers, takers = Who(s.npcs, s.objects), Who(f.npcs, f.objects)
	return { id = id, title = q.name, level = q.level or 0, text = "", objectivesText = table.concat(q.objectivesText or NONE, "\n"),
		objectives = objectives, items = {}, choices = {}, money = 0, coins = "", xp = 0, canAbandon = false,
		canShare = false, watched = false, complete = false, rev = 0, preview = true, requiredLevel = q.requiredLevel,
		givers = Names(givers), takers = Names(takers) }
end

-- The pins of quest id; the map with most of them, and their rect on it.
local function Pins(id)
	local q = Atlas.Quest(id)
	local out, count = {}, {}
	local function Put(kind, name, line, inst, col, row)
		out[#out + 1] = { key = "preview:" .. #out, kind = "preview", look = kind, name = name, text = line, live = false,
			pos = { inst = inst, col = col, row = row } }
		count[inst] = (count[inst] or 0) + (kind == "giver" and 1000 or 1) -- (the givers' map first)
	end
	local s, f = q.startedBy or NONE, q.finishedBy or NONE
	for _, e in ipairs(Who(s.npcs, s.objects)) do
		Spawns(e, function(inst, col, row) Put("giver", e.name, "Gives " .. q.name, inst, col, row) end)
	end
	for _, e in ipairs(Who(f.npcs, f.objects)) do
		Spawns(e, function(inst, col, row) Put("taker", e.name, "Takes in " .. q.name, inst, col, row) end)
	end
	local spots = 0
	for _, o in ipairs(Atlas.QuestSources(id)) do
		for _, src in ipairs(o.sources) do
			local e = src.kind == "npc" and Atlas.Npc(src.id) or Atlas.Object(src.id)
			Spawns(e, function(inst, col, row)
				if spots >= MAX_SPOTS then return end
				spots = spots + 1
				Put("spot", e.name, o.text or o.name, inst, col, row)
			end)
		end
	end
	local best
	for inst, n in pairs(count) do
		if not best or n > count[best] then best = inst end
	end
	return out, best
end

-- Quest id's pins on the map, the big map flown to them. False: Atlas has nowhere for it.
function QuestPreview.Show(id)
	if shown == id then return true end
	if not Atlas.Quest(id) then return false end
	local pins, inst = Pins(id)
	list, shown, QuestPreview.rev = pins, id, QuestPreview.rev + 1
	if not inst then return false end
	local c0, r0, c1, r1
	for _, e in ipairs(pins) do
		local p = e.pos
		if p.inst == inst then
			c0, r0 = math.min(c0 or p.col, p.col), math.min(r0 or p.row, p.row)
			c1, r1 = math.max(c1 or p.col, p.col), math.max(r1 or p.row, p.row)
		end
	end
	local pc, pr = math.max(0, MIN_SPAN - (c1 - c0)) / 2, math.max(0, MIN_SPAN - (r1 - r0)) / 2
	UI.Camera.inst = inst
	Motion.FlyToRect(c0 - pc, r0 - pr, c1 + pc, r1 + pr, Atlas.Quest(id).name)
	return true
end

-- Its pins off the map (the map stays where it is).
function QuestPreview.Clear()
	if not shown then return end
	list, shown, QuestPreview.rev = {}, nil, QuestPreview.rev + 1
end
