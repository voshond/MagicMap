-- Places on the map: Known("places") as pins on the pin store (ui/Pins.lua), each kind its gear row:
-- flight points (their art, 18; else a dot of their faction's colour), dungeon entrances (20), piers (18: a ship's, a
-- zeppelin's art, a tram's dot), graveyards (16, off until turned on) and the zones' points of
-- interest (18), each in the art Model hands on: the client's atlas (Blizzard's HD art), a point of
-- interest without one its POIIcons cell (the art the client draws it with), a dot of the kind's colour
-- where the client has neither (ui/Pins.lua's (d)). And what the game shows near you now: Known("vignettes"),
-- rares and treasures, 20. One pin layer for them all: a kind turned off is left out of its next layout. Tooltips: the name, then what it is (a flight point, a
-- graveyard, a dungeon or raid), its description (a dungeon's, a point of interest's), "Nearby now" (a vignette).
-- Their types (Settings > Pins): each kind's (Places), and the vignettes' (Rares & treasures); the art is the client's
-- for each place, so no icon to choose.

local _, ns = ...
local UI, Model, Atlas = ns.UI, ns.Model, ns.Atlas
local Pins, Menus, Engine = UI.Pins, UI.Menus, UI.Engine
local LayerOn = Engine.LayerOn

local LEVEL = 11 -- with the rares
local GOLD = { 1, 0.82, 0 } -- a flight point's, neutral
local FACTION = { H = { 0.9, 0.2, 0.2 }, A = { 0.3, 0.5, 1 } }
local VIGNETTE = { size = 20, color = { 1, 0.4, 0.3 }, line = "Nearby now", sample = "vignetteloot" }
-- A vessel under way's look by its kind: its art as an entry's icon (Look's), its size and a tram's dot colour.
local VESSEL = { size = 20, color = { 0.75, 0.8, 0.9 }, ship = { icon = { atlas = "ShipMissionIcon-Training-Map" } },
	zeppelin = { icon = { atlas = "flightpath" } }, tram = { icon = {} } }

-- Each kind of place: its layer's key (the gear's), size and fallback colour, its tooltip's line (nil: the place's own text); its type's name and
-- the art its row shows (the client names each place's); big: on the big map always, zoomed out too (ui/PinTypes.lua).
local TRIM = { 0.08, 0.92, 0.08, 0.92 } -- an icon's own border trimmed off
local KINDS = {
	flight = { key = "flight", size = 18, line = "Flight point", name = "Flight point", sample = "taxinode_neutral", big = "always" },
	dungeon = { key = "dungeons", size = 20, color = { 0.7, 0.4, 1 }, name = "Dungeon & raid", sample = "dungeon", big = "always" },
	graveyard = { key = "graveyards", size = 16, color = { 0.7, 0.7, 0.7 }, line = "Graveyard", name = "Graveyard",
		sample = "poi-graveyard-neutral", off = true },
	poi = { key = "areaPOIs", size = 18, color = { 0.6, 0.85, 1 }, name = "Landmark", sample = "poi-town", off = true },
	pier = { key = "transports", size = 18, color = { 0.75, 0.8, 0.9 }, name = "Boat & zeppelin", sample = "ShipMissionIcon-Training-Map",
		big = "always", off = true, alone = true },
	spirit = { key = "spirit", size = 16, color = { 0.55, 0.85, 1 }, line = "Spirit healer", name = "Spirit healer",
		art = { texture = "Interface\\Icons\\Spell_Holy_Resurrection", coords = TRIM }, off = true },
	stone = { key = "stone", size = 16, color = { 0.7, 0.5, 1 }, line = "Meeting stone: summons your party to a dungeon",
		name = "Meeting stone", art = { texture = "Interface\\Icons\\Spell_Shadow_Twilight", coords = TRIM }, off = true },
}
local ORDER = { "flight", "dungeon", "pier", "graveyard", "spirit", "stone", "poi" }
local TIPS = { flight = "A flight master you can fly to or from.", dungeon = "A dungeon's or raid's entrance.",
	pier = "Where a boat, zeppelin or tram calls, where it goes and, once you've ridden it, when it comes.",
	spirit = "A spirit healer: resurrects your ghost, at a cost.", stone = "A meeting stone by a dungeon: summons your party there.",
	graveyard = "Where your spirit goes when you release.",
	poi = "A place the game marks in its zone: a town, a camp, a landmark." }
for _, place in ipairs(ORDER) do
	local k = KINDS[place]
	if k.art then k.look = { size = k.size, icon = k.art, type = place } end
	local t = { id = place, family = "places", name = k.name, look = { size = k.size, icon = k.art or { atlas = k.sample, color = k.color } },
		groups = not k.alone, big = k.big, tip = TIPS[place] } -- (alone: never in a group's pill, a harbour stays in sight)
	if k.off then t.show = false end -- (off until turned on)
	UI.PinTypes.Add(t)
end
-- The boats and zeppelins under way (Known("vessels"): the routes whose timetable you've learned by riding them,
-- model/Transports.lua), each where its timetable says it is now, in its pier's art; shown with the piers.
UI.PinTypes.Add({ id = "vessel", family = "places", name = "Vessel under way",
	look = { size = VESSEL.size, icon = { atlas = KINDS.pier.sample } }, big = "always",
	tip = "A boat or zeppelin where its timetable says it is now: ride it once and MagicMap learns when it sails." })
UI.PinTypes.Add({ id = "vignette", family = "rares", name = "Nearby now",
	look = { size = VIGNETTE.size, icon = { atlas = VIGNETTE.sample, color = VIGNETTE.color } }, groups = true,
	tip = "A rare, treasure or event the game shows near you now, in its own art." })

-- POIIcons: the art the client draws an area POI with when it names no atlas for it (its textureIndex):
-- 14 cells of 18 px a row on a 256x512 sheet, as the game's GetPOITextureCoords cuts them (export_icons.py).
local POI_SHEET, POI_W, POI_H, POI_COLUMNS, POI_CELL = 136441, 256, 512, 14, 18
local cells = {}
local function Cell(n) -- cell n's texture part (left, right, top, bottom)
	local c = cells[n]
	if not c then
		local x, y = n % POI_COLUMNS * POI_CELL, math.floor(n / POI_COLUMNS) * POI_CELL
		c = { x / POI_W, (x + POI_CELL) / POI_W, y / POI_H, (y + POI_CELL) / POI_H }
		cells[n] = c
	end
	return c
end

-- A pin look (ui/Pins.lua's Style) for e's art at size, color its dot's: one table a look (by art and colour). The art: its
-- atlas, which Pins uses if the client has it; else (icon.alt) a POI's cell, POIIcons; else a dot.
local looks = {}
local function Look(kind, size, e, color)
	local icon = e.icon or {}
	local name = icon.atlas or (icon.cell and "cell:" .. icon.cell) or ""
	local of = looks[kind]
	if not of then of = {}; looks[kind] = of end
	local by = of[size]
	if not by then by = {}; of[size] = by end
	local at = by[name]
	if not at then at = {}; by[name] = at end
	local look = at[color]
	if not look then
		local art = { atlas = icon.atlas, color = color }
		if icon.cell then art.alt = { texture = POI_SHEET, coords = Cell(icon.cell) } end
		look = { size = size, icon = art, type = kind }
		at[color] = look
	end
	return look
end

-- Which kinds are on, and the lists' revs: the layer's rev moves with any.
-- While Blizzard's Minimap is seen over the small map (obs.minimap.overlaid: at one of its zooms) its own flight
-- masters are there: ours step aside.
local on, last, rev = {}, {}, 0
local function Rev()
	local mm = Model.minimap
	local blips = mm and mm.overlaid or false
	local changed = on.blips ~= blips
	on.blips = blips
	for _, place in ipairs(ORDER) do
		local v = LayerOn(KINDS[place].key)
		if on[place] ~= v then on[place], changed = v, true end
	end
	local v = LayerOn("vignettes")
	local p, q, s = select(2, Model.Known("places")), select(2, Model.Known("vignettes")), select(2, Model.Known("vessels"))
	local m, f = UI.Markers.rev, UI.Floors.rev
	if on.vignettes ~= v or last.places ~= p or last.vignettes ~= q or last.vessels ~= s or last.markers ~= m or last.floors ~= f then
		changed = true
	end
	on.vignettes, last.places, last.vignettes, last.vessels, last.markers, last.floors = v, p, q, s, m, f
	if changed then rev = rev + 1 end
	return rev
end

-- A pier's: where it goes, then each vessel calling there and when (Model.Timetable: known once ridden).
local VERB = { ship = "Ship to ", zeppelin = "Zeppelin to ", tram = "Tram to " }
local function Clock(s) -- "2:05"
	s = math.floor(s + 0.5)
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end
local function Vessel(r)
	if r.vessel ~= "Unnamed Vessel" then return r.vessel end
	return r.kind == "zeppelin" and "The zeppelin" or "The ship"
end
local function Pier(e)
	local lines = {}
	for i, dests in ipairs(e.ways) do lines[i] = VERB[e.vessel] .. table.concat(dests, ", then ") end
	for _, l in ipairs(e.links) do
		local r, cycle = Atlas.Transport(l.route), Model.Timetable(l.route)
		if r and cycle then
			local docked, wait = Atlas.TransportStop(r, l.stop, cycle)
			lines[#lines + 1] = Vessel(r) .. (docked and ": here, leaves in " or ": arrives in ") .. Clock(wait)
		elseif r then
			lines[#lines + 1] = Vessel(r) .. ": timetable unknown, ride it once"
		end
	end
	return e.name, unpack(lines)
end
UI.PierLines = Pier -- (its tooltip's lines: tools/tests/test_transports.py)

-- A vessel under way's: its next stop and when ("Next: Booty Bay, Stranglethorn Vale in 1:20"), or where it's docked.
local function Under(e)
	local r, cycle = Atlas.Transport(e.route), Model.Timetable(e.route)
	if not (r and cycle) then return e.name end
	local soon, wait
	for n, name in ipairs(r.stops) do
		local docked, w = Atlas.TransportStop(r, n, cycle)
		if docked then return Vessel(r), "At " .. name .. ", leaves in " .. Clock(w) end
		if w and (not wait or w < wait) then soon, wait = name, w end
	end
	return Vessel(r), soon and "Next: " .. soon .. " in " .. Clock(wait) or nil
end

local function Lines(e)
	if e.kind == "vignettes" then return e.name, VIGNETTE.line end
	if e.kind == "vessels" then return Under(e) end
	if e.kind == "markers" then return e.name, "Your marker" end
	if e.kind == "floors" then return UI.Floors.Lines(e) end
	if e.place == "pier" then return Pier(e) end
	if e.place == "dungeon" then return e.name, e.icon.atlas == "raid" and "Raid" or "Dungeon", e.text end
	return e.name, KINDS[e.place].line or e.text
end

UI.Places = Pins.Layer("places", LEVEL, function(put, inst)
	for _, e in ipairs(Model.Known("places")) do
		local k = KINDS[e.place]
		if k.art then
			if on[e.place] then put(e, k.look) end
		elseif on[e.place] and not (e.place == "flight" and on.blips) then put(e, Look(e.place, k.size, e, k.color or FACTION[e.faction] or GOLD)) end
	end
	for _, e in ipairs(UI.Markers.List()) do put(e, UI.Markers.LOOK) end
	local floor = UI.Floors.Pins(inst) -- (a floor map's: ui/Floors.lua)
	for i = 1, #floor, 2 do put(floor[i], floor[i + 1]) end
	if on.pier then
		for _, e in ipairs(Model.Known("vessels")) do put(e, Look("vessel", VESSEL.size, VESSEL[e.vessel], VESSEL.color)) end
	end
	if not on.vignettes then return end
	for _, e in ipairs(Model.Known("vignettes")) do put(e, Look("vignette", VIGNETTE.size, e, VIGNETTE.color)) end
end, Rev, { lines = Lines, cluster = true })

-- Their gear rows.
Menus.Layer({ key = "flight", label = "Flight points", group = "places", tip = "Flight masters you can fly to or from." })
Menus.Layer({ key = "dungeons", label = "Dungeons & raids", group = "places", tip = "Dungeon and raid entrances." })
Menus.Layer({ key = "transports", label = "Boats & zeppelins", group = "places",
	tip = "Piers, zeppelin towers and tram stations, and the vessels under way once you've ridden them." })
Menus.Layer({ key = "graveyards", label = "Graveyards", group = "places",
	tip = "Where your spirit goes when you release." })
Menus.Layer({ key = "areaPOIs", label = "Points of interest", group = "places", tip = "Places the game marks in each zone." })
-- (vignettes: the gear's "Rares & treasures" row turns them with the rares, ui/Menus.lua)
