-- The Map Pin button on the big map, as Forever's world map has (WaypointLocationDataProvider.lua: toggleActive):
-- a toggle at the map's top right, left of the quest log's chevron (ui/QuestLog.lua), on the zoom buttons' line.
-- Armed (lit), a left press on the map puts the waypoint at the cursor, as Ctrl-click does (ui/ZoneInfo.lua's
-- Waypoint), taken on the press (no pan), and disarms; a right press, the map shrinking or the window hiding, or the
-- button again, disarms. Not where no zone's map is (Atlas.ZoneMapAt): the press stays the map's, still armed.

local _, ns = ...
local UI, Runtime = ns.UI, ns.Runtime
local Window, Chrome = UI.Window, UI.Chrome

local SIZE = 20 -- px (the zoom buttons')
local GAP = 4 -- px between it and the quest log's toggle
local TOGGLE = 20 -- ui/QuestLog.lua's
local TIP = "Map Pin"
local TIP_HELP = "Click the map to place a waypoint (or Ctrl-click any time)"

local MapPin = { armed = false }
UI.MapPin = MapPin

-- A map button (ui/Controls.lua), selected while armed, made on the window's first show (its only presses come after).
local button
local function Look() button.widget:SetSelected(MapPin.armed) end

local function Arm(on)
	if MapPin.armed == on then return end
	MapPin.armed = on
	Look()
end

Window.OnBuild(function()
	button = UI.Controls.Button(Chrome.overlay, "map_pin_plus", SIZE)
	button:SetPoint("CENTER", Chrome.overlay, "TOPRIGHT", -(UI.Controls.COLUMN + (TOGGLE + SIZE) / 2 + GAP), -2 - TOGGLE / 2) -- (the toggle's line)
	button:Hide()
	MapPin.button = button
	Look()
	button:SetScript("OnClick", Runtime.Wrap("map: map pin toggle", function() Arm(not MapPin.armed) end, Runtime.FRAME_MS))
	UI.Controls.Tip(button, function() return TIP, TIP_HELP end)
end)

-- A press on the map (ui/Window.lua): true if taken.
function MapPin.Press(mouseButton)
	if not MapPin.armed then return false end
	if mouseButton ~= "LeftButton" then
		Arm(false)
		return false
	end
	if not UI.ZoneInfo.Waypoint() then return false end
	Arm(false)
	return true
end

local shown = false -- button's, as last set here (only this file shows or hides it)
Runtime.Step("ui", "map: map pin", function()
	local big = UI.BigMap.big == true
	if shown ~= big then
		shown = big
		button:SetShown(big)
	end
	if not big then Arm(false) end
end, { shownOnly = Window.frame })
Window.frame:HookScript("OnHide", Runtime.Wrap("map: map pin hidden", function()
	shown = false
	button:Hide()
	Arm(false)
end))
