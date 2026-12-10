-- The unexplored shade (Layers.lua:1257-1269, 1334-1361, 1772-1784, 2245-2248), off until turned on (Settings > Map >
-- Look: Unexplored areas, and the gear's row): the parts of each zone you haven't discovered, tinted over the tiles
-- in the colour and strength chosen there (Dark at 55%: the spike's black), under the quest areas. The map shown's continent in cells CELL tiles a side: a cell where the
-- client names no explored area is dark (Model.exploredCells, Game's sweep: Layers.lua:1347), each row's runs
-- of dark cells one rectangle, PAD px past each side so neighbours meet. Worked out in a job, a Yield each
-- EVERY cells, when the map or its cells change; the old shade kept until it's done (and Game hands them
-- over only when a sweep ends). A layout places the rectangles meeting its region, clipped to it, keeping those the
-- canvas showed whole at its epoch; scaled while the zoom moves. Game sweeps the cells only while the big map
-- shows (game/parts/Explored.lua), so the shade is the big map's.

local _, ns = ...
local UI, Model = ns.UI, ns.Model
local Atlas, Runtime, Engine = ns.Atlas, ns.Runtime, UI.Engine
local Camera = UI.Camera
local Get, Keep, Yield = Engine.Get, Engine.Keep, Runtime.Yield

local LEVEL = 2 -- over the tiles (1), under the quest areas (3) (Core.lua:149)
local CELL = 0.2 -- tiles (~107 yd): the spike's sampling grid (Layers.lua:75)
-- Its colours (Feel's), the first the spike's black (Layers.lua:1779), the rest as MapUtils' unexplored tints.
local COLORS = {
	{ "Dark", { 0, 0, 0 } }, { "Blue", { 0.15, 0.2, 0.55 } }, { "Gray", { 0.35, 0.35, 0.35 } },
	{ "Gold", { 0.55, 0.42, 0.1 } }, { "Green", { 0.12, 0.38, 0.12 } }, { "Red", { 0.5, 0.1, 0.08 } },
	{ "Purple", { 0.38, 0.15, 0.55 } },
}
local SHADE = { 0, 0, 0, 0.55 } -- the colour now, and its strength
local look = 0 -- moves as the colour or strength does: a rectangle set again takes them
local PAD = 0.5 -- px (Layers.lua:1782)
local EVERY = 128 -- cells a Yield
local NONE = {}

-- The rectangles, flat: col0, row0, col1 each (CELL tall), for a map and its cells then.
local shade = { n = 0 }
local aim, rev = {}, 0 -- what the job works out (inst, cells); the layer's rev
local job

local function Build(inst, cells)
	return Runtime.Job("map: shade", function()
		local r, out, n, k = Atlas.MapRect(Atlas.Continent(inst)), { inst = inst }, 0, 0
		local nc, nr = math.ceil((r.col1 - r.col0) / CELL), math.ceil((r.row1 - r.row0) / CELL)
		for j = 0, nr - 1 do
			local lit, start = cells[j + 1] or NONE, nil
			for i = 0, nc do
				local dark = false
				if i < nc then
					dark = lit[i + 1] == false -- (at sea: nil)
					k = k + 1
					if k % EVERY == 0 then Yield() end
				end
				if dark and not start then
					start = i
				elseif not dark and start then
					out[n + 1], out[n + 2], out[n + 3] = r.col0 + start * CELL, r.row0 + j * CELL, r.col0 + i * CELL
					n, start = n + 3, nil
				end
			end
		end
		out.n, shade, rev = n, out, rev + 1
	end, 1)
end

-- The layer's rev: a new shade worked out when the map shown or its cells change (none known, or off: none).
local on = false
local function Rev()
	local inst, all = Camera.inst, Model.exploredCells
	local cells = on and all and all[inst]
	if inst ~= aim.inst or cells ~= aim.cells then
		aim.inst, aim.cells = inst, cells
		if job then Runtime.Cancel(job) end
		job = cells and Build(inst, cells) or nil
	end
	return rev * 64 + look % 64
end

local function Make(c)
	local t = c:CreateTexture(nil, "ARTWORK")
	t:SetColorTexture(1, 1, 1, 1)
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	return t
end

-- A rectangle's region t, its run clipped to the layout's region from x0 to x1; whole: not clipped.
local function Set(c, t, x0, x1, row, whole)
	local zoom = c.zoom
	t:SetPoint("TOPLEFT", c, "TOPLEFT", (x0 - c.ox) * zoom, -(row - c.oy) * zoom)
	t:SetSize((x1 - x0) * zoom + PAD, CELL * zoom + PAD)
	if t.look ~= look then
		t.look = look
		t:SetVertexColor(SHADE[1], SHADE[2], SHADE[3], SHADE[4])
	end
	t.e = whole and c.epoch
end

local miss, nmiss = {}, 0 -- those the canvas didn't show: their index, then Get (after the Keeps)
UI.Shade = Engine.Layer("unexplored", LEVEL, function(c, inst, _, c0, r0, c1, r1)
	local s = shade
	if not on or s.inst ~= inst or s.n == 0 then return true end
	nmiss = 0
	for i = 1, s.n, 3 do
		local a, row, b = s[i], s[i + 1], s[i + 2]
		if row < r1 and row + CELL > r0 and a < c1 and b > c0 then
			local x0, x1 = math.max(a, c0), math.min(b, c1)
			local whole, t = x0 == a and x1 == b, Keep(c, "shade", i)
			if not t then
				nmiss = nmiss + 1
				miss[nmiss] = i
			elseif not (whole and t.e == c.epoch) then
				Set(c, t, x0, x1, row, whole)
			end
		end
		if i % 96 == 1 then Yield() end
	end
	for j = 1, nmiss do
		local i = miss[j]
		local a, row, b = s[i], s[i + 1], s[i + 2]
		local x0, x1 = math.max(a, c0), math.min(b, c1)
		Set(c, Get(c, "shade", "tex", Make, i), x0, x1, row, x0 == a and x1 == b)
		if j % 32 == 0 then Yield() end
	end
end, Rev)

UI.Menus.Layer({ key = "unexplored", label = "Unexplored areas", group = "map",
	tip = "Tint the parts of each zone you haven't discovered yet, on the big map." })

local function Tint()
	local _, rgb = UI.Feel.RGB(COLORS, UI.Feel.Get("shade.color"), COLORS[1][1])
	SHADE[1], SHADE[2], SHADE[3], SHADE[4], look = rgb[1], rgb[2], rgb[3], UI.Feel.Get("shade.alpha"), look + 1
end
UI.Feel.Add("map", "Look", {
	{ key = "shade.on", kind = "toggle", label = "Unexplored areas", default = false, apply = function(v) on, look = v, look + 1 end,
		tip = "On the big map, the parts of each zone you haven't discovered yet are tinted." },
	{ key = "shade.color", kind = "color", label = "Colour", colors = COLORS, default = COLORS[1][1], under = "shade.on",
		when = "shade.on", apply = Tint, tip = "The tint over what you haven't discovered." },
	{ key = "shade.alpha", kind = "slider", label = "Strength", min = 0.1, max = 0.9, step = 0.05, pct = true,
		default = SHADE[4], under = "shade.on", when = "shade.on", apply = Tint, tip = "How strong the tint is." },
})
