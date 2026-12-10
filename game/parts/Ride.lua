-- obs.ride (types/observation.lua MM.ObsRide), per frame: the same table, refilled: the server's time in seconds
-- with the frame's fractions (GetServerTime ticks whole seconds; GetTime runs smooth: the two lined up once), and
-- whether you're on a flight (UnitOnTaxi). Model learns the boats' and zeppelins' timetables from it (model/Transports.lua).

local _, ns = ...
local Game = ns.Game

local ride = {}
local base -- the server's time less GetTime(), taken once

Game.Part("ride", function()
	local t = GetTime()
	if not base then base = (GetServerTime and GetServerTime() or time()) - t end
	ride.now, ride.taxi = base + t, UnitOnTaxi("player") == true
	return ride
end)
