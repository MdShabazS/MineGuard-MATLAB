function tests = testV22Defence
%TESTV22DEFENCE V22-T15: VIRTUAL grid references (UTM/MGRS), endurance model, keep-out zones and the mission brief.
%   Pure computation, base MATLAB, no graphics.
tests = functiontests(localfunctions);
end

function setupOnce(tc)
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
for p = {fullfile(root, 'v2', 'matlab'), fullfile(root, 'v2_1', 'matlab'), fullfile(root, 'v2_2', 'matlab')}
    tc.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
end
end

%% gridRef
function testEquatorCentralMeridian(tc)
G = mgv22.defence.gridRef(0, 3);
verifyEqual(tc, G.zone, 31); verifyEqual(tc, G.band, "N"); verifyEqual(tc, G.hemisphere, "N");
verifyEqual(tc, G.easting, 500000, 'AbsTol', 1e-6);
verifyEqual(tc, G.northing, 0, 'AbsTol', 1e-6);
verifyEqual(tc, G.mgrs, "31N EA 00000 00000");
verifyEqual(tc, G.sim_label, "VIRTUAL (simulation origin)");
end

function testMeridianArcAt45(tc)
% WGS84 meridian distance to 45 deg is 4 984 944.378 m; on the central meridian N = k0 * M
G = mgv22.defence.gridRef(45, 9);
verifyEqual(tc, G.easting, 500000, 'AbsTol', 1e-6);
verifyEqual(tc, G.northing, 0.9996 * 4984944.378, 'AbsTol', 0.01);
end

function testCitiesAgainstIndependentSnyderSeries(tc)
% second, independent computation (USGS Snyder 1987 series) agrees to well below 1 m
ll = [12.9716 77.5946; 15.1682 76.8504; 51.5074 -0.1278; -33.8688 151.2093; 40.7128 -74.0060; 21.3069 -157.8583];
G = mgv22.defence.gridRef(ll(:,1), ll(:,2));
verifyEqual(tc, G.zone', [43 43 30 56 18 4]);
verifyEqual(tc, G.band', ["P" "P" "U" "H" "T" "Q"]);
verifyEqual(tc, G.hemisphere', ["N" "N" "N" "S" "N" "N"]);
for k = 1:size(ll, 1)
    [e, n] = snyder(ll(k,1), ll(k,2), (G.zone(k) - 1) * 6 - 177);
    verifyEqual(tc, G.easting(k), e, 'AbsTol', 0.05, sprintf('easting point %d', k));
    verifyEqual(tc, G.northing(k), n, 'AbsTol', 0.05, sprintf('northing point %d', k));
end
verifySubstring(tc, G.mgrs(6), "4Q FJ ");                 % Honolulu lies in the 4Q FJ square
verifyTrue(tc, all(~cellfun(@isempty, regexp(G.mgrs, "^\d{1,2}[C-HJ-NP-X] [A-HJ-NP-Z][A-HJ-NP-V] \d{5} \d{5}$", "once"))));
for k = 1:size(ll, 1)                                      % MGRS digits are the UTM metres within the square
    p = split(G.mgrs(k));
    verifyEqual(tc, str2double(p(3)), mod(floor(G.easting(k)), 1e5));
    verifyEqual(tc, str2double(p(4)), mod(floor(G.northing(k)), 1e5));
end
verifySubstring(tc, G.latlon_text(4), "S");
verifySubstring(tc, G.latlon_text(4), "E");
verifySubstring(tc, G.latlon_text(3), "W");
end

function testSymmetryAndSouthernFalseNorthing(tc)
Gp = mgv22.defence.gridRef([30; 30], [75 + 2.3; 75 - 2.3]);
verifyEqual(tc, Gp.easting(1) + Gp.easting(2), 1e6, 'AbsTol', 1e-6);
verifyEqual(tc, Gp.northing(1), Gp.northing(2), 'AbsTol', 1e-6);
Gn = mgv22.defence.gridRef(25.5, 77.1); Gs = mgv22.defence.gridRef(-25.5, 77.1);
verifyEqual(tc, Gs.northing, 1e7 - Gn.northing, 'AbsTol', 1e-6);
verifyEqual(tc, Gs.easting, Gn.easting, 'AbsTol', 1e-6);
end

function testBandsAndZoneExceptions(tc)
G = mgv22.defence.gridRef([-80; -72.01; 0; 71.99; 72; 84; 60; 78], [0; 0; 0; 0; 0; 0; 5; 10]);
verifyEqual(tc, G.band', ["C" "C" "N" "W" "X" "X" "V" "X"]);
verifyEqual(tc, G.zone(7), 32);                            % Norway 32V
verifyEqual(tc, G.zone(8), 33);                            % Svalbard 33X
verifyEqual(tc, G.zone(3), 31);
all20 = mgv22.defence.gridRef((-76:8:76)', zeros(20, 1));
verifyEqual(tc, strjoin(all20.band', ""), "CDEFGHJKLMNPQRSTUVWX");
G180 = mgv22.defence.gridRef(10, 180);
verifyEqual(tc, G180.zone, 60);
end

function testGridRefErrors(tc)
verifyError(tc, @() mgv22.defence.gridRef(84.01, 0), 'mgv22:GridRefOutOfRange');
verifyError(tc, @() mgv22.defence.gridRef(-80.01, 0), 'mgv22:GridRefOutOfRange');
verifyError(tc, @() mgv22.defence.gridRef(10, 181), 'mgv22:GridRefOutOfRange');
verifyError(tc, @() mgv22.defence.gridRef([1; 2], 3), 'mgv22:GridRefSize');
verifyError(tc, @() mgv22.defence.gridRef(NaN, 3), ?MException);
end

%% endurance
function testEnduranceNumbers(tc)
E = mgv22.defence.endurance(6000, 6);
verifyEqual(tc, E.usable_Wh, 74.25, 'AbsTol', 1e-9);
verifyEqual(tc, E.endurance_min, 74.25 * 3600 / 220 / 60, 'AbsTol', 1e-9);
verifyEqual(tc, E.flight_s, 1060, 'AbsTol', 1e-9);
verifyEqual(tc, E.energy_Wh, (220 * 1000 + 180 * 60) / 3600, 'AbsTol', 1e-9);
verifyEqual(tc, E.margin_pct, (74.25 - E.energy_Wh) / 74.25 * 100, 'AbsTol', 1e-9);
verifyTrue(tc, E.rtl_ok);
verifyFalse(tc, E.meets_requirement, '20 min model endurance is below the 45 min requirement');
verifyEqual(tc, E.sim_label, "SIMULATED endurance model (not a measured aircraft)");
verifyTrue(tc, mgv22.defence.endurance(100, 6, RequirementMin=15).meets_requirement);
verifyTrue(tc, mgv22.defence.endurance(100, 6, BatteryWh=300).meets_requirement);
end

function testEnduranceWindAndReturn(tc)
E = mgv22.defence.endurance(6000, 6, WindMps=4, ReturnDistM=1000);
verifyEqual(tc, E.ground_speed_mps, 4, 'AbsTol', 1e-12);
verifyEqual(tc, E.flight_s, 1560, 'AbsTol', 1e-9);
verifyEqual(tc, E.rtl_Wh, 220 * 500 / 3600, 'AbsTol', 1e-9);
verifyFalse(tc, E.rtl_ok, '94.7 Wh + 30.6 Wh exceeds 74.25 Wh usable');
verifyTrue(tc, mgv22.defence.endurance(2000, 6, WindMps=4, ReturnDistM=300).rtl_ok);
H = mgv22.defence.endurance(2000, 6, WindMps=7, ReturnDistM=300);
verifyEqual(tc, H.rtl_Wh, Inf); verifyFalse(tc, H.rtl_ok);
verifyEqual(tc, H.ground_speed_mps, 2.5, 'AbsTol', 1e-12);
verifyEqual(tc, mgv22.defence.endurance(100, 6, WindMps=20).ground_speed_mps, 0.6, 'AbsTol', 1e-12);   % bounded
end

function testEnduranceValidation(tc)
verifyError(tc, @() mgv22.defence.endurance(-1, 6), ?MException);
verifyError(tc, @() mgv22.defence.endurance(100, 0), ?MException);
verifyError(tc, @() mgv22.defence.endurance(100, 6, ReservePct=100), ?MException);
verifyError(tc, @() mgv22.defence.endurance(100, 6, WindMps=-1), ?MException);
verifyError(tc, @() mgv22.defence.endurance(NaN, 6), ?MException);
end

%% keepOut
function testKeepOut(tc)
Z = [10 10; 20 10; 20 20; 10 20];
K = mgv22.defence.keepOut([0 0; 30 0; 30 5], {Z});
verifyFalse(tc, K.any_conflict); verifyEmpty(tc, K.first_point); verifyEqual(tc, K.first_zone, 0);
K = mgv22.defence.keepOut([0 15; 30 15], {Z});
verifyTrue(tc, K.any_conflict); verifyEqual(tc, K.first_point, [10 15], 'AbsTol', 1e-12);
K = mgv22.defence.keepOut([15 15; 40 40], Z);
verifyTrue(tc, K.any_conflict); verifyEqual(tc, K.first_point, [15 15]);
Z2 = [50 -5; 60 -5; 60 5; 50 5];
K = mgv22.defence.keepOut([0 0; 100 0; 100 15; 0 15], {Z, Z2});
verifyEqual(tc, K.conflict, [true true]);
verifyEqual(tc, K.first_zone, 2); verifyEqual(tc, K.first_point, [50 0], 'AbsTol', 1e-12);
K = mgv22.defence.keepOut([0 0; 100 0], {Z, Z2});
verifyEqual(tc, K.conflict, [false true]);
K = mgv22.defence.keepOut([0 10; 30 10], {Z});              % along an edge counts as touching
verifyTrue(tc, K.any_conflict);
verifyError(tc, @() mgv22.defence.keepOut([0 0; 1 1], {[0 0; 1 1]}), 'mgv22:InvalidKeepOut');
end

%% missionBrief
function testMissionBriefFromRealMission(tc)
[pub, rep] = realMission();
B = mgv22.defence.missionBrief(pub, rep, GsdCm=0.6);
verifyEqual(tc, B.area_m2, rep.area_m2);
verifyEqual(tc, B.n_lines, rep.n_lines);
verifyEqual(tc, B.alt_agl_m, pub.mission.alt_agl_setpoint_m);
verifyEqual(tc, B.speed_mps, pub.mission.speed_mps);
verifyGreaterThan(tc, B.path_length_m, rep.survey_length_m);
verifyEqual(tc, B.centre_enu_m, [0 0], 'AbsTol', 1e-9);
verifyEqual(tc, B.standoff_m, 25, 'AbsTol', 1e-9);        % home (-55,-50) to corner (-40,-30)
verifyFalse(tc, B.home_inside);
verifyEqual(tc, B.anchor_lla, [0 0 0]);                    % public mission carries the placeholder origin
verifySubstring(tc, B.anchor_note, "placeholder");
verifyEqual(tc, B.grid.sim_label, "VIRTUAL (simulation origin)");
verifyEqual(tc, B.grid.zone, 31);
verifyEqual(tc, B.endurance.requirement_min, 45);
verifyTrue(tc, B.wind_ok); verifyEqual(tc, B.wind_mps, 0);
verifySubstring(tc, B.task, "NTS");
verifySubstring(tc, B.task, "SIMULATION");
verifySubstring(tc, B.threat_text, "no GPR/magnetometer");
verifyEqual(tc, B.wording, mgv22.wording().suspected);
verifyTrue(tc, any(B.lines == mgv22.wording().suspected));
verifyTrue(tc, any(contains(B.lines, "0.6 cm/px")));
mgv21.scenario.assertPublic(B, "brief");
end

function testMissionBriefAtPresentationAnchorAndWind(tc)
[pub, rep] = realMission();
a = mgv22.siteConfig().anchor_lla;
B = mgv22.defence.missionBrief(pub, rep, AnchorLla=a, WindMps=12, WindLimitMps=10);
verifyEqual(tc, B.grid.zone, 43);
verifyEqual(tc, B.grid.band, "P");
verifyTrue(tc, startsWith(B.grid.mgrs, "43P "));
verifyEqual(tc, B.grid.lat, a(1), 'AbsTol', 1e-6);
verifyEqual(tc, B.grid.lon, a(2), 'AbsTol', 1e-6);
verifyFalse(tc, B.wind_ok);
verifySubstring(tc, B.wind_text, "ABOVE LIMIT");
verifyTrue(tc, any(contains(B.lines, "VIRTUAL")));
end

function testMissionBriefWording(tc)
[pub, rep] = realMission();
B = mgv22.defence.missionBrief(pub, rep);
w = mgv22.wording();
txt = lower(strjoin([B.lines; B.title; B.task; B.threat_text; B.wind_text; B.sim_label; B.endurance.sim_label; B.grid.sim_label], newline));
for f = w.forbidden
    verifyEmpty(tc, regexp(txt, "\<" + regexprep(f, '([\-])', '\\$1') + "\>", 'once'), f);
end
verifyFalse(tc, isfield(B, 'truth') || isfield(B, 'priv'));
end

function [pub, rep] = realMission()
s = mgv21.scenario.defaultSurvey("TRAINING_FIELD_A");
pub = mgv21.scenario.buildPublicMission("TRAINING_FIELD_A", s);
[~, rep] = mgv21.scenario.validateSurvey(s, "TRAINING_FIELD_A");
end

function [x, y] = snyder(latDeg, lonDeg, lon0Deg)
% USGS Professional Paper 1395 (Snyder 1987), eqs. 8-9, 8-10, 3-21; WGS84, k0 0.9996
a = 6378137; f = 1 / 298.257223563; k0 = 0.9996; e2 = f * (2 - f); ep2 = e2 / (1 - e2);
phi = deg2rad(latDeg); A = deg2rad(lonDeg - lon0Deg) * cos(phi);
N = a / sqrt(1 - e2 * sin(phi)^2); T = tan(phi)^2; C = ep2 * cos(phi)^2;
M = a * ((1 - e2/4 - 3*e2^2/64 - 5*e2^3/256) * phi - (3*e2/8 + 3*e2^2/32 + 45*e2^3/1024) * sin(2*phi) ...
    + (15*e2^2/256 + 45*e2^3/1024) * sin(4*phi) - (35*e2^3/3072) * sin(6*phi));
x = 500000 + k0 * N * (A + (1 - T + C) * A^3/6 + (5 - 18*T + T^2 + 72*C - 58*ep2) * A^5/120);
y = k0 * (M + N * tan(phi) * (A^2/2 + (5 - T + 9*C + 4*C^2) * A^4/24 + (61 - 58*T + T^2 + 600*C - 330*ep2) * A^6/720));
if latDeg < 0, y = y + 1e7; end
end
