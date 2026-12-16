-- questlink (types/view.lua MM.CmdQuestLink): a quest's chat link, as a shift-click on the world map's quest log
-- (QuestMapLogTitleButton_OnClick: ChatFrameUtil.InsertLink(GetQuestLink(id))): into the chat box where one is open,
-- else the chat box opened holding it (not sent).

local _, ns = ...
local Game = ns.Game

Game.Handle("questlink", function(c)
	local link = GetQuestLink(c.quest)
	if not link then return end
	if ChatFrameUtil.InsertLink(link) then return end
	local open = ChatFrame_OpenChat or ChatFrameUtil.OpenChat
	open(link)
end)
