-- Your quests in progress on the map: Known("quests") as pins on the pin store (ui/Pins.lua),
-- Blizzard's atlases as Blizzard's world map draws them: the yellow dots "Quest-In-Progress-Icon-yellow" at full size
-- on the quest disc "UI-QuestPoi-QuestNumber" untinted (Pins' (c)); 24 px, the one you follow
-- the same size, its glow saying it (ui/Pins.lua's Glow). Ready to turn in: the "questturnin" "?" Model names, at 19,
-- where you hand it in. And quests to pick up: Known("offers"), the "!" at 18, their tooltip the
-- quest, then "Quest to pick up" and its line's name. Ours, not Blizzard's blips: Game turns Blizzard's quest
-- tracking off while ours show (game/Tracking.lua), and the overlay isn't on the big map. (3.0 left them to the
-- blips; 3.1 draws them again.)
-- Under it, each behind its own switch (both off by default): its name in the subzone names' size and font
-- (UI.LabelsSub), solid, in its difficulty's colour, and its progress under that; on the big map (Names on big
-- map) and on the small map (Names on small map: for those without Questie, whose own pins say it).
-- Hovering one lights its area (ui/Areas.lua) and shows its tooltip (ui/QuestTooltip.lua); a click grows the
-- tooltip into the popup (ui/Popup.lua), whose buttons (ui/Track.lua's Actions) follow it (Track, Path to), again
-- to stop, or open it in the quest log.
-- Its type (Settings > Pins, ui/PinTypes.lua): In progress, never grouped. 2.1's "Quest icon size" (quests.scale, a
-- factor on top of the icon size) is moved, once, onto In progress's own size at load.

local _, ns = ...
local UI, Model = ns.UI, ns.Model
local Pins, Areas = UI.Pins, UI.Areas

local SIZE = 24 -- px, in progress
local TURN_IN = 19 -- ready to turn in: the "?" a little smaller
local OFFER = 18 -- px, to pick up
local SEP = UI.Tip.SEP
local UNDER = "UI-QuestPoi-QuestNumber" -- the world map's quest disc: dark, its gold ring (untinted)
local ACTIVE = { atlas = "Quest-In-Progress-Icon-yellow", under = UNDER, scale = 1 } -- (model/Quests.lua's, its page sample)
local Types, Feel = UI.PinTypes, UI.Feel

Types.Add({ id = "quest", family = "quests", name = "In progress", look = { size = SIZE, icon = ACTIVE },
	tip = "A quest in your log not yet done; on the big map its name under it, in its difficulty's colour." })
local TURN, OFFER_ART = ns.Atlas.BlipArt("questender"), ns.Atlas.BlipArt("questgiver")
Types.Add({ id = "turnin", family = "quests", name = "To turn in", look = { size = TURN_IN, icon = { atlas = TURN } },
	icons = { { "Turn in", "A:" .. TURN }, { "Repeatable", "A:questrepeatableturnin" }, { "Campaign", "A:quest-campaign-turnin" } },
	big = "always", tip = "A quest of yours ready to hand in, where you hand it in." })
Types.Add({ id = "offer", family = "quests", name = "To pick up", look = { size = OFFER, icon = { atlas = OFFER_ART } },
	icons = { { "Available", "A:" .. OFFER_ART }, { "Daily", "A:questdaily" }, { "Small", "A:smallquestbang" },
		{ "Campaign", "A:quest-campaign-available" } },
	tip = "A quest you could start nearby." })
-- 2.1's Quest icon size: its saved factor times the icon size's, onto In progress's own size (on its step, in
-- range), and gone.
local OLD = "quests.scale"
Feel.OnLoad(function()
	local t = UI.saved.feel
	local q = t and t[OLD]
	if type(q) ~= "number" then return end
	t[OLD] = nil
	local k = Feel.Entry("pins.quest.size")
	local v = math.floor(q * Feel.Get("icons.scale") / k.step + 0.5) * k.step -- /: never 0 (a slider's step > 0)
	v = math.floor(math.max(k.min, math.min(k.max, v)) * 1000 + 0.5) / 1000
	if not next(t) then UI.saved.feel = nil end
	Feel.Set("pins.quest.size", v)
end)

-- A pin look (ui/Pins.lua's Style), one an entry (Model makes a new one when it changes) and map size: (b), in progress.
local small, big = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local WHITE = { 1, 1, 1 }
local styles, styleRev = {}, nil -- the name's { font, size, colour } by colour, for the labels' rev
local function Style(c)
	local font, size, rev = UI.LabelsSub()
	if rev ~= styleRev then styles, styleRev = {}, rev end
	local s = styles[c]
	if not s then
		s = { font, size, c }
		styles[c] = s
	end
	return s
end
-- The progress under the name: a size smaller, muted (secondary).
local MUTED = { 0.8, 0.76, 0.68 }
local subs, subRev = {}, nil
local function SubStyle()
	local font, size, rev = UI.LabelsSub()
	if rev ~= subRev then subs, subRev = { font, math.max(6, size - 2), MUTED }, rev end
	return subs
end
-- Each quest's name under its pin and its progress under that (Settings > Pins > Quest: off by default), on the
-- big map and the small map apart.
local bigText, smallText = false, false
local function Look(e)
	local isBig = UI.BigMap.big == true and bigText or UI.BigMap.big ~= true and smallText
	local looks = isBig and big or small
	local look = looks[e]
	if look and (not isBig or look.countStyle == Style(e.color or WHITE) and look.subStyle == SubStyle()) then return look end
	local icon = UI.Art.Icon(e.icon.atlas) -- (a missing atlas: no icon, a dot)
	icon.color = e.icon.color
	if not e.complete then icon.under, icon.scale = UNDER, 1 end -- (the world map's: its dots on the disc, full size)
	-- (the one you follow its size too: it glows, ui/Pins.lua)
	look = { size = e.complete and TURN_IN or SIZE, icon = icon, type = e.complete and "turnin" or "quest" }
	if isBig then
		look.count, look.countStyle = e.name, Style(e.color or WHITE)
		if e.count and e.count ~= "" then look.sub, look.subStyle = e.count, SubStyle() end
	end
	looks[e] = look
	return look
end

-- Only tracked quests on the map (Settings > Quests > Quest log > Tracked quests only, on): a quest you've taken out of Blizzard's
-- tracker (the quest log's box: ui/QuestLog.lua) leaves the map, its pin and its area (ui/Areas.lua) and Questie's
-- icons for it (View.trackedOnly: game/AddonPins.lua), as Questie's own "hide untracked" does; the one you follow stays.
local trackedOnly, trackedRev = true, 0
Feel.Add("quests", "Quest log", {
	{ key = "questlog.trackedOnly", kind = "toggle", label = "Tracked quests only", default = true,
		apply = function(v) trackedOnly, trackedRev = v, trackedRev + 1 end,
		tip = "A quest you untrack (the box in the big map's quest log, or Blizzard's tracker) leaves the map: its icon, its area and Questie's icons for it. The quest you follow always shows." },
})
function UI.QuestOnMap(e) return not trackedOnly or e.watched or e.followed end
function UI.TrackedOnly() return trackedOnly, trackedRev end

-- In progress on the quests layer; ready to turn in on a layer of their own over other addons' pins (ui/Sockets.lua:
-- their world pins 41, a Questie turn-in 43, the minimap socket's 42), so Questie's objectives round a quest giver
-- don't bury the "?". The quests switch turns both off.
local TURN_INS = 44
local function Fill(complete)
	return function(put)
		for _, e in ipairs(Model.Known("quests")) do
			if (e.complete == true) == complete and UI.QuestOnMap(e) then put(e, Look(e)) end
		end
	end
end
local function Rev()
	local _, _, labels = UI.LabelsSub()
	return select(2, Model.Known("quests")) * 8 + (UI.BigMap.big and 1 or 0) + (bigText and 2 or 0) + (smallText and 4 or 0) + labels * 1e7 + trackedRev * 1e12
end
local QUEST_OPTS = {
	tooltip = UI.QuestTooltip.Fill, -- (a click grows it into the popup: ui/Pins.lua's Tap)
	hover = Areas.Hover,
	-- (never grouped: a quest always stands where it is)
}
UI.Quests = Pins.Layer("quests", 15, Fill(false), Rev, QUEST_OPTS)
UI.TurnIns = Pins.Layer("turnins", TURN_INS, Fill(true), Rev, QUEST_OPTS)
UI.TurnIns.idle = function() return not UI.Engine.LayerOn("quests") end

-- An offer's look: its kind's icon (Model's: Blizzard's world map's, a campaign's banner, a repeatable's blue...) or,
-- with Settings > Quests > Quests to pick up: By kind off, the plain one; a dungeon's or raid's quest with its badge
-- (Blizzard's quest log's dungeon and raid icons), with Dungeon badge on.
local BADGES = { dungeon = "questlog-questtypeicon-dungeon", raid = "questlog-questtypeicon-raid" }
local PLAIN = { atlas = "QuestNormal", color = { 1, 0.82, 0 } } -- (model/Offers.lua's)
local byKind, badges, offerRev = true, true, 0
local offers = {} -- an offer's icon -> its badge (or "") -> its look
local function OfferLook(e)
	local art = byKind and e.icon or PLAIN
	local badge = badges and BADGES[e.group] or ""
	local by = offers[art]
	if not by then
		by = {}
		offers[art] = by
	end
	local look = by[badge]
	if not look then
		local icon = UI.Art.Icon(art.atlas)
		icon.color = art.color
		look = { size = OFFER, icon = icon, type = "offer", badge = badge ~= "" and badge or nil }
		by[badge] = look
	end
	return look
end
UI.Offers = Pins.Layer("offers", 14, function(put)
	for _, e in ipairs(Model.Known("offers")) do put(e, OfferLook(e)) end
end, function() return select(2, Model.Known("offers")) * 64 + offerRev % 64 end, {
	lines = function(e) return e.name, e.text .. (e.line and SEP .. e.line or "") end,
	-- (never grouped, as the quests)
})

UI.Menus.Layer({ key = "quests", label = "Quests", group = "quests", tip = "Quests in your log, and those ready to turn in. Click one to track it." })
UI.Menus.Layer({ key = "offers", label = "Quests to pick up", group = "quests", tip = "Quests you could start nearby." })

Feel.Add("quests", "On the map", {
	{ key = "quests.bigText", kind = "toggle", label = "Names on big map", default = false,
		apply = function(v) bigText = v end,
		tip = "On the big map, each quest's name under its pin, in its difficulty's colour, and its progress under that." },
	{ key = "quests.smallText", kind = "toggle", label = "Names on small map", default = false,
		apply = function(v) smallText = v end,
		tip = "On the small map, each quest's name under its pin, in its difficulty's colour, and its progress under that." },
	{ key = "offers.byKind", kind = "toggle", label = "Icons by kind", default = byKind,
		apply = function(v) byKind, offerRev = v, offerRev + 1 end,
		tip = "Quests to pick up in Blizzard's own icons for their kind, as its world map draws them: a campaign's banner, a repeatable's blue, a legendary's orange. Off: the plain yellow mark for all." },
	{ key = "offers.badges", kind = "toggle", label = "Dungeon badge", default = badges,
		apply = function(v) badges, offerRev = v, offerRev + 1 end,
		tip = "A quest to pick up for a dungeon or raid wears the quest log's dungeon or raid icon in its corner." },
})
