-- A quest's details in the big map's quest log, in the list's place on its Quests page (ui/QuestLog.lua), drawn with
-- FramesUI (ui/Kit.lua): Model.questdetails (game/parts/QuestDetails.lua, read for the quest we name with the
-- questdetails Command), laid out again only when its rev, the party's or the chains' changes:
--   * a band: a Back button (the list again, its scroll kept) and the quest's title
--   * a scroll: the title, "Quest Objectives" (what it asks and each objective, done ones greyed and ticked), in a
--     party "Party" (who has it, who hasn't, who can't and why: ui/PartyQuest.lua), "Description", "Quest Chain" (its
--     steps, what it needs first and what it opens, each marked done, in your log, to pick up or not yet:
--     Model.QuestChain; a click on one in your log opens its details, on any other the Chain tab around it), and
--     "Rewards": what you choose one of, what you receive (an icon with its count, its name in its quality's colour,
--     two a row), money and experience; hovering a reward shows the item's tooltip (the tooltip Command)
--   * a bar: Abandon, Share (while the quest can be shared: you're in a group), Track or Untrack, Chain
-- Opened by a click on a quest in the list, shown once Game has read it; back to the list on Back, when the quest leaves
-- the log, or the panel is put away.
-- A quest not in your log (a chain box's chevron: ui/QuestChain.lua) opens as a preview instead: what Atlas knows of it
-- (ui/QuestPreview.lua's Details: no description or rewards; who gives it and takes it in), its places on the map
-- while it's open, and Path to its giver in Track's place (Abandon and Share off).

local _, ns = ...
local UI, Model, Runtime = ns.UI, ns.Model, ns.Runtime
local QuestLog, Window, Kit = UI.QuestLog, UI.Window, UI.Kit
local Command = ns.Game.Command
local PartyQuest = UI.PartyQuest

local PAD, Font = QuestLog.PAD, QuestLog.Font
local BAND = 32 -- the Back button's band
local BAR = 36 -- the buttons' bar
local BUTTON_W, BUTTON_GAP = 64, 6
local BAR_ROOM = 10 -- the scroll bar's room on the right
local TEXT_W = 1 -- the texts' width: the pane's, less the padding and the bar (QuestLog.OnSize)
local GAP, PARA = 6, 3 -- px under a text, between a quest's paragraphs
local ICON, CELL_H, COL_W = 32, 40, 136 -- a reward: its icon, its cell, two a row
local STEP_H = 18 -- a chain quest's line
local MEMBER = 14 -- a party member's class icon, in its line
local GOLD, BODY, WHITE = { 1, 0.82, 0 }, { 0.93, 0.89, 0.78 }, { 1, 1, 1 }
local DONE_GREY = 0.6
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t "
-- A chain quest's mark by its state (Model.QuestState), as the quest givers' and OneMoreQuest's: done, in your log,
-- to pick up, not yet (greyed); and its name's colour.
local STATE_MARK = {
	done = TICK,
	log = "|TInterface\\GossipFrame\\ActiveQuestIcon:12|t ",
	open = "|TInterface\\GossipFrame\\AvailableQuestIcon:12|t ",
	later = "|TInterface\\GossipFrame\\AvailableQuestIcon:12:12:0:0:16:16:0:16:0:16:110:110:110|t ",
}
local STATE_COLOR = { done = { DONE_GREY, DONE_GREY, DONE_GREY }, log = WHITE, open = BODY, later = { 0.72, 0.68, 0.55 } }

local QuestDetails = { STATE_MARK = STATE_MARK, STATE_COLOR = STATE_COLOR }
UI.QuestDetails = QuestDetails

-- On the quest log's Quests page, made with it on the window's first show (Build, below).
local details, band, view, body, abandon, share, track, chain

---------------------------------------------------------------------------
-- The bar: what you can do with the quest
---------------------------------------------------------------------------

local preview -- the open quest's details when it's not in your log (QuestPreview.Details), nil: Game's
local function Current() return preview or Model.questdetails end

local slot = PAD
local function Action(label, fn)
	local b = Kit:Button(details, { text = label, size = "sm", width = BUTTON_W,
		onClick = Runtime.Wrap("map: quest details " .. label, function()
			local d = Current()
			if d then fn(d) end
		end, Runtime.FRAME_MS) })
	b:SetPoint("BOTTOMLEFT", details, "BOTTOMLEFT", slot, (BAR - b:GetHeight()) / 2)
	slot = slot + BUTTON_W + BUTTON_GAP
	return b
end
local Relayout -- (below: the details laid out again at the pane's new width)
-- Track or Untrack's; a preview's: Path to its first giver.
local function PathToGiver(d)
	for _, e in ipairs(UI.QuestPreview.List()) do
		if e.look == "giver" then
			UI.Track.Start({ kind = "place", key = "preview:" .. d.id, name = e.name, pos = e.pos }, true)
			return
		end
	end
end

Window.OnBuild(function()
	details = CreateFrame("Frame", nil, QuestLog.pages.quests)
	details:SetAllPoints()
	details:Hide()
	QuestDetails.frame = details

	local back = Kit:IconButton(details, { symbol = "chevron_left", variant = "ghost", size = "sm",
		tooltip = "Back to the quest log",
		onClick = Runtime.Wrap("map: quest details back", function() QuestDetails.Close() end, Runtime.FRAME_MS) })
	back:SetPoint("TOPLEFT", PAD - 2, -4)
	QuestDetails.back = back:GetFrame()

	band = Font(details:CreateFontString(nil, "OVERLAY"), "label")
	band:SetJustifyH("LEFT")
	band:SetWordWrap(false)
	band:SetPoint("LEFT", back:GetFrame(), "RIGHT", 6, 0)
	band:SetPoint("RIGHT", details, "TOPRIGHT", -PAD, 0)
	QuestDetails.band = band

	view = Kit:ScrollArea(details, { width = 300, height = 200 })
	view:SetPoint("TOPLEFT", details, "TOPLEFT", 0, -BAND)
	body = view:GetContent()
	QuestDetails.scroll, QuestDetails.body = view, body

	QuestLog.OnSize(function(w, h)
		view:SetSize(w, math.max(1, h - BAND - BAR))
		local textW = math.max(1, w - 2 * PAD - BAR_ROOM)
		if textW ~= TEXT_W then
			TEXT_W = textW
			if Relayout then Relayout() end
		end
	end)
	abandon = Action("Abandon", function(d) Command({ kind = "questabandon", quest = d.id }) end)
	share = Action("Share", function(d) Command({ kind = "questshare", quest = d.id }) end)
	track = Action("Untrack", function(d)
		if d.preview then return PathToGiver(d) end
		Command({ kind = "questwatch", quest = d.id, on = not d.watched })
	end)
	chain = Action("Chain", function(d) QuestLog.ShowChain(d.id) end)
	QuestDetails.abandon, QuestDetails.share, QuestDetails.track, QuestDetails.chain = abandon, share, track, chain
end)

---------------------------------------------------------------------------
-- The scroll's contents: texts, chain quests and rewards, made as needed, reused
---------------------------------------------------------------------------

local texts, steps, items = {}, {}, {}
QuestDetails.texts, QuestDetails.steps, QuestDetails.cells = texts, steps, items
local y, textN, stepN, itemN = 0, 0, 0, 0 -- the layout's cursor, and how many of each it has used

-- The next text, str in style and colour c, wrapped to the width left of x.
local function Text(str, style, c, x)
	textN = textN + 1
	local fs = texts[textN]
	if not fs then
		fs = body:CreateFontString(nil, "ARTWORK")
		fs:SetJustifyH("LEFT")
		fs:SetJustifyV("TOP")
		fs:SetWordWrap(true)
		texts[textN] = fs
	end
	x = x or PAD
	Font(fs, style)
	fs:SetWidth(TEXT_W - (x - PAD))
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", body, "TOPLEFT", x, -y)
	fs:SetText(str)
	fs:SetTextColor(c[1], c[2], c[3])
	fs:Show()
	y = y + fs:GetStringHeight() + GAP
	return fs
end

local function Heading(str)
	y = y + GAP
	Text(str, "h3", GOLD)
end

local function Paragraphs(str)
	for paragraph in str:gmatch("[^\n]+") do
		Text(paragraph, "body", BODY)
		y = y + PARA
	end
end

-- A chain quest e (Model.QuestChain's) clicked: its details where it's in your log, else the Chain tab around it.
local StepClicked = Runtime.Wrap("map: quest details chain", function(self)
	local e = self.entry
	if not e or e.this then return end
	if e.state == "log" then QuestDetails.Open(e.id) else QuestLog.ShowChain(e.id) end
end, Runtime.FRAME_MS)

-- A chain quest's chevron (its line's right): its details, one not in your log as a preview.
local StepMore = Runtime.Wrap("map: quest details chain details", function(w)
	local e = w:GetFrame():GetParent().entry
	if e and not e.this then QuestDetails.Open(e.id, true) end
end, Runtime.FRAME_MS)

-- A chain quest's line: its mark, its level and name, and (not the quest itself) a chevron to its details; the quest
-- itself in gold.
local function Step(e)
	stepN = stepN + 1
	local b = steps[stepN]
	if not b then
		b = CreateFrame("Button", nil, body)
		b:SetHeight(STEP_H)
		b.text = Font(b:CreateFontString(nil, "ARTWORK"), "body")
		b.text:SetJustifyH("LEFT")
		b.text:SetWordWrap(false)
		local more = Kit:IconButton(b, { symbol = "lucide_chevron_right", finish = "plain", variant = "icon",
			height = STEP_H, iconSize = STEP_H - 4, tooltip = "Details", onClick = StepMore })
		more:SetPoint("RIGHT", b, "RIGHT", 0, 0)
		b.more = more:GetFrame()
		b.text:SetPoint("TOPLEFT")
		b.text:SetPoint("BOTTOMRIGHT", b.more, "BOTTOMLEFT", -2, 0)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.06)
		b:SetScript("OnClick", StepClicked)
		steps[stepN] = b
	end
	b.entry = e
	b.more:SetShown(not e.this)
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -y)
	b:SetWidth(TEXT_W)
	b.text:SetText(STATE_MARK[e.state] .. ((e.level and ("[" .. e.level .. "] ")) or "") .. e.name)
	local c = e.this and GOLD or STATE_COLOR[e.state]
	b.text:SetTextColor(c[1], c[2], c[3])
	b:Show()
	y = y + STEP_H
end

-- The quests around the quest (Model.QuestChain): its chain step by step, what it needs first, what it opens.
local function Chain(d)
	local c = Model.QuestChain(d.id)
	if #c.steps == 0 and #c.requires == 0 and #c.unlocks == 0 then return end
	Heading(c.step and ("Quest Chain (" .. c.step .. " of " .. c.total .. ")") or "Before and After")
	for _, e in ipairs(c.steps) do Step(e) end
	if #c.requires > 0 then
		y = y + PARA
		Text(c.any and "Needs one of these first:" or "Needs first:", "label", GOLD)
		for _, e in ipairs(c.requires) do Step(e) end
	end
	if #c.unlocks > 0 then
		y = y + PARA
		Text(#c.unlocks == 1 and "Unlocks:" or ("Unlocks " .. #c.unlocks .. " quests:"), "label", GOLD)
		for _, e in ipairs(c.unlocks) do Step(e) end
	end
	y = y + GAP
end

local function Entered(self)
	Command({ kind = "tooltip", owner = self, anchor = "ANCHOR_LEFT",
		questItem = { kind = self.kind, index = self.index, quest = self.quest } })
end
local function Left() Command({ kind = "tooltip", owner = false }) end

local function NewItem()
	local b = CreateFrame("Button", nil, body)
	b:SetSize(COL_W, CELL_H)
	b.icon = Kit:Icon(b, { size = ICON })
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -2)
	b.icon:GetFrame():EnableMouse(false) -- (the cell takes the mouse: its tooltip)
	b.name = Font(b:CreateFontString(nil, "ARTWORK"), "small")
	b.name:SetJustifyH("LEFT")
	b.name:SetWidth(COL_W - ICON - 8)
	b.name:SetPoint("LEFT", b.icon:GetFrame(), "RIGHT", 6, 0)
	b:SetScript("OnEnter", Runtime.Wrap("map: quest details item", Entered))
	b:SetScript("OnLeave", Runtime.Wrap("map: quest details item left", Left))
	return b
end

-- reward r (kind "reward" or "choice" of quest id) at column col of the row at the cursor.
local function Item(r, kind, id, col)
	itemN = itemN + 1
	local b = items[itemN] or NewItem()
	items[itemN] = b
	b.kind, b.index, b.quest = kind, r.index, id
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + col * COL_W, -y)
	b.icon:SetTexture(r.texture)
	b.icon:SetCount(r.count)
	b.name:SetText(r.name)
	b.name:SetTextColor(r.color[1], r.color[2], r.color[3])
	b:Show()
end

-- list as rows of two, the cursor under them.
local function Grid(list, kind, id)
	for k, r in ipairs(list) do
		if k > 1 and k % 2 == 1 then y = y + CELL_H end
		Item(r, kind, id, (k - 1) % 2)
	end
	if #list > 0 then y = y + CELL_H + GAP end
end

local function Rewards(d)
	if #d.choices == 0 and #d.items == 0 and d.money <= 0 and d.xp <= 0 then return end
	Heading("Rewards")
	if #d.choices > 0 then
		Text("You will be able to choose one of these rewards:", "body", BODY)
		Grid(d.choices, "choice", d.id)
	end
	Text("You will receive:", "body", BODY)
	Grid(d.items, "reward", d.id)
	if d.money > 0 then Text("Money: " .. d.coins, "body", WHITE) end
	if d.xp > 0 then Text("Experience: " .. d.xp, "body", WHITE) end
end

local function Party(d)
	if not PartyQuest.Any() then return end
	Heading("Party")
	for _, line in ipairs(PartyQuest.Lines(d.id, MEMBER)) do Text(line, "body", WHITE) end
end

local opened, seen -- the quest asked for; Game's read of it came
local laidRev, laidId, laidParty, laidChain -- the Model.questdetails rev laid out, its quest, the party's rev
-- (PartyQuest.Rev) and the chains' (Model.chainRev)

local function Fill(d)
	laidRev, laidParty, laidChain = d.rev, PartyQuest.Rev(), Model.chainRev
	y, textN, stepN, itemN = PAD, 0, 0, 0
	band:SetText(d.title)
	Text(d.title, "h2", GOLD)
	if d.preview then
		Text("Not in your log" .. (d.requiredLevel and d.requiredLevel > 0 and (" · needs level " .. d.requiredLevel) or ""),
			"label", BODY)
		if d.givers ~= "" then Heading("Given by"); Text(d.givers, "body", WHITE) end
		if d.takers ~= "" then Heading("Turned in to"); Text(d.takers, "body", WHITE) end
	end
	if d.objectivesText ~= "" or #d.objectives > 0 then
		Heading("Quest Objectives")
		Paragraphs(d.objectivesText)
		for _, o in ipairs(d.objectives) do
			if o.finished then
				Text(TICK .. o.text, "body", { DONE_GREY, DONE_GREY, DONE_GREY })
			else
				Text("- " .. o.text, "body", BODY)
			end
		end
	end
	Party(d)
	if d.text ~= "" then
		Heading("Description")
		Paragraphs(d.text)
	end
	Chain(d)
	Rewards(d)
	for i = textN + 1, #texts do texts[i]:Hide() end
	for i = stepN + 1, #steps do steps[i]:Hide() end
	for i = itemN + 1, #items do items[i]:Hide() end
	view:SetContentHeight(math.max(1, y + PAD))
	view:ScrollTo(laidId == d.id and view:GetScroll() or 0, true)
	laidId = d.id
	abandon:SetEnabled(d.canAbandon)
	share:SetEnabled(d.canShare)
	track:SetText(d.preview and "Path to" or d.watched and "Untrack" or "Track")
end

---------------------------------------------------------------------------
-- Open, close
---------------------------------------------------------------------------

-- Back to the list; Game stops reading the quest.
function QuestDetails.Close()
	if not opened then return end
	for _, b in ipairs(items) do
		if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
	end
	opened, seen, laidRev, laidId, preview = nil, false, nil, nil, nil
	UI.QuestPreview.Clear()
	details:Hide()
	QuestLog.SetListShown(true)
	Command({ kind = "questdetails", quest = false })
end

function Relayout() laidRev = nil end -- (the step lays it out again)

-- Ask Game for quest id's details: shown in the list's place once they're read.
-- orPreview (a chain box's chevron): a quest not in your log as its preview (Atlas hasn't it: the Chain tab around it
-- instead).
function QuestDetails.Open(id, orPreview)
	if opened == id then return QuestLog.Page("quests") end
	if orPreview and Model.QuestState(id) ~= "log" then
		local d = UI.QuestPreview.Details(id)
		if not d then return QuestLog.ShowChain(id) end
		QuestLog.Page("quests")
		if opened and not preview then Command({ kind = "questdetails", quest = false }) end
		opened, seen, laidRev, preview = id, true, nil, d
		UI.QuestPreview.Show(id)
		return
	end
	QuestLog.Page("quests")
	UI.QuestPreview.Clear()
	opened, seen, laidRev, preview = id, false, nil, nil
	Command({ kind = "questdetails", quest = id })
end

-- The quest whose details are open (or asked for), nil: the list.
function QuestDetails.Opened() return opened end

Window.OnBuild(function()
	QuestLog.panel:HookScript("OnHide", Runtime.Wrap("map: quest details hidden", QuestDetails.Close))
end)

Runtime.Step("ui", "map: quest details", function()
	if not opened then return end
	local d = Current()
	if not (d and d.id == opened) then
		if seen then QuestDetails.Close() end
		return
	end
	seen = true
	if d.rev ~= laidRev or PartyQuest.Rev() ~= laidParty or Model.chainRev ~= laidChain then Fill(d) end
	if not details:IsShown() then
		QuestLog.SetListShown(false)
		details:Show()
	end
end, { shownOnly = Window.frame, budgetMs = Runtime.FRAME_MS })
