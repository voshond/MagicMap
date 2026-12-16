-- Quest chains: a quest's place in its chain, what it needs first and what it opens, and the tree of every quest
-- around it. Read from Atlas.Quest's preQuestSingle, preQuestGroup and nextQuest, and Data/QuestChains.lua's
-- follow (the quests that need a quest first) and instant (a step done straight after the one before, counted as
-- one step with it). Ported from OneMoreQuest's Quests/Chain.lua (github.com/Vidlec/OneMoreQuest, GPLv3:
-- NOTICE.md). No player state here: who is { race, class } (UnitRace's raceID, UnitClass's classID), the character
-- the quests are for (the other faction's or another class's quests are left out where a chain forks); nil: anyone.
-- A chain is one line: it is cut where a quest opens several (a fork) or needs several at once. Previous and
-- Next follow every link; Diagram draws them all.

local _, ns = ...
local Atlas = ns.Atlas or {}; ns.Atlas = Atlas
local Data = ns.Data

local Chain = {}
Atlas.Chain = Chain

local MAX_STEPS = 40 -- a chain's steps shown, at most
local MAX_STEPS_BACK = 100 -- a guard against a loop in the data: chains are far shorter
local MAX_DIAGRAM_DEPTH = 12 -- how far back and on the diagram follows a quest's links
local MAX_DIAGRAM_SIDE = 60 -- and how many quests it shows on each side
local NONE = {}

local function Links() return Data.QuestChains or NONE end

-- Bit n - 1 of mask set (a QuestieDB races or classes mask); no mask (nil, 0) or no n: any.
local function Allows(mask, n)
	if not mask or mask == 0 or not n then return true end
	local bit = 2 ^ (n - 1)
	return mask % (bit * 2) >= bit
end

-- Quest id is who's to do: their race's and class's (Atlas knows nothing of it: it is).
function Chain.IsFor(id, who)
	local q = Atlas.Quest(id)
	if not (q and who) then return true end
	return Allows(q.races, who.race) and Allows(q.classes, who.class)
end

local function Level(id)
	local q = Atlas.Quest(id)
	return q and q.level or 0
end

-- Lowest level first, then lowest id.
local function ByLevel(a, b)
	local la, lb = Level(a), Level(b)
	if la ~= lb then return la < lb end
	return a < b
end

-- Quest id's preQuestSingle, preQuestGroup and exclusiveTo ({} for each it lacks, or a quest Atlas lacks).
function Chain.Fields(id)
	local q = Atlas.Quest(id) or NONE
	return q.preQuestSingle or NONE, q.preQuestGroup or NONE, q.exclusiveTo or NONE
end

-- The quests that need id first (Data/QuestChains.lua's follow).
function Chain.FollowUps(id) return (Links().follow or NONE)[id] or NONE end

-- The quests id needs first, as QuestieDB lists them: any one of preQuestSingle, else every one of preQuestGroup;
-- and whether one of several is enough.
function Chain.Previous(id)
	local preSingle, preGroup = Chain.Fields(id)
	local single = #preSingle > 0
	local out, seen = {}, { [id] = true }
	for _, signed in ipairs(single and preSingle or preGroup) do
		local before = math.abs(signed)
		if not seen[before] then
			seen[before] = true
			out[#out + 1] = before
		end
	end
	return out, single and #out > 1
end

-- The one quest id needs first, when there is just one.
local function Before(id)
	local preSingle, preGroup = Chain.Fields(id)
	if #preSingle == 1 then return math.abs(preSingle[1]) end
	if #preGroup == 1 then return math.abs(preGroup[1]) end
end

-- What comes after id: QuestieDB's nextQuest, else the one quest that needs it alone (several: a fork, nil).
local function Following(id)
	local q = Atlas.Quest(id)
	if q and q.nextQuest and q.nextQuest ~= 0 then return q.nextQuest end
	local found
	for _, after in ipairs(Chain.FollowUps(id)) do
		if after ~= found and Before(after) == id then
			if found then return nil end
			found = after
		end
	end
	return found
end

-- A step leads to the next only when both agree: the first names the second as what follows, and the second needs
-- the first alone. Read from one side only, a chain asked from its first quest and from a later one came out
-- different.
local function Later(id)
	local after = Following(id)
	return after and Before(after) == id and after or nil
end

local function Earlier(id)
	local before = Before(id)
	return before and Following(before) == id and before or nil
end

-- Every quest of id's chain in order, back-to-back steps too: the same list whichever of them is asked.
local function Linked(id)
	local first, seen, n = id, { [id] = true }, 0
	local before = Earlier(id)
	while before and not seen[before] and n < MAX_STEPS_BACK do
		seen[before], n = true, n + 1
		first = before
		before = Earlier(before)
	end
	local out, listed = { first }, { [first] = true }
	local after = Later(first)
	while after and not listed[after] and #out < MAX_STEPS do
		listed[after] = true
		out[#out + 1] = after
		after = Later(after)
	end
	if not listed[id] then -- (a chain longer than MAX_STEPS, asked from past them: from the quest itself on)
		out, after = { id }, Later(id)
		while after and not seen[after] and #out < MAX_STEPS do
			seen[after] = true
			out[#out + 1] = after
			after = Later(after)
		end
	end
	return out
end

-- The step done straight after id, and the one id goes with (Data/QuestChains.lua's instant).
local function InstantAfter(id) return (Links().instant or NONE)[id] end
local instantBefore
local function InstantBefore(id)
	if not instantBefore then
		instantBefore = {}
		for before, after in pairs(Links().instant or NONE) do instantBefore[after] = before end
	end
	return instantBefore[id]
end

-- A chain's quests with a back-to-back step folded into the one before: it stands as the last of them.
local function Steps(ids)
	local out = {}
	for k, id in ipairs(ids) do
		if InstantBefore(ids[k + 1] or 0) ~= id then out[#out + 1] = id end
	end
	return out
end

-- id's chain in order, just id when it is in none.
function Chain.Quests(id) return Steps(Linked(id)) end

-- id's position in its chain and how many steps it has (back-to-back steps count once); nil when in none.
function Chain.Step(id)
	local ids = Linked(id)
	if #ids < 2 then return nil end
	local steps = Steps(ids)
	if #steps < 2 then return nil end
	local at = {}
	for k, step in ipairs(steps) do at[step] = k end
	local last, n = id, 0
	while InstantAfter(last) and n < MAX_STEPS do last, n = InstantAfter(last), n + 1 end
	if at[last] then return at[last], #steps end
	local past = false -- a quest folded into the step after it stands at that step
	for _, chained in ipairs(ids) do
		past = past or chained == id
		if past and at[chained] then return at[chained], #steps end
	end
end

local function InChain(id)
	local set = {}
	for _, chained in ipairs(Linked(id)) do set[chained] = true end
	return set
end

local function Has(list, id)
	for _, x in ipairs(list) do
		if x == id then return true end
	end
	return false
end

-- The quests that need id first and are who's to do, lowest level first: the next step of its chain among them; a
-- quest in several versions (one a profession's, one a bracket's) once.
function Chain.Next(id, who)
	local out, seen, named = {}, { [id] = true }, {}
	local after = Later(id)
	if after then
		local q = Atlas.Quest(after)
		seen[after], named[q and q.name or ""] = true, true
		out[1] = after
	end
	for _, f in ipairs(Chain.FollowUps(id)) do
		local q = Atlas.Quest(f)
		if not seen[f] and q and not named[q.name] and Chain.IsFor(f, who) and Has((Chain.Previous(f)), id) then
			seen[f], named[q.name] = true, true
			out[#out + 1] = f
		end
	end
	table.sort(out, ByLevel)
	return out
end

-- The quests id opens that its chain doesn't show: what "Unlocks 2 quests" counts.
function Chain.Unlocks(id, who)
	local chained, out = InChain(id), {}
	for _, after in ipairs(Chain.Next(id, who)) do
		if not chained[after] then out[#out + 1] = after end
	end
	return out
end

-- The quests id needs first that its chain doesn't show, and whether one of several is enough.
function Chain.Requires(id)
	local chained, out = InChain(id), {}
	local before, any = Chain.Previous(id)
	for _, b in ipairs(before) do
		if not chained[b] then out[#out + 1] = b end
	end
	return out, any and #out > 1
end

-- The quests a side of the diagram has room for: the nearest first, each once however many ways lead to it.
local function Tree(root, children, seen)
	local under, cut, n = {}, false, 0
	local queue, at = { { root, 0 } }, 1
	while queue[at] do
		local current, depth = queue[at][1], queue[at][2]
		at = at + 1
		under[current] = {}
		for _, child in ipairs(children(current)) do
			if not seen[child] then
				if depth < MAX_DIAGRAM_DEPTH and n < MAX_DIAGRAM_SIDE then
					seen[child], n = true, n + 1
					table.insert(under[current], child)
					queue[#queue + 1] = { child, depth + 1 }
				else
					cut = true
				end
			end
		end
	end
	return under, cut
end

-- id among the quests around it: what it needs first and what those need (before), what it opens and what those
-- open (after), each quest once: { id, before = { { id, children }, ... }, after = ..., cutBefore, cutAfter }.
function Chain.Diagram(id, who)
	local seen = { [id] = true }
	local before, cutBefore = Tree(id, function(x) return (Chain.Previous(x)) end, seen)
	local after, cutAfter = Tree(id, function(x) return Chain.Next(x, who) end, seen)
	local function Nodes(under, current)
		local out = {}
		for _, child in ipairs(under[current]) do out[#out + 1] = { id = child, children = Nodes(under, child) } end
		return out
	end
	return { id = id, before = Nodes(before, id), after = Nodes(after, id), cutBefore = cutBefore, cutAfter = cutAfter }
end
