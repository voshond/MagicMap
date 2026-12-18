-- Quest fixtures for specs and proofs: quests placed by map tile (column,
-- row) on Elwynn Forest, put into wowmock's quest log, and QuestieDB rows
-- made up for them (CI has no QuestieDB data).
local Helpers = require("helpers")
local State = Helpers.State

local Quests = {}

Quests.FRONTIER = { id = 52, title = "Protect the Frontier", level = 11, col = 31.8, row = 49.7,
	objectives = { { "monster", "Prowler slain: 2/8", 2, 8, false } }, area = 0.02 }
Quests.GOLD = { id = 47, title = "Gold Dust Exchange", level = 7, col = 32.0, row = 49.7,
	objectives = { { "item", "Gold Dust: 0/10", 0, 10, false } }, area = 0.05 }
Quests.LOVERS = { id = 106, title = "Young Lovers", level = 6, col = 32.1, row = 49.85, complete = true }
Quests.CANDLES = { id = 60, title = "Kobold Candles", level = 7, col = 31.95, row = 49.6,
	objectives = { { "item", "Large Candle: 3/8", 3, 8, false } } }

-- A fixture as wowmock's quest record: its pin on its map (Elwynn by default)
-- from its tile, its objectives as QuestObjectiveInfo. `fields` adds or
-- overrides record fields (header, rewards, ...).
function Quests.Record(ns, q, fields)
	local map = q.map or 1429
	local x, y = ns.Atlas.TileToMap(map, q.col, q.row)
	local objectives = {}
	for i, o in ipairs(q.objectives or {}) do
		objectives[i] = { type = o[1], text = o[2], numFulfilled = o[3], numRequired = o[4], finished = o[5] }
	end
	local record = { questID = q.id, title = q.title, level = q.level, difficultyLevel = q.level,
		header = q.header or "Elwynn Forest", uiMapID = map, x = x, y = y, isComplete = q.complete == true,
		objectives = objectives, tag = q.tag, suggestedGroup = q.group }
	for k, v in pairs(fields or {}) do record[k] = v end
	return record
end

-- The log: the fixtures, each with its extra fields from `extra[id]`.
function Quests.Set(ns, list, extra)
	local records = {}
	for i, q in ipairs(list) do records[i] = Quests.Record(ns, q, extra and extra[q.id]) end
	State.SetQuests(records)
end

-- QuestieDB's rows for these quests, as Atlas reads them (made up).
function Quests.Data(ns)
	local Atlas = ns.Atlas
	local items = { [772] = { name = "Large Candle", icon = 133750, npcDrops = { 9001, 9002 }, objectDrops = { 9101 },
		vendors = {} } }
	local npcs = { [9001] = { name = "Candle Thief", minLevel = 6, maxLevel = 8 }, [9301] = { name = "Candle Taker" } }
	local objects = { [9101] = { name = "Candle Crate" } }
	local quests = { [60] = { objectives = { { kind = "item", id = 772 } }, finishedBy = { npcs = { 9301 }, objects = {} } } }
	Atlas.Item = function(id) return items[id] end
	local npc = Atlas.Npc -- (the rest Atlas's: SpawnsIn's, the town services' gathering)
	Atlas.Npc = function(id) return npcs[id] or npc(id) end
	Atlas.Object = function(id) return objects[id] end
	Atlas.Quest = function(id) return quests[id] end
end

return Quests
