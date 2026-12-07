-- Blizzard's blips' names, kept on the map (the overlay: game/Minimap.lua). The client lists no blips and names one
-- only under the cursor, so a blip's name is known once you've pointed at it (obs.minimap.hover: one more each blip):
-- from then it stands under the blip, where the cursor was (the middle of where it went while on the blip), in the
-- client's words: its names (obs.minimap.names, stacked blips each on a line), or for one the client keeps secret
-- what its tooltip says as given (obs.minimap.text: handed to SetText, never looked at). Pointing at a blip MERGE px
-- from a kept name is that blip again. A name goes when you're RANGE yards from it (the blip's gone from the
-- Minimap), when you leave it after standing at it (NEAR, then LEFT: gathered, most likely; one pointed at too far
-- off its middle stays), on another map, or past MAX of them (the oldest). Shown only while the blips are (obs.minimap.overlaid). Settings > Pins > Resources.

local _, ns = ...
local UI, Model, Runtime = ns.UI, ns.Model, ns.Runtime
local Camera, Window = UI.Camera, UI.Window
local Maths, TILE_YARDS = ns.Atlas.Camera, ns.Atlas.TILE_YARDS

local LEVEL = 16 -- over the quests (15), under a ping (17)
local GAP = 7 -- px: a name's top under its blip's centre
local MERGE = 10 -- px: a blip's box, about
local RANGE = 250 -- yd: past the Minimap's widest view (233)
local NEAR, LEFT = 15, 30 -- yd
local MAX = 40

local labels = {} -- { inst, col, row, c0, r0, c1, r1 (where the cursor went on it), near, fs, x, y, vis }
local BlipNames = { labels = labels }
UI.BlipNames = BlipNames

local frame = CreateFrame("Frame", nil, Window.view)
frame:SetAllPoints()
frame:SetFrameLevel(Window.view:GetFrameLevel() + LEVEL)
frame:Hide()
BlipNames.frame = frame

local free = {} -- FontStrings no name uses
local function Drop(i)
	local l = table.remove(labels, i)
	l.fs:Hide()
	free[#free + 1] = l.fs
end

local on = true
UI.Feel.Add("pins", "Resources", {
	{ key = "blips.names", kind = "toggle", label = "Keep blip names", default = on,
		apply = function(v)
			on = v
			if not v then
				for i = #labels, 1, -1 do Drop(i) end
			end
		end,
		tip = "The name of a blip you've pointed at (a herb, an ore vein, a mailbox) stays under it on the small map, "
			.. "until you've been to it or are far from it. The game names a blip only under the cursor, so each needs "
			.. "pointing at once." },
})

-- The name kept for the blip the cursor came onto at (col, row): the one MERGE px from there again, else a new one.
local function Add(mm, inst, col, row, zoom)
	local text
	if mm.names then text = table.concat(mm.names, "\n") else text = mm.text end
	if not issecretvalue(text) and text == nil then return nil end
	local l
	for _, k in ipairs(labels) do
		if k.inst == inst and math.abs(k.col - col) * zoom < MERGE and math.abs(k.row - row) * zoom < MERGE then l = k end
	end
	if not l then
		if #labels >= MAX then Drop(1) end
		local fs = table.remove(free)
		if not fs then
			fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
			fs:Hide()
		end
		l = { fs = fs, vis = false }
		labels[#labels + 1] = l
	end
	l.inst, l.col, l.row, l.c0, l.r0, l.c1, l.r1, l.near = inst, col, row, col, row, col, row, false
	l.fs:SetText(text)
	return l
end

local function Show(l, vis)
	if l.vis == vis then return end
	l.vis = vis
	l.fs:SetShown(vis)
end

local hover, cur -- obs.minimap.hover as last seen; its name
local shown = false -- frame's, as last set here (only this file shows or hides it)
Runtime.Step("ui", "map: blip names", function()
	local mm, you = Model.minimap, Model.you
	local seen = mm and mm.overlaid or false
	local h = on and seen and mm.hover or nil
	if not h then
		hover, cur = nil, nil
		if not labels[1] then return end -- (an idle frame: nothing kept, nothing done)
	end
	local cam, w, ht = Camera.cam, Window.Size()
	if h then
		local col, row = Maths.ScreenToTile(cam, w, ht, Window.Cursor())
		if h ~= hover then
			hover, cur = h, Add(mm, Camera.inst, col, row, cam.zoom)
		elseif cur then -- (still on it: the middle of where the cursor's been)
			cur.c0, cur.r0, cur.c1, cur.r1 = math.min(cur.c0, col), math.min(cur.r0, row), math.max(cur.c1, col), math.max(cur.r1, row)
			cur.col, cur.row = (cur.c0 + cur.c1) / 2, (cur.r0 + cur.r1) / 2
		end
	end
	if you.col and not you.stale then
		for i = #labels, 1, -1 do
			local l = labels[i]
			local yd = l.inst == you.inst and math.sqrt((l.col - you.col) ^ 2 + (l.row - you.row) ^ 2) * TILE_YARDS
			if not yd or yd > RANGE or l.near and yd > LEFT then
				if l == cur then cur = nil end
				Drop(i)
			elseif yd < NEAR then
				l.near = true
			end
		end
	end
	if shown ~= seen then
		shown = seen
		frame:SetShown(seen)
	end
	if not seen then return end
	for _, l in ipairs(labels) do
		local x, y = Maths.TileToScreen(cam, w, ht, l.col, l.row)
		local vis = l.inst == Camera.inst and x >= 0 and x <= w and y >= 0 and y <= ht
		if vis and (l.x ~= x or l.y ~= y) then
			l.x, l.y = x, y
			l.fs:SetPoint("TOP", frame, "TOPLEFT", x, -(y + GAP))
		end
		Show(l, vis)
	end
end, { shownOnly = Window.frame })
