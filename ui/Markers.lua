-- Your markers: places you name on the map yourself (the map's right-click "Add marker here", or a middle-click),
-- saved for the account (UI.saved.markers, types/saved.lua: { id, name, inst, col, row } each; id: its key's, kept
-- while others are removed, so what you track stays tracked). Each is a pin on the
-- places layer (ui/Places.lua draws Markers.List()), its popup Track, Path to, Rename and Remove (ui/Track.lua).
-- The name is asked in the client's own dialog (StaticPopup's edit box, MAX_LETTERS at most; empty: "Marker").

local _, ns = ...
local UI, Runtime = ns.UI, ns.Runtime

local MAX_LETTERS = 60
local DEFAULT = "Marker"
local Markers = { rev = 0 }
UI.Markers = Markers

UI.PinTypes.Add({ id = "marker", family = "places", name = "Your marker", look = { size = 18, icon = { atlas = "xmarksthespot" } },
	big = "always", tip = "A place you marked on the map yourself: right-click the map, Add marker here." })
Markers.LOOK = { size = 18, icon = { atlas = "xmarksthespot" }, type = "marker" }

local list = {} -- the saved ones as entries, made again when they change
local function Saved()
	local s = UI.saved
	if not s then return nil end
	s.markers = s.markers or {}
	return s.markers
end

-- The markers as MM.Known-shaped entries (kind "markers"), for the places layer; Markers.rev moves with them.
function Markers.List()
	return list
end
local function Changed()
	local out = {}
	for i, m in ipairs(Saved() or {}) do
		out[i] = { key = "marker:" .. m.id, kind = "markers", name = m.name, live = false, id = m.id,
			pos = { inst = m.inst, col = m.col, row = m.row } }
	end
	list, Markers.rev = out, Markers.rev + 1
end
Markers.Loaded = Changed -- (ui/View.lua: the saved ones, at load)

-- The dialog: OnAccept with the edit box's text (its data: what to do with it).
local DIALOG = "MAGICMAP_MARKER"
local function Box(dialog) return dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox end
local function Accept(dialog, data)
	local name = strtrim(Box(dialog):GetText() or "")
	data.done(name ~= "" and name or DEFAULT)
end
StaticPopupDialogs[DIALOG] = {
	text = "%s", button1 = ACCEPT, button2 = CANCEL, hasEditBox = true, maxLetters = MAX_LETTERS, whileDead = true,
	hideOnEscape = true, timeout = 0, preferredIndex = 3,
	OnAccept = Runtime.Wrap("map: marker named", Accept),
	EditBoxOnEnterPressed = Runtime.Wrap("map: marker named", function(box, data)
		local dialog = box:GetParent()
		Accept(dialog, data)
		dialog:Hide()
	end),
	EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
	OnShow = function(dialog, data)
		local box = Box(dialog)
		box:SetText(data.name or "")
		box:HighlightText()
	end,
}
local function Ask(title, name, done) StaticPopup_Show(DIALOG, title, nil, { name = name, done = done }) end
local function Find(e)
	for i, m in ipairs(Saved() or {}) do
		if m.id == e.id then return m, i end
	end
end

-- A new marker at (inst, col, row): named, then saved.
function Markers.Add(inst, col, row)
	Ask("Name this marker", nil, function(name)
		local s = Saved()
		if not s then return end
		local id = 0
		for _, m in ipairs(s) do id = math.max(id, m.id or 0) end
		s[#s + 1] = { id = id + 1, name = name, inst = inst, col = col, row = row }
		Changed()
	end)
end

function Markers.Rename(e)
	local m = Find(e)
	if not m then return end
	Ask("Rename " .. m.name, m.name, function(name)
		m.name = name
		Changed()
	end)
end

function Markers.Remove(e)
	local _, i = Find(e)
	if not i then return end
	if UI.Track.Focus(e) then UI.Track.Stop() end
	table.remove(Saved(), i)
	Changed()
end
