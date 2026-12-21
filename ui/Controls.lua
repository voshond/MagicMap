-- The window's buttons: on the band, right-aligned on the title's line,
-- the AddOns button, the gear and the mode button (grow, and on the big map shrink: ui/BigMap.lua), each a FramesUI
-- icon button with its gold symbol (MapButton);
-- inside the map, bottom left the quest pill (what you track: its name, progress, yards and time to it over a faint
-- fill of how far you've come), bottom right the zoom buttons, above them the
-- reset while the map is off its default (not following you, or not at the default zoom). They and
-- the grip fade in while you hover (away from the map, as faint as Buttons at rest: hidden by
-- default), and each has a tip, its name. Their settings (ui/Feel.lua): General > Map window >
-- Buttons at rest, and the Quest pill page (declared at the bottom: what it shows and says, its fill, its fade, its
-- backing and size).

local _, ns = ...
local UI = ns.UI
local Atlas, Model, Runtime = ns.Atlas, ns.Model, ns.Runtime
local Camera, Window, Chrome, Menus, Kit = UI.Camera, UI.Window, UI.Chrome, UI.Menus, UI.Kit

local HEADER_ICON = 20 -- px
local PAD = 12 -- px from the map's edges
local FADE = 0.15 -- s, hover reveal
local REACH = HEADER_ICON + 12 -- the title's line counts as over the map
local GRIP_ALPHA = 0.8
local TIP_DELAY = 0.35 -- s
local FONT = UI.Kit.FONTS.medium

local Controls = {}
UI.Controls = Controls

-- The first of these atlases the client has, if any.
local function FirstAtlas(...)
	for i = 1, select("#", ...) do
		local name = select(i, ...)
		if C_Texture.GetAtlasInfo(name) then return name end
	end
end

-- A map button: FramesUI's bare icon button showing one of its gold symbols, size px square, in MagicMap's own map
-- variant (ui/Kit.lua: near full gold at rest, full under the mouse, amber while pressed or selected), and under the
-- mouse a copy of the symbol added over it (a glow). Its frame, with .widget.
local GLOW = 0.5
local function MapButton(parent, symbol, size)
	local w = Kit:IconButton(parent, { symbol = symbol, variant = "map", height = size, iconSize = size })
	local b = w:GetFrame()
	local glow = b:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints(w.icon)
	glow:SetBlendMode("ADD")
	glow:SetAlpha(GLOW)
	Kit.Pieces.SetSymbol(glow, symbol)
	b.widget, b.glow, b.symbol = w, glow, symbol
	return b
end
-- Another symbol on a map button, in its gold or "plain" (white, shaded the same way).
local function SetSymbol(b, symbol, finish)
	if b.symbol == symbol and b.finish == finish then return end
	b.symbol, b.finish = symbol, finish
	Kit.Pieces.SetSymbol(b.widget.icon, symbol, finish)
	Kit.Pieces.SetSymbol(b.glow, symbol, finish)
end
-- A map button that comes and goes with the map's state (the reset, the pin): shown always, seen and taking the mouse
-- only while on. A FramesUI widget restyles as it's shown (its OnShow: Apply, ~20 KB), and the reset shows the frame
-- a drag begins (R-P7).
local function SetOn(b, on)
	if b.on == on then return end
	b.on = on
	b:SetAlpha(on and 1 or 0)
	b:EnableMouse(on)
end
Controls.Button, Controls.SetSymbol = MapButton, SetSymbol

-- The buttons, made on the window's first show (ui/Window.lua's OnBuild: they're FramesUI widgets).
local mode, gear, addons, zoomOut, zoomIn, zoomReset, zoomPin
local ZOOM, ZOOM_GAP, ZOOM_Y = 20, 2, 6 -- px; ZOOM_Y: the -'s lift over the pill's bottom line (clear of the grip)
-- The quest pill's gap from the window's left and bottom borders is one: the border's insets differ, so its
-- bottom offset makes up the difference (bottomY), and the zoom buttons drop by as much. Set from the border shown
-- (Chrome.OnInsets, below the pill's Place).
local function BottomY(insets) return math.max(2, PAD + insets[1] - insets[4]) end
local bottomY = 0
Window.OnBuild(function()
	-- The band's: placed by the title (ui/Title.lua: above the map, or below at the screen's top).
	mode = MapButton(Chrome.band, "maximize_2", HEADER_ICON)
	gear = MapButton(Chrome.band, "settings", HEADER_ICON)
	gear:SetPoint("RIGHT", mode, "LEFT", -4, 0)
	-- The AddOns button, left of the gear: the minimap's buttons the takeover hides (ui/Menus.lua's AddOns). Shown only
	-- while you point at the map (Reveal), whatever Buttons at rest.
	addons = MapButton(Chrome.band, "puzzle", HEADER_ICON)
	addons:SetPoint("RIGHT", gear, "LEFT", -4, 0)
	Controls.mode, Controls.gear, Controls.addons = mode, gear, addons

	-- The zoom buttons, bottom right, a column of ZOOM px squares 2 px apart: - at the bottom, + over it.
	bottomY = BottomY(Chrome.border.insets)
	zoomOut = MapButton(Chrome.controls, "minus", ZOOM)
	zoomOut:SetPoint("BOTTOMRIGHT", -PAD, bottomY + ZOOM_Y)
	zoomIn = MapButton(Chrome.controls, "plus", ZOOM)
	zoomIn:SetPoint("BOTTOM", zoomOut, "TOP", 0, ZOOM_GAP)
	Controls.zoomIn, Controls.zoomOut = zoomIn, zoomOut

	-- Reset: above the +, shown only while the map is off its default: not following you, or the zoom isn't the
	-- default (UI.DefaultZoom(), ui/View.lua); a click flies back to you at that zoom (Motion.Reset).
	zoomReset = MapButton(Chrome.controls, "navigation", ZOOM)
	zoomReset:SetPoint("BOTTOM", zoomIn, "TOP", 0, ZOOM_GAP)
	SetOn(zoomReset, false)
	Controls.zoomReset = zoomReset

	-- Pin: above the reset, on the small map while it would go back by itself (Return to default on: Motion's idle
	-- return) and is off its default, or is pinned. A click holds this view till it's clicked again (Motion.Pin; till a
	-- reload, a reset, Track or Path to). Selected while pinned.
	zoomPin = MapButton(Chrome.controls, "pin", ZOOM)
	zoomPin:SetPoint("BOTTOM", zoomReset, "TOP", 0, ZOOM_GAP)
	function zoomPin.Lit(on) zoomPin.widget:SetSelected(on) end
	SetOn(zoomPin, false)
	Controls.zoomPin = zoomPin
end)

---------------------------------------------------------------------------
-- The quest pill (bottom left): the one pill for what you go to. With a target on this map (Model.Target: your
-- corpse, the quest you follow, your waypoint or the icon you track; UI.You.Target names it), that; else the quest
-- you follow (on another map: no distance); else nothing. On a small dark pill
-- that reads on any map. What it says is the pieces chosen on its page, in their order (as the title's,
-- ui/Title.lua): the name, the quest's progress, the yards to it (along the way, Model.Route, else straight) and
-- the time to arrive at your pace (now if you're moving, else the last pace you were seen at, else a run's: RUN).
-- Behind its text a faint gold fill, how far you've come: empty at the farthest you've been from this target since
-- you began going to it (where you started, unless you've wandered further off since: so it never runs backwards
-- past empty, and a target picked from across the zone starts empty however far it is), full on arriving (inside
-- its area). Worked out every EVERY s from Model's quest list and the target; its text fitted again only
-- when it changes. Always at full alpha (it shows only what you go to); on the followed quest
-- it is that quest's pin: hovering it shows the quest's tooltip and lights its area, a click (either button) grows it
-- into the popup (ui/Popup.lua; ui/Track.lua's Actions: Stop tracking or pathing, the other mode, Open in quest log).
-- Otherwise it takes no mouse. While it shows what you track or path to (not your corpse), a small x at its right
-- end lets it go (Track.Clear). Its look is FramesUI's progress bar (ui/Kit.lua: below).
---------------------------------------------------------------------------

-- The pill's layout (Settings > Advanced > Pill layout; these its defaults, px in the pill's own units): its height;
-- the padding at its ends (the icon's left, the x glyph's right; without the x, PAD_PLAIN more); the icon's size
-- and its gap to the text; the text's size (the rest's a point smaller) and the gap before the rest; the gap
-- left of the x and its alpha at rest.
local LOOK = { height = 20, pad = 4, icon = 10, iconGap = 2.3, text = 9, textGap = 5, xGap = 5.4, xAlpha = 0.35 }
local PAD_PLAIN = 3
local ZOOM_COL = 30 -- px at the map's right kept clear of the line: the zoom buttons' column and a gap
local EVERY = 0.3 -- s between looks: three or so a second (the yards change as you walk)
local RUN = 7 -- yd/s, a run
local YARDS_STEP = 10 -- yards are rounded to this from 100 up: no flicker while you walk
local SEP = "  \194\183  " -- between the secondary pieces
local ELLIPSIS = "\226\128\166" -- "…" in UTF-8
local BAR = { 1, 0.82, 0.25, 0.6 } -- the fill: the title's gold (its colour Settings > Quests > Quest pill: Bar colour)
local BAR_COLORS = {
	{ "Gold", { 1, 0.82, 0.25 } }, { "Parchment", { 1, 0.93, 0.76 } }, { "White", { 1, 1, 1 } },
	{ "Green", { 0.35, 0.9, 0.35 } }, { "Sky", { 0.45, 0.75, 1 } }, { "Rose", { 1, 0.5, 0.6 } },
}

-- On Chrome.overlay, not under the controls: the line shows at full alpha while it shows a target,
-- and fades with the controls otherwise (the step below).
local overlay = Chrome.overlay
local line = CreateFrame("Frame", nil, overlay) -- (placed by Place, once the border's insets are known)
line:SetHeight(LOOK.height)
line:Hide()
local tracked = false -- the line shows a target (or the followed quest)
local followedQuest -- the followed quest's Known entry, while the line shows it
local hover = 1 -- the controls' fade (the step below)

-- The icon: the quest log tab's for a quest (filled: the client has no outline of it to pair with; the zone's count
-- dimmed), your corpse's and your waypoint's own (ui/You.lua's) for those.
local questAtlas = FirstAtlas("questlog-tab-icon-quest", "QuestNormal")
local ICONS = { quest = questAtlas, corpse = "deathrecap-icon-tombstone", waypoint = "Waypoint-MapPin-Tracked" }
local icon = line:CreateTexture(nil, "ARTWORK")
if questAtlas then icon:SetAtlas(questAtlas) else icon:Hide() end
local iconKind = "quest"
-- The pill's art: FramesUI's ProgressBar (ui/Kit.lua: the Slider's track, the fill inside it at its share), as wide
-- as the pill, under its icon, texts and x, made on the window's first show. The fill's colour and opacity (Bar colour,
-- Bar opacity); the track's darkness (Backing) as the bar's alpha, full at PILL_A and up. Set before it's made, they
-- wait for it (pillA, BAR).
local PILL_A = 0.35 -- the backing's default ("pills.alpha" sets it live: SetPillAlpha)
local bar, barFrame
local pillA = PILL_A
local function SetPillAlpha(a)
	pillA = a
	if barFrame then barFrame:SetAlpha(math.min(1, a / PILL_A)) end -- /: never 0 (PILL_A is a constant)
end
-- The fill's colour (a preset's name or "#rrggbb") and its opacity.
local function SetBarColor(v)
	local _, c = UI.Feel.RGB(BAR_COLORS, v, BAR_COLORS[1][1])
	BAR[1], BAR[2], BAR[3] = c[1], c[2], c[3]
	if bar then bar:SetColor({ BAR[1], BAR[2], BAR[3], BAR[4] }) end
end
local function SetBarAlpha(v)
	BAR[4] = v
	SetBarColor(UI.Feel.Get("pills.barColor"))
end
SetBarColor(BAR_COLORS[1][1])
Window.OnBuild(function()
	bar = Kit:ProgressBar(line, { width = 100, value = 0, max = 1, thin = false })
	bar:SetPoint("LEFT", line, "LEFT", 0, 0)
	barFrame = bar:GetFrame()
	barFrame:SetFrameLevel(line:GetFrameLevel()) -- (under the icon and texts: regions on the line, drawn over a child's)
	Controls.questFill = bar.fill
	SetPillAlpha(pillA)
	bar:SetColor({ BAR[1], BAR[2], BAR[3], BAR[4] })
end)
-- The fill at frac of the pill (nil: none); the bar as wide as the pill (w).
local function Fill(frac, w)
	if w and bar:GetWidth() ~= w then bar:SetWidth(w) end
	bar:SetValue(math.min(1, frac or 0))
end

-- The x: what the pill shows (a followed quest, a tracked or pathed icon, your waypoint) let go (Track.Clear); not
-- your corpse (the game ends that). Minimal: a thin x glyph (the client's, else a drawn one) in the text's colour,
-- soft at rest, full on hover, in a small square at the pill's right end.
-- Its glyph's right edge as far in as the icon's left (LOOK.pad); LOOK.xGap px between the text and its square.
local X_GLYPH = 11 -- its glyph (px)
local X = X_GLYPH + 3 -- its square
local function XRight() return LOOK.pad - (X - X_GLYPH) / 2 end
local close = CreateFrame("Button", nil, line)
close:SetSize(X, X)
local glyph = close:CreateTexture(nil, "OVERLAY")
glyph:SetSize(X_GLYPH, X_GLYPH)
glyph:SetPoint("CENTER")
local xAtlas = FirstAtlas("uitools-icon-close")
if xAtlas then glyph:SetAtlas(xAtlas) else glyph:SetTexture("Interface\\Buttons\\UI-StopButton") end
close:SetScript("OnEnter", Runtime.Wrap("map: pill x", function() glyph:SetVertexColor(1, 1, 1, 1) end))
close:SetScript("OnLeave", Runtime.Wrap("map: pill x", function() glyph:SetVertexColor(0.95, 0.9, 0.8, LOOK.xAlpha) end))
close:Hide()
Controls.questClose = close

-- The pill's look and behaviour (its page, through SetPill; these its defaults): its size, whether it shows, what it
-- says (the pieces, in order), its fill, and whether it fades until you point at the map.
local PILL = { scale = 0.9, questShow = "off", pieces = { "progress", "distance" }, bar = true }
-- The first piece in the pill's text; the rest secondary, smaller and muted, after it.
local lineText = line:CreateFontString(nil, "OVERLAY")
lineText:SetTextColor(0.95, 0.9, 0.8)
local restText = line:CreateFontString(nil, "OVERLAY")
restText:SetTextColor(0.72, 0.67, 0.58)
Controls.questLine = line

-- LOOK applied: the height, the icon, the text, the x and the frame (the width: Show's, next look).
local function Layout()
	line:SetHeight(LOOK.height)
	icon:SetSize(LOOK.icon, LOOK.icon)
	icon:ClearAllPoints()
	icon:SetPoint("LEFT", line, "LEFT", LOOK.pad, 0)
	lineText:SetFont(FONT, LOOK.text, "")
	restText:SetFont(FONT, LOOK.text - 1, "")
	restText:ClearAllPoints()
	restText:SetPoint("LEFT", lineText, "RIGHT", LOOK.textGap, 0)
	close:ClearAllPoints()
	close:SetPoint("RIGHT", line, "RIGHT", -XRight(), 0)
	glyph:SetVertexColor(0.95, 0.9, 0.8, LOOK.xAlpha)
end
Layout()

local NONE = {}

-- A quest's progress: its counted objectives summed ("2/5" across them), else the finished ones of all
-- (have, need; need 0: none to count). Model's objectives carry have and need (model/Quests.lua).
local function Progress(e)
	local have, need, counted, done = 0, 0, false, 0
	for _, o in ipairs(e.objectives or NONE) do
		if o.finished then done = done + 1 end
		if o.need and o.need > 1 and o.type ~= "progressbar" then
			counted = true
			have, need = have + math.min(o.have or 0, o.need), need + o.need
		end
	end
	if counted then return have, need end
	return done, #(e.objectives or NONE)
end

-- The yards to the target: along the way if there's one (tiles to yards), else straight (yd); rounded to
-- YARDS_STEP from 100 up.
local function Yards(yd)
	local way = Model.Route()
	if way and #way > 1 then
		local d = 0
		for i = 1, #way - 1 do
			local a, b = way[i], way[i + 1]
			d = d + math.sqrt((b.col - a.col) ^ 2 + (b.row - a.row) ^ 2)
		end
		yd = math.floor(d * Atlas.TILE_YARDS + 0.5)
	end
	if yd >= 100 then yd = math.floor(yd / YARDS_STEP + 0.5) * YARDS_STEP end
	return yd
end

local pace = RUN -- the last non-zero speed seen
local function Eta(yd)
	local secs = yd / pace -- /: never 0 (pace starts at RUN and only takes speeds above 0)
	if secs < 60 then return "<1 min" end
	if secs < 5400 then return string.format("%d min", math.floor(secs / 60 + 0.5)) end
	return string.format("%d h", math.floor(secs / 3600 + 0.5))
end

-- One piece's words, or nil: none to say.
local function Piece(p, name, quest, yd)
	if p == "name" then return name end
	if p == "progress" then
		if not quest then return nil end
		if quest.complete then return "ready to turn in" end
		local have, need = Progress(quest)
		return need > 0 and have .. "/" .. need or nil
	end
	if type(yd) ~= "number" then return nil end
	if p == "distance" then return yd .. " yd" end
	return Eta(yd)
end

-- The fill's reference: the farthest you've been from the target since you began going to it. The same target: a
-- quest by its key (its area's edge moves as you do), a corpse or waypoint (or the icon tracked on it) by its spot.
local farKind, farKey, far
local function Share(t, yd)
	if yd == false then return 1 end -- (inside its area: arrived)
	if not yd then return nil end
	local key = t.kind == "quest" and t.key or t.pos
	if t.kind ~= farKind or key ~= farKey then farKind, farKey, far = t.kind, key, yd end
	if yd > far then far = yd end
	return far > 0 and 1 - yd / far or 1 -- /: never 0 (far > 0 checked)
end

-- What the line says, its pieces in order (the first primary, the rest secondary) and which is the name (cut
-- first when long), or nil for nothing; and
-- what it's about: followedQuest, tracked, iconKind and the fill's share (frac; nil: none) set.
local frac
local function Words(list)
	followedQuest, tracked, frac = nil, false, nil
	if PILL.questShow == "off" then return nil end
	local title, yd = UI.You.Target()
	local t = title and Model.Target()
	local quest
	if not t or t.kind == "quest" then
		for _, e in ipairs(list) do
			if e.followed then
				quest = e
				break
			end
		end
	end
	if quest or t then
		followedQuest, tracked = quest, true
		iconKind = quest and "quest" or t.kind
		if type(yd) == "number" then yd = Yards(yd) end -- (no target here, the followed quest elsewhere: none)
		frac = PILL.bar and t and Share(t, yd) or nil
		local name = quest and quest.name or title
		local out, at = {}, nil
		for _, p in ipairs(PILL.pieces) do
			local w = Piece(p, name, quest, yd)
			if w then
				out[#out + 1] = w
				if p == "name" then at = #out end
			end
		end
		if not out[1] then out[1] = name end
		return out, at
	end
	iconKind = "quest"
	return nil
end

-- The byte count of the first i bytes of s, backed off to a UTF-8 character's start.
local function Cut(s, i)
	local b = s:byte(i + 1)
	while i > 0 and b and b >= 0x80 and b < 0xC0 do
		i = i - 1
		b = s:byte(i + 1)
	end
	return i
end

-- The pieces in the two texts, the name (piece at) cut to n bytes with an ellipsis (nil: whole); their width.
local function Put(pieces, at, n)
	local first, rest = pieces[1], ""
	if at and n then
		local name = pieces[at]
		local cut = name:sub(1, Cut(name, n)) .. ELLIPSIS
		if at == 1 then first = cut end
		for i = 2, #pieces do rest = rest .. (i > 2 and SEP or "") .. (i == at and cut or pieces[i]) end
	else
		for i = 2, #pieces do rest = rest .. (i > 2 and SEP or "") .. pieces[i] end
	end
	lineText:SetText(first)
	restText:SetText(rest)
	local w = lineText:GetStringWidth()
	return rest ~= "" and w + LOOK.textGap + restText:GetStringWidth() or w
end

-- The pieces put so they're at most avail px: the name cut with an ellipsis as far as it takes; their width.
local function Fit(pieces, at, avail)
	local w = Put(pieces, at)
	if w <= avail or not at then return w end
	local lo, hi = 0, #pieces[at]
	while lo < hi do
		local mid = math.floor((lo + hi + 1) / 2)
		if Put(pieces, at, mid) <= avail then lo = mid else hi = mid - 1 end
	end
	return Put(pieces, at, lo)
end

local function Show(pieces, at)
	line:EnableMouse(followedQuest ~= nil)
	local x = pieces ~= nil and tracked and iconKind ~= "corpse"
	close:SetShown(x)
	if not pieces then
		line:Hide()
		return
	end
	local xw = x and LOOK.xGap + X + XRight() or LOOK.pad + PAD_PLAIN
	-- Capped so the line never reaches the zoom buttons (the map's width less the zoom column).
	local textX = questAtlas and LOOK.pad + LOOK.icon + LOOK.iconGap or LOOK.pad + PAD_PLAIN
	-- In the pill's own units (SetScale).
	local w = overlay:GetWidth() / PILL.scale -- /: never 0 (the scale's least is 0.8)
	local avail = w > 0 and w - (2 * PAD + ZOOM_COL) / PILL.scale - textX - xw or math.huge -- /: never 0 (as above)
	lineText:SetPoint("LEFT", line, "LEFT", textX, 0)
	line:SetWidth(textX + Fit(pieces, at, avail) + xw)
	local atlas = ICONS[iconKind] or questAtlas
	if atlas and icon:GetAtlas() ~= atlas then icon:SetAtlas(atlas) end
	icon:SetDesaturated(not tracked)
	icon:SetAlpha(tracked and 1 or 0.6)
	line:Show()
end

-- The followed quest's pin, in the pill: its tooltip and area under the cursor, its popup on a click.
line:SetScript("OnEnter", Runtime.Wrap("map: quest pill", function()
	local e = followedQuest
	if not e then return end
	UI.Areas.Hover(e)
	if UI.Popup.IsOpen() then return end
	GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
	UI.QuestTooltip.Fill(GameTooltip, e)
	GameTooltip:Show()
end))
line:SetScript("OnLeave", Runtime.Wrap("map: quest pill", function()
	UI.Areas.Hover(nil)
	if GameTooltip:IsOwned(line) then GameTooltip:Hide() end
end))
line:SetScript("OnMouseUp", Runtime.Wrap("map: quest pill", function()
	local e = followedQuest
	if not e then return end
	UI.Popup.Open(function(tip) UI.QuestTooltip.Fill(tip, e) end, UI.Track.Actions(e))
end))

-- What the line last said (and the map's width: its cap), so it's fitted again only on a change; the fill each look.
local lastSaid, lastW, lastKind, lastFrac, lastFillW
local function Look()
	if not bar then return end -- (the pill looks once the window's built: its step)
	local speed = Model.you.speed
	if speed and speed > 0 then pace = speed end
	local pieces, at = Words(Model.Known("quests"))
	local said = pieces and table.concat(pieces, "\n") .. "\n" .. tostring(at) or nil
	local w = overlay:GetWidth()
	if said ~= lastSaid or w ~= lastW or iconKind ~= lastKind then
		lastSaid, lastW, lastKind = said, w, iconKind
		Show(pieces, at)
	end
	local lw = pieces and line:GetWidth()
	if pieces and (frac ~= lastFrac or lw ~= lastFillW) then
		lastFrac, lastFillW = frac, lw
		Fill(frac, lw)
	end
end

-- The pill's size (SetScale: its offsets are in its own units, so divided by it).
local function Place()
	local sc = PILL.scale
	line:SetScale(sc)
	line:ClearAllPoints()
	line:SetPoint("BOTTOMLEFT", PAD / sc, bottomY / sc) -- /: never 0 (the scale's least is 0.8)
end
-- The zoom buttons' centre line, px in from the map's right edge: what lines up on it, the quest log's toggle
-- (ui/QuestLog.lua).
Controls.COLUMN = PAD + ZOOM / 2
Window.OnBuild(function()
	Chrome.OnInsets(function(insets)
		bottomY = BottomY(insets)
		zoomOut:ClearAllPoints()
		zoomOut:SetPoint("BOTTOMRIGHT", -PAD, bottomY + ZOOM_Y)
		Place()
	end)
end)

-- The buttons' and the pill's alphas from the hover's fade: the buttons from Buttons at rest (away) to 1 (over).
local rest = 0
local function Reveal()
	if not gear then return end -- (revealed as the window's built: below)
	local a = rest + (1 - rest) * hover
	Chrome.controls:SetAlpha(a)
	gear:SetAlpha(a)
	mode:SetAlpha(a)
	-- (only while ours replaces the minimap: else its buttons are on Blizzard's, where they were)
	local own = UI.Replace.Get("minimap")
	addons:SetShown(own)
	addons:SetAlpha(hover)
	addons:EnableMouse(own and hover > 0)
	Chrome.grip:SetAlpha(GRIP_ALPHA * a)
end

-- One of PILL's settings: applied at once, the pill worked out again.
local function SetPill(key, v)
	if PILL[key] == v then return end
	PILL[key] = v
	Place()
	lastSaid, lastFrac = false, -1 -- (false: not nil, which is "nothing to say")
	Look()
	Reveal()
end

-- The mode button points the way it goes: grow on the small map; on the big one shrink, or a cross when shrinking
-- closes it (the minimap not replaced: ui/BigMap.lua's Toggle).
local function ModeLook()
	local big = UI.BigMap.big == true
	SetSymbol(mode, not big and "maximize_2" or UI.Replace.Get("minimap") and "minimize_2" or "x")
end

---------------------------------------------------------------------------
-- Reset: the button shows while the map is off its default (following you, at the default zoom); a click flies back.
-- The zoom buttons tinted while the zoom is past Blizzard's Minimap's (Motion.PastBlips: its blips not shown).
---------------------------------------------------------------------------

local resetShown, pinShown, pinLit, past = false, false, false, nil
local function ResetLook()
	local off = UI.Motion.OffDefault()
	if off ~= resetShown then
		resetShown = off
		SetOn(zoomReset, off)
	end
	local pinned = UI.Motion.pinned
	local pin = pinned or (off and UI.Motion.Returns() and not UI.View().window.big)
	if pin ~= pinShown then
		pinShown = pin
		SetOn(zoomPin, pin)
	end
	if pinned ~= pinLit then
		pinLit = pinned
		zoomPin.Lit(pinned)
	end
	local p = UI.Motion.PastBlips()
	if p ~= past then
		past = p
		SetSymbol(zoomIn, "plus", p and "plain" or nil) -- (white, not gold: past Blizzard's Minimap's zooms)
		SetSymbol(zoomOut, "minus", p and "plain" or nil)
	end
end

local Scan = Runtime.Wrap("map: addons scan", function() ns.Game.Command({ kind = "buttons" }) end)
Window.OnBuild(function()
	zoomReset:SetScript("OnClick", Runtime.Wrap("map: zoom reset", function() UI.Motion.Reset() end))
	zoomPin:SetScript("OnClick", Runtime.Wrap("map: zoom pin", function() UI.Motion.Pin(not UI.Motion.pinned) end))

	-- The buttons zoom held on you while following, else on the view's centre.
	zoomIn:SetScript("OnClick", Runtime.Wrap("map: zoom in", function() UI.Motion.ZoomStep(1) end))
	zoomOut:SetScript("OnClick", Runtime.Wrap("map: zoom out", function() UI.Motion.ZoomStep(-1) end))
	-- (The gear's click builds the client's own menu, MenuUtil: ~3 ms in the client, once a click, the frame's
	-- budget.)
	gear:SetScript("OnClick", Runtime.Wrap("map: gear", function(self) Menus.Gear(self) end, Runtime.FRAME_MS))
	addons:SetScript("OnClick", Runtime.Wrap("map: addons", function(self) Menus.AddOns(self) end, Runtime.FRAME_MS))
	-- The Minimap's buttons are looked for as the pointer reaches the button (and at its press): the menu a click
	-- opens, a frame or more later, lists what's there now (Game looks only when asked: Model.buttons has one reader).
	addons:HookScript("OnEnter", Scan)
	addons:HookScript("OnMouseDown", Scan)
end)

-- Following you, or free: the slash command (and the Settings row: ui/Motion.lua). Back to you with a
-- glide.
local function ToggleFollow() UI.Motion.SetFollow(not Camera.follow, true) end

---------------------------------------------------------------------------
-- Hover reveal: the controls and grip fade in while the mouse is over the map
---------------------------------------------------------------------------

-- One step for the map's controls: the fade (the quest pill's too, unless it shows a target), the zoom reset's,
-- the zoom buttons' tint and the mode button's looks (each frame: a cheap compare), and the pill's (EVERY s: a step's
-- probes cost each frame, so these share one).
local since = EVERY

-- Fade while moving (Settings > General > Window): while you move (your position, not the client's speed: it may
-- be secret) and the pointer is off the map, the whole window eases to its visibility; back to whole as you stop or
-- point at it. Controls.alpha: the window's, View.window.alpha (Game fades Blizzard's blips over it the same).
local fadeOn, visibility = false, 0.5
local MOVE_YD = 1 -- yd you've moved since the last look: moving
local LOOK_S = 0.2 -- s between looks at where you are
local moving, lookIn, lc, lr = false, 0, nil, nil
Controls.alpha = 1
local function Moving(elapsed)
	lookIn = lookIn - elapsed
	if lookIn > 0 then return moving end
	lookIn = LOOK_S
	local you = Model.you
	local c, r = you.col, you.row
	moving = c ~= nil and lc ~= nil and math.sqrt((c - lc) ^ 2 + (r - lr) ^ 2) * Atlas.TILE_YARDS >= MOVE_YD
	lc, lr = c, r
	return moving
end
-- Not while the quest log's pane shows (the grown map with it, ui/QuestLog.lua): a list you read stays solid.
local function Fade(elapsed, over)
	local to = fadeOn and not over and Chrome.side == 0 and Moving(elapsed) and visibility or 1
	local a = Controls.alpha
	if a == to then return end
	local step = elapsed / FADE * (1 - visibility)
	a = to > a and math.min(to, a + step) or math.max(to, a - step)
	Controls.alpha = a
	Window.frame:SetAlpha(a)
end

Runtime.Step("ui", "map: controls", function(elapsed)
	Chrome.Unblock()
	local want = (Window.frame:IsMouseOver(REACH, -REACH, 0, 0) or Menus.IsOpen()) and 1 or 0
	if hover ~= want then
		local step = elapsed / FADE
		hover = want > hover and math.min(want, hover + step) or math.max(want, hover - step)
		Reveal()
	end
	if fadeOn or Controls.alpha ~= 1 then Fade(elapsed, want == 1) end
	ResetLook()
	ModeLook()
	if UI.Cluster then UI.Cluster.Watch() end
	since = since + elapsed
	if since >= EVERY then
		since = 0
		Look()
	end
end, { shownOnly = Window.frame })

---------------------------------------------------------------------------
-- Tips: a button's name (and a line of help under it, if its fn gives one), a GameTooltip title right of it (ui/Tip.lua's Label), after a moment's hover; gone
-- when you leave, click or open a menu
---------------------------------------------------------------------------

local wait = CreateFrame("Frame", nil, UIParent) -- shown while a tip waits for its moment
wait:Hide()
Runtime.Step("ui", "map: tip", function(elapsed)
	wait.t = wait.t + elapsed
	if Menus.IsOpen() or not wait.owner:IsMouseOver() then
		wait:Hide()
	elseif wait.t >= TIP_DELAY then
		wait:Hide()
		local title, help = wait.fn()
		UI.Tip.Label(wait.owner, title, nil, help)
	end
end, { shownOnly = wait })

local function Hide(self)
	wait:Hide()
	if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end
Hide = Runtime.Wrap("map: tip hide", Hide)

function Controls.Tip(button, fn)
	button:HookScript("OnEnter", Runtime.Wrap("map: tip show", function(self)
		wait.owner, wait.fn, wait.t = self, fn, 0
		wait:Show()
	end))
	button:HookScript("OnLeave", Hide)
	button:HookScript("OnMouseDown", Hide)
end
Window.OnBuild(function()
	Controls.Tip(zoomIn, function() return "Zoom in" end)
	Controls.Tip(zoomOut, function() return "Zoom out" end)
	Controls.Tip(zoomReset, function() return Camera.follow and "Reset zoom" or "Back to you" end)
	Controls.Tip(zoomPin, function() return UI.Motion.pinned and "Unpin this view" or "Pin this view" end)
	Controls.Tip(gear, function() return "Settings" end)
	Controls.Tip(addons, function() return "AddOns" end)
	Reveal() -- (Buttons at rest, as set before)
end)
close:SetScript("OnClick", Runtime.Wrap("map: pill close", function() UI.Track.Clear() end))
Controls.Tip(close, function() return UI.Track.ClearLabel() end)

ns.Game.Command({ kind = "slash", name = "follow", help = "follow you on the map, or stop",
	fn = ToggleFollow })

---------------------------------------------------------------------------
-- Settings (ui/Feel.lua): General > Map window, and the Quest pill page
---------------------------------------------------------------------------

UI.Feel.Add("general", "Window", {
	{ key = "controls.rest", kind = "slider", label = "Buttons at rest", min = 0, max = 1, step = 0.05, pct = true, default = rest,
		apply = function(v) rest = v; Reveal() end,
		tip = "How much the map's buttons (gear, zoom, grow) and its resize grip show while you're not pointing at the map. 0%: hidden till you do." },
	{ key = "general.border", kind = "select", label = "Border", default = "framesui", apply = Chrome.SetBorder,
		options = { { "MagicMap", "framesui" }, { "Metal", "metal" }, { "Tooltip", "tooltip" } },
		tip = "The map window's frame: MagicMap's own (FramesUI), the client's metal border, or Blizzard's thin tooltip edge." },
	{ key = "fade.on", kind = "toggle", label = "Fade while moving", default = fadeOn, apply = function(v) fadeOn = v end,
		tip = "While you move, the map fades so you see the world through it; pointing at it brings it back." },
	{ key = "fade.visibility", kind = "slider", label = "Visibility", min = 0.1, max = 0.9, step = 0.05, pct = true,
		default = visibility, under = "fade.on", when = "fade.on", apply = function(v) visibility = v end,
		tip = "How much of the map shows while you move." },
})
local function Pill(key) return function(v) SetPill(key, v) end end
local function QuestPill() return UI.Feel.Get("pills.questShow") ~= "off" end
local PIECES = { { "Name", "name" }, { "Objective progress", "progress" }, { "Distance", "distance" },
	{ "Time to arrive", "time" } }
-- 2.x's "Target or zone count" (the zone's count is gone): what you track.
UI.Feel.OnLoad(function()
	if UI.Feel.Get("pills.questShow") == "all" then UI.Feel.Set("pills.questShow", "followed") end
end)
UI.Feel.Add("quests", "Quest pill", {
	{ key = "pills.questShow", kind = "select", label = "Shows", default = PILL.questShow, apply = Pill("questShow"),
		options = { { "What you track", "followed" }, { "Off", "off" } },
		tip = "Bottom left: what you track (a quest, an icon, your waypoint, your corpse), or nothing." },
	{ key = "pills.quest", kind = "list", ordered = true, label = "Says", options = PIECES, when = QuestPill,
		default = table.concat(PILL.pieces, ","), apply = function() SetPill("pieces", UI.Feel.List("pills.quest")) end,
		tip = "What the pill says about what you track, in this order: its name, the quest's progress (2/5, or ready to turn in), the yards to it along the way, and the time to get there at your pace." },
	{ key = "pills.questBar", kind = "toggle", label = "Progress bar", default = PILL.bar, when = QuestPill, apply = Pill("bar"),
		tip = "A fill behind the pill's text, how far you've come: empty at the farthest you've been from it since you began tracking it, full once you're there." },
	{ key = "pills.barAlpha", kind = "slider", label = "Bar opacity", min = 0.05, max = 1, step = 0.05, pct = true,
		default = BAR[4], when = function() return QuestPill() and UI.Feel.Get("pills.questBar") ~= false end,
		apply = SetBarAlpha, tip = "How solid the progress bar is behind the text." },
	{ key = "pills.barColor", kind = "color", label = "Bar colour", colors = BAR_COLORS, default = BAR_COLORS[1][1],
		when = function() return QuestPill() and UI.Feel.Get("pills.questBar") ~= false end, apply = SetBarColor,
		tip = "The progress bar's colour." },
})
UI.Feel.Add("quests", "Quest pill", {
	{ key = "pills.alpha", kind = "slider", label = "Backing", min = 0, max = 0.8, step = 0.05, pct = true, default = PILL_A,
		apply = SetPillAlpha, tip = "How dark the pill's track is, behind the progress bar." },
	{ key = "pills.scale", kind = "slider", label = "Size", min = 0.8, max = 1.6, step = 0.1, pct = true, default = PILL.scale,
		apply = Pill("scale"), tip = "The pill's size, text and all." },
})
-- Layout: LOOK's, live (Layout, then the pill fitted again).
local function Px(v) return (math.floor(v * 10 + 0.5) / 10) .. " px" end
local function Lay(key)
	return function(v)
		if LOOK[key] == v then return end
		LOOK[key] = v
		Layout()
		lastSaid, lastFrac = false, -1
		Look()
	end
end
local function Slider(key, label, min, max, step, tip, pct)
	return { key = "pills." .. key, kind = "slider", label = label, min = min, max = max, step = step, default = LOOK[key],
		pct = pct, fmt = not pct and Px or nil, apply = Lay(key), tip = tip }
end
UI.Feel.Add("advanced", "Pill layout", {
	Slider("height", "Height", 14, 32, 1, "The pill's height, inside its border."),
	Slider("pad", "Padding", 0, 12, 0.5, "The space inside the pill's ends: before the icon, after the x."),
	Slider("icon", "Icon size", 6, 18, 1, "The icon at the pill's left."),
	Slider("iconGap", "Icon spacing", 0, 12, 0.1, "The space between the icon and the text."),
})
UI.Feel.Add("advanced", "Pill text and close", {
	Slider("text", "Text size", 6, 16, 1, "The first piece's size; the rest are a point smaller."),
	Slider("textGap", "Text spacing", 0, 16, 0.5, "The space between the first piece and the rest."),
	Slider("xGap", "Close spacing", 0, 16, 0.1, "The space between the text and the x."),
	Slider("xAlpha", "Close opacity", 0.1, 1, 0.05, "The x's opacity until you point at it.", true),
})
