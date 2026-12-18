-- UI.Kit: MagicMap's FramesUI-1.0 context (Libs/FramesUI, fetched by scripts/fetch-framesui.sh: NOTICE.md), in its
-- bagsmith theme (BagSmith's warm charcoal and amber): the map window's border and its layout (ui/Chrome.lua: the
-- map's pane, the quest log's), and the quest log in it (ui/QuestLog.lua, ui/QuestDetails.lua, ui/QuestChain.lua).
-- Its widgets call back what MagicMap hands them: each such callback is a Runtime.Wrap closure, so an error in it is
-- caught and timed as the rest of the addon's scripts (tools/tests/replays/R-P6.lua).
-- The library finds its art by its own file's path (debugstack); a loader that hides it gets this copy's folder.

local ADDON, ns = ...
local UI = ns.UI

local FUI = LibStub("FramesUI-1.0")
if not FUI.mediaPath then FUI:SetMediaPath("Interface\\AddOns\\" .. ADDON .. "\\Libs\\FramesUI") end

local Kit = FUI:New(ADDON, { preset = "bagsmith" })
UI.Kit = Kit
Kit.Pieces = FUI.Pieces -- (its art helpers: a symbol on a texture of our own)
-- The theme's faces (Roboto Condensed) as font files, for MagicMap's own text: the header, the quest line, the map's names.
Kit.FONTS = {}
for face, file in pairs(Kit.theme.fonts.faces) do Kit.FONTS[face] = FUI:FontFile(file) end
