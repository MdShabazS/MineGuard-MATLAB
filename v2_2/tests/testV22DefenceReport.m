function tests = testV22DefenceReport
%TESTV22DEFENCEREPORT V22-T16: candidate SHA clustering and the NTS-style survey report (base MATLAB).
tests = functiontests(localfunctions);
end

function setupOnce(tc)
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
tc.TestData.root = root;
tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'v2', 'matlab')));
tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'v2_1', 'matlab')));
tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'v2_2', 'matlab')));
end

function ev = events(xy, s)
ev = struct('event_id', num2cell(compose("EV-%03d", (1:size(xy, 1))')), 'x_est_m', num2cell(xy(:, 1)), ...
    'y_est_m', num2cell(xy(:, 2)), 'model_score', num2cell(s(:)), 'uncertainty_m', 0.8, 'detection_basis', "RGB+THERMAL");
ev = ev(:);
end

function ev = twoClustersAndNoise()
rng(7, 'twister');
a = [10 10] + 1.5 * randn(5, 2);          % cluster A, 5 events
b = [60 40] + 1.5 * randn(3, 2);          % cluster B, 3 events
noise = [100 5; 5 90; 90 90];             % isolated, low score
ev = events([a; b; noise], [0.7 * ones(5, 1); 0.8 * ones(3, 1); 0.5; 0.6; 0.4]);
end

function testTwoClustersPlusNoiseGiveTwoSHAs(tc)
S = mgv22.defence.candidateSHA(twoClustersAndNoise());
verifyEqual(tc, height(S), 2);
verifyEqual(tc, S.n_events, [5; 3]);
verifyEqual(tc, S.id, ["SHA-01"; "SHA-02"]);
verifyEqual(tc, sort(S.event_index{1}), 1:5);
verifyEqual(tc, sort(S.event_index{2}), 6:8);
verifyEqual(tc, S.mean_score, [0.7; 0.8], 'AbsTol', 1e-12);
verifyGreaterThan(tc, S.area_m2, pi * 2.5^2 - 1);
verifyLessThan(tc, vecnorm(S.centroid_xy(1, :) - [10 10], 2, 2), 3);
verifyLessThan(tc, vecnorm(S.centroid_xy(2, :) - [60 40], 2, 2), 3);
end

function testPolygonContainsItsEventsWithBuffer(tc)
ev = twoClustersAndNoise();
S = mgv22.defence.candidateSHA(ev, BufferM=2.5);
for k = 1:height(S)
    P = S.polygon{k}; i = S.event_index{k};
    x = [ev(i).x_est_m]'; y = [ev(i).y_est_m]';
    verifyTrue(tc, all(inpolygon(x, y, P(:, 1), P(:, 2))));
    % buffer: points 2 m east/north of each event are still inside
    verifyTrue(tc, all(inpolygon(x + 2, y, P(:, 1), P(:, 2))));
    verifyTrue(tc, all(inpolygon(x, y - 2, P(:, 1), P(:, 2))));
end
end

function testMinScoreFilter(tc)
S = mgv22.defence.candidateSHA(twoClustersAndNoise(), MinScore=0.75);
verifyEqual(tc, height(S), 1);
verifyEqual(tc, S.n_events, 3);
verifyGreaterThanOrEqual(tc, S.max_score, 0.75);
end

function testAreaPolygonFilter(tc)
S = mgv22.defence.candidateSHA(twoClustersAndNoise(), AreaPolygon=[0 0; 30 0; 30 30; 0 30]);
verifyEqual(tc, height(S), 1);
verifyEqual(tc, S.n_events, 5);
verifyError(tc, @() mgv22.defence.candidateSHA(twoClustersAndNoise(), AreaPolygon=[0 0; 1 1]), 'mgv22:defence:BadArea');
end

function testSingletonRule(tc)
ev = events([0 0; 50 50; 100 0], [0.95 0.5 0.9]);
S = mgv22.defence.candidateSHA(ev, BufferM=2);
verifyEqual(tc, height(S), 2);                       % 0.95 and 0.90 kept, 0.5 ignored
verifyEqual(tc, S.n_events, [1; 1]);
verifyEqual(tc, sort(S.max_score), [0.9; 0.95], 'AbsTol', 1e-12);
verifyEqual(tc, S.area_m2, pi * 2^2 * [1; 1], 'RelTol', 0.02);   % small circle
verifyEmpty(tc, mgv22.defence.candidateSHA(events([0 0], 0.89)));
verifyEmpty(tc, mgv22.defence.candidateSHA(struct([])));
end

function testLinkRadius(tc)
ev = events([0 0; 5 0; 10 0], [0.6 0.6 0.6]);
verifyEqual(tc, mgv22.defence.candidateSHA(ev, LinkRadiusM=6).n_events, 3);    % chain links
verifyEmpty(tc, mgv22.defence.candidateSHA(ev, LinkRadiusM=4));                % no links, low scores
end

function testLabelsAndWording(tc)
S = mgv22.defence.candidateSHA(twoClustersAndNoise());
w = mgv22.wording();
for L = S.label'
    verifySubstring(tc, L, "CANDIDATE SHA");
    verifySubstring(tc, L, "recommended for technical survey");
    verifySubstring(tc, L, "SIMULATION");
    verifySubstring(tc, L, "indirect evidence");
    verifyEmpty(tc, regexp(lower(L), "\<(cha|cleared|clear|safe)\>|mine found", 'once'));
    verifyFalse(tc, any(arrayfun(@(f) ~isempty(regexp(lower(L), "\<" + f + "\>", 'once')), w.forbidden)));
end
end

function R = reportInput()
ev = twoClustersAndNoise();
R = struct('brief', ["Task: NTS of a VIRTUAL field"; "Altitude 20 m, speed 4 m/s"], ...
    'area_polygon', [-10 -10; 120 -10; 120 110; -10 110], 'takeoff', [-5 -5], 'coverage', 0.93, ...
    'events', ev, 'sha', mgv22.defence.candidateSHA(ev), 'origin', [12.9716 77.5946 920], ...
    'stats', "Suspected events: 11");
end

function testReportFiles(tc)
f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
out = fullfile(f.Folder, 'run1');
files = mgv22.defence.surveyReport(reportInput(), out);
names = string(arrayfun(@(p) string(regexprep(char(p), '.*[\\/]', '')), files));
verifyTrue(tc, all(ismember(["report.html", "anomalies.csv", "sha.geojson"], names)));
verifyTrue(tc, all(arrayfun(@isfile, files)));

html = string(fileread(fullfile(out, 'report.html')));
verifySubstring(tc, html, "SIMULATION ONLY");
verifySubstring(tc, html, "VIRTUAL");
verifySubstring(tc, html, "SHA-01");
verifySubstring(tc, html, "Limitations");
verifySubstring(tc, html, "Method");
verifySubstring(tc, html, "12.97");                       % VIRTUAL lat at the fictitious origin
verifyEmpty(tc, regexpi(html, "mine found|cleared|\<cha\>", 'once'));

L = splitlines(strtrim(string(fileread(fullfile(out, 'anomalies.csv')))));
verifyTrue(tc, startsWith(L(1), "#"));
verifySubstring(tc, L(1), "SIMULATION");
verifySubstring(tc, L(1), "VIRTUAL");
rows = L(3:end);
verifyEqual(tc, numel(rows), 11);
verifyTrue(tc, all(startsWith(rows, "VIRTUAL SIMULATION")));

g = jsondecode(fileread(fullfile(out, 'sha.geojson')));
verifyEqual(tc, g.type, 'FeatureCollection');
verifyTrue(tc, g.properties.simulation);
verifyEqual(tc, numel(g.features), 2);
for k = 1:numel(g.features)
    ft = g.features(k);
    if iscell(g.features), ft = g.features{k}; end
    verifyTrue(tc, ft.properties.simulation);
    verifySubstring(tc, string(ft.properties.label), "CANDIDATE SHA");
    c = ft.geometry.coordinates; c = reshape(c, [], 2);
    verifyLessThan(tc, max(abs(c(:, 1) - 77.5946)), 0.01);     % lon first
    verifyLessThan(tc, max(abs(c(:, 2) - 12.9716)), 0.01);
end
end

function testPlaceholderOriginGivesNA(tc)
f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
R = reportInput(); R.origin = [0 0 0];
mgv22.defence.surveyReport(R, f.Folder);
L = splitlines(strtrim(string(fileread(fullfile(f.Folder, 'anomalies.csv')))));
verifySubstring(tc, L(3), "n/a");
verifySubstring(tc, string(fileread(fullfile(f.Folder, 'report.html'))), "n/a");
end

function testRefusesRepoFolder(tc)
d = fullfile(tc.TestData.root, 'v2_2', 'tests');
verifyError(tc, @() mgv22.defence.surveyReport(reportInput(), d), 'mgv22:defence:InsideRepo');
verifyFalse(tc, isfile(fullfile(d, 'report.html')));
end

function testNoTruthFields(tc)
f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
R = reportInput(); R.truth_targets = [1 2];
verifyError(tc, @() mgv22.defence.surveyReport(R, f.Folder), 'mgv22:defence:TruthNotAllowed');
R = reportInput(); [R.events.truth_id] = deal(1);
verifyError(tc, @() mgv22.defence.surveyReport(R, f.Folder), 'mgv22:defence:TruthNotAllowed');
% extra private fields on events are never copied
R = reportInput(); [R.events.secret_note] = deal("XYZZY-HIDDEN");
mgv22.defence.surveyReport(R, f.Folder);
txt = string(fileread(fullfile(f.Folder, 'report.html'))) + string(fileread(fullfile(f.Folder, 'anomalies.csv'))) + ...
    string(fileread(fullfile(f.Folder, 'sha.geojson')));
verifyFalse(tc, contains(txt, "XYZZY"));
verifyFalse(tc, contains(lower(txt), "truth"));
end

function testFigureSnapshotAndPdf(tc)
f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
fig = figure('Visible', 'off'); c = onCleanup(@() close(fig));
plot(axes(fig), 1:3, [1 3 2]);
R = reportInput(); R.figure = fig;
files = mgv22.defence.surveyReport(R, f.Folder);
verifyTrue(tc, isfile(fullfile(f.Folder, 'snapshot.png')));
verifyTrue(tc, isfile(fullfile(f.Folder, 'report.pdf')));
verifyTrue(tc, any(endsWith(files, "report.pdf")));
verifySubstring(tc, string(fileread(fullfile(f.Folder, 'report.html'))), "data:image/png;base64,");
end
