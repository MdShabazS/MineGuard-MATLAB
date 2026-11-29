function tests = testV22World3D
%TESTV22WORLD3D V22-T13/T14: 3D mission world (guided planning, live orthomosaic). Plan from terrain clicks, a short real flight with live sensor data,
%   suspected marks, truth hidden until evaluation, wording, the V2.1 button and no leftovers. Hidden windows.
tests = functiontests(localfunctions);
end

function setupOnce(tc)
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
for p = {fullfile(root, 'v2', 'matlab'), fullfile(root, 'v2', 'enhancements'), fullfile(root, 'v2_1', 'matlab'), fullfile(root, 'v2_2', 'matlab')}
    tc.applyFixture(matlab.unittest.fixtures.PathFixture(p{1}));
end
f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture); tc.TestData.export = string(f.Folder);
end

function app = openApp(tc)
app = mgv22.world3d.MissionWorld3D(Visible="off", Speed="Max");
tc.addTeardown(@() delete(app));
end

function click(app, xy)
% what a real click on the terrain delivers: the patch ButtonDownFcn with a Hit IntersectionPoint
cb = app.Terrain.ButtonDownFcn;
cb(app.Terrain, struct('IntersectionPoint', [xy 0]));
end

function testWorldDroneAndNoTruthAtStart(tc)
app = openApp(tc);
verifyEqual(tc, app.Phase, "PLAN");
verifyEqual(tc, size(app.Terrain.Faces, 1), size(app.World.F, 1), 'the V2.1 world mesh is drawn');
verifyClass(tc, app.Drone, 'matlab.graphics.primitive.Transform');
verifyGreaterThanOrEqual(tc, numel(findobj(app.Drone, 'Type', 'patch')), 8, 'a quadcopter model (body, arms, rotors), not a marker');
verifyEmpty(tc, app.TruthMarks);
verifySubstring(tc, string(app.Banner.Text), "SIMULATION ONLY");
end

function testPlanFromTerrainClicks(tc)
app = openApp(tc);
cb = app.Controls.takeoff.ButtonPushedFcn; cb(app.Controls.takeoff, []);
click(app, [-50 -45]);
verifyEqual(tc, app.TakeoffXY, [-50 -45]);
cb = app.Controls.field.ButtonPushedFcn; cb(app.Controls.field, []);
verifyEqual(tc, app.Camera, "Top-down", 'drawing the area switches to a top-down map');
for c = [-30 -20; 30 -20; 30 20]', click(app, c'); end
verifyTrue(tc, isgraphics(app.RouteLine), 'the zig-zag route is previewed live from 3 corners');
verifyNotEqual(tc, app.Phase, "PLANNED", 'a preview is not a plan');
click(app, [-30 20]);
cb = app.Controls.finish.ButtonPushedFcn; cb(app.Controls.finish, []);
verifyEqual(tc, size(app.Corners, 1), 4);
app.setGrid(Altitude=12, Overlap=60, Heading=90, Speed=5);
verifyEqual(tc, app.Controls.spacingOut.UserData, round(2 * 12 * tand(35) * 0.4, 1), 'spacing = RGB footprint x (1 - overlap)');
verifySubstring(tc, string(app.Controls.gsdOut.Text), "cm/px");
rep = app.plan();
verifyEqual(tc, app.Phase, "PLANNED");
verifyEqual(tc, rep.area_m2, 2400, 'RelTol', 1e-9);
verifyEqual(tc, app.Pub.mission.alt_agl_setpoint_m, 12);
verifyEqual(tc, app.Pub.mission.home_enu_m, [-50 -45]);
verifyTrue(tc, isgraphics(app.RouteLine));
verifyEqual(tc, string(app.Controls.fly.Enable), "on");
app.setGrid(Altitude=20);
verifyEqual(tc, app.Phase, "PLAN", 'a changed grid must be validated again (START MISSION re-plans)');
app.alignToField();
verifyEqual(tc, mod(app.Controls.heading.Value, 180), 90, 'AbsTol', 1e-9, 'lines along the longest (60 m east-west) side');
end

function testRefusedPlanIsExplained(tc)
app = openApp(tc);
app.startField(); app.addCorner([-10 -10]); app.addCorner([10 -10]); app.addCorner([0 -9]); app.finishField();   % tiny sliver
verifyError(tc, @() app.plan(), 'mgv21:InvalidSurvey');
verifySubstring(tc, string(app.StatusText.Text), "Route refused");
verifyNotEqual(tc, app.Phase, "PLANNED");
end

function testShortFlightShowsLiveSensorsAndSuspectedMarks(tc)
app = openApp(tc);
app.setGrid(Targets=6, Seed=2);
app.plan();
app.setEvaluation(true);
verifyEmpty(tc, app.TruthMarks, 'evaluation cannot be shown before the flight');
app.fly(MaxTicks=420, AutoChase=true);
verifyEqual(tc, app.Phase, "DONE");
verifyEqual(tc, app.Ticks, 420);
verifyGreaterThan(tc, nnz(app.ImRGB.CData), 0, 'the RGB tile shows the simulated camera image');
verifyGreaterThan(tc, nnz(isfinite(app.ImThermal.CData) & app.ImThermal.CData > 0), 0, 'the thermal tile shows temperatures');
verifyGreaterThan(tc, nnz(isfinite(app.ImLidar.CData)), 0, 'the LiDAR tile shows ranges');
verifyGreaterThan(tc, app.CloudPoints, 1000, 'the LiDAR point cloud accumulates');
verifyGreaterThan(tc, app.CoverageFraction, 0);
verifyGreaterThan(tc, app.MosaicFrames, 10, 'RGB frames are projected onto the live orthomosaic');
verifyGreaterThan(tc, nnz(app.Mosaic.AlphaData == 1), 100, 'mapped cells are drawn opaque');
app.setMapLayer("Thermal mosaic"); verifyGreaterThan(tc, nnz(app.Mosaic.AlphaData == 1), 100, 'thermal mosaic layer');
app.setMapLayer("Off"); verifyEqual(tc, nnz(app.Mosaic.AlphaData == 1), 0);
app.setMapLayer("RGB mosaic");
verifyEqual(tc, app.Camera, "Orbit", 'after landing the whole field is shown');
r = app.results();
mgv21.scenario.assertPublic(r.events, "events");
verifyEqual(tc, app.Controls.minScore.Value, 0.9, 'clean view after landing: high-score pins');
verifyTrue(tc, app.Controls.inField.Value, 'clean view after landing: area only');
verifyEqual(tc, string(app.Cloud.Visible), "off", 'clean view after landing: LiDAR cloud hidden, mosaic visible');
verifyLessThanOrEqual(tc, app.ShownMarks, r.suspected);
verifySubstring(tc, string(app.ResultText.Text), sprintf('%d suspected anomalies', r.suspected), 'full count still shown');
app.Controls.minScore.Value = 0; app.Controls.inField.Value = false;
cb0 = app.Controls.minScore.ValueChangedFcn; cb0(app.Controls.minScore, []);
verifyEqual(tc, app.ShownMarks, r.suspected, 'the operator can return to the full view');
if r.suspected > 0
    verifyNotEmpty(tc, app.Marks);
    names = string(arrayfun(@(h) string(get(h, 'DisplayName')), app.Marks));
    verifyTrue(tc, any(names == "SUSPECTED anomaly (SIMULATION)"));
    app.Controls.minScore.Value = 1; cb = app.Controls.minScore.ValueChangedFcn; cb(app.Controls.minScore, []);
    verifyLessThanOrEqual(tc, app.ShownMarks, r.suspected, 'the display filter never changes the count');
    verifySubstring(tc, string(app.ResultText.Text), sprintf('%d suspected anomalies', r.suspected));
    app.Controls.minScore.Value = 0; cb(app.Controls.minScore, []);
end
verifyEmpty(tc, app.TruthMarks, 'truth hidden until evaluation');
verifyFalse(tc, contains(string(app.ResultText.Text), "EVALUATION"));
app.setEvaluation(true);
verifyNotEmpty(tc, app.TruthMarks);
verifySubstring(tc, string(app.TruthMarks(1).DisplayName), "evaluation only");
verifySubstring(tc, string(app.ResultText.Text), "EVALUATION");
app.setEvaluation(false);
verifyEmpty(tc, app.TruthMarks);
app.newPlan();
verifyEqual(tc, app.Phase, "PLAN");
verifyEqual(tc, app.Controls.minScore.Value, 0); verifyFalse(tc, app.Controls.inField.Value); verifyTrue(tc, app.Controls.lidar.Value);
verifyEmpty(tc, app.Marks);
end

function testWordingNoForbiddenWords(tc)
app = openApp(tc); app.plan(); app.fly(MaxTicks=200);
w = mgv22.wording();
t = findall(app.Figure, '-property', 'Text'); vals = get(t, 'Text'); vals = cellfun(@(x) strjoin(string(x), " "), vals, 'UniformOutput', false);
s = findall(app.Figure, 'Type', 'text'); sv = string(get(s, 'String'));
txt = lower(strjoin([string(vals(:)); sv(:)], " "));
verifyFalse(tc, any(arrayfun(@(f) contains(txt, f), w.forbidden)), 'no clear/safe/mine found wording');
verifySubstring(tc, txt, lower(w.suspected));
end

function testOpenFromV21AndNoLeftovers(tc)
n0 = numel(findall(groot, 'Type', 'figure'));
L = mgv21.ui.Launcher('Visible', "off", 'RealTime', 0, 'ExportRoot', tc.TestData.export, ...
    'SiteViewsOptions', {'MetadataReader', @(~) struct('copyrightText', "Source: Test")});
b = L.SiteViews.Buttons.world3d;
verifyEqual(tc, ancestor(b, 'figure'), L.Setup.Figure);
cb = b.ButtonPushedFcn; cb(b, []);
verifyTrue(tc, L.SiteViews.World3D.isOpen());
delete(L);
verifyEqual(tc, numel(findall(groot, 'Type', 'figure')), n0, 'closing the app closes the 3D world');
end

function testMosaicProjectionAtGridEdgesNeverFails(tc)
% regression (Shabaz's demo run, 2026-11-29): a camera footprint overlapping a single row (or column) of the mosaic
% grid near the end of the flight crashed projectFrame (sub2ind size mismatch) and froze the mission
app = openApp(tc);
x = app.Corners(:, 1); y = app.Corners(:, 2); xmax = max(x) + 3; ymax = max(y) + 3;     % mosaic bounding box edge
R = [1 0 0; 0 -1 0; 0 0 -1];                                                         % camera looking straight down
for c = {[0 ymax + 1], [xmax + 1 0]}
    p = [c{1} 15]; T = [R p'; 0 0 0 1]; K = [228.5 0 160.5; 0 228.5 120.5; 0 0 1];
    if c{1}(2) > ymax - 1, fp = [-20 ymax - 0.3; 20 ymax - 0.3; 20 ymax + 6; -20 ymax + 6]; else, fp = [xmax - 0.3 -20; xmax + 6 -20; xmax + 6 20; xmax - 0.3 20]; end
    rgb = struct('footprint_enu_m', fp, 'T_world_sensor', T, 'K', K, 'image_rgb_uint8', uint8(128 * ones(240, 320, 3)));
    th = struct('footprint_enu_m', fp, 'T_world_sensor', T, 'K', K / 2, 'temperature_K', 298 * ones(120, 160), ...
        'valid_pixel_mask', true(120, 160), 'display_min_K', 297, 'display_max_K', 299);
    verifyWarningFree(tc, @() app.projectFrame(rgb, "rgb"));
    verifyWarningFree(tc, @() app.projectFrame(th, "thermal"));
end
end

function testDefenceSceneryIsDisplayOnlyAndFollowsTheArea(tc)
% V22-T19: western-border plain props (trees, scrub, GCS, vehicle) and a perimeter fence with warning signs; display only
app = openApp(tc);
nObj = height(app.World.objects);
verifyGreaterThanOrEqual(tc, numel(app.Scene), 3, 'trees/scrub patch, GCS tent and label, vehicle');
verifyGreaterThan(tc, numel(app.Fence), 3, 'fence posts, wire and warning signs');
verifyEqual(tc, height(app.World.objects), nObj, 'the sensor world is unchanged (props are display only)');
P = app.Corners; th = findobj(app.Scene, 'Type', 'patch');
V = vertcat(th.Vertices); inArea = inpolygon(V(:, 1), V(:, 2), P(:, 1), P(:, 2));
verifyEqual(tc, nnz(inArea(1:min(end, 1e5))), 0, 'no scenery inside the survey area');
n0 = numel(app.Fence);
app.startField(); for c = [-20 -15; 20 -15; 20 15; -20 15]', app.addCorner(c'); end; app.finishField();
verifyGreaterThan(tc, numel(app.Fence), 2, 'the fence is redrawn around the new area');
verifyNotEqual(tc, numel(app.Fence), n0);
txt = string(get(findobj(app.Fence, 'Type', 'text'), 'String'));
verifyTrue(tc, all(contains(txt, "SIMULATION")), 'warning sign label says SIMULATION');
w = mgv22.wording(); verifyFalse(tc, any(arrayfun(@(f) contains(lower(strjoin(txt)), f), w.forbidden)));
end

function testMissionBriefWindAirframeAndKeepOut(tc)
% V22-T15: mission brief card with VIRTUAL grid references, wind into the mission, endurance per airframe, keep-out refusal
app = openApp(tc);
app.setGrid(Altitude=15, Overlap=60);
app.Controls.wind.Value = 4; cb = app.Controls.wind.ValueChangedFcn; cb(app.Controls.wind, []);
app.plan();
verifyEqual(tc, app.Pub.mission.wind.mean_enu_mps, [4 0 0], 'the wind setting reaches the simulated mission');
verifyTrue(tc, app.Pub.mission.wind.enabled);
cb = app.Controls.brief.ButtonPushedFcn; cb(app.Controls.brief, []);
verifyTrue(tc, isvalid(app.BriefFig));
txt = strjoin(string(app.Brief.lines), " ");
verifySubstring(tc, txt, "VIRTUAL"); verifySubstring(tc, txt, "UTM (VIRTUAL)");
verifySubstring(tc, txt, "Endurance");
verifyTrue(tc, app.Brief.endurance.meets_requirement, 'survey quad meets the 45-min requirement (simulated parameters)');
app.Controls.airframe.Value = app.Controls.airframe.Items{2}; cb = app.Controls.airframe.ValueChangedFcn; cb(app.Controls.airframe, []);
app.plan();
verifyFalse(tc, app.Brief.endurance.meets_requirement, 'the small quad is honestly shown below the requirement');
verifySubstring(tc, string(app.Controls.routeOut.Text), "below");
% a keep-out zone across the area must refuse the plan
cb = app.Controls.keepout.ButtonPushedFcn; cb(app.Controls.keepout, []);
for c = [-10 -10; 10 -10; 10 10; -10 10]', app.Terrain.ButtonDownFcn(app.Terrain, struct('IntersectionPoint', [c' 0])); end
cb(app.Controls.keepout, []);
verifyNumElements(tc, app.KeepOuts, 1);
verifyError(tc, @() app.plan(), 'mgv22:KeepOutConflict');
verifySubstring(tc, string(app.StatusText.Text), "keep-out");
cb = app.Controls.clearKeep.ButtonPushedFcn; cb(app.Controls.clearKeep, []); app.plan(); verifyEqual(tc, app.Phase, "PLANNED");
end

function testCandidateShaAndSurveyReport(tc)
% V22-T16: candidate SHA polygons from the displayed suspected anomalies, and the survey report (VIRTUAL coordinates)
app = openApp(tc); app.plan(); app.fly(MaxTicks=500, AutoChase=false);
verifyEqual(tc, string(app.Controls.report.Enable), "on", 'report available after landing');
app.Controls.minScore.Value = 0; app.Controls.inField.Value = false; cb = app.Controls.minScore.ValueChangedFcn; cb(app.Controls.minScore, []);
if numel(app.Events) >= 2
    verifyGreaterThan(tc, height(app.Sha), 0, 'candidate SHA polygons are drawn');
    verifyTrue(tc, all(contains(app.Sha.label, "CANDIDATE SHA")) && all(contains(app.Sha.label, "SIMULATION")));
end
f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
files = app.writeReport(fullfile(f.Folder, 'rep'));
verifyTrue(tc, all(isfile(files)));
html = fileread(files(endsWith(files, ".html")));
verifySubstring(tc, html, "SIMULATION"); verifySubstring(tc, html, "VIRTUAL");
verifyFalse(tc, contains(lower(html), "evaluation only") || contains(lower(html), "matched"), 'no synthetic-target positions or evaluation results in the operator report');
verifyFalse(tc, any(arrayfun(@(x) contains(lower(html), x), ["mine found", "mines found", "mine-free", "hazard-free"])));
csv = fileread(files(endsWith(files, ".csv"))); verifySubstring(tc, csv, "VIRTUAL");
gj = jsondecode(fileread(files(endsWith(files, ".geojson")))); verifyTrue(tc, gj.properties.simulation);
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
verifyError(tc, @() app.writeReport(fullfile(root, 'tmp_report_should_fail')), ?MException, 'reports are never written into the repository');
app.newPlan(); verifyEqual(tc, string(app.Controls.report.Enable), "off"); verifyEmpty(tc, app.Sha);
end

function testEvidenceDrillDown(tc)
% V22-T17: clicking a suspected-anomaly pin opens its evidence (public detector output, chips from the mosaic)
app = openApp(tc); app.plan(); app.fly(MaxTicks=500, AutoChase=false);
if isempty(app.Events), return; end
app.Controls.minScore.Value = 0; app.Controls.inField.Value = false; cb = app.Controls.minScore.ValueChangedFcn; cb(app.Controls.minScore, []);
heads = app.Marks(2); bd = heads.ButtonDownFcn; e1 = app.Events(1);
bd(heads, struct('IntersectionPoint', [e1.x_est_m e1.y_est_m 0]));                 % a real click on the first pin
verifyTrue(tc, isvalid(app.InspectFig), 'evidence window opens');
txt = strjoin(string(get(findall(app.InspectFig, 'Type', 'uitextarea'), 'Value')), " ");
verifySubstring(tc, txt, "MGRS (VIRTUAL)"); verifySubstring(tc, txt, "Fusion"); verifySubstring(tc, txt, "Thermal deviation");
lab = strjoin(string(get(findall(app.InspectFig, 'Type', 'uilabel'), 'Text')), " ");
verifySubstring(tc, lab, "SUSPECTED ANOMALY S1"); verifySubstring(tc, lab, "not a confirmation");
verifyFalse(tc, contains(lower(txt + lab), "truth") || contains(lower(txt + lab), "matched"));
verifyNumElements(tc, findall(app.InspectFig, 'Type', 'image'), 2, 'RGB and thermal chips');
end

function testEvaluationAndImpactWindow(tc)
% V22-T18: operating curve against synthetic truth, sensor honesty, impact framed as prioritisation, roadmap
app = openApp(tc); app.plan(); app.fly(MaxTicks=500, AutoChase=false);
app.setEvaluation(true);
verifyTrue(tc, isvalid(app.EvalFig), 'ticking Evaluation opens the evaluation and impact window');
tabs = string(get(findall(app.EvalFig, 'Type', 'uitab'), 'Title'));
verifyEqual(tc, sort(tabs), sort(["Detection vs false alarms"; "Sensor capability"; "Impact vs manual clearance"; "Roadmap"]));
vals = get(findall(app.EvalFig, 'Type', 'uitextarea'), 'Value'); vals = vertcat(vals{:});
txt = lower(strjoin(string(vals), " "));
verifySubstring(tc, txt, "synthetic"); verifySubstring(tc, txt, "not validated"); verifySubstring(tc, txt, "prioritisation");
verifySubstring(tc, txt, "deminer-days"); verifySubstring(tc, txt, "trl");
tbl = findall(app.EvalFig, 'Type', 'uitable'); verifyNumElements(tc, tbl, 1);
verifyTrue(tc, any(contains(string(tbl.Data(:, 4)), "Future payload")), 'GPR and magnetometer shown as future payloads');
bad = ["mine found", "mines found", "mine detected", "mine-free", "hazard-free"];
verifyFalse(tc, any(arrayfun(@(x) contains(txt, x), bad)));
end
