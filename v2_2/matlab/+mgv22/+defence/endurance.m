function E = endurance(pathLength_m, speed_mps, opts)
%ENDURANCE Simple battery/endurance model with a return-to-launch reserve (V22-T15). SIMULATED, not a measured aircraft.
%   E = mgv22.defence.endurance(pathLength_m, speed_mps)
%   E = mgv22.defence.endurance(pathLength_m, speed_mps, Name=Value)
%   Options (defaults): BatteryWh (99), CruisePowerW (220), HoverPowerW (180), ReservePct (25),
%       WindMps (0), TakeoffLandS (60), RequirementMin (45), ReturnDistM (0, farthest route point to launch).
%   Model: usable energy = battery x (1 - reserve). Mean ground speed on the route = speed - wind/2 (headwind
%   half the time), bounded below at 10 % of air speed; the return leg is flown into a full headwind
%   (speed - wind). Energy = cruise power x route time + hover power x take-off/landing time.
%   E fields: ground_speed_mps, flight_s, energy_Wh, usable_Wh, rtl_Wh, endurance_min (usable energy at cruise
%   power), margin_pct ((usable - mission energy) / usable), rtl_ok (mission + return from the farthest point
%   fits in usable energy), meets_requirement (endurance_min >= RequirementMin), requirement_min, wind_mps,
%   sim_label "SIMULATED endurance model (not a measured aircraft)".
arguments
    pathLength_m (1,1) double {mustBeFinite, mustBeNonnegative}
    speed_mps (1,1) double {mustBeFinite, mustBePositive}
    opts.BatteryWh (1,1) double {mustBeFinite, mustBePositive} = 99
    opts.CruisePowerW (1,1) double {mustBeFinite, mustBePositive} = 220
    opts.HoverPowerW (1,1) double {mustBeFinite, mustBePositive} = 180
    opts.ReservePct (1,1) double {mustBeFinite, mustBeGreaterThanOrEqual(opts.ReservePct, 0), mustBeLessThan(opts.ReservePct, 100)} = 25
    opts.WindMps (1,1) double {mustBeFinite, mustBeNonnegative} = 0
    opts.TakeoffLandS (1,1) double {mustBeFinite, mustBeNonnegative} = 60
    opts.RequirementMin (1,1) double {mustBeFinite, mustBePositive} = 45
    opts.ReturnDistM (1,1) double {mustBeFinite, mustBeNonnegative} = 0
end
gs = max(speed_mps - opts.WindMps / 2, 0.1 * speed_mps);
cruise_s = pathLength_m / gs;
flight_s = cruise_s + opts.TakeoffLandS;
energy_Wh = (opts.CruisePowerW * cruise_s + opts.HoverPowerW * opts.TakeoffLandS) / 3600;
usable_Wh = opts.BatteryWh * (1 - opts.ReservePct / 100);
gsRet = speed_mps - opts.WindMps;
if opts.ReturnDistM == 0
    rtl_Wh = 0;
elseif gsRet <= 0
    rtl_Wh = Inf;                      % cannot make headway home against this wind
else
    rtl_Wh = opts.CruisePowerW * (opts.ReturnDistM / gsRet) / 3600;
end
endurance_min = usable_Wh * 3600 / opts.CruisePowerW / 60;
E = struct('ground_speed_mps', gs, 'flight_s', flight_s, 'energy_Wh', energy_Wh, 'usable_Wh', usable_Wh, ...
    'rtl_Wh', rtl_Wh, 'endurance_min', endurance_min, ...
    'margin_pct', (usable_Wh - energy_Wh) / usable_Wh * 100, ...
    'rtl_ok', energy_Wh + rtl_Wh <= usable_Wh, ...
    'meets_requirement', endurance_min >= opts.RequirementMin, ...
    'requirement_min', opts.RequirementMin, 'wind_mps', opts.WindMps, ...
    'sim_label', "SIMULATED endurance model (not a measured aircraft)");
end
