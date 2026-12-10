-- Dungeon and raid maps (atlas/Instances.lua): on a floor map (-instanceID), the floor's picture on its rectangle
-- (the "floor" layer, scaled with the zoom as the tiles are), a row of its floors under the title to pick one
-- (none for one floor), the picture's credit in the corner, and the floor's pins on the places layer (ui/Places.lua
-- draws Floors.Pins()): bosses, the entrance, the ways to the other floors (a click on one goes there), quests and
-- items. The floor shown is the last you picked there (UI.saved.floors, by instance), else the first. In an instance
-- that hides where you are, the big map opens on its floor map (ui/Window.lua); the small map stays Blizzard's.

local _, ns = ...
local UI, Atlas, Runtime = ns.UI, ns.Atlas, ns.Runtime
local Engine, Camera, Window = UI.Engine, UI.Camera, UI.Window
local Get, Keep = Engine.Get, Engine.Keep

local Floors = { rev = 0 }
UI.Floors = Floors

local LEVEL = 1 -- the tiles' (a floor map has none)
local ROW_H, ROW_GAP, ROW_TOP = 20, 4, 30 -- px: the floor buttons', between them, the row under the view's top
local RANK = { [1] = "Elite", [2] = "Rare elite", [3] = "Boss", [4] = "Rare" }

-- The floor shown on instance inst's map.
function Floors.Of(inst)
	local m = Atlas.InstanceMap(inst)
	if not m then return nil end
	local s = UI.saved and UI.saved.floors
	local n = s and s[inst]
	return m.floors[n] and n or 1
end

function Floors.Set(inst, n)
	local s = UI.saved
	if not s then return end
	s.floors = s.floors or {}
	s.floors[inst] = n
	Floors.rev = Floors.rev + 1
end

-- The instance with floors whose entrance a dungeon place is (Known("places"): Atlas's, keyed by its instance, or the
-- game's, by its journal's, its marker a few hundred yards from where Atlas puts the entrance): among Atlas's entrances
-- within NAMED tiles, the one whose name holds the place's (or the other way round), else the nearest within NEAR;
-- nil: none.
local NAMED, NEAR = 1, 0.3 -- tiles (530 yd, 160 yd)
local function Named(a, b)
	a, b = a:lower(), b:lower()
	return a:find(b, 1, true) ~= nil or b:find(a, 1, true) ~= nil
end
function Floors.Entrance(e)
	local p = e.pos
	local best, d, named = nil, nil, false
	for _, x in ipairs(Atlas.Dungeons(p.inst)) do
		local dd = (x.col - p.col) ^ 2 + (x.row - p.row) ^ 2
		if Atlas.InstanceMap(x.id) and dd <= NAMED * NAMED then
			local n = e.name ~= nil and Named(x.name, e.name)
			if n and not named or n == named and not (d and dd >= d) then best, d, named = x.id, dd, n end
		end
	end
	if named or d and d <= NEAR * NEAR then return best end
end

-- Instance inst's floor map on the big map, whole (a dungeon entrance's Open map: ui/Track.lua).
function Floors.Open(inst)
	if not UI.BigMap.big then UI.BigMap.Toggle() end
	UI.Menus.ShowMap(-inst)
end

---------------------------------------------------------------------------
-- The picture
---------------------------------------------------------------------------

local function Make(c)
	local t = c:CreateTexture(nil, "BACKGROUND")
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	return t
end

UI.FloorLayer = Engine.Layer("floor", LEVEL, function(c, map)
	local inst = Atlas.FloorOf(map)
	if not inst then return true end
	local n = Floors.Of(inst)
	local floor = Atlas.InstanceMap(inst).floors[n]
	local c0, r0, c1, r1 = Atlas.FloorRect(floor)
	local key = inst .. ":" .. n
	local t = Keep(c, "floor", key) or Get(c, "floor", "tex", Make, key)
	if t.file ~= floor.file then
		t.file = floor.file
		t:SetTexture(floor.file)
		t:SetTexCoord(0, 1, 0, floor.h / 1024)
	end
	t:SetPoint("TOPLEFT", c, "TOPLEFT", (c0 - c.ox) * c.zoom, -(r0 - c.oy) * c.zoom)
	t:SetSize((c1 - c0) * c.zoom, (r1 - r0) * c.zoom)
end, function() return Floors.rev end, "scale")

---------------------------------------------------------------------------
-- The pins (drawn on the places layer)
---------------------------------------------------------------------------

local TYPES = {
	boss = { name = "Boss", size = 20, icon = { atlas = "dungeonskull" }, tip = "A dungeon's or raid's boss, where it stands." },
	floorLink = { name = "Floor change", size = 18, icon = { atlas = "CaveUnderground-Down" },
		tip = "Stairs, a ramp or a portal to another floor: click it to go there." },
	instanceEntrance = { name = "Dungeon entrance", size = 18, icon = { atlas = "dungeon" }, tip = "Where you come in." },
	instanceQuest = { name = "Dungeon quest", size = 18, icon = { atlas = "questnormal" },
		tip = "A quest given or handed in inside the dungeon." },
	instanceItem = { name = "Dungeon item", size = 18, icon = { texture = "Interface\\Icons\\INV_Misc_Bag_10" },
		tip = "A quest item to find inside the dungeon." },
}
local LOOKS = {}
for id, t in pairs(TYPES) do
	UI.PinTypes.Add({ id = id, family = "places", name = t.name, look = { size = t.size, icon = t.icon }, big = "always", tip = t.tip })
	LOOKS[id] = { size = t.size, icon = t.icon, type = id }
end
LOOKS.up = { size = 18, icon = { atlas = "CaveUnderground-Up" }, type = "floorLink" }
LOOKS.questend = { size = 18, icon = { atlas = "questturnin" }, type = "instanceQuest" }
local ITEM_ICONS = {} -- item -> its look (its own icon where Atlas has it)

local function Look(p)
	if p.kind == "boss" then return LOOKS.boss end
	if p.kind == "entrance" then return LOOKS.instanceEntrance end
	if p.kind == "level" then return p.up and LOOKS.up or LOOKS.floorLink end
	if p.kind == "queststart" then return LOOKS.instanceQuest end
	if p.kind == "questend" then return LOOKS.questend end
	local l = ITEM_ICONS[p.item]
	if not l then
		local it = Atlas.Item(p.item)
		l = it and it.icon and { size = 18, icon = { texture = it.icon }, type = "instanceItem" } or LOOKS.instanceItem
		ITEM_ICONS[p.item] = l
	end
	return l
end

local entries, at = {}, nil -- the shown floor's, made again when it changes
-- The floor shown's pins as MM.Known-shaped entries (kind "floors"), with their looks: e, look, e, look...
function Floors.Pins(map)
	local inst = Atlas.FloorOf(map)
	local key = inst and inst .. ":" .. Floors.Of(inst)
	if key == at then return entries end
	at, entries = key, {}
	if not inst then return entries end
	local n = Floors.Of(inst)
	for _, p in ipairs(Atlas.InstancePins(inst, n)) do
		local e = { key = "floor:" .. p.key, kind = "floors", pin = p, inst = inst, live = false,
			pos = { inst = map, col = p.col, row = p.row } }
		if p.kind == "boss" then
			e.name = p.name
		elseif p.kind == "level" then
			e.name = Atlas.InstanceMap(inst).floors[p.to].name
		elseif p.kind == "entrance" then
			e.name = "Entrance"
		elseif p.kind == "item" then
			local it = Atlas.Item(p.item)
			e.name = it and it.name or ("Item " .. p.item)
		else
			e.name = p.name or ("Quest " .. p.quest)
		end
		entries[#entries + 1] = e
		entries[#entries + 1] = Look(p)
	end
	return entries
end

-- Its tooltip: the name, then what it is.
function Floors.Lines(e)
	local p = e.pin
	if p.kind == "boss" then
		local what = RANK[p.rank] or "Boss"
		return e.name, p.level and (what .. ", level " .. p.level) or what
	end
	if p.kind == "level" then return e.name, (p.up and "Up" or "Down") .. " to this floor: click to go there" end
	if p.kind == "entrance" then return Atlas.InstanceMap(e.inst).name, "Entrance" end
	if p.kind == "item" then return e.name, "Quest item", p.hint end
	return e.name, p.kind == "queststart" and "Quest: starts here" or "Quest: hand it in here"
end

-- Its popup's actions (ui/Track.lua): a way to another floor goes there; none else (no waypoint inside).
function Floors.Actions(e)
	local p = e.pin
	if p.kind ~= "level" then return {} end
	return { { "Go to " .. e.name, function() Floors.Set(e.inst, p.to) end, word = "Go" } }
end

---------------------------------------------------------------------------
-- The floor row and the credit
---------------------------------------------------------------------------

local row = CreateFrame("Frame", nil, Window.view)
row:SetPoint("TOP", Window.view, "TOP", 0, -ROW_TOP)
row:SetSize(1, ROW_H)
row:SetFrameLevel(Window.view:GetFrameLevel() + 20)
row:Hide()
local buttons = {}
Floors.row, Floors.buttons = row, buttons -- (tools/tests/test_floors.py)
local credit = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
credit:SetTextColor(0.8, 0.8, 0.8, 0.9)

local function Button(i)
	local b = buttons[i]
	if b then return b end
	b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
	b:SetHeight(ROW_H)
	b:SetScript("OnClick", Runtime.Wrap("map: floor", function(self) Floors.Set(self.inst, self.n) end))
	buttons[i] = b
	return b
end

local shown -- what the row shows: "inst:floor", or false
Runtime.Step("ui", "map: floors", function()
	local inst = UI.BigMap.big and Atlas.FloorOf(Camera.inst)
	local want = inst and inst .. ":" .. Floors.Of(inst) or false
	if want == shown then return end
	shown = want
	if not inst then
		row:Hide()
		return
	end
	local m, n = Atlas.InstanceMap(inst), Floors.Of(inst)
	local w = 0
	for i, f in ipairs(m.floors) do
		local b = Button(i)
		b.inst, b.n = inst, i
		b:SetText(f.name)
		b:SetWidth(b:GetFontString():GetStringWidth() + 20)
		b:ClearAllPoints()
		b:SetPoint("LEFT", row, "LEFT", w, 0)
		b:SetEnabled(i ~= n)
		b:SetShown(#m.floors > 1)
		w = w + b:GetWidth() + ROW_GAP
	end
	for i = #m.floors + 1, #buttons do buttons[i]:Hide() end
	row:SetWidth(math.max(1, w - ROW_GAP))
	local by = m.floors[n].credit
	credit:ClearAllPoints()
	credit:SetPoint("BOTTOMLEFT", Window.view, "BOTTOMLEFT", 8, 8)
	credit:SetText(by and ("Map: " .. by) or "")
	row:Show()
end, { shownOnly = Window.frame })
