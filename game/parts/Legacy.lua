-- obs.legacy (types/observation.lua), on change: each zone's Explore achievement as WoW Forever's Legacy counts it,
-- { [uiMap] = { done, total } }: the criteria (one a subzone) you have of the achievement Atlas names for the zone
-- (Data/Legacy.lua). Read while the map shows (the title's Explored piece says it: ui/Title.lua), once,
-- then again after CRITERIA_UPDATE or ACHIEVEMENT_EARNED, AGAIN s apart at most (criteria update with every kill).
-- nil where the client has no achievements.

local _, ns = ...
local Atlas, Game, Runtime = ns.Atlas, ns.Game, ns.Runtime

local AGAIN = 5 -- s
local legacy
local dirty, last = true, nil
local function Dirty() dirty = true end
Runtime.On("CRITERIA_UPDATE", "game.legacy", Dirty)
Runtime.On("ACHIEVEMENT_EARNED", "game.legacy earned", Dirty)

local function Read()
	local out, same = {}, legacy ~= nil
	for uiMap, id in pairs(Atlas.ExploreAchievements()) do
		local total = GetAchievementNumCriteria(id) or 0
		if total > 0 then
			local done = 0
			for i = 1, total do
				if select(3, GetAchievementCriteriaInfo(id, i)) then done = done + 1 end
			end
			out[uiMap] = { done, total }
			local was = legacy and legacy[uiMap]
			same = same and was and was[1] == done and was[2] == total
		end
	end
	return out, same
end

Game.Part("legacy", function()
	if not (dirty and Game.shownInst ~= false and Game.shownInst ~= nil and GetAchievementNumCriteria) then return legacy end
	local now = GetTime()
	if last and now - last < AGAIN then return legacy end
	dirty, last = false, now
	local out, same = Read()
	if not same then legacy = out end
	return legacy
end)
