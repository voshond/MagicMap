-- obs.pathlab (types/observation.lua MM.ObsPathlab|false), on change: PathLab's route while its goal is ours (set by
-- game/Pathlab.lua from View.pathlab), its legs in tile space; false: PathLab isn't loaded (its PathlabAPI, version
-- API on), or its goal isn't ours (none, or one the user set in PathLab). Read again only when PathLab says something
-- changed (its Subscribe: a new route, arrived, replaced, cleared; it throttles them) or we handed it a goal: never
-- each frame. Its points are world yards in UnitPosition's order (north, west) on an instance (PathLab's Way.lua).

local _, ns = ...
local Atlas, Game, Runtime = ns.Atlas, ns.Game, ns.Runtime

local API = 3 -- PathlabAPI.version: its goal calls and owners
local OWNER = "MagicMap"
Game.PATHLAB_OWNER = OWNER

local out, dirty, subscribed = false, true, false

-- Read PathLab again this observe.
function Game.PathlabChanged() dirty = true end

-- PathlabAPI, if it's one we can use; nil: PathLab not loaded, or too old.
function Game.Pathlab()
	local api = PathlabAPI
	if type(api) ~= "table" or type(api.version) ~= "number" or api.version < API then return nil end
	return api
end

-- One of its legs: { inst, kind ("walk" | "ride": a flight, boat, zeppelin or tram), later (after a ride), pts }.
local function Leg(leg)
	local pts = {}
	for i, p in ipairs(leg.points or {}) do
		local col, row = Atlas.WorldToTile(p.x, p.y)
		pts[i] = { inst = leg.map, col = col, row = row }
	end
	return { inst = leg.map, kind = leg.kind, later = leg.later == true, pts = pts }
end

Game.Part("pathlab", function()
	local api = Game.Pathlab()
	if not api then
		out = false
		return out
	end
	if not subscribed then
		subscribed = true
		api.Subscribe(Runtime.Wrap("game.pathlab: changed", Game.PathlabChanged))
	end
	if not dirty then return out end
	dirty = false
	local goal = api.GetGoal()
	if not (goal and goal.owner == OWNER) then
		out = false
		return out
	end
	local legs = {}
	for i, leg in ipairs(api.GetRoute() or {}) do legs[i] = Leg(leg) end
	local col, row = Atlas.WorldToTile(goal.x, goal.y)
	out = { id = goal.id, state = goal.state, goal = { inst = goal.map, col = col, row = row }, legs = legs }
	return out
end)
