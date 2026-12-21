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
local HEAD = 28 -- the pane's head, down to its rail's cell: the tabs and the count
local BOTTOM = 0 -- the list's room above the pane's bottom (its border's line is the window's)
local SEARCH_H = 36 -- the search box's band, under it (FramesUI's md control and a gap)
local HEADER_H = 24
local PAD = 8
local CHECK_BOX = 18 -- the tracking box
local REWARD_GAP = 3 -- between a row's reward icons
local MEMBER_GAP, TIP_MEMBER = 2, 14 -- between a row's party icons; a member's icon in its tooltip
local GOLD, WHITE, RED = { 1, 0.82, 0 }, { 1, 1, 1 }, { 1, 0.13, 0.13 }
local XP_COLOR = { 0.6, 0.6, 1 }
local LINE_GREY = 0.8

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
-- The quest log's pane in the window's layout (ui/Chrome.lua's split), and all on it: made on the window's first show
-- (ui/Window.lua's OnBuild, below), as the split is.
local panel, head, count, content, search, none, list, toggle
local pages = {}
QuestLog.pages = pages
QuestLog.page = "quests"

-- The head's frame out to the lines around the pane (the split's rail on its left, the window's box on its right and
-- top), where a box's lines would be: FramesUI's tabs draw their rail on it, teed into those lines.
local function PlaceHead()
	local lead, trail = Chrome.split:Edges()
	head:ClearAllPoints()
	head:SetPoint("TOPLEFT", panel, "TOPLEFT", -lead, lead)
	head:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", trail, -trail)
end

-- Where the pages start under the pane's top: under the tabs' rail (its row: a border size), as a Panel's content.
local function Top()
	local size = Kit.Pieces.Metrics(panel, Kit.theme.border.size)
	return HEAD + size - Chrome.split:Edges()
end

-- The pages' size, and who sizes by it (the list, the details, the diagram): the pane's width (Chrome.side) and the
-- window's height inside the border, under the head. Set from the window's size and the pane's width (a scroll area
-- sized by two anchors hears no change in every client).
local fits, insets = {}, nil -- (the border's: set on the window's first show)
local function PageSize()
	return math.max(1, Chrome.side), math.max(1, frame:GetHeight() - insets[2] - insets[4] - Top())
end
function QuestLog.OnSize(fn)
	fits[#fits + 1] = fn
	fn(PageSize())
end
local fitW, fitH -- the size last handed out
local function Fit()
	if Chrome.side == 0 then return end -- (hidden: sized when it shows; the grow's every frame costs nothing here)
	local w, h = PageSize()
	if w == fitW and h == fitH then return end
	fitW, fitH = w, h
	for _, fn in ipairs(fits) do fn(w, h) end
end
QuestLog.Fit = Fit
Chrome.OnSide(Fit)
frame:HookScript("OnSizeChanged", Runtime.Wrap("map: quest log size", Fit))

local Layout -- (below)
local query -- the search box's text, lowercased and trimmed; nil while empty

Window.OnBuild(function()
	-- Shown with the quest log (Chrome.SetSide), its width dragged on its rail. Its head holds the tabs and the count,
	-- over FramesUI's rail; the pages fill the rest.
	panel = Chrome.questPane
	panel:EnableMouse(true) -- (the map beside it takes no press through it)
	panel:Hide() -- (shown with the quest log: the step below)
	QuestLog.panel = panel
	-- Its own solid background (the theme's panel, opaque): the window's fill is a touch see-through, and the map
	-- beside it fades while you move (Settings > Map window > Fade while moving), never the quest log.
	local fill = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
	fill:SetAllPoints()
	local r, g, b = Kit:ColorRGBA("panel")
	fill:SetColorTexture(r, g, b, 1)
	head = CreateFrame("Frame", nil, panel)
	QuestLog.head = head
	Chrome.OnInsets(function(now)
		insets = now
		PlaceHead()
		Fit()
	end)

	count = Font(panel:CreateFontString(nil, "OVERLAY"), "label")
	QuestLog.count = count

	-- The pages under the tabs: Quests (the list, or a quest's details in its place) and Chain.
	content = CreateFrame("Frame", nil, panel)
	content:SetPoint("TOPLEFT", 0, -Top())
	content:SetPoint("BOTTOMRIGHT")
	Chrome.OnInsets(function()
		content:SetPoint("TOPLEFT", 0, -Top())
	end)
	for _, name in ipairs({ "quests", "chain" }) do
		local page = CreateFrame("Frame", nil, content)
		page:SetAllPoints()
		page:SetShown(name == "quests")
		pages[name] = page
	end

	search = Kit:SearchBox(pages.quests, {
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

	none = Font(pages.quests:CreateFontString(nil, "OVERLAY"), "muted")
	none:SetPoint("TOP", 0, -SEARCH_H - PAD)
	none:SetText("No quests found")
	none:Hide()
	QuestLog.none = none
end)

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

-- The map to it: fitted to where it's done (its objectives' spots, or once complete where it's turned in: Atlas's) and
-- its pin; else its pin at the zoom you have; else its zone whole.
local function Fly(q)
	local e = Pin(q.id)
	local p = e and e.pos
	if UI.QuestPreview.FlyTo(q.id, q.complete, p) then return end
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

-- The tabs: FramesUI's tab bar on the head (its own rail: the pane is the window's split's, no Panel of its own), the
-- chosen one open into its page; the count at the head's right, on the tabs' line.
Window.OnBuild(function()
	QuestLog.tabs = Kit:Tabs(head, {
		header = HEAD,
		tabs = { { value = "quests", label = "Quests" }, { value = "chain", label = "Chain" } },
		value = "quests",
		left = PAD,
		size = "sm",
		onChange = Runtime.Wrap("map: quest log tab", function(_, value) QuestLog.Page(value) end),
	})
	count:SetPoint("RIGHT", panel, "TOPRIGHT", -PAD - 2, -(HEAD - Chrome.split:Edges()) / 2)
end)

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

-- A quest's row (the quest log's A3 look), built of parts, top down, each left aligned at X0 past the box:
--   * its box: FramesUI's compact checkbox, in its own column, centred top to bottom (tracked: the questwatch Command)
--   * the title: its level as a pill in its difficulty's colour (done: a green tick in its place), its name; its chain
--     step ("2/3") a pill at the top right
--   * its objectives: a counted one (2 or more to do) a bar (a segment each, up to SEGMENTS) and its words; others
--     their words; done, the log's completion line ("Ready to turn in"), in green
--   * its foot: its rewards (chamfered icons: what you choose from, then what you get; hovered, the item's tooltip),
--     the experience and the money; at its right, the party's class icons (chamfered; ui/PartyQuest.lua)
--   * half the gap on each side of the block
local COL = 30 -- the box's column
local X0 = COL + 2 -- where every part starts
local TOP_H, OBJ_H, FOOT_H = 22, 17, 22 -- the title's line, an objective's, the foot's
local BAR_W, BAR_GAP, SEGMENTS = 72, 6, 12
local REWARD_ICON, MEMBER_ICON = 18, 16
local DONE_GREEN = { 0.25, 0.75, 0.25 }
local DONE_TICK = 16 -- the tick in the level pill's place
local ROW_GAP = 8
local INSET = ROW_GAP / 2 -- /: never 0 (split between adjacent rows)
local TITLE_Y = -INSET - TOP_H / 2 -- /: never 0 (title centre)

local function HasRewards(w)
	return w and (#w.choices > 0 or #w.items > 0 or w.money > 0 or w.xp > 0)
end

-- How many of your party show on quest id (their icons at the foot's right): kept while the party is the same (a
-- row's height asks it at every fill).
local partyCounts, countedRev = {}, nil
local function PartyCount(id)
	if not PartyQuest.Any() then return 0 end
	if countedRev ~= PartyQuest.Rev() then partyCounts, countedRev = {}, PartyQuest.Rev() end
	local n = partyCounts[id]
	if not n then
		local on = Model.PartyOnQuest(id)
		n = #on.accepted + #on.missing + #on.ineligible
		partyCounts[id] = n
	end
	return n
end

-- Objective o counted: two or more to do, a bar for it.
local function Counted(o) return o.need and o.need > 1 and o.type ~= "progressbar" end

-- Quest r's row height: its title, a line each objective, its foot (rewards or party) if it has one, plus the gap.
local function QuestHeight(r)
	local foot = HasRewards(r.rewards) or PartyCount(r.id) > 0
	return TOP_H + #r.objectives * OBJ_H + (foot and FOOT_H or 0) + ROW_GAP
end

local function QuestRow(row)
	row.check = Kit:Checkbox(row, { compact = true, size = CHECK_BOX,
		onChange = Runtime.Wrap("map: quest log track", function()
			if row.data then Watch(row.data) end
		end) })
	row.check:SetPoint("LEFT", row, "LEFT", (COL - CHECK_BOX) / 2 + 2, 0) -- /: never 0 (centre in the checkbox column)
	row.level = Kit:Badge(row, { text = "" })
	row.level:SetPoint("LEFT", row, "TOPLEFT", X0, TITLE_Y)
	row.done = row:CreateTexture(nil, "ARTWORK")
	row.done:SetSize(DONE_TICK, DONE_TICK)
	row.done:SetPoint("LEFT", row, "TOPLEFT", X0, TITLE_Y)
	Kit.Pieces.SetIcon(row.done, "check")
	row.done:SetVertexColor(DONE_GREEN[1], DONE_GREEN[2], DONE_GREEN[3])
	row.done:Hide()
	row.done._on = false
	row.chain = Kit:Badge(row, { text = "" })
	row.chain:SetPoint("RIGHT", row, "TOPRIGHT", -PAD, TITLE_Y)
	row.text = Font(row:CreateFontString(nil, "ARTWORK"), "body")
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	row.lines, row.bars, row.rewards, row.members = {}, {}, {}, {}
	QuestLog.rows[#QuestLog.rows + 1] = row
end

-- A row binds by difference: each part keeps what it last showed (its own fields, _-led), and only a change reaches the
-- client (each widget call is time a frame pays, docs/runtime.md: a scroll binds rows every frame).
local function Shown(part, on)
	if part._on ~= on then
		part._on = on
		part:SetShown(on)
	end
end
local function Text(fs, str)
	if fs._str ~= str then
		fs._str = str
		fs:SetText(str)
	end
end
local function Color(fs, c)
	if fs._color ~= c then
		fs._color = c
		fs:SetTextColor(c[1], c[2], c[3])
	end
end
-- part's LEFT at x, mid on the row (its other points kept).
local function Left(part, row, x, mid)
	if part._x ~= x or part._mid ~= mid then
		part._x, part._mid = x, mid
		part:SetPoint("LEFT", row, "TOPLEFT", x, mid)
	end
end

-- Objective line k: its words (made once, at its line's place: line k is always the same height down) and its bar (made
-- as first needed, at the line's start).
local function Line(row, k, mid)
	local fs = row.lines[k]
	if not fs then
		fs = Font(row:CreateFontString(nil, "ARTWORK"), "small")
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		fs:SetPoint("RIGHT", row, "TOPRIGHT", -PAD, mid)
		fs._on = true
		row.lines[k] = fs
	end
	return fs
end
local function Bar(row, k, mid)
	local bar = row.bars[k]
	if not bar then
		bar = Kit:ProgressBar(row, { width = BAR_W })
		bar:SetPoint("LEFT", row, "TOPLEFT", X0, mid)
		bar._on = true
		row.bars[k] = bar
	end
	return bar
end

local LINE_COLOR = { LINE_GREY, LINE_GREY, LINE_GREY }
-- Objective o on line k at y: its words in green (done), a bar and its words (counted), or its words.
local function Objective(row, o, k, y, complete)
	local mid = -y - OBJ_H / 2 -- /: never 0 (objective centre)
	local fs = Line(row, k, mid)
	Shown(fs, true)
	local x = X0
	local counted = not complete and Counted(o)
	if counted then
		local bar = Bar(row, k, mid)
		local segments, have = o.need <= SEGMENTS and o.need or 0, math.min(o.have or 0, o.need)
		if bar._segments ~= segments then
			bar._segments = segments
			bar:SetSegments(segments)
		end
		if bar._have ~= have or bar._need ~= o.need then
			bar._have, bar._need = have, o.need
			bar:SetValue(have, o.need)
		end
		Shown(bar, true)
		x = X0 + BAR_W + BAR_GAP
	elseif row.bars[k] then
		Shown(row.bars[k], false)
	end
	Color(fs, complete and DONE_GREEN or LINE_COLOR)
	Left(fs, row, x, mid)
	Text(fs, o.text)
end

-- The rows' icons' border size, measured once (FramesUI's compact icons: chamfered, cheap enough for every row).
local borderSize
local function BorderSize()
	borderSize = borderSize or Kit:BorderSize(panel)
	return borderSize
end

local function Reward(row, k)
	local icon = row.rewards[k]
	if not icon then
		icon = Kit:Icon(row, { compact = true, size = REWARD_ICON, borderSize = BorderSize() })
		local f = icon:GetFrame()
		f:EnableMouse(true)
		f:SetScript("OnEnter", Runtime.Wrap("map: quest log reward", RewardEntered))
		f:SetScript("OnLeave", Runtime.Wrap("map: quest log reward left", RewardLeft))
		f:SetScript("OnMouseUp", Runtime.Wrap("map: quest log reward click", function(_, button)
			if row.item then Clicked(row.item, button) end
		end, Runtime.FRAME_MS))
		icon._on = true
		row.rewards[k] = icon
	end
	return icon
end

-- fs showing str (false: hidden) at x on the line through mid; x past it.
local function Fact(fs, str, x, mid)
	Shown(fs, str and true or false)
	if not str then return x end
	Left(fs, fs:GetParent(), x, mid)
	if fs._str ~= str then
		Text(fs, str)
		fs._w = fs:GetStringWidth()
	end
	return x + fs._w + 8
end

-- A row's experience and money texts, made the first time it shows a quest with rewards.
local function Facts(row)
	if row.xp then return end
	row.xp = Font(row:CreateFontString(nil, "ARTWORK"), "small")
	row.xp:SetTextColor(XP_COLOR[1], XP_COLOR[2], XP_COLOR[3])
	row.xp._on = true
	row.money = Font(row:CreateFontString(nil, "ARTWORK"), "small")
	row.money:SetTextColor(WHITE[1], WHITE[2], WHITE[3])
	row.money._on = true
end

-- Quest r's foot at y: the choices' and items' icons, its experience, its money; how many icons it used.
local function Rewards(row, r, y)
	Facts(row)
	local w, n, x = r.rewards, 0, X0
	local mid = -y - FOOT_H / 2
	for _, list in ipairs({ { w.choices, "choice" }, { w.items, "reward" } }) do
		for _, item in ipairs(list[1]) do
			n = n + 1
			local icon = Reward(row, n)
			local f = icon:GetFrame()
			f.kind, f.index, f.quest = list[2], item.index, r.id
			Left(icon, row, x, mid)
			if icon._texture ~= item.texture then
				icon._texture = item.texture
				icon:SetTexture(item.texture)
			end
			local count = item.count > 1 and item.count or nil
			if icon._count ~= count then
				icon._count = count
				icon:SetCount(count)
			end
			Shown(icon, true)
			x = x + REWARD_ICON + REWARD_GAP
		end
	end
	if n > 0 then x = x + REWARD_GAP end
	x = Fact(row.xp, w.xp > 0 and (w.xp .. " XP"), x, mid)
	Fact(row.money, w.money > 0 and w.coins, x, mid)
	return n
end

-- Quest r's party at its foot's right, right to left (accepted nearest the edge), chamfered class icons.
local function Members(row, r)
	local on, n = Model.PartyOnQuest(r.id), 0
	local mid = -(row.footY or 0) - FOOT_H / 2
	for k = 1, #PartyQuest.GROUPS do
		local g = PartyQuest.GROUPS[k]
		for _, e in ipairs(on[g.key]) do
			n = n + 1
			local icon = row.members[n]
			if not icon then
				icon = Kit:Icon(row, { compact = true, size = MEMBER_ICON, borderSize = BorderSize() })
				icon._on = true
				row.members[n] = icon
			end
			if icon._mid ~= mid then
				icon._mid = mid
				icon:ClearAllPoints()
				icon:SetPoint("RIGHT", row, "TOPRIGHT", -PAD - (n - 1) * (MEMBER_ICON + MEMBER_GAP), mid)
			end
			PartyQuest.Icon(icon.texture, e, g)
			Shown(icon, true)
		end
	end
	for k = n + 1, #row.members do Shown(row.members[k], false) end
end

local partyLater = false -- a new log's rows bind without their party's icons, painted the frame after (Paint)

-- The level pill's colour: one table a colour (a new one each bind would set it each bind).
local pillColors = setmetatable({}, { __mode = "k" })
local function PillColor(c)
	local t = pillColors[c]
	if not t then
		t = { c[1], c[2], c[3], 1 }
		pillColors[c] = t
	end
	return t
end

local function BindQuest(row, item)
	local r = item.data
	row.data = r
	local c = r.failed and RED or r.color
	-- The title: the level's pill (done: the tick in its place), the name after it (short of the chain's pill).
	local done = r.complete and not r.failed
	local pill = r.level ~= nil and not done
	Shown(row.done, done)
	Shown(row.level, pill)
	if pill then
		local level = tostring(r.level)
		if row.level._str ~= level then
			row.level._str = level
			row.level:SetText(level)
		end
		local pc = PillColor(c)
		if row.level._color ~= pc then
			row.level._color = pc
			row.level:SetColor(pc, "onAccent")
		end
	end
	local step, total = Model.ChainStep(r.id)
	Shown(row.chain, step ~= nil)
	local chain = step and (step .. "/" .. total)
	if chain and row.chain._str ~= chain then
		row.chain._str = chain
		row.chain:SetText(chain)
	end
	local marker = done and "done" or pill and "level" or "none"
	if row.text._marker ~= marker or row.text._step ~= (step ~= nil) then
		row.text._marker, row.text._step = marker, step ~= nil
		row.text:ClearAllPoints()
		if done then
			row.text:SetPoint("LEFT", row.done, "RIGHT", 5, 0)
		elseif pill then
			row.text:SetPoint("LEFT", row.level:GetFrame(), "RIGHT", 5, 0)
		else
			row.text:SetPoint("LEFT", row, "TOPLEFT", X0, TITLE_Y)
		end
		if step then
			row.text:SetPoint("RIGHT", row.chain:GetFrame(), "LEFT", -6, 0)
		else
			row.text:SetPoint("RIGHT", row, "TOPRIGHT", -PAD, TITLE_Y)
		end
	end
	Text(row.text, r.failed and (r.title .. " (Failed)") or r.title)
	Color(row.text, c)
	row.check:SetChecked(r.watched, true) -- (it compares itself)
	-- The objectives.
	local y = INSET + TOP_H
	for k, o in ipairs(r.objectives) do
		Objective(row, o, k, y, r.complete)
		y = y + OBJ_H
	end
	for k = #r.objectives + 1, #row.lines do
		Shown(row.lines[k], false)
		if row.bars[k] then Shown(row.bars[k], false) end
	end
	-- The foot.
	row.footY = y
	local used = 0
	if HasRewards(r.rewards) then
		used = Rewards(row, r, y)
	elseif row.xp then
		Shown(row.xp, false)
		Shown(row.money, false)
	end
	for k = used + 1, #row.rewards do Shown(row.rewards[k], false) end
	row.party = nil
	if not partyLater then Members(row, r) end
end

-- The party's icons on the rows in view whose party isn't painted, PAINT_STEP rows a frame (each a few chamfered icons,
-- made as first needed): from the frame after a new log's rows (Layout) till every row in view has them.
local PAINT_STEP = 2
local function Paint()
	local n = 0
	for _, row in ipairs(QuestLog.rows) do
		if row.item and row:IsShown() and row.party == nil then
			if n == PAINT_STEP then return end
			n = n + 1
			row.party = true
			Members(row, row.data)
		end
	end
	partyLater = false
end

QuestLog.rows = {} -- every quest row the list made (QuestRow)

Window.OnBuild(function()
	list = Kit:VirtualList(pages.quests, {
		beamEdge = "left",
		width = Chrome.QUESTLOG_W,
		rowTypes = {
			header = Kit:NavHeaderRow({ height = HEADER_H, haloSide = "left" }), -- (the zone, its level range a pill, the fold on the right)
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
end)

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

-- Weak both ways: an item holds its row (item.data), and Lua 5.1 keeps a weak key its own value refers to, so weak keys
-- alone kept every row the log ever had (the soak's growth). An item lives while the list holds it.
local items = setmetatable({}, { __mode = "kv" }) -- Model.questlog's row -> its list item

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
-- A row is many regions (its box, pills, bars and chamfered icons), and each one a Show makes visible costs the
-- client: the list is revealed REVEAL_STEP items a frame (revealing: how many so far) whenever the pane opens and on its
-- first fill, the rows of the items past it hidden (made, the first time, as they come); then all at once.
local REVEAL_STEP = 3
local revealing = 0 -- items handed to the list so far while revealing; false: all of them
local cut = {} -- (the revealed items, reused)
function QuestLog.Reveal() revealing = 0 end
function Layout()
	local log = Model.questlog
	laidRev, laidParty, laidChain = log and log.rev, PartyQuest.Rev(), Model.chainRev
	local shown = Shown(log)
	if revealing then
		revealing = revealing + REVEAL_STEP
		if revealing >= #shown then
			revealing = false
		else
			for k = 1, revealing do cut[k] = shown[k] end
			for k = revealing + 1, #cut do cut[k] = nil end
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

-- The toggle: a map button (ui/Controls.lua) at the map's top right, on the zoom buttons' centre line: the panel shut
-- puts it away, the panel opened brings it out. The same setting as Settings' (questlog.sidebar). Shown on the big
-- map once grown, where the window has room for the panel.
local TOGGLE = 20
local function ToggleLook()
	UI.Controls.SetSymbol(toggle, QuestLog.on and "panel_right_close" or "panel_right_open")
	toggle.on = QuestLog.on
end
Window.OnBuild(function()
	toggle = UI.Controls.Button(Chrome.overlay, "panel_right_close", TOGGLE)
	toggle:SetPoint("CENTER", Chrome.overlay, "TOPRIGHT", -UI.Controls.COLUMN, -2 - TOGGLE / 2) -- (on the zoom buttons' line)
	toggle:Hide()
	QuestLog.toggle = toggle
	ToggleLook()
	toggle:SetScript("OnClick", Runtime.Wrap("map: quest log toggle", function()
		UI.Feel.Set("questlog.sidebar", not QuestLog.on)
	end, Runtime.FRAME_MS))
	UI.Controls.Tip(toggle, function() return QuestLog.on and "Hide quest log" or "Show quest log" end)
end)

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
		if want then
			content:Hide()
			list:SetItems({}) -- (its rows hidden while it's hidden: the reveal shows them a few a frame)
		end
		panel:SetShown(want)
		if not want then search.edit:ClearFocus() end -- (the keyboard back to the game)
		Chrome.SetSide(want and Width() or 0)
		Fit()
		if want then return end
	end
	if not want then return end
	if not content:IsShown() then -- (its rows revealed from the next frame on: Layout)
		QuestLog.Reveal()
		return content:Show()
	end
	local log = Model.questlog
	if (log and log.rev) ~= laidRev or revealing then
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
