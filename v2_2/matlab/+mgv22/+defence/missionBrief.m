function B = missionBrief(pub, rep, opts)
%MISSIONBRIEF Display data for the defence mission brief card (V22-T15). SIMULATION only.
%   B = mgv22.defence.missionBrief(pub, rep)
%   B = mgv22.defence.missionBrief(pub, rep, Name=Value)
%   pub   public mission from mgv21.scenario.buildPublicMission (no truth)
%   rep   report from mgv21.scenario.validateSurvey (area_m2, n_lines, survey_length_m, plan.waypoints_xy)
%   Options: GsdCm (NaN = not given), WindMps (mean wind speed of pub.mission.wind), WindLimitMps (10),
%       AnchorLla (pub.mission.virtual_wgs84_origin), RequirementMin (45), BatteryWh, CruisePowerW,
%       HoverPowerW, ReservePct, TakeoffLandS (passed to mgv22.defence.endurance).
%   B fields: title, task, area_m2, n_lines, path_length_m, alt_agl_m, speed_mps, gsd_cm, centre_enu_m,
%       anchor_lla, anchor_note, grid (mgv22.defence.gridRef of the survey centre), standoff_m, home_inside,
%       wind_mps, wind_limit_mps, wind_ok, wind_text, endurance (mgv22.defence.endurance), threat_text,
%       wording, sim_label, lines (string column "Label: value" for the card).
%   The anchor is VIRTUAL: when the public mission carries the [0 0 0] placeholder origin, the grid reference is
%   computed relative to that placeholder by a small-offset approximation and anchor_note says so. Pass
%   AnchorLla (for example mgv22.siteConfig().anchor_lla) to place the VIRTUAL survey at a presentation point.
arguments
    pub (1,1) struct
    rep (1,1) struct
    opts.GsdCm (1,1) double = NaN
    opts.WindMps double = []
    opts.WindLimitMps (1,1) double {mustBeFinite, mustBePositive} = 10
    opts.AnchorLla double = []
    opts.RequirementMin (1,1) double {mustBeFinite, mustBePositive} = 45
    opts.BatteryWh (1,1) double {mustBeFinite, mustBePositive} = 99
    opts.CruisePowerW (1,1) double {mustBeFinite, mustBePositive} = 220
    opts.HoverPowerW (1,1) double {mustBeFinite, mustBePositive} = 180
    opts.ReservePct (1,1) double {mustBeFinite, mustBeNonnegative} = 25
    opts.TakeoffLandS (1,1) double {mustBeFinite, mustBeNonnegative} = 60
end
mgv21.scenario.assertPublic(pub, "missionBrief.pub");
m = pub.mission;
poly = double(m.survey_polygon_enu_m);
home = double(m.home_enu_m(1:2));
wp = double(rep.plan.waypoints_xy);

% VIRTUAL anchor
note = "";
if ~isempty(opts.AnchorLla)
    anchor = double(opts.AnchorLla(:)');
    note = "VIRTUAL presentation anchor supplied by the caller.";
elseif isfield(m, 'virtual_wgs84_origin') && numel(m.virtual_wgs84_origin) == 3
    anchor = double(m.virtual_wgs84_origin(:)');
else
    anchor = [0 0 0];
    note = "pub.mission.virtual_wgs84_origin missing: [0 0 0] placeholder used.";
end
if numel(anchor) ~= 3 || any(~isfinite(anchor))
    error('mgv22:InvalidAnchor', 'AnchorLla must be a finite [lat lon alt].');
end

% survey centre (area centroid) and its VIRTUAL grid reference
[cx, cy] = centroid(poly);
placeholder = hypot(anchor(1), anchor(2)) < 0.01;
if placeholder
    lla = smallOffset([cx cy], anchor);
    if note == "", note = "VIRTUAL origin is the [0 0 0] placeholder; grid reference is relative to it, not a real place."; end
else
    lla = mgv22.geo.enuToWgs84([cx cy 0], anchor);
end
G = mgv22.defence.gridRef(lla(1), lla(2));

% lengths, stand-off, wind
pathLen = rep.survey_length_m + norm(wp(1,:) - home) + norm(wp(end,:) - home);
retDist = max(hypot(wp(:,1) - home(1), wp(:,2) - home(2)));
homeInside = inpolygon(home(1), home(2), poly(:,1), poly(:,2));
standoff = distToEdges(home, poly);
if homeInside, standoff = 0; end
if isempty(opts.WindMps)
    w = m.wind;
    if isfield(w, 'enabled') && w.enabled, wind = norm(w.mean_enu_mps(1:2)); else, wind = 0; end
else
    wind = double(opts.WindMps);
end
if ~(isscalar(wind) && isfinite(wind) && wind >= 0)
    error('mgv22:InvalidWind', 'WindMps must be a finite non-negative scalar.');
end
E = mgv22.defence.endurance(pathLen, m.speed_mps, BatteryWh=opts.BatteryWh, CruisePowerW=opts.CruisePowerW, ...
    HoverPowerW=opts.HoverPowerW, ReservePct=opts.ReservePct, WindMps=wind, TakeoffLandS=opts.TakeoffLandS, ...
    RequirementMin=opts.RequirementMin, ReturnDistM=retDist);
windOk = wind <= opts.WindLimitMps;
okTxt = "within limit"; if ~windOk, okTxt = "ABOVE LIMIT - do not fly"; end
windText = sprintf('Wind %.1f m/s (limit %.1f m/s): %s', wind, opts.WindLimitMps, okTxt);
threat = "Synthetic targets; surface signatures only; no GPR/magnetometer";
wd = mgv22.wording();
if isfinite(opts.GsdCm), gsdTxt = sprintf('%.1f cm/px', opts.GsdCm); else, gsdTxt = "not given"; end
reqTxt = "below"; if E.meets_requirement, reqTxt = "meets"; end
rtlTxt = "RTL reserve NOT met"; if E.rtl_ok, rtlTxt = "RTL reserve met"; end

lines = [ ...
    "Task: Non-technical survey (NTS) support — SIMULATION"
    string(sprintf('Area: %.0f m² (%.2f ha), %d lines', rep.area_m2, rep.area_m2 / 1e4, rep.n_lines))
    string(sprintf('Path: %.0f m at %.0f m AGL, %.1f m/s; GSD %s', pathLen, m.alt_agl_setpoint_m, m.speed_mps, gsdTxt))
    "Centre (VIRTUAL): " + G.mgrs
    "UTM (VIRTUAL): " + G.utm_text
    "WGS84 (VIRTUAL): " + G.latlon_text
    string(sprintf('Launch stand-off: %.0f m from the nearest area edge', standoff))
    string(windText)
    string(sprintf('Endurance %.0f min vs %.0f min requirement (%s); flight %.1f min, margin %.0f %%; %s', ...
        E.endurance_min, E.requirement_min, reqTxt, E.flight_s / 60, E.margin_pct, rtlTxt))
    "Threat assumption: " + threat
    wd.suspected];
if note ~= "", lines(end+1) = "Note: " + note; end

B = struct('title', "MISSION BRIEF — SIMULATION", 'task', "Non-technical survey (NTS) support — SIMULATION", ...
    'area_m2', rep.area_m2, 'n_lines', rep.n_lines, 'path_length_m', pathLen, 'alt_agl_m', m.alt_agl_setpoint_m, ...
    'speed_mps', m.speed_mps, 'gsd_cm', opts.GsdCm, 'centre_enu_m', [cx cy], 'anchor_lla', anchor, ...
    'anchor_note', note, 'grid', G, 'standoff_m', standoff, 'home_inside', homeInside, 'wind_mps', wind, ...
    'wind_limit_mps', opts.WindLimitMps, 'wind_ok', windOk, 'wind_text', string(windText), 'endurance', E, ...
    'threat_text', threat, 'wording', wd.suspected, 'sim_label', "SIMULATION — VIRTUAL coordinates", 'lines', lines);
mgv21.scenario.assertPublic(B, "missionBrief");
end

function [cx, cy] = centroid(P)
x = P(:,1); y = P(:,2); x2 = circshift(x, -1); y2 = circshift(y, -1);
c = x .* y2 - x2 .* y; A = sum(c) / 2;
if abs(A) < eps
    cx = mean(x); cy = mean(y);
else
    cx = sum((x + x2) .* c) / (6 * A); cy = sum((y + y2) .* c) / (6 * A);
end
end

function d = distToEdges(p, P)
Q = [P; P(1,:)]; d = Inf;
for j = 1:size(P, 1)
    a = Q(j,:); b = Q(j+1,:); ab = b - a;
    t = 0; if any(ab), t = min(max(dot(p - a, ab) / dot(ab, ab), 0), 1); end
    d = min(d, norm(p - (a + t * ab)));
end
end

function lla = smallOffset(en, anchor)
% local small-offset approximation around a placeholder anchor (WGS84 meridian / prime-vertical radii)
a = 6378137; f = 1 / 298.257223563; e2 = f * (2 - f);
s = sind(anchor(1)); w = sqrt(1 - e2 * s^2);
M = a * (1 - e2) / w^3; Nr = a / w;
lla = [anchor(1) + rad2deg(en(2) / M), anchor(2) + rad2deg(en(1) / (Nr * cosd(anchor(1)))), anchor(3)];
end
