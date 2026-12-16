-- The big map's quest log: a FramesUI panel (ui/Kit.lua) down the map's right side, inside the border (the map narrows
-- to leave it: Chrome.SetSide), with two tabs on its header, Quests and Chain, and the count of the log at its right
-- (red when over). Model.questlog (game/parts/QuestLog.lua: Game reads it only while the big map is up), handed to the
-- list again only when its rev changes:
--   * Quests: a search box (typed in, only the quests whose name or zone has the text, every zone unfolded; "No quests
--     found" where none has it) over a list (FramesUI's VirtualList: only the rows in view are made)
--   * a header a zone, at its right its level range in its colour for your level; the zone you're in first, then the
--     lowest range (model/QuestLog.lua); a click folds or unfolds it (UI.saved.questCollapsed: by its name)
--   * a quest: its level and name in its difficulty's colour (the pins'), its step in its chain ("2/5"), its icon (in
--     progress, or ready to turn in), the one you follow selected, a box ticked while it's in Blizzard's tracker (the
--     questwatch Command), under it what it still needs (done: the log's completion line), and under that its rewards
--     in a line: small icons of what you choose from and what you get (hovered: the item's tooltip, the tooltip
--     Command), the experience and the money
--   * in a party, beside a quest's name, a class icon for each other member (ui/PartyQuest.lua): bright, they have it;
--     faded, they don't; faded red, they can't take it
--   * Chain: the quest diagram (ui/QuestChain.lua)
-- Hovering a quest lights its area on the map and shows its pin's tooltip (ui/QuestTooltip.lua), where it has a pin,
-- and under it who in your party has it, who hasn't and who can't. A click follows it (the follow Command) and flies
-- the map there: to its pin, else its zone whole, and opens its details (ui/QuestDetails.lua) in the list's place. A
-- shift-click puts its link in chat (the questlink Command). A right-click, FramesUI's menu: Details, Track or Untrack,
-- Follow or Stop following, Show chain, Share, Abandon, Open in quest log.
-- The chevron at the map's top right puts the panel away and brings it back, as Settings > Quests > Quest log on the
-- big map does. With Replace quest log (ui/Replace.lua), L opens the big map with it out, and closes the big map
-- again (Key).

local _, ns = ...
local UI, Model, Atlas, Runtime = ns.UI, ns.Model, ns.Atlas, ns.Runtime
local Window, Chrome, Camera, Motion, Kit = UI.Window, UI.Chrome, UI.Camera, UI.Motion, UI.Kit
local Command = ns.Game.Command
local PartyQuest = UI.PartyQuest

local MIN_MAP = 400 -- px of map it leaves at least: a narrower big window has no quest log
local HEAD = 32 -- the pane's head: the tabs and the count
local BOTTOM = 0 -- the list's room above the pane's bottom (its border's line is the window's)
local SEARCH_H = 36 -- the search box's band, under it (FramesUI's md control and a gap)
local HEADER_H, TITLE_H, LINE_H = 24, 18, 14
local PAD = 8
local TEXT_X = 24 -- a quest's name, past its icon
local LINE_X = 30 -- its objectives', past the dash
local CHECK, CHECK_BOX = 20, 14 -- the tracking box's room, and the box
local ICON = 16
local REWARD, REWARD_GAP, REWARD_H = 16, 3, 20 -- a reward's icon, between them, its line
local MEMBER, MEMBER_GAP, TIP_MEMBER = 13, 2, 14 -- a party member's icon beside a quest's name, between them; in its tooltip
local GOLD, WHITE, RED = { 1, 0.82, 0 }, { 1, 1, 1 }, { 1, 0.13, 0.13 }
local XP_COLOR = { 0.6, 0.6, 1 }
local LINE_GREY = 0.8
local CHAIN = "|cffa59f8b" -- a quest's step in its chain, after its name ("2/5": model/Chain.lua)
local ACTIVE, TURN_IN = "Quest-In-Progress-Icon-yellow", "questturnin" -- the client's quest icons, where it has them

local QuestLog = { on = true, PAD = PAD }
UI.QuestLog = QuestLog

local function Has(atlas) return C_Texture.GetAtlasInfo(atlas) ~= nil end
QuestLog.Has = Has

-- Font string fs in FramesUI's text style (its font, size and colour: theme.text).
local function Font(fs, style)
	fs:SetFont(Kit:Font(style))
	local spec = Kit.theme.text[style]
	fs:SetTextColor(Kit:ColorRGBA(spec and spec.color or "text"))
	return fs
end
QuestLog.Font = Font

local frame = Window.frame
-- The quest log's pane in the window's layout (ui/Chrome.lua's split): shown with the quest log (Chrome.SetSide), its
-- width dragged on its rail. Its head holds the tabs and the count; the pages fill the rest.
local panel = Chrome.questPane
panel:EnableMouse(true) -- (the map beside it takes no press through it)
panel:Hide() -- (shown with the quest log: the step below)
QuestLog.panel = panel
-- Its own solid background (the theme's panel, opaque): the window's fill is a touch see-through, and the map beside it
-- fades while you move (Settings > Map window > Fade while moving), never the quest log.
local fill = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
fill:SetAllPoints()
do
	local r, g, b = Kit:ColorRGBA("panel")
	fill:SetColorTexture(r, g, b, 1)
end
local head = CreateFrame("Frame", nil, panel)
head:SetPoint("TOPLEFT")
head:SetPoint("TOPRIGHT")
head:SetHeight(HEAD)
QuestLog.head = head

-- The pages' size, and who sizes by it (the list, the details, the diagram): the pane's width (Chrome.side) and the
-- window's height inside the border, under the head. Set from the window's size and the pane's width (a scroll area
-- sized by two anchors hears no change in every client).
local fits, insets = {}, Chrome.border.insets
local function PageSize()
	return math.max(1, Chrome.side), math.max(1, frame:GetHeight() - insets[2] - insets[4] - HEAD)
end
function QuestLog.OnSize(fn)
	fits[#fits + 1] = fn
	fn(PageSize())
end
local function Fit()
	local w, h = PageSize()
	for _, fn in ipairs(fits) do fn(w, h) end
end
QuestLog.Fit = Fit
Chrome.OnInsets(function(now)
	insets = now
	Fit()
end)
Chrome.OnSide(Fit)
frame:HookScript("OnSizeChanged", Runtime.Wrap("map: quest log size", Fit))

local count = Font(head:CreateFontString(nil, "OVERLAY"), "label")
count:SetPoint("RIGHT", -PAD - 2, 0)
QuestLog.count = count

-- The pages under the tabs: Quests (the list, or a quest's details in its place) and Chain.
local content = CreateFrame("Frame", nil, panel)
content:SetPoint("TOPLEFT", 0, -HEAD)
content:SetPoint("BOTTOMRIGHT")
local pages = {}
QuestLog.pages = pages
for _, name in ipairs({ "quests", "chain" }) do
	local page = CreateFrame("Frame", nil, content)
	page:SetAllPoints()
	page:SetShown(name == "quests")
	pages[name] = page
end
QuestLog.page = "quests"

local Layout -- (below)
local query -- the search box's text, lowercased and trimmed; nil while empty

local search = Kit:SearchBox(pages.quests, {
	width = Chrome.QUESTLOG_W - 2 * PAD,
	onChange = Runtime.Wrap("map: quest log search", function(_, text)
		local trimmed = (text or ""):match("^%s*(.-)%s*$"):lower()
		local q = trimmed ~= "" and trimmed or nil
		if q == query then return end
		query = q
		QuestLog.list.area:ScrollTo(0, true)
		Layout()
	end, Runtime.FRAME_MS),
})
search:SetPoint("TOPLEFT", pages.quests, "TOPLEFT", PAD, -4)
QuestLog.search = search
QuestLog.OnSize(function(w) search:SetWidth(math.max(1, w - 2 * PAD)) end)

local none = Font(pages.quests:CreateFontString(nil, "OVERLAY"), "muted")
none:SetPoint("TOP", 0, -SEARCH_H - PAD)
none:SetText("No quests found")
none:Hide()
QuestLog.none = none

---------------------------------------------------------------------------
-- What a row does: fold a header; follow a quest and fly there; its menu; its box
---------------------------------------------------------------------------

local function Collapsed()
	local s = UI.saved
	s.questCollapsed = s.questCollapsed or {}
	return s.questCollapsed
end

-- Its pin (Known("quests"): the quests on your map's zones and the shown one's), if it has one.
local function Pin(id)
	for _, e in ipairs(Model.Known("quests")) do
		if e.quest == id then return e end
	end
end

-- The map to it: its pin, at the zoom you have, else its zone whole.
local function Fly(q)
	local e = Pin(q.id)
	local p = e and e.pos
	if p and p.col then
		Motion.SetFollow(false)
		Camera.inst = p.inst
		Motion.FlyTo(p.col, p.row, Camera.cam.zoom)
		return
	end
	local r = q.map and Atlas.MapRect(q.map)
	if not r then return end
	local m = Atlas.UiMap(q.map)
	Camera.inst = r.inst
	Motion.FlyToRect(r.col0, r.row0, r.col1, r.row1, m and m.name)
end
QuestLog.Fly = Fly

local Fits -- (below)

-- One of the tabs' pages: "quests" or "chain" (the tabs follow).
function QuestLog.Page(name)
	if QuestLog.page == name then return end
	QuestLog.page = name
	for key, page in pairs(pages) do page:SetShown(key == name) end
	if QuestLog.tabs:GetValue() ~= name then QuestLog.tabs:SetValue(name) end
	if name ~= "quests" then search.edit:ClearFocus() end
end

-- The tabs: FramesUI's segment control in the head (a Panel's Tabs need a panel of their own: the pane is the window's).
QuestLog.tabs = Kit:SegmentButton(head, {
	options = { { value = "quests", label = "Quests" }, { value = "chain", label = "Chain" } },
	value = "quests",
	size = "sm",
	onChange = Runtime.Wrap("map: quest log tab", function(_, value) QuestLog.Page(value) end),
})
QuestLog.tabs:SetPoint("LEFT", head, "LEFT", PAD, 0)

-- The map grown with the log out (a big window too narrow for it: false, the client's log instead).
local function Out(id)
	local big = UI.BigMap
	if big.big and not big.Tweening() and not Fits(frame:GetWidth()) then
		Command({ kind = "questlog", quest = id })
		return false
	end
	if not QuestLog.on then UI.Feel.Set("questlog.sidebar", true) end
	if not big.big then big.Toggle() end
	return true
end

-- Quest id's details in this log (a pin's Open in quest log: ui/Track.lua), the log brought back if put away.
function QuestLog.Open(id)
	if not Out(id) then return end
	QuestLog.Page("quests")
	UI.QuestDetails.Open(id)
end

-- Quest id in the Chain tab's diagram.
function QuestLog.ShowChain(id)
	if not Out(id) then return end
	UI.QuestChain.Show(id)
	QuestLog.Page("chain")
end

-- L, caught (hooked "questlog": game/Hooks.lua, with Replace quest log): the big map with this log out, as L
-- opens Blizzard's; again, the big map closed. The log put away, L brings it back; a big window too narrow for
-- it closes, as on M.
function QuestLog.Key()
	local big = UI.BigMap
	if not frame:IsShown() then -- (the minimap not replaced: shown, it grows at once, ui/BigMap.lua)
		if not QuestLog.on then UI.Feel.Set("questlog.sidebar", true) end
		return frame:Show()
	end
	if not big.big then
		if not QuestLog.on then UI.Feel.Set("questlog.sidebar", true) end
		return big.Toggle()
	end
	if QuestLog.on or (not big.Tweening() and not Fits(frame:GetWidth())) then return big.Close() end
	UI.Feel.Set("questlog.sidebar", true)
end

local function Watch(q) Command({ kind = "questwatch", quest = q.id, on = not q.watched }) end

-- Quest q's menu (FramesUI's, at the cursor). A choice runs wrapped (Pick).
local Pick = Runtime.Wrap("map: quest log pick", function(fn) fn() end)
local function Item(text, fn) return { text = text, onClick = function() Pick(fn) end } end
function QuestLog.Menu(q)
	Kit:OpenMenu({
		{ text = q.title, isTitle = true },
		Item("Details", function() QuestLog.Open(q.id) end),
		Item(q.watched and "Untrack" or "Track", function() Watch(q) end),
		Item(q.followed and "Stop following" or "Follow", function() Command({ kind = "follow", quest = not q.followed and q.id }) end),
		Item("Show chain", function() QuestLog.ShowChain(q.id) end),
		Item("Share", function() Command({ kind = "questshare", quest = q.id }) end),
		Item("Abandon", function() Command({ kind = "questabandon", quest = q.id }) end),
		{ separator = true },
		Item("Open in quest log", function() Command({ kind = "questlog", quest = q.id }) end),
	})
end

local function Clicked(item, button)
	local r = item.data
	if r.header then return end -- (the list folded it: Toggled)
	if button == "RightButton" then
		QuestLog.Menu(r)
	elseif IsShiftKeyDown() then
		Command({ kind = "questlink", quest = r.id })
	else
		Command({ kind = "follow", quest = r.id })
		Fly(r)
		UI.QuestDetails.Open(r.id)
	end
end

-- A header folded or unfolded: kept by its name; searching, every zone shows its matches, folded or not.
local function Toggled(item, collapsed)
	if query then return false end
	Collapsed()[item.data.title] = collapsed or nil
end

local function Entered(item, row)
	local r = item.data
	if r.header then return end
	local e = Pin(r.id)
	local party = PartyQuest.Any() and PartyQuest.Lines(r.id, TIP_MEMBER) or {}
	if not e and #party == 0 then return end
	GameTooltip:SetOwner(row, "ANCHOR_LEFT")
	if e then
		UI.Areas.Hover(e)
		UI.QuestTooltip.Fill(GameTooltip, e)
	else
		GameTooltip:AddLine(r.title, r.color[1], r.color[2], r.color[3])
	end
	for _, line in ipairs(party) do GameTooltip:AddLine(line, WHITE[1], WHITE[2], WHITE[3]) end
	GameTooltip:Show()
end

local function Left(_, row)
	UI.Areas.Hover(nil)
	if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

---------------------------------------------------------------------------
-- Rows: FramesUI's VirtualList makes the ones in view; each binds a header or a quest
---------------------------------------------------------------------------

local function RewardEntered(self)
	Command({ kind = "tooltip", owner = self, anchor = "ANCHOR_LEFT",
		questItem = { kind = self.kind, index = self.index, quest = self.quest } })
end
local function RewardLeft() Command({ kind = "tooltip", owner = false }) end

local function QuestRow(row)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ICON, ICON)
	row.icon:SetPoint("TOPLEFT", PAD - 2, -1)
	row.text = Font(row:CreateFontString(nil, "ARTWORK"), "body")
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	row.text:SetPoint("TOPLEFT", TEXT_X, -2)
	row.text:SetPoint("TOPRIGHT", -PAD - CHECK - 4, -2)
	row.memberN = 0 -- (its name placed for no party icons: Members moves it)
	-- (the box is FramesUI's compact checkbox; the reward icons plain textures: a bordered widget each costs the
	-- first layout a frame's budget when the log fills the list)
	row.check = Kit:Checkbox(row, { compact = true, size = CHECK_BOX,
		onChange = Runtime.Wrap("map: quest log track", function()
			if row.data then Watch(row.data) end
		end) })
	row.check:SetPoint("TOPRIGHT", row, "TOPRIGHT", -PAD, -2)
	row.lines, row.rewards, row.members = {}, {}, {}
	QuestLog.rows[#QuestLog.rows + 1] = row
end

local function Line(row, k)
	local fs = row.lines[k]
	if not fs then
		fs = Font(row:CreateFontString(nil, "ARTWORK"), "small")
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		fs:SetPoint("TOPLEFT", LINE_X, -TITLE_H - (k - 1) * LINE_H)
		fs:SetPoint("TOPRIGHT", -PAD, -TITLE_H - (k - 1) * LINE_H)
		row.lines[k] = fs
	end
	fs:Show()
	return fs
end

local function Reward(row, k)
	local b = row.rewards[k]
	if not b then
		b = CreateFrame("Button", nil, row)
		b:SetSize(REWARD, REWARD)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.count = Font(b:CreateFontString(nil, "OVERLAY"), "small")
		b.count:SetPoint("BOTTOMRIGHT", 2, -1)
		b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
		b:SetScript("OnEnter", Runtime.Wrap("map: quest log reward", RewardEntered))
		b:SetScript("OnLeave", Runtime.Wrap("map: quest log reward left", RewardLeft))
		b:SetScript("OnClick", Runtime.Wrap("map: quest log reward click", function(_, button)
			if row.item then Clicked(row.item, button) end
		end, Runtime.FRAME_MS))
		row.rewards[k] = b
	end
	return b
end

-- fs showing str (false: hidden) at x on the line through mid; x past it.
local function Fact(fs, str, x, mid)
	fs:SetShown(str and true or false)
	if not str then return x end
	fs:ClearAllPoints()
	fs:SetPoint("LEFT", fs:GetParent(), "TOPLEFT", x, mid)
	fs:SetText(str)
	return x + fs:GetStringWidth() + 8
end

-- A row's experience and money texts, made the first time it shows a quest with rewards.
local function Facts(row)
	if row.xp then return end
	row.xp = Font(row:CreateFontString(nil, "ARTWORK"), "small")
	row.xp:SetTextColor(XP_COLOR[1], XP_COLOR[2], XP_COLOR[3])
	row.money = Font(row:CreateFontString(nil, "ARTWORK"), "small")
	row.money:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
end

local function HasRewards(w)
	return w and (#w.choices > 0 or #w.items > 0 or w.money > 0 or w.xp > 0)
end

-- Quest r's rewards in a line at y under its name: the choices' and items' icons, its experience, its money; how
-- many icons it used.
local function Rewards(row, r, y)
	Facts(row)
	local w, n, x = r.rewards, 0, LINE_X
	for _, list in ipairs({ { w.choices, "choice" }, { w.items, "reward" } }) do
		for _, item in ipairs(list[1]) do
			n = n + 1
			local b = Reward(row, n)
			b.kind, b.index, b.quest = list[2], item.index, r.id
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", x, -y)
			b.icon:SetTexture(item.texture)
			b.count:SetText(item.count > 1 and item.count or "")
			b:Show()
			x = x + REWARD + REWARD_GAP
		end
	end
	local mid = -y - REWARD / 2
	if n > 0 then x = x + REWARD_GAP end
	x = Fact(row.xp, w.xp > 0 and (w.xp .. " XP"), x, mid)
	Fact(row.money, w.money > 0 and w.coins, x, mid)
	return n
end

-- Quest r's party beside its name, right to left from its box (accepted first, nearest the name), its name short of them.
local function Members(row, r)
	local on, n = Model.PartyOnQuest(r.id), 0
	for k = #PartyQuest.GROUPS, 1, -1 do
		local g = PartyQuest.GROUPS[k]
		local list = on[g.key]
		for i = #list, 1, -1 do
			n = n + 1
			local t = row.members[n]
			if not t then
				t = row:CreateTexture(nil, "ARTWORK")
				t:SetSize(MEMBER, MEMBER)
				row.members[n] = t
			end
			t:ClearAllPoints()
			t:SetPoint("TOPRIGHT", row, "TOPRIGHT", -PAD - CHECK - 4 - (n - 1) * (MEMBER + MEMBER_GAP), -3)
			PartyQuest.Icon(t, list[i], g)
			t:Show()
		end
	end
	for k = n + 1, #row.members do row.members[k]:Hide() end
	if row.memberN == n then return end -- (its name placed for so many already)
	row.memberN = n
	row.text:ClearAllPoints()
	row.text:SetPoint("TOPLEFT", TEXT_X, -2)
	row.text:SetPoint("TOPRIGHT", -PAD - CHECK - 4 - n * (MEMBER + MEMBER_GAP), -2)
end

local partyLater = false -- a new log's rows bind without their party's icons, painted the frame after (Paint)

-- Quest r's row height: its name, a line each objective, its rewards' line.
local function QuestHeight(r)
	return TITLE_H + #r.objectives * LINE_H + 4 + (HasRewards(r.rewards) and REWARD_H or 0)
end

local function BindQuest(row, item)
	local r = item.data
	row.data = r
	local c = r.failed and RED or r.color
	local name = r.level and ("[" .. r.level .. "] " .. r.title) or r.title
	if r.failed then name = name .. " (Failed)" end
	local step, total = Model.ChainStep(r.id)
	if step then name = name .. "  " .. CHAIN .. step .. "/" .. total .. "|r" end
	local atlas = r.complete and TURN_IN or ACTIVE
	if row.atlas ~= atlas then
		row.atlas = atlas
		if Has(atlas) then row.icon:SetAtlas(atlas) end
	end
	row.icon:SetShown(not r.failed and Has(atlas))
	row.text:SetText(name)
	row.text:SetTextColor(c[1], c[2], c[3])
	row.check:SetChecked(r.watched, true)
	for k, o in ipairs(r.objectives) do
		local fs = Line(row, k)
		fs:SetText("- " .. o.text)
		local v = o.finished and 1 or LINE_GREY
		fs:SetTextColor(v, v, v)
	end
	for k = #r.objectives + 1, #row.lines do row.lines[k]:Hide() end
	local used = 0
	if HasRewards(r.rewards) then
		used = Rewards(row, r, TITLE_H + #r.objectives * LINE_H + 3)
	elseif row.xp then
		row.xp:Hide()
		row.money:Hide()
	end
	for k = used + 1, #row.rewards do row.rewards[k]:Hide() end
	row.party = nil
	if not partyLater then Members(row, r) end
end

-- The party's icons on the rows in view whose party isn't painted: the frame after a new log's rows (Layout).
local function Paint()
	partyLater = false
	for _, row in ipairs(QuestLog.rows) do
		if row.item and row:IsShown() and row.party == nil then
			row.party = true
			Members(row, row.data)
		end
	end
end

QuestLog.rows = {} -- every quest row the list made (QuestRow)

local list = Kit:VirtualList(pages.quests, {
	width = Chrome.QUESTLOG_W,
	rowTypes = {
		header = Kit:NavHeaderRow({ height = HEADER_H }), -- (the zone, its level range a pill, the fold on the right)
		quest = { height = function(item) return QuestHeight(item.data) end, create = QuestRow, bind = BindQuest },
	},
	items = {},
	onClick = Runtime.Wrap("map: quest log click", function(_, item, _, button) Clicked(item, button) end, Runtime.FRAME_MS),
	onRightClick = Runtime.Wrap("map: quest log menu", function(_, item) Clicked(item, "RightButton") end),
	onToggle = Runtime.Wrap("map: quest log fold", function(_, item, collapsed)
		local keep = Toggled(item, collapsed)
		if keep == false then return false end
	end),
	onEnter = Runtime.Wrap("map: quest log hover", function(_, item, row) Entered(item, row) end),
	onLeave = Runtime.Wrap("map: quest log left", function(_, item, row) Left(item, row) end),
})
list:SetPoint("TOPLEFT", pages.quests, "TOPLEFT", 0, -SEARCH_H)
QuestLog.list = list
QuestLog.OnSize(function(w, h) list:SetSize(w, math.max(1, h - SEARCH_H - BOTTOM)) end)

-- The list (the search box and the rows) shown, or put away while a quest's details take its place (its scroll kept).
function QuestLog.SetListShown(on)
	if not on then
		UI.Areas.Hover(nil)
		GameTooltip:Hide()
		search.edit:ClearFocus()
	end
	search:SetShown(on)
	list:SetShown(on)
	none:SetShown(on and none.want == true)
end

---------------------------------------------------------------------------
-- The list's items: one a model row, the same table while Model keeps the row (the list binds only what changed)
---------------------------------------------------------------------------

local items = setmetatable({}, { __mode = "k" }) -- Model.questlog's row -> its list item

local function ItemOf(r)
	local item = items[r]
	if not item then
		item = { type = r.header and "header" or "quest", data = r }
		if r.header then -- (the nav header's: its title and its level range's pill, in the range's colour)
			item.text = r.title
			item.badge = r.lo and (r.lo == r.hi and tostring(r.lo) or (r.lo .. "-" .. r.hi)) or nil
			item.badgeColor = r.color
			item.badgeTextColor = "onAccent"
		end
		items[r] = item
	end
	return item
end

local function Matches(text) return text:lower():find(query, 1, true) ~= nil end

-- The log's items to show, top down: every header (folded as saved) and its quests; searching, only the quests whose
-- name or zone has the text, under their headers (none folded).
local function Shown(log)
	local out, header, hit, added = {}, nil, nil, nil
	for _, r in ipairs(log or {}) do
		local item = ItemOf(r)
		if r.header then
			header, added = item, false
			item.collapsed = not query and Collapsed()[r.title] == true
			hit = query and Matches(r.title)
			if not query then out[#out + 1] = item end
		elseif not query then
			out[#out + 1] = item
		elseif hit or Matches(r.title) then
			if header and not added then
				out[#out + 1], added = header, true
			end
			out[#out + 1] = item
		end
	end
	return out
end

local laidRev, laidParty, laidChain -- the Model.questlog rev handed to the list, the party's (PartyQuest.Rev), the chains'
-- Rows are made as they first come into view, a FramesUI checkbox and texts each: the list's first fill hands it
-- WARM_STEP more items a frame (warming), until a frame makes no new row (the view has its rows); after, all at once.
local WARM_STEP = 6
local warming = nil -- the rows made before this frame's fill, while the list is still making its first rows
function Layout()
	local log = Model.questlog
	laidRev, laidParty, laidChain = log and log.rev, PartyQuest.Rev(), Model.chainRev
	local shown = Shown(log)
	local made = #list.rows
	if warming == nil and made == 0 then warming = -1 end -- (the list's first fill)
	if warming then
		if made == warming then
			warming = false -- (the last step made none: the view has its rows)
		else
			warming = made
			local cut = {}
			for k = 1, math.min(#shown, made + WARM_STEP) do cut[k] = shown[k] end
			if #cut == #shown then warming = false end
			shown = cut
		end
	end
	partyLater = true -- (a whole new log fills the frame's budget alone)
	list:SetItems(shown)
	local followed
	for _, item in ipairs(shown) do
		if item.data.followed then followed = item end
	end
	list:SetSelected(followed)
	local want = query ~= nil and #shown == 0
	if none.want ~= want then
		none.want = want
		none:SetShown(want and list:IsShown())
	end
	local quests, max = log and log.quests or 0, log and log.max
	local c = max and quests > max and RED or GOLD
	count:SetText(max and (quests .. "/" .. max) or tostring(quests))
	count:SetTextColor(c[1], c[2], c[3])
end
QuestLog.Layout = Layout

---------------------------------------------------------------------------
-- Shown on the big map once it's grown (and with it the room on the map's right), laid out as the log changes
---------------------------------------------------------------------------

-- The pane's width: as dragged (UI.saved.questlogWidth), else the layout's own.
local function Width() return UI.saved and UI.saved.questlogWidth or Chrome.QUESTLOG_W end

-- px it takes off the map's right in a big window w wide: its width, or 0 (off, or a window too narrow for it).
function Fits(w) return w - Width() >= MIN_MAP end
function QuestLog.Room(w)
	return QuestLog.on and Fits(w) and Width() + Chrome.RAIL or 0
end

-- The toggle: a chevron at the map's top right, on the zoom buttons' centre line, against the panel (Blizzard's spellbook page arrows): right, ">",
-- puts the panel away; left, "<", brings it out. The same setting as Settings' (questlog.sidebar). Shown on the big
-- map once grown, where the window has room for the panel.
local CHEVRON = "Interface\\Buttons\\UI-SpellbookIcon-%sPage-%s"
local TOGGLE = 26
local toggle = CreateFrame("Button", nil, Chrome.overlay)
toggle:SetSize(TOGGLE, TOGGLE)
toggle:SetPoint("CENTER", Chrome.overlay, "TOPRIGHT", -UI.Controls.COLUMN, -2 - TOGGLE / 2) -- (on the zoom buttons' line)
toggle:Hide()
QuestLog.toggle = toggle
local function ToggleLook()
	local way = QuestLog.on and "Next" or "Prev"
	toggle:SetNormalTexture(CHEVRON:format(way, "Up"))
	toggle:SetPushedTexture(CHEVRON:format(way, "Down"))
	toggle:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	toggle.on = QuestLog.on
end
ToggleLook()
toggle:SetScript("OnClick", Runtime.Wrap("map: quest log toggle", function()
	UI.Feel.Set("questlog.sidebar", not QuestLog.on)
end, Runtime.FRAME_MS))
UI.Controls.Tip(toggle, function() return QuestLog.on and "Hide quest log" or "Show quest log" end)

local panelShown, toggleShown = false, false -- as last set here (only this file shows or hides them)
Runtime.Step("ui", "map: quest log", function()
	local big = UI.BigMap
	local grown = big.big == true and (panelShown or not big.Tweening()) and Fits(frame:GetWidth())
	local want = grown and QuestLog.on
	if toggleShown ~= grown then
		toggleShown = grown
		toggle:SetShown(grown)
	end
	if toggle.on ~= QuestLog.on then ToggleLook() end
	if panelShown ~= want then
		panelShown = want
		-- (each region a Show makes visible costs the client: the panel's frame and the map's narrowing this frame,
		-- its content with its rows the next)
		if want then content:Hide() end
		panel:SetShown(want)
		if not want then search.edit:ClearFocus() end -- (the keyboard back to the game)
		Chrome.SetSide(want and Width() or 0)
		Fit()
		if want then return end
	end
	if not want then return end
	if not content:IsShown() then return content:Show() end -- (its rows laid out on the next frame, if new)
	local log = Model.questlog
	if (log and log.rev) ~= laidRev or warming then
		Layout()
	elseif partyLater then
		Paint()
	elseif Model.chainRev ~= laidChain then -- (a quest handed in: the rows' chain steps)
		laidChain = Model.chainRev
		list:Rebind()
	elseif PartyQuest.Rev() ~= laidParty then -- (the party's icons alone, as a new log's: Paint)
		laidParty = PartyQuest.Rev()
		for _, row in ipairs(QuestLog.rows) do row.party = nil end
		Paint()
	end
end, { shownOnly = frame, budgetMs = Runtime.FRAME_MS }) -- (the first layout makes the rows in view: the frame's budget)
-- Hidden while big comes back small (ui/BigMap.lua): the panel and its chevron go with it, not shown again with the window.
frame:HookScript("OnHide", Runtime.Wrap("map: quest log hidden", function()
	search.edit:ClearFocus()
	Kit:CloseMenu()
	panel:Hide()
	toggle:Hide()
	panelShown, toggleShown = false, false
	Chrome.SetSide(0)
end))

UI.Feel.Add("quests", "Quest log", {
	{ key = "questlog.sidebar", kind = "toggle", label = "Quest log on the big map", default = true,
		apply = function(v) QuestLog.on = v end,
		tip = "Your quests down the big map's right side: click one to follow it and fly there, right-click for more, Chain for the quests around it." },
})
