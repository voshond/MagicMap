-- PathLab finds the way (Settings > Tracking > Route > Find the way with): Game hands it the goal UI asks for
-- (View.pathlab: the target while its route line shows), owned as "MagicMap", and reads its route back
-- (game/parts/Pathlab.lua). Set as the goal appears or moves more than MOVED yd (an area's nearest edge slides as
-- you go); cleared as it goes, only while it's still ours (a goal the user set in PathLab since is left be). Not in
-- combat: PathLab draws as its goal changes, and what its code may not do in combat the client blames on us, the
-- addon whose code began the call; done the first frame out.

local _, ns = ...
local Atlas, Game = ns.Atlas, ns.Game

local MOVED = 20 -- yd the goal moves before PathLab's is set again
local set -- the goal handed over: { inst, col, row }

local function Far(a, b)
	return a.inst ~= b.inst or math.sqrt((a.col - b.col) ^ 2 + (a.row - b.row) ^ 2) * Atlas.TILE_YARDS > MOVED
end

Game.Apply("pathlab", function(view)
	local want, api = view.pathlab, Game.Pathlab()
	if not api or InCombatLockdown() then return end
	if want then
		if set and not Far(set, want) then return end
		local north, west = Atlas.TileToWorld(want.col, want.row)
		api.SetWorldGoal(want.inst, north, west, want.title, { owner = Game.PATHLAB_OWNER })
		set = { inst = want.inst, col = want.col, row = want.row } -- (refused too: tried again once it moves)
		Game.PathlabChanged()
	elseif set then
		set = nil
		local goal = api.GetGoal()
		if goal and goal.owner == Game.PATHLAB_OWNER then api.ClearGoal(goal.id) end
		Game.PathlabChanged()
	end
end)
