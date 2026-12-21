-- UI.Kit: MagicMap's FramesUI-1.0 context (the FramesUI addon MagicMap depends on: NOTICE.md), in its
-- bagsmith theme (BagSmith's warm charcoal and amber): the map window's border and its layout (ui/Chrome.lua: the
-- map's pane, the quest log's), and the quest log in it (ui/QuestLog.lua, ui/QuestDetails.lua, ui/QuestChain.lua).
-- Its widgets call back what MagicMap hands them: each such callback is a Runtime.Wrap closure, so an error in it is
-- caught and timed as the rest of the addon's scripts (tools/tests/replays/R-P6.lua).
-- Its widgets are the load-on-demand FramesUI_Widgets: the first one made loads them, so MagicMap makes none at load
-- or login, only when the window first shows (UI.Build).
-- The library finds its art by its own file's path (debugstack); a loader that hides it gets the FramesUI addon's.

local ADDON, ns = ...
local UI = ns.UI

local FUI = LibStub("FramesUI-1.0")
if not FUI.mediaPath then FUI:SetMediaPath("Interface\\AddOns\\FramesUI") end

-- buttons.map: the map's buttons (ui/Controls.lua's MapButton), bare as FramesUI's icon variant, but their gold symbols
-- near full at rest (the icon variant shades them textMuted: over the map they all but vanished), full under the mouse
-- (with a glow of their own), amber pressed or selected.
local MAP_REST, MAP_HOVER = { 0.9, 0.9, 0.9, 1 }, { 1, 1, 1, 1 }
local Kit = FUI:New(ADDON, { preset = "bagsmith", buttons = { map = { bare = true,
	normal = { text = MAP_REST }, hover = { text = MAP_HOVER }, pressed = { text = "accent" }, selected = { text = "accent" },
	disabled = { text = "textDisabled" } } } })
UI.Kit = Kit
Kit.Pieces = FUI.Pieces -- (its art helpers: a symbol on a texture of our own)
-- The theme's faces (Roboto Condensed) as font files, for MagicMap's own text: the header, the quest line, the map's names.
Kit.FONTS = {}
for face, file in pairs(Kit.theme.fonts.faces) do Kit.FONTS[face] = FUI:FontFile(file) end
