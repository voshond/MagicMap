-- The window's chrome: the template's frame gives way to FramesUI's box (ui/Kit.lua: the bagsmith theme's border),
-- or, by Settings > General > Map window > Border, the client's metal border on all four sides (its frame atlases) or
-- Blizzard's tooltip edge (Chrome.SetBorder). Inside it, the window's layout: FramesUI's SplitPanel, the map's pane on
-- the left (the view fills it) and the quest log's on the right (ui/QuestLog.lua), its rail dragged to size it, the
-- pane shown only while the quest log is (Chrome.SetSide). Above it: the band (title, gear, mode: ui/Title.lua,
-- ui/Controls.lua), the map's controls and the resize grip at the window's corner. Everything else of the template
-- is hidden. The view and what Chrome.OnInsets places follow the shown border's insets.

local _, ns = ...
local UI = ns.UI
local Runtime = ns.Runtime
local Window, Kit = UI.Window, UI.Kit
local frame, view = Window.frame, Window.view

local MAX_INSET = 6 -- px a side, at most
local LEVEL_BORDER, LEVEL_BAND, LEVEL_CONTROLS, LEVEL_GRIP = 505, 515, 518, 520 -- over the frame's

local Chrome = { CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask" }
UI.Chrome = Chrome

-- An atlas piece with an optional vertical flip: file + texcoords set here (not SetAtlas)
-- so the bottom corners and edge mirror for the top.
local function Piece(parent, atlas, flipV)
	local info = C_Texture.GetAtlasInfo(atlas)
	local t = parent:CreateTexture(nil, "OVERLAY")
	t:SetTexture(info.file)
	local l, r, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	if flipV then top, bottom = bottom, top end
	t:SetTexCoord(l, r, top, bottom)
	t:SetSize(info.width, info.height)
	return t
end

-- ref: the template's NineSlice, whose corners say where the art sits. b.insets = { left,
-- top, right, bottom }: how far in the border reaches, so the view stops there.
local function Border(level, ref)
	local b = CreateFrame("Frame", nil, frame)
	b:SetAllPoints()
	b:SetFrameLevel(level)
	-- Only the thin bottom corners and edges; the top ones carry a header bar.
	local bl = Piece(b, "UI-Frame-Metal-CornerBottomLeft")
	local br = Piece(b, "UI-Frame-Metal-CornerBottomRight")
	local tl = Piece(b, "UI-Frame-Metal-CornerBottomLeft", true)
	local tr = Piece(b, "UI-Frame-Metal-CornerBottomRight", true)
	local bottom = Piece(b, "_UI-Frame-Metal-EdgeBottom")
	local top = Piece(b, "_UI-Frame-Metal-EdgeBottom", true)
	local left = Piece(b, "!UI-Frame-Metal-EdgeLeft")
	local right = Piece(b, "!UI-Frame-Metal-EdgeRight")
	-- The corner art carries padding; the template knows where it sits.
	local lx, y, rx = -3, -3, 3
	if ref and ref.BottomLeftCorner and ref.BottomRightCorner then
		local _, _, _, x1, y1 = ref.BottomLeftCorner:GetPoint(1)
		local _, _, _, x2 = ref.BottomRightCorner:GetPoint(1)
		if x1 and y1 and x2 then lx, y, rx = x1, y1, x2 end
	end
	bl:SetPoint("BOTTOMLEFT", lx, y)
	br:SetPoint("BOTTOMRIGHT", rx, y)
	tl:SetPoint("TOPLEFT", lx, -y)
	tr:SetPoint("TOPRIGHT", rx, -y)
	-- Edges are uniform strips: stretched, they look tiled.
	bottom:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT")
	bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
	top:SetPoint("TOPLEFT", tl, "TOPRIGHT")
	top:SetPoint("TOPRIGHT", tr, "TOPLEFT")
	left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
	left:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
	right:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT")
	right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
	-- Each edge starts |lx| (|y|) outside the frame; a pixel of overlap so nothing shows
	-- between the art and what it frames; capped (L2).
	local function In(thickness, outside)
		return math.max(2, math.min(MAX_INSET, math.floor((thickness or 0) - outside - 1)))
	end
	b.insets = { In(left:GetWidth(), -lx), In(top:GetHeight(), -y), In(right:GetWidth(), rx), In(bottom:GetHeight(), -y) }
	return b
end

-- Settings > General > Map window > Border's other look: Blizzard's chamfered tooltip edge, as unit-frames draws its
-- frames (Backdrop.lua, Theme.lua: "Blizzard Tooltip", 12, grey 0.5). Edge only: its background would cover the
-- view under it, so the dark behind the corners is the frame's own (TOOLTIP_BACKING, below).
local TOOLTIP_EDGE, TOOLTIP_BG = "Interface\\Tooltips\\UI-Tooltip-Border", "Interface\\Tooltips\\UI-Tooltip-Background"
local TOOLTIP_SIZE, TOOLTIP_INSET, TOOLTIP_GREY = 12, 3, 0.5
local TOOLTIP_BACKING = { 0, 0, 0, 0.85 }
local function Tooltip(level)
	local b = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	b:SetAllPoints()
	b:SetFrameLevel(level)
	b:SetBackdrop({ edgeFile = TOOLTIP_EDGE, edgeSize = TOOLTIP_SIZE })
	b:SetBackdropBorderColor(TOOLTIP_GREY, TOOLTIP_GREY, TOOLTIP_GREY, 1)
	b.insets = { TOOLTIP_INSET, TOOLTIP_INSET, TOOLTIP_INSET, TOOLTIP_INSET }
	return b
end

-- FramesUI's box (the bagsmith theme's border): the window's own look, its lines over the map's edge; its fill is
-- the frame's own (framedFill, below: under the view). Its insets: the split's edge, where its panes start
-- (SplitPanel.Edges), so the rail tees into its walls.
local function Framed(level)
	local b = CreateFrame("Frame", nil, frame)
	b:SetAllPoints()
	b:SetFrameLevel(level)
	b.box = Kit:Box(b, { fill = false })
	return b
end

local base = frame:GetFrameLevel()

local borders = { framesui = Framed(base + LEVEL_BORDER), metal = Border(base + LEVEL_BORDER, frame.NineSlice),
	tooltip = Tooltip(base + LEVEL_BORDER) }
Chrome.borders = borders
Chrome.border = borders.metal -- the one shown (Chrome.SetBorder)

-- The band: above the border, holding the zone line and its buttons. No mouse of its own.
local band = CreateFrame("Frame", nil, frame)
band:SetFrameLevel(base + LEVEL_BAND)
band:SetAllPoints()
Chrome.band = band

-- At the window's corner, 4 px in from it (over the quest log's pane when it shows): it sizes the whole window.
local grip = CreateFrame("Button", nil, frame)
grip:SetSize(14, 14)
grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
grip:SetFrameLevel(base + LEVEL_GRIP)
grip:SetAlpha(0.8)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:SetScript("OnMouseDown", Runtime.Wrap("map: resize", function() if not UI.Window.locked then frame:StartSizing("BOTTOMRIGHT") end end))
grip:SetScript("OnMouseUp", Runtime.Wrap("map: resized", function()
	frame:StopMovingOrSizing()
	Window.Moved()
end))
Chrome.grip = grip

-- Inside the map, shown while you hover: the zoom buttons and reset (ui/Controls.lua).
local controls = CreateFrame("Frame", nil, frame)
controls:SetAllPoints(view)
controls:SetFrameLevel(base + LEVEL_CONTROLS) -- under the grip
Chrome.controls = controls

-- The pills' frame (ui/Controls.lua: the quest and tracking pills): at the controls' level, but not under them, so a pill
-- can stay shown at full alpha when they fade.
local overlay = CreateFrame("Frame", nil, frame)
overlay:SetAllPoints(view)
overlay:SetFrameLevel(base + LEVEL_CONTROLS)
Chrome.overlay = overlay

-- Both span the map over everything on it, other addons' pins too (Questie's, ui/Sockets.lua's world socket): they take
-- no mouse themselves, only their buttons and pills do. One taking it in the client hid the borrowed pins' tooltips
-- under it (all but those near you, on the minimap socket's higher level); Chrome.Unblock keeps them see-through.
local function Unblock(f)
	f:EnableMouse(false)
	f:EnableMouseWheel(false)
end
function Chrome.Unblock()
	Unblock(controls)
	Unblock(overlay)
end
Chrome.Unblock()

-- Where Blizzard's mail and crafting-order indicators (MinimapCluster.IndicatorFrame) hang while the takeover hides
-- their cluster (#23: View.chrome.indicators, game/Chrome.lua): the map's top right, as on Blizzard's minimap; on the
-- pills' frame, so at full alpha whatever Buttons at rest.
local indicators = CreateFrame("Frame", nil, overlay)
indicators:SetSize(1, 1)
indicators:SetPoint("TOPRIGHT", view, "TOPRIGHT", -3, -3)
Chrome.indicators = indicators

-- The window's layout: the map's pane and the quest log's, split by a rail (FramesUI's SplitPanel, no box of its own:
-- its rail tees into the window's border), made on the window's first show (below). The quest log's pane starts hidden
-- (Chrome.SetSide); its width is saved (UI.saved.questlogWidth) after a drag.
local QUESTLOG_W, QUESTLOG_MIN, QUESTLOG_MAX = 300, 240, 520
local split
Chrome.QUESTLOG_W = QUESTLOG_W

-- Everything of the template but its border's art goes; the map stops where that art begins.
local KEEP = { [view] = true, [band] = true, [grip] = true, [borders.metal] = true, [borders.tooltip] = true,
	[borders.framesui] = true, [controls] = true, [overlay] = true }
for _, r in ipairs({ frame:GetRegions() }) do r:Hide() end
for _, c in ipairs({ frame:GetChildren() }) do
	if not KEEP[c] then c:Hide() end
end

-- The tooltip border's dark: on the frame, under the view, showing round its edge and behind the chamfered corners.
local backing = frame:CreateTexture(nil, "BACKGROUND")
backing:SetTexture(TOOLTIP_BG)
backing:SetVertexColor(unpack(TOOLTIP_BACKING))
backing:SetPoint("TOPLEFT", TOOLTIP_INSET, -TOOLTIP_INSET)
backing:SetPoint("BOTTOMRIGHT", -TOOLTIP_INSET, TOOLTIP_INSET)
Chrome.backing = backing
-- Inset as the box's own fill would be (Box:GetInset): out to the frame's edge it hides the box's soft outer shadow
-- under a hard dark line.
local framedFill = frame:CreateTexture(nil, "BACKGROUND")
framedFill:SetColorTexture(Kit:ColorRGBA("panel"))
Chrome.framedFill = framedFill

-- Who places by the border's insets (ui/Controls.lua: the zoom buttons, the quest pill): fn(insets), now and on each change.
local placed = {}
function Chrome.OnInsets(fn)
	placed[#placed + 1] = fn
	fn(Chrome.border.insets)
end

-- FramesUI's insets: where its split's panes start (SplitPanel.Edges). Its texels are whole pixels at the scale the
-- window has now, so they're measured again on each layout: kept from the load, the panes started a few pixels in
-- from the box's top and left lines once the client's scale settled. Changed in place (ui/QuestLog.lua keeps the
-- table); true if they changed.
local function Measure()
	local lead, trail = split:Edges()
	local i = borders.framesui.insets
	Chrome.RAIL = select(2, split.box:GetMetrics()) -- the rail's line between the panes (a texel), as the map loses it
	if i[1] == lead and i[3] == trail then return false end
	i[1], i[2], i[3], i[4] = lead, lead, trail, trail
	return true
end

-- The split inside the border shown (FramesUI's: out to its walls, so its panes start at the insets), laid out again as
-- the window's size changes; the view fills the map's pane.
Chrome.side = 0
local function PlaceSplit()
	if not split then return end -- (placed once made: a resize before the window's first show)
	local moved = Measure() and Chrome.border == borders.framesui
	local inset = borders.framesui.box:GetInset()
	framedFill:ClearAllPoints()
	framedFill:SetPoint("TOPLEFT", inset, -inset)
	framedFill:SetPoint("BOTTOMRIGHT", -inset, inset)
	local f = split:GetFrame()
	local insets = Chrome.border.insets
	local lead, trail = split:Edges()
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", insets[1] - lead, -(insets[2] - lead))
	f:SetPoint("BOTTOMRIGHT", -(insets[3] - trail), insets[4] - trail)
	split:Layout()
	if moved then
		for _, fn in ipairs(placed) do fn(Chrome.border.insets) end
	end
end
local function PlaceView()
	PlaceSplit()
	view:ClearAllPoints()
	view:SetAllPoints(Chrome.mapPane)
end
frame:HookScript("OnSizeChanged", Runtime.Wrap("map: layout", PlaceSplit))

-- Settings > General > Map window > Border: "framesui" (the window's own), "metal" (the client's frame) or "tooltip";
-- the view and all placed by it follow. FramesUI's insets are where its split's panes start.
borders.framesui.insets = {} -- (measured once the split is made)
function Chrome.SetBorder(style)
	local shown = borders[style] or borders.framesui
	for _, b in pairs(borders) do b:SetShown(b == shown) end
	backing:SetShown(shown == borders.tooltip)
	framedFill:SetShown(shown == borders.framesui)
	Chrome.border = shown
	if not split then return end -- (placed once made)
	PlaceView()
	for _, fn in ipairs(placed) do fn(shown.insets) end
end

-- The quest log's pane shown (px: its width, the saved one if dragged) or hidden (0): the map's pane (and the controls
-- and pills placed on it) narrows to leave it. Chrome.side: its width while shown, else 0.
function Chrome.SetSide(px)
	local on = px > 0
	local want = on and (UI.saved and UI.saved.questlogWidth or px) or 0
	if want == Chrome.side then return end
	Chrome.side = want
	if on then split:SetSizes({ questlog = want }) end
	split:SetPaneShown("questlog", on)
	split:Layout()
end

-- Who follows the quest log pane's width as it's dragged: fn(px).
function Chrome.OnSide(fn)
	Chrome.sided = Chrome.sided or {}
	Chrome.sided[#Chrome.sided + 1] = fn
end
Chrome.SetBorder("framesui")

-- The split, made with the window's other widgets on its first show (ui/Window.lua), its insets measured and the view
-- placed in its map's pane by the border shown.
Window.OnBuild(function()
	split = Kit:SplitPanel(frame, { border = false, padding = 0,
		panes = { { key = "map", min = 200, padding = 0 }, { key = "questlog", size = QUESTLOG_W, min = QUESTLOG_MIN,
			max = QUESTLOG_MAX, padding = 0 } },
		onResize = Runtime.Wrap("map: split", function(_, sizes)
			if sizes.questlog then
				UI.saved.questlogWidth = sizes.questlog
				Chrome.side = sizes.questlog
				for _, fn in ipairs(Chrome.sided or {}) do fn(sizes.questlog) end
			end
		end) })
	split:GetFrame():SetFrameLevel(base + 2) -- (over the view, under the layers on it: the rail alone takes the mouse)
	split:SetPaneShown("questlog", false)
	Chrome.split = split
	Chrome.mapPane, Chrome.questPane = split:GetPane("map"), split:GetPane("questlog")
	Measure()
	PlaceView()
end)
