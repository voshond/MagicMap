-- Shared helpers for specs and proofs: a fresh mocked client (wowmock) with
-- Blizzard's settings, minimap and world map, the player in Goldshire, and
-- MagicMap loaded and logged in.
local Mock = require("wowmock")
local Loader = require("wowmock.loader")
local State = require("wowmock.state")
local Blizzard = require("wowmock.blizzard")

local Helpers = { Mock = Mock, Loader = Loader, State = State, Blizzard = Blizzard }

-- A map tile is 1600/3 yards; tile (32, 32) is the world's origin. North and
-- west grow toward row 0 and column 0 (Atlas.TileToWorld).
local TILE = 1600 / 3
function Helpers.TileToWorld(col, row)
	return (32 - row) * TILE, (32 - col) * TILE
end

-- Where the player logs in: Goldshire, Elwynn Forest (tile column, row).
Helpers.START = { col = 31.95, row = 49.75 }
-- The client's facing: radians counter-clockwise from north.
Helpers.FACING = { north = 0, east = 3 * math.pi / 2, south = math.pi, west = math.pi / 2 }

-- MagicMap2DB as the tests had it: the map hidden at login (/mm toggle opens
-- it), 720x520 in the screen's middle, 96 px a tile, grouping off.
function Helpers.Saved()
	return { UI = { _v = 1, shown = false, zoom = 96, window = { left = 600, top = 800, w = 720, h = 520 },
		cluster = false } }
end

-- The look the old tests measured (sizes at 100%, the dotted parchment line
-- with its edge, glow and breath, every pin on the big map at any zoom).
function Helpers.TestLook()
	local saved = Helpers.Saved()
	saved.UI.feel = { ["icons.scale"] = 1, ["pins.all.big"] = "always", ["pills.alpha"] = 0.4,
		["path.style"] = "dotted", ["path.weight"] = 1.6, ["path.color"] = "Parchment", ["path.glow"] = true,
		["path.breath"] = true, ["path.opacity"] = 1, ["path.edge"] = true }
	return saved
end

-- FramesUI's two addons (scripts/fetch-framesui.sh into .framesui/), as the client has them beside MagicMap: the core
-- loaded before it (its ## Dependencies), the widgets when a context makes its first one (C_AddOns.LoadAddOn: load on
-- demand, once).
local FRAMESUI = "./.framesui/"
local function LoadFramesUI()
	local load = C_AddOns.LoadAddOn
	C_AddOns.LoadAddOn = function(name)
		if name ~= "FramesUI_Widgets" then return load(name) end
		if not Mock.loadedAddons[name] then
			Loader.LoadToc(FRAMESUI .. "FramesUI_Widgets/FramesUI_Widgets.toc", name)
			Mock.FireEvent("ADDON_LOADED", name)
		end
		return true
	end
	Loader.LoadToc(FRAMESUI .. "FramesUI/FramesUI.toc", "FramesUI")
	Mock.FireEvent("ADDON_LOADED", "FramesUI")
end

Mock.Extend("MagicMap", {
	globals = { "MagicMap2DB", "MagicMap_OnAddonCompartmentClick" },
})

-- A fresh client with MagicMap logged in at Helpers.START.
-- options.saved: MagicMap2DB at load (default Helpers.TestLook()).
-- options.level: the player's level (default 8).
-- options.reload: entered as a /reload does, not a login.
-- options.before(ns): runs after the files load, before ADDON_LOADED.
function Helpers.LoadAddon(options)
	options = options or {}
	Mock.Install()
	Mock.InstallUI()
	for _, name in ipairs(Blizzard.SETTINGS_ADDONS) do Blizzard.Load(name) end
	Blizzard.Load("Blizzard_Minimap")
	Blizzard.LoadWorldMap()
	State.SetUnit("player", { name = "Tester", class = "MAGE", level = options.level or 8 })
	local north, west = Helpers.TileToWorld(Helpers.START.col, Helpers.START.row)
	State.SetPosition(0, north, west)
	State.SetFacing(0)
	local saved = options.saved or Helpers.TestLook()
	_G.MagicMap2DB = saved
	LoadFramesUI()
	local ns = Loader.LoadToc("./MagicMap.toc", "MagicMap")
	Helpers.ns = ns -- the last client's, for scripts that only get a frame back (the render CLI's scenarios)
	if options.before then options.before(ns) end
	Mock.FireEvent("ADDON_LOADED", "MagicMap")
	Mock.FireEvent("PLAYER_LOGIN")
	Mock.FireEvent("PLAYER_ENTERING_WORLD", not options.reload, options.reload == true)
	-- The game always starts at the default zoom (ui/View.lua); a test starts where its saved zoom says.
	local zoom = saved.UI and saved.UI.zoom
	if zoom then ns.UI.StartAt(zoom) end
	return ns
end

-- The errors the mock collected and the ones MagicMap's Runtime caught, as strings.
function Helpers.Errors(ns)
	local out = {}
	for _, e in ipairs(Mock.errors) do out[#out + 1] = tostring(e) end
	for _, e in pairs(ns.Runtime.errors or {}) do out[#out + 1] = tostring(e.name) .. ": " .. tostring(e.err) end
	return out
end

return Helpers
