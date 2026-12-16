-- Quest chains as you stand in them (Atlas.Chain, with obs.questsdone, your quest log and your level, race and class):
-- Model.ChainStep(id): quest id's step in its chain and how many it has (nil: in none).
-- Model.QuestState(id): "done" (handed in), "log" (in your quest log), "open" (yours to pick up now, as far as Atlas
-- knows: your level, and what it needs first done and nothing it excludes taken) or "later".
-- Model.QuestChain(id): { id, step, total, steps, requires, any, unlocks }: the chain's steps, the quests it needs
-- first that the chain doesn't show (any: one of them is enough) and those it opens that aren't done, each
-- { id, name, level, state, this }; worked out again only after one of those changed (Model.chainRev).

local _, ns = ...
local Model, Atlas = ns.Model, ns.Atlas
local Chain = Atlas.Chain

local done, inLog, level, who = {}, {}, 0, nil
local steps = {} -- [id] = { step, total } | false: static
local chains = {} -- [id] = Model.QuestChain's: while nothing it reads changed

-- The quests a quest log read holds, [id] = true.
local function Logged(log)
	local out = {}
	for _, r in ipairs(log or {}) do
		if r.id then out[r.id] = true end
	end
	return out
end

local lastLog
Model.chainRev = 0 -- one more each time a quest's state may have changed (UI lays a chain out again only then)

Model.Part(function(obs)
	local you = obs.you
	if not who and you.race then who = { race = you.race, class = you.class } end
	local d, log, l = obs.questsdone or done, obs.questlog, you.level or level
	if d == done and log == lastLog and l == level then return end
	done, lastLog, level = d, log, l
	inLog = Logged(log)
	chains = {}
	Model.chainRev = Model.chainRev + 1
end)

function Model.ChainStep(id)
	local s = steps[id]
	if s == nil then
		local step, total = Chain.Step(id)
		s = step and { step, total } or false
		steps[id] = s
	end
	if s then return s[1], s[2] end
end

local function AnyDone(ids)
	for _, id in ipairs(ids) do
		if done[id] then return true end
	end
	return #ids == 0
end

local function AllDone(ids)
	for _, id in ipairs(ids) do
		if not done[id] then return false end
	end
	return true
end

function Model.QuestState(id)
	if done[id] then return "done" end
	if inLog[id] then return "log" end
	local q = Atlas.Quest(id)
	if not q then return "later" end
	if q.requiredLevel and level < q.requiredLevel then return "later" end
	local preSingle, _, exclusive = Chain.Fields(id)
	local before = Chain.Previous(id)
	if #preSingle > 0 and not AnyDone(before) or #preSingle == 0 and not AllDone(before) then return "later" end
	for _, other in ipairs(exclusive) do
		if done[other] or inLog[other] then return "later" end
	end
	return "open"
end

local function Entry(id, this)
	local q = Atlas.Quest(id)
	return { id = id, name = q and q.name or ("Quest " .. id), level = q and q.level, state = Model.QuestState(id),
		this = this }
end

function Model.QuestChain(id)
	local c = chains[id]
	if c then return c end
	local step, total = Model.ChainStep(id)
	c = { id = id, step = step, total = total, steps = {}, requires = {}, unlocks = {} }
	if step then
		for k, chained in ipairs(Chain.Quests(id)) do c.steps[k] = Entry(chained, k == step) end
	end
	local requires, any = Chain.Requires(id)
	for _, before in ipairs(requires) do c.requires[#c.requires + 1] = Entry(before) end
	c.any = any
	for _, after in ipairs(Chain.Unlocks(id, who)) do
		if not done[after] then c.unlocks[#c.unlocks + 1] = Entry(after) end
	end
	chains[id] = c
	return c
end

-- Quest id among the quests around it, for the diagram (Atlas.Chain.Diagram): { id, name, level, state, before, after,
-- cutBefore, cutAfter }, before and after lists of the same with children (before: what each needs first; after: what
-- each opens).
function Model.QuestDiagram(id)
	local d = Chain.Diagram(id, who)
	local function Nodes(list)
		local out = {}
		for k, n in ipairs(list) do
			local e = Entry(n.id)
			e.children = Nodes(n.children)
			out[k] = e
		end
		return out
	end
	local out = Entry(id, true)
	out.before, out.after, out.cutBefore, out.cutAfter = Nodes(d.before), Nodes(d.after), d.cutBefore, d.cutAfter
	return out
end
