-- Instance maps (Data/Instances.lua, MapUtils' pictures: NOTICE.md): a dungeon's or raid's floors, a picture each,
-- and their pins. A floor map is shown as a map of its own, -instanceID (the instance's own id stays its tiles' and
-- every other datum's, so nothing else lands on the picture): the picture lies on FLOOR, a fixed rectangle of tile
-- space, so the camera, the pins and their tooltips work on it as on any map. The client gives no position in an
-- instance: no arrow on it, and the floor is the one you pick.

local _, ns = ...
local Atlas = ns.Atlas or {}; ns.Atlas = Atlas
local Data = ns.Data -- the generated datasets (Data/*.lua; atlas/Coords.lua)

local NONE = {}
local SIZE = 1024 -- px: a picture's side
local WIDE = 3 -- tiles: a floor's width (its height as the picture's own shape)
local function Instances() return Data.Instances or NONE end

-- A map id's instance, if it's a floor map (-instanceID with floors); nil: not one.
function Atlas.FloorOf(map)
	if map and map < 0 and (Instances().maps or NONE)[-map] then return -map end
end

local maps = {} -- instanceID -> named | false
-- An instance's floor map: { id (its map's: -instanceID), inst, name, raid, floors = { { file, name, credit, h } } }; nil: none.
function Atlas.InstanceMap(inst)
	local m = maps[inst]
	if m == nil then
		local r = (Instances().maps or NONE)[inst]
		m = false
		if r then
			local d = Atlas.Dungeon and Atlas.Dungeon(inst)
			m = { id = -inst, inst = inst, name = r[1], raid = d and d.kind == "raid" or r[2], floors = {} }
			for i, f in ipairs(r[3]) do
				m.floors[i] = { file = Atlas.ROOT .. "Textures\\" .. f[1], name = f[2] or ("Floor " .. i), credit = f[3], h = f[4] }
			end
		end
		maps[inst] = m
	end
	return m or nil
end

-- Every floor map, sorted by name.
local list
function Atlas.InstanceMaps()
	if not list then
		list = {}
		for inst in pairs(Instances().maps or NONE) do list[#list + 1] = Atlas.InstanceMap(inst) end
		table.sort(list, function(a, b) return a.name < b.name end)
	end
	return list
end

-- A floor's rectangle in tile space: col0, row0, col1, row1 (the picture's map part, h px of its SIZE).
function Atlas.FloorRect(floor)
	local c0, r0 = 32 - WIDE / 2, 32 - WIDE / 2
	return c0, r0, c0 + WIDE, r0 + WIDE * floor.h / SIZE
end

-- A spot on a floor (u, v: of its picture's map part) in tile space.
function Atlas.FloorToTile(floor, u, v)
	local c0, r0, c1, r1 = Atlas.FloorRect(floor)
	return c0 + (c1 - c0) * u, r0 + (r1 - r0) * v
end

local pins = {} -- [inst][floor] = named rows
-- A floor's pins: { kind, col, row, ... } each (Data/Instances.lua's rows, placed in tile space): kind "boss" (npc, name,
-- level, rank), "entrance", "level" (to: the floor it leads to, up), "queststart" | "questend" (quest, name), "item"
-- (item, hint).
function Atlas.InstancePins(inst, n)
	local by = pins[inst]
	if not by then
		by = {}
		pins[inst] = by
	end
	local out = by[n]
	if out then return out end
	out = {}
	local m, rows = Atlas.InstanceMap(inst), (Instances().pins or NONE)[inst]
	local floor = m and m.floors[n]
	for i, r in ipairs(floor and rows and rows[n] or NONE) do
		local col, row = Atlas.FloorToTile(floor, r[2], r[3])
		local p = { key = inst .. ":" .. n .. ":" .. i, kind = r[1], col = col, row = row }
		if r[1] == "boss" then
			p.npc, p.name, p.level, p.rank = r[4], r[5], r[6], r[7]
		elseif r[1] == "level" then
			p.to, p.up = r[4], r[5]
		elseif r[1] == "queststart" or r[1] == "questend" then
			p.quest, p.name = r[4], r[5]
		elseif r[1] == "item" then
			p.item, p.hint = r[4], r[5]
		end
		out[#out + 1] = p
	end
	by[n] = out
	return out
end
