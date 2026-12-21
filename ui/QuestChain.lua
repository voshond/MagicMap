-- The quest log's Chain tab (ui/QuestLog.lua): a quest among every quest around it, as OneMoreQuest's quest diagram
-- draws it (Log/Diagram.lua, GPLv3: NOTICE.md), on FramesUI's Diagram (ui/Kit.lua), which pans (a drag, the wheel,
-- Shift and the wheel sideways) and zooms (Ctrl and the wheel). From top to bottom: what the quest needs first and what
-- those need, the quest itself, what it opens and what those open (Model.QuestDiagram), a box each, joined by lines.
-- A box: its state's mark (done, in your log, to pick up, not yet: ui/QuestDetails.lua's), its level and name; the
-- quest itself outlined in gold. A click on one in your log opens its details; on any other, the diagram around it.
-- The chevron at its right opens its details whatever its state: one not in your log as a preview, its places on the
-- map (ui/QuestDetails.lua, ui/QuestPreview.lua).
-- Over the diagram, how many quests come before and after; under it, what the marks mean.
-- Its quest: the one asked for (QuestChain.Show: a quest's Chain button or menu), else the details' quest, else the
-- one you follow, else the log's first. Drawn again when the chains' states change (Model.chainRev) while it shows.

local _, ns = ...
local UI, Model, Runtime = ns.UI, ns.Model, ns.Runtime
local QuestLog, QuestDetails, Window, Kit = UI.QuestLog, UI.QuestDetails, UI.Window, UI.Kit

local PAD, Font = QuestLog.PAD, QuestLog.Font
local CAPTION, LEGEND = 26, 24 -- the line over the diagram, and the one under it
local NODE_W, NODE_H, SLOT_GAP, LEVEL_GAP = 132, 26, 14, 30
local WRAP_FROM, WRAP_ACROSS = 5, 3 -- so many quests with nothing beyond them stand in rows of three
local MARK_X = 8
local MORE, MORE_ICON = 20, 14 -- the chevron's button and its symbol
local THIS_EDGE = { 1, 0.82, 0 } -- the quest itself's name
local STATE_WORDS = { done = "Done", log = "In your log", open = "To pick up", later = "Not yet" }
local STATE_ORDER = { "done", "log", "open", "later" }

local QuestChain = {}
UI.QuestChain = QuestChain

-- The quest log's Chain page and all on it, made with the quest log on the window's first show (below).
local page, caption, none, diagram
Window.OnBuild(function()
	page = QuestLog.pages.chain
	caption = Font(page:CreateFontString(nil, "OVERLAY"), "label")
	caption:SetJustifyH("LEFT")
	caption:SetWordWrap(false)
	caption:SetPoint("TOPLEFT", PAD, -6)
	caption:SetPoint("TOPRIGHT", -PAD, -6)
	QuestChain.caption = caption

	local legendParts = {}
	for _, state in ipairs(STATE_ORDER) do
		legendParts[#legendParts + 1] = QuestDetails.STATE_MARK[state] .. STATE_WORDS[state]
	end
	local legend = Font(page:CreateFontString(nil, "OVERLAY"), "small")
	legend:SetJustifyH("LEFT")
	legend:SetWordWrap(false)
	legend:SetPoint("BOTTOMLEFT", PAD, 6)
	legend:SetPoint("BOTTOMRIGHT", -PAD, 6)
	legend:SetText(table.concat(legendParts, "   "))
	QuestChain.legend = legend

	none = Font(page:CreateFontString(nil, "OVERLAY"), "muted")
	none:SetPoint("TOP", 0, -CAPTION - 20)
	none:SetText("No quest to show")
	none:Hide()
end)

local asked -- the quest asked for (Show), nil: the details' or the followed one
local laidId, laidChain -- the quest drawn, and the chains' rev it was drawn at (Model.chainRev)

---------------------------------------------------------------------------
-- A box: its mark, level and name, in its state's colour; its edge gold for the quest itself
---------------------------------------------------------------------------

local MoreClicked = Runtime.Wrap("map: quest chain details", function(w)
	local e = w:GetFrame():GetParent().quest
	if e then QuestDetails.Open(e.id, true) end
end, Runtime.FRAME_MS)

local function CreateNode(f)
	local more = Kit:IconButton(f, { symbol = "lucide_chevron_right", finish = "plain", variant = "icon", height = MORE,
		iconSize = MORE_ICON, tooltip = "Details", onClick = MoreClicked })
	more:SetPoint("RIGHT", f, "RIGHT", -2, 0)
	f.more = more:GetFrame()
	f.text = Font(f:CreateFontString(nil, "OVERLAY"), "small")
	f.text:SetJustifyH("LEFT")
	f.text:SetWordWrap(false)
	f.text:SetPoint("LEFT", MARK_X, 0)
	f.text:SetPoint("RIGHT", f.more, "LEFT", 0, 0)
end

-- A box (FramesUI's: the diagram draws it, the quest itself selected): its mark, level and name in its state's colour.
local function BindNode(f, node)
	local e = node.quest
	f.quest = e
	f.text:SetText(QuestDetails.STATE_MARK[e.state] .. (e.level and ("[" .. e.level .. "] ") or "") .. e.name)
	local tc = e.this and THIS_EDGE or QuestDetails.STATE_COLOR[e.state]
	f.text:SetTextColor(tc[1], tc[2], tc[3])
end

---------------------------------------------------------------------------
-- The layout: OneMoreQuest's (Diagram.compose), a slot across each, a quest with quests beyond it in their middle
---------------------------------------------------------------------------

-- Places a side of the tree: every quest a slot of its own unless it has quests further out, which it then stands in
-- the middle of; WRAP_FROM or more with nothing beyond them stand in rows of WRAP_ACROSS, one ring further out each.
-- boxes: filled with { quest, depth, slot, parent }. The slots the nodes stand in, and the first slot still free.
local function Place(nodes, depth, step, nextSlot, parent, boxes)
	local first, last
	local leaves = #nodes >= WRAP_FROM
	for _, n in ipairs(nodes) do leaves = leaves and #n.children == 0 end
	if leaves then
		for k, n in ipairs(nodes) do
			boxes[#boxes + 1] = { quest = n, parent = parent, slot = nextSlot + (k - 1) % WRAP_ACROSS,
				depth = depth + step * math.floor((k - 1) / WRAP_ACROSS) }
		end
		return nextSlot, nextSlot + WRAP_ACROSS - 1, nextSlot + WRAP_ACROSS
	end
	for _, n in ipairs(nodes) do
		local b = { quest = n, depth = depth, parent = parent }
		boxes[#boxes + 1] = b
		if #n.children > 0 then
			local f, l
			f, l, nextSlot = Place(n.children, depth + step, step, nextSlot, b, boxes)
			b.slot = (f + l) / 2
		else
			b.slot, nextSlot = nextSlot, nextSlot + 1
		end
		first, last = first or b.slot, b.slot
	end
	return first, last, nextSlot
end

-- The diagram's graph for quest d (Model.QuestDiagram): nodes at their places, and links from what comes first to
-- what comes after (down the page: a before quest to the one it's needed by, the quest to what it opens).
local function Graph(d)
	local boxes, this = {}, { quest = d, depth = 0 }
	local bf, bl = Place(d.before, -1, -1, 0, this, boxes)
	local before = #boxes
	local af, al = Place(d.after, 1, 1, 0, this, boxes)
	local bm, am = bf and (bf + bl) / 2 or 0, af and (af + al) / 2 or 0
	this.slot = math.max(bm, am)
	for k, b in ipairs(boxes) do b.slot = b.slot + this.slot - (k <= before and bm or am) end
	boxes[#boxes + 1] = this
	local top = 0
	for _, b in ipairs(boxes) do top = math.min(top, b.depth) end
	local nodes, links = {}, {}
	for k, b in ipairs(boxes) do
		b.id = k
		nodes[k] = { id = k, quest = b.quest, x = b.slot * (NODE_W + SLOT_GAP), y = (b.depth - top) * (NODE_H + LEVEL_GAP),
			width = NODE_W, height = NODE_H, selected = b.quest.this == true }
	end
	for k, b in ipairs(boxes) do
		if b.parent then
			if b.depth < 0 then links[#links + 1] = { from = k, to = b.parent.id }
			else links[#links + 1] = { from = b.parent.id, to = k } end
		end
	end
	return { nodes = nodes, links = links }, this.id, before, #boxes - before - 1
end

---------------------------------------------------------------------------
-- The diagram, drawn for its quest
---------------------------------------------------------------------------

local NodeClicked = Runtime.Wrap("map: quest chain click", function(_, node)
	local e = node.quest
	if e.this then return end
	if e.state == "log" then QuestLog.Open(e.id) else QuestChain.Show(e.id) end
end, Runtime.FRAME_MS)

local NodeEntered = Runtime.Wrap("map: quest chain hover", function(_, node, f)
	local e = node.quest
	GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
	GameTooltip:AddLine((e.level and ("[" .. e.level .. "] ") or "") .. e.name, 1, 0.82, 0)
	GameTooltip:AddLine(STATE_WORDS[e.state], 1, 1, 1)
	if not e.this then
		GameTooltip:AddLine(e.state == "log" and "Click to open its details" or "Click to see the quests around it",
			0.6, 0.6, 0.6)
	end
	GameTooltip:Show()
end)

local NodeLeft = Runtime.Wrap("map: quest chain left", function(_, _, f)
	if GameTooltip:IsOwned(f) then GameTooltip:Hide() end
end)

Window.OnBuild(function()
	diagram = Kit:Diagram(page, { width = 300, height = 200, minZoom = 0.4, maxZoom = 1.5,
		onNodeClick = NodeClicked, onNodeEnter = NodeEntered, onNodeLeave = NodeLeft })
	diagram:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -CAPTION)
	QuestLog.OnSize(function(w, h) diagram:SetSize(w, math.max(1, h - CAPTION - LEGEND)) end)
	QuestChain.diagram = diagram
end)

-- The quest the tab shows: asked for, else the details', the followed one, the log's first.
local function Current()
	if asked then return asked end
	local opened = QuestDetails.Opened()
	if opened then return opened end
	local first
	for _, r in ipairs(Model.questlog or {}) do
		if r.followed then return r.id end
		first = first or (not r.header and r.id)
	end
	return first
end

local function Draw(id)
	laidId, laidChain = id, Model.chainRev
	none:SetShown(id == nil)
	diagram:SetShown(id ~= nil)
	if not id then
		caption:SetText("")
		return
	end
	local d = Model.QuestDiagram(id)
	local graph, focus, before, after = Graph(d)
	local more = (d.cutBefore or d.cutAfter) and " (more not shown)" or ""
	caption:SetText(d.name .. " \194\183 " .. before .. " before, " .. after .. " after" .. more)
	diagram:SetGraph(graph, { create = CreateNode, bind = BindNode }, { focus = focus })
end
QuestChain.Draw = Draw

-- Quest id in the diagram (a quest's Chain button or menu, a box clicked).
function QuestChain.Show(id)
	asked = id
	Draw(id)
end

Runtime.Step("ui", "map: quest chain", function()
	if QuestLog.page ~= "chain" or not page:IsVisible() then return end
	local id = Current()
	if id ~= laidId or Model.chainRev ~= laidChain then Draw(id) end
end, { shownOnly = Window.frame, budgetMs = Runtime.FRAME_MS })
