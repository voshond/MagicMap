-- MagicMap's proof scenarios: the small map, the big map with its quest log,
-- the quest details, the zone title's menu, the Chain tab and the folded log.
-- Each starts from a fresh client (Base) and walks to its state.
local Helpers = require("helpers")
local Quests = require("quests")
local Mock, State = Helpers.Mock, Helpers.State

-- The client's frames come 60 a second.
local function Run(seconds) Mock.Advance(seconds, 1 / 60) end

-- The quest details of Kobold Candles (QuestInfo.lua's), and rewards for the others.
local EXTRA = {
	[60] = { description = "Bring me 8 candles.\nI mean it.", objectivesText = "Gather the candles from the kobolds.",
		rewards = { { name = "Large Candle", texture = 133750, count = 5, quality = 1, itemID = 772 },
			{ name = "Gold-Trimmed Cloak", texture = 133001, count = 1, quality = 2, itemID = 1001 } },
		choices = { { name = "Rusty Dagger", texture = 135641, count = 1, quality = 1, itemID = 1002 },
			{ name = "Kobold Mace", texture = 135321, count = 1, quality = 3, itemID = 1003 } },
		money = 12500, xp = 450 },
	[52] = { money = 4500, xp = 1150,
		rewards = { { name = "Militia Buckler", texture = 134955, count = 1, quality = 2, itemID = 1005 } } },
	[106] = { header = "Westfall", money = 250, xp = 600 },
	[47] = { xp = 875,
		choices = { { name = "Prospector's Boots", texture = 132539, count = 1, quality = 2, itemID = 1006 },
			{ name = "Miner's Gloves", texture = 132939, count = 1, quality = 1, itemID = 1007 } } },
}

-- A client on the quest log of the quest specs, two zones of it, Kobold Candles
-- followed, a party of three around you, the map open small.
local function Base()
	local ns = Helpers.LoadAddon()
	Quests.Data(ns)
	local log = {}
	for i, q in ipairs({ Quests.FRONTIER, Quests.CANDLES, Quests.GOLD, Quests.LOVERS }) do
		log[i] = Quests.Record(ns, q, EXTRA[q.id])
	end
	-- Kobold Candles' second objective (the details list both).
	table.insert(log[2].objectives, { text = "Find the mine", type = "event", finished = true, numFulfilled = 1, numRequired = 1 })
	log[#log + 1] = { questID = 840, title = "Conscript of the Horde", level = 10, difficultyLevel = 10, header = "Durotar",
		uiMapID = 1411, x = 0.5, y = 0.5,
		objectives = { { text = "Speak to Kargal", type = "event", finished = false, numFulfilled = 0, numRequired = 1 } } }
	-- A list longer than the panel (it scrolls); out of the tracker, which holds 25.
	for id = 1000, 1030 do
		log[#log + 1] = { questID = id, title = "Filler " .. id, level = 5, difficultyLevel = 5, header = "Elwynn Forest",
			uiMapID = 1429, x = 0.5, y = 0.5, watched = false, objectives = {} }
	end
	State.SetQuests(log)
	C_QuestLog.SetSelectedQuest(52)
	C_SuperTrack.SetSuperTrackedQuestID(60)
	local start = Helpers.START
	local function Member(name, class, level, guid, dc, dr)
		local north, west = Helpers.TileToWorld(start.col + dc, start.row + dr)
		return { name = name, class = class, level = level, guid = guid, y = north, x = west }
	end
	State.SetGroup({ members = {
		Member("Brannock", "WARRIOR", 9, "Player-1-00000002", 0.16, 0.1),
		Member("Elandra", "PRIEST", 8, "Player-1-00000003", -0.18, 0.06),
		Member("Thrall", "SHAMAN", 10, "Player-1-00000004", 0.1, -0.15),
	} })
	Mock.Slash("/mm toggle")
	Run(1.5)
	-- The cursor rests on the map's middle: the header shows its coordinates, the controls fade in.
	local view = ns.UI.Window.view
	local x, y = view:GetCenter()
	local scale = view:GetEffectiveScale()
	Mock.MoveCursor(x * scale, y * scale)
	Run(1.5)
	return ns
end

-- The map's ground (the minimap tiles) left out with MM_PROOF_GROUND=0: fast, the layout alone.
local function Ground(ns, options)
	if os.getenv("MM_PROOF_GROUND") ~= "0" then return end
	local skipped = {}
	for _, layer in ipairs(ns.UI.Engine.layers) do
		if layer.zoom == "scale" then
			for _, canvas in ipairs({ layer.front, layer.back }) do skipped[canvas] = true end
		end
	end
	options.skip = function(region) return skipped[region] == true end
end

-- The quest log's rows in view, top down.
local function ShownRows(ns)
	local rows = {}
	for _, r in pairs(ns.UI.QuestLog.list.rows) do
		if r:IsShown() and r.item then rows[#rows + 1] = r end
	end
	table.sort(rows, function(a, b) return a:GetTop() > b:GetTop() end)
	return rows
end

-- A row's title as read: "[level] name" for a quest, the name for a header.
local function Title(r)
	if r.done and r.done:IsShown() then return "[done] " .. r.text:GetText() end
	if r.level and r.level:IsShown() then return "[" .. r.level:GetText() .. "] " .. r.text:GetText() end
	return r.text:GetText()
end

local function Row(ns, text)
	for _, r in ipairs(ShownRows(ns)) do
		if Title(r) == text then return r end
	end
	error("no quest log row " .. text)
end

local function Grow()
	Mock.Press("M")
	Run(1)
end

-- Your ping, as a click on the small map sends it (ui/ZoneInfo.lua's Tap): Forever has no MINIMAP_PING, so a
-- group member's never reaches us, and ours is read as sent (Game.Pinged). Two steps out first: at the start's
-- zoom Blizzard's Minimap is over the small map (obs.minimap.overlaid) and the client draws the ping, not us.
local function Ping(ns)
	local view = ns.UI.Window.view
	for _ = 1, 2 do
		Mock.Wheel(view, -1)
		Run(1)
	end
	local w, h = view:GetSize()
	Mock.Click(view, "LeftButton", w / 2 + 40, h / 2 + 25)
	Run(0.4)
end

local function Details(ns)
	Mock.Click(Row(ns, "[7] Kobold Candles"))
	Run(0.5)
end

local function TogglePin(ns)
	Mock.Click(ns.UI.MapPin.button)
	Run(0.2)
end

local function Back(ns)
	Mock.Click(ns.UI.QuestDetails.back)
	Run(0.3)
end

-- The big map's steps so far, in the order the scenarios list them.
local function OnBigMap(ns, step)
	Grow()
	if step == "grown" then return end
	Details(ns)
	if step == "details" then return end
	TogglePin(ns)
	if step == "pin" then return end
	TogglePin(ns)
	Back(ns)
end

local MAP, PANEL = { pad = 30 }, { pad = 8 }

local function Map(name, build)
	local options = { pad = MAP.pad }
	return { name = name, options = options, build = function()
		local ns = Base()
		build(ns)
		Ground(ns, options)
		return ns.UI.Window.frame
	end }
end

local function Panel(name, build)
	return { name = name, options = { pad = PANEL.pad }, build = function()
		local ns = Base()
		build(ns)
		return ns.UI.QuestLog.panel
	end }
end

return {
	Map("small-map", function() end),
	Map("small-map-ping", function(ns) Ping(ns) end),
	Map("big-map-quest-log", function(ns) OnBigMap(ns, "grown") end),
	Panel("quest-log-panel", function(ns) OnBigMap(ns, "grown") end),
	Panel("quest-details-kobold-candles", function(ns) OnBigMap(ns, "details") end),
	Map("big-map-details-pin-armed", function(ns) OnBigMap(ns, "pin") end),
	Panel("quest-log-back-from-details", function(ns) OnBigMap(ns, "back") end),
	Map("big-map-kalimdor", function(ns)
		OnBigMap(ns, "back")
		Mock.Click(ns.UI.Title.hit)
		Mock.PickMenu("Kalimdor")
		Run(1)
	end),
	Panel("quest-log-chain-tab", function(ns)
		OnBigMap(ns, "back")
		ns.UI.QuestLog.ShowChain(60)
		Run(0.5)
	end),
	Panel("quest-log-elwynn-folded", function(ns)
		OnBigMap(ns, "back")
		ns.UI.Feel.Set("questlog.sidebar", true)
		Run(0.2)
		Mock.Click(Row(ns, "Elwynn Forest"))
		Run(0.2)
	end),
	Map("big-map-quest-log-off", function(ns)
		OnBigMap(ns, "grown")
		ns.UI.Feel.Set("questlog.sidebar", false)
		Run(0.2)
	end),
}
