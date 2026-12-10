-- The boats and zeppelins under way: Known("vessels") (model/Transports.lua: the routes whose timetable you've learned
-- by riding them), those on the map shown, each where its timetable says it is now, in its pier's art (a tram's: a
-- dot). Not an engine layer: drawn as the party's dots are (ui/Group.lua), each a texture placed again whenever Model's
-- list moves (each half second) or the view does; a layer laying out its pins again every half second dropped the
-- vessel from every other layout in the client. Under the cursor (no pin there: ui/Pins.lua's go first), its tooltip:
-- its next stop and when (ui/Places.lua's VesselLines). Its type: Vessel under way (Settings > Pins > Places: shown or
-- not, its size, 100% of 20 px, and opacity).

local _, ns = ...
local UI, Model, Runtime = ns.UI, ns.Model, ns.Runtime
local Camera, Window, Pins, Tip = UI.Camera, UI.Window, UI.Pins, UI.Tip
local Maths = ns.Atlas.Camera

local LEVEL = 12 -- over the places (11), under the party (13)
local SIZE = 20 -- px, at 100%
local ART = { ship = "ShipMissionIcon-Training-Map", zeppelin = "flightpath" }
local DOT = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- a tram's
local TRAM = { 0.75, 0.8, 0.9 }
local NONE = {}

local Types = UI.PinTypes
Types.Add({ id = "vessel", family = "places", name = "Vessel under way", look = { size = SIZE, icon = { atlas = ART.ship } },
	big = "always", tip = "A boat or zeppelin where its timetable says it is now: ride it once and MagicMap learns when it sails." })

local Vessels = {}
UI.Vessels = Vessels

local view = Window.view
local frame = CreateFrame("Frame", nil, view)
frame:SetAllPoints()
frame:SetFrameLevel(view:GetFrameLevel() + LEVEL + 2) -- (as a pin layer's pins stand)
local tip = CreateFrame("Frame", nil, frame) -- the tooltip's owner, on the vessel under the cursor
tip:SetSize(SIZE, SIZE)
local marks, shown = {}, 0 -- 1..shown on the map
Vessels.marks = marks

local function Mark(i)
	local t = marks[i]
	if not t then
		t = frame:CreateTexture(nil, "ARTWORK")
		t:SetSnapToPixelGrid(false)
		t:SetTexelSnappingBias(0)
		marks[i] = t
	end
	return t
end

-- Its art for kind: the pier's atlas, else a dot of TRAM's colour.
local function Art(t, kind)
	if t.kind == kind then return end
	t.kind = kind
	local atlas = ART[kind]
	if atlas and C_Texture.GetAtlasInfo(atlas) then
		t:SetAtlas(atlas, false)
		t:SetVertexColor(1, 1, 1, 1)
	else
		t:SetTexture(DOT)
		t:SetVertexColor(TRAM[1], TRAM[2], TRAM[3], 1)
	end
end

-- The marks as placed last: Known's rev, the camera, the view's size, the map, the type's style.
local at = { rev = -1 }
local size = SIZE
local function Place()
	local list, rev = Model.Known("vessels")
	local st, srev = Types.Of("vessel"), Types.Rev()
	local on = st.show
	if shown == 0 and not (on and list[1]) then return end
	local cam, w, h = Camera.cam, Window.Size()
	local inst = Camera.inst
	if at.rev == rev and at.cx == cam.cx and at.cy == cam.cy and at.zoom == cam.zoom and at.w == w and at.h == h
		and at.inst == inst and at.on == on and at.style == srev then return end
	at.rev, at.cx, at.cy, at.zoom, at.w, at.h, at.inst, at.on, at.style = rev, cam.cx, cam.cy, cam.zoom, w, h, inst, on, srev
	size = SIZE * st.size
	if frame.alpha ~= st.alpha then
		frame.alpha = st.alpha
		frame:SetAlpha(st.alpha)
	end
	local n = 0
	for _, e in ipairs(on and list or NONE) do
		local p = e.pos
		local x, y = Maths.TileToScreen(cam, w, h, p.col, p.row)
		if p.inst == inst and x >= -size and x <= w + size and y >= -size and y <= h + size then
			n = n + 1
			local t = Mark(n)
			t.entry = e
			Art(t, e.vessel)
			if t.size ~= size then
				t.size = size
				t:SetSize(size, size)
			end
			if t.x ~= x or t.y ~= y then
				t.x, t.y = x, y
				t:SetPoint("CENTER", frame, "TOPLEFT", x, -y)
			end
			if not t.shown then t.shown = true; t:Show() end
		end
	end
	for i = n + 1, shown do
		marks[i].shown, marks[i].entry = false, nil
		marks[i]:Hide()
	end
	shown = n
end

-- The vessel under the cursor (the nearest within its size), while the view has the mouse and no pin's there.
local inside, hovered = false, nil
view:HookScript("OnEnter", Runtime.Wrap("map: vessels entered", function() inside = true end))
view:HookScript("OnLeave", Runtime.Wrap("map: vessels left", function() inside = false end))

local function Under()
	local mm = Model.minimap
	if not (inside or mm and mm.mouse) or mm and mm.blip or Pins.Hovered() then return nil end
	local x, y = Window.Cursor()
	local best, d
	for i = 1, shown do
		local t = marks[i]
		local dx, dy = t.x - x, t.y - y
		if math.abs(dx) <= size / 2 and math.abs(dy) <= size / 2 and not (best and dx * dx + dy * dy >= d) then
			best, d = t, dx * dx + dy * dy
		end
	end
	return best
end

local function Hover(t)
	local e = t and t.entry
	if e == hovered then return end
	if hovered and GameTooltip:IsOwned(tip) then GameTooltip:Hide() end
	hovered = e
	if not e then return end
	tip:SetPoint("CENTER", frame, "TOPLEFT", t.x, -t.y)
	GameTooltip:SetOwner(tip, "ANCHOR_RIGHT")
	local title, line = UI.VesselLines(e)
	GameTooltip:AddLine(title or e.name, 1, 1, 1)
	Tip.Title(Tip.Last(GameTooltip))
	if line then Tip.Sub(GameTooltip, line) end
	GameTooltip:Show()
end

Runtime.Step("ui", "map: vessels", function()
	Place()
	Hover(Under())
end, { shownOnly = Window.frame })
Window.frame:HookScript("OnHide", Runtime.Wrap("map: vessels hidden", function() hovered = nil end))
