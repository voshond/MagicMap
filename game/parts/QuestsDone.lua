-- obs.questsdone (types/observation.lua), on change: the quests you handed in, [questID] = true
-- (C_QuestLog.GetAllCompletedQuestIDs): a quest chain's steps done (model/Chain.lua). Read at the first observe and
-- again on the frame after one is handed in (QUEST_TURNED_IN; QUEST_REMOVED too: a quest handed in leaves the log),
-- or after the server's list came (QUEST_LOG_UPDATE's first, at login: the list may be empty before).

local _, ns = ...
local Game, Runtime = ns.Game, ns.Runtime

local done
local dirty, logged = true, false

local function Due() dirty = true end
Runtime.On("QUEST_TURNED_IN", "game.questsdone", Due)
Runtime.On("QUEST_REMOVED", "game.questsdone", Due)
Runtime.On("QUEST_LOG_UPDATE", "game.questsdone", function()
	if logged then return end
	logged, dirty = true, true
end)

Game.Part("questsdone", function()
	if not dirty then return done end
	dirty = false
	local read = {}
	for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do read[id] = true end
	done = read
	return done
end)
