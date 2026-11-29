function files = surveyReport(R, folder, opts)
%SURVEYREPORT Write an NTS-style survey report for one SIMULATED mission (V22-T16).
%   files = mgv22.defence.surveyReport(R, folder)
%   files = mgv22.defence.surveyReport(R, folder, AllowRepo=true)
%
%   R fields (all optional except events):
%     brief         string array, mission brief lines
%     area_polygon  N-by-2 survey area, local ENU metres
%     takeoff       1-by-2 take-off point, local ENU metres
%     coverage      fraction of the area covered, 0..1
%     events        struct array of PUBLIC suspected events (x_est_m, y_est_m, model_score; optional
%                   event_id, uncertainty_m, detection_basis). No other event field is ever written.
%     sha           table from mgv22.defence.candidateSHA
%     figure        figure/uifigure handle for a snapshot (PNG in the report, plus report.pdf)
%     origin        1-by-3 [lat lon alt] FICTITIOUS V2 virtual origin (pub.mission.virtual_wgs84_origin)
%     stats         string array, statistics text
%
%   Writes into folder (created if needed): report.html (self-contained), anomalies.csv, sha.geojson,
%   and report.pdf + snapshot.png when a figure is given. Returns the file paths (string column).
%   Every file is labelled SIMULATION and VIRTUAL. Coordinates are VIRTUAL: they come from the fictitious
%   virtual origin, never from a real site. Synthetic targets / truth are never accepted or written.
%   The folder must be outside the git repository (reports are run outputs) unless AllowRepo is true.
arguments
    R (1,1) struct
    folder {mustBeTextScalar}
    opts.AllowRepo (1,1) logical = false
end
folder = char(folder);
if ~isfolder(folder), mkdir(folder); end
folder = absPath(folder);
if ~opts.AllowRepo
    root = repoRoot(folder);
    if ~isempty(root)
        error('mgv22:defence:InsideRepo', ['Survey reports are run outputs and are not written inside the ' ...
            'git repository (%s). Choose a folder outside it, e.g. tempdir.'], root);
    end
end
rejectTruth(R);
R = withDefaults(R);
E = publicEvents(R.events);
[lla, geoOk, geoNote] = virtualLatLon([E.east_m E.north_m], R.origin);
mgrs = gridRefs(lla, geoOk);

banner = "SIMULATION ONLY — suspected anomalies are indirect evidence, not verified mines — VIRTUAL coordinates";
files = strings(0, 1);

% snapshot (PNG embedded in the HTML) and PDF
imgTag = "";
if ~isempty(R.figure) && isgraphics(R.figure)
    png = fullfile(folder, 'snapshot.png');
    try
        exportgraphics(R.figure, png, 'Resolution', 110);
    catch
        exportapp(R.figure, png);
    end
    files(end+1, 1) = string(png);
    fid = fopen(png, 'r'); bytes = fread(fid, inf, '*uint8'); fclose(fid);
    imgTag = "<figure><img alt=""Mission snapshot (simulation)"" style=""max-width:100%"" src=""data:image/png;base64," + ...
        string(matlab.net.base64encode(bytes)) + """><figcaption>Mission snapshot — SIMULATION, VIRTUAL coordinates</figcaption></figure>";
    pdf = fullfile(folder, 'report.pdf');
    try
        exportgraphics(R.figure, pdf, 'ContentType', 'image');
        files(end+1, 1) = string(pdf);
    catch err
        warning('mgv22:defence:PdfFailed', 'report.pdf was not written: %s', err.message);
    end
end

% anomalies.csv
csv = fullfile(folder, 'anomalies.csv');
L = strings(0, 1);
L(end+1) = "# MineGuard " + banner + ". Origin: fictitious V2 virtual origin " + originText(R.origin) + ...
    ". Not for operational use.";
L(end+1) = "label,event_id,east_m,north_m,model_score,uncertainty_m,detection_basis,virtual_lat_deg,virtual_lon_deg,virtual_mgrs";
for k = 1:numel(E.east_m)
    L(end+1) = strjoin(["VIRTUAL SIMULATION suspected anomaly", csvCell(E.event_id(k)), num(E.east_m(k), 2), ...
        num(E.north_m(k), 2), num(E.model_score(k), 3), num(E.uncertainty_m(k), 2), csvCell(E.detection_basis(k)), ...
        latlonCell(lla, k, 1, geoOk), latlonCell(lla, k, 2, geoOk), csvCell(mgrs(k))], ","); %#ok<AGROW>
end
writeText(csv, L);
files(end+1, 1) = string(csv);

% sha.geojson
gj = fullfile(folder, 'sha.geojson');
writeText(gj, string(jsonencode(geoJson(R.sha, R.origin, geoOk, banner), 'PrettyPrint', true)));
files(end+1, 1) = string(gj);

% report.html
html = fullfile(folder, 'report.html');
writeText(html, htmlReport(R, E, lla, geoOk, geoNote, mgrs, banner, imgTag));
files(end+1, 1) = string(html);
files = flipud(files);
end

% ---------------------------------------------------------------- inputs

function R = withDefaults(R)
d = struct('brief', strings(0, 1), 'area_polygon', zeros(0, 2), 'takeoff', zeros(0, 2), 'coverage', NaN, ...
    'events', struct([]), 'sha', table(), 'figure', [], 'origin', [0 0 0], 'stats', strings(0, 1));
f = fieldnames(d);
for k = 1:numel(f)
    if ~isfield(R, f{k}) || (isempty(R.(f{k})) && ~istable(R.(f{k}))), R.(f{k}) = d.(f{k}); end
end
R.brief = string(R.brief(:)); R.stats = string(R.stats(:));
end

function rejectTruth(R)
% truth or synthetic targets must never reach a report
bad = @(names) names(~cellfun(@isempty, regexpi(names, 'truth|target|private|hidden', 'once')));
b = bad(fieldnames(R));
if isfield(R, 'events') && isstruct(R.events), b = [b; bad(fieldnames(R.events))]; end
if isfield(R, 'sha') && istable(R.sha), b = [b; bad(R.sha.Properties.VariableNames(:))]; end
if ~isempty(b)
    error('mgv22:defence:TruthNotAllowed', 'Truth or target data is never written to a report (field: %s).', strjoin(b, ', '));
end
end

function E = publicEvents(ev)
% whitelist: only public suspected-event fields are copied
n = numel(ev);
E = struct('event_id', strings(n, 1), 'east_m', zeros(n, 1), 'north_m', zeros(n, 1), 'model_score', zeros(n, 1), ...
    'uncertainty_m', NaN(n, 1), 'detection_basis', strings(n, 1));
for k = 1:n
    e = ev(k);
    if isfield(e, 'event_id'), E.event_id(k) = strjoin(string(e.event_id), " "); else, E.event_id(k) = sprintf("EV-%03d", k); end
    E.east_m(k) = double(e.x_est_m); E.north_m(k) = double(e.y_est_m); E.model_score(k) = double(e.model_score);
    if isfield(e, 'uncertainty_m') && ~isempty(e.uncertainty_m), E.uncertainty_m(k) = double(e.uncertainty_m); end
    if isfield(e, 'detection_basis'), E.detection_basis(k) = strjoin(string(e.detection_basis), " + "); end
end
end

function [lla, ok, note] = virtualLatLon(en, origin)
lla = NaN(size(en, 1), 3); ok = false;
note = "No fictitious virtual origin is set, so VIRTUAL lat/lon are n/a; positions are local E/N metres.";
try
    lla = mgv22.geo.enuToWgs84([en zeros(size(en, 1), 1)], double(origin(:)'));
    ok = true;
    note = "Lat/lon are VIRTUAL: local E/N metres placed at the fictitious V2 virtual origin " + originText(origin) + ...
        ". They are not a real site and not for navigation.";
catch
end
end

function g = gridRefs(lla, ok)
g = repmat("n/a", size(lla, 1), 1);
if ~ok || ~hasGridRef(), return; end
for k = 1:size(lla, 1)
    try
        r = mgv22.defence.gridRef(lla(k, 1), lla(k, 2));
        if isstruct(r) && isfield(r, 'mgrs'), r = r.mgrs; end
        if (isstring(r) || ischar(r)) && strlength(string(r)) > 0, g(k) = string(r); end
    catch
    end
end
end

function tf = hasGridRef()
tf = exist('mgv22.defence.gridRef', 'file') == 2 || ~isempty(which('mgv22.defence.gridRef'));
end

% ---------------------------------------------------------------- outputs

function s = geoJson(S, origin, ok, banner)
frame = "WGS84 lon/lat, VIRTUAL (fictitious V2 virtual origin " + originText(origin) + ")";
if ~ok, frame = "local ENU metres (no virtual origin set)"; end
feats = cell(0, 1);
for k = 1:height(S)
    ring = S.polygon{k};
    if ok
        g = mgv22.geo.enuToWgs84([ring zeros(size(ring, 1), 1)], double(origin(:)'));
        c = g(:, [2 1]);
    else
        c = ring;
    end
    if any(c(1, :) ~= c(end, :)), c(end+1, :) = c(1, :); end %#ok<AGROW>
    props = struct('id', S.id(k), 'label', S.label(k), 'simulation', true, 'coordinates', "VIRTUAL", ...
        'n_events', S.n_events(k), 'mean_score', S.mean_score(k), 'max_score', S.max_score(k), ...
        'area_m2', S.area_m2(k), 'centroid_east_m', S.centroid_xy(k, 1), 'centroid_north_m', S.centroid_xy(k, 2));
    feats{end+1, 1} = struct('type', "Feature", 'properties', props, ...
        'geometry', struct('type', "Polygon", 'coordinates', {{c}})); %#ok<AGROW>
end
s = struct('type', "FeatureCollection", 'name', "MineGuard candidate SHA (SIMULATION)", ...
    'properties', struct('simulation', true, 'label', banner, 'coordinate_frame', frame), 'features', {feats});
end

function h = htmlReport(R, E, lla, ok, geoNote, mgrs, banner, imgTag)
H = strings(0, 1);
H(end+1) = "<!DOCTYPE html><html lang=""en""><head><meta charset=""utf-8""><title>MineGuard survey report (SIMULATION)</title>";
H(end+1) = "<style>body{font-family:Helvetica,Arial,sans-serif;margin:24px;color:#1b1f24;background:#fff}" + ...
    ".banner{background:#b3261e;color:#fff;font-weight:700;padding:10px 14px;border-radius:4px}" + ...
    "table{border-collapse:collapse;margin:8px 0;font-size:13px}th,td{border:1px solid #c6cbd1;padding:4px 8px;text-align:left}" + ...
    "th{background:#eef1f4}h2{margin-top:26px}.note{color:#57606a;font-size:13px}</style></head><body>";
H(end+1) = "<div class=""banner"">" + esc(banner) + "</div>";
H(end+1) = "<h1>MineGuard non-technical survey report (SIMULATION)</h1>";
H(end+1) = "<p class=""note"">Generated " + esc(string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm'))) + ...
    ". " + esc(mgv22.wording().scope) + "</p>";

H(end+1) = "<h2>Mission brief</h2>";
if isempty(R.brief), H(end+1) = "<p>n/a</p>"; else, H(end+1) = "<ul><li>" + strjoin(esc(R.brief), "</li><li>") + "</li></ul>"; end
H(end+1) = "<table><tr><th>Item</th><th>Value</th></tr>";
H(end+1) = row(["Survey area (local E/N m)", polyText(R.area_polygon)]);
if size(R.area_polygon, 1) >= 3
    H(end+1) = row(["Survey area size", sprintf('%.0f m² (%.2f ha)', polyarea(R.area_polygon(:, 1), R.area_polygon(:, 2)), ...
        polyarea(R.area_polygon(:, 1), R.area_polygon(:, 2)) / 1e4)]);
end
H(end+1) = row(["Take-off (local E/N m)", polyText(R.takeoff)]);
cov = "n/a"; if isfinite(R.coverage), cov = sprintf('%.1f %%', 100 * R.coverage); end
H(end+1) = row(["Coverage of the area", cov]);
H(end+1) = row(["Virtual origin", originText(R.origin) + " (fictitious, VIRTUAL)"]);
H(end+1) = row(["Suspected anomalies", string(numel(E.east_m))]);
H(end+1) = row(["Candidate SHAs", string(height(R.sha))]);
H(end+1) = "</table>";
if imgTag ~= "", H(end+1) = imgTag; end

H(end+1) = "<h2>Method</h2><ul>";
H(end+1) = "<li>A simulated drone flew a lawn-mower survey over the area with simulated RGB, thermal and LiDAR sensors.</li>";
H(end+1) = "<li>The detector reports suspected anomalies (indirect evidence) with a model score; the simulator's hidden reference layout is never used or shown.</li>";
H(end+1) = "<li>Suspected anomalies within the link radius were grouped by single linkage; each group is drawn as a buffered convex hull " + ...
    "and labelled a candidate SHA recommended for technical survey. A lone event becomes a small circle only if its score is at least 0.9.</li>";
H(end+1) = "<li>" + esc(geoNote) + "</li></ul>";

H(end+1) = "<h2>Limitations</h2><ul>";
H(end+1) = "<li>Simulation only. No real sensor data, no real field, no verified detection capability.</li>";
H(end+1) = "<li>A suspected anomaly is indirect evidence, not a verified mine. A candidate SHA only recommends technical survey; " + ...
    "it does not release land, and an empty area does not mean the ground is free of hazards.</li>";
H(end+1) = "<li>" + esc(mgv22.wording().no_detection) + "</li>";
H(end+1) = "<li>Coordinates are VIRTUAL (fictitious origin); MGRS is shown only when the grid-reference function is available.</li></ul>";

if ~isempty(R.stats)
    H(end+1) = "<h2>Statistics</h2><ul><li>" + strjoin(esc(R.stats), "</li><li>") + "</li></ul>";
end

H(end+1) = "<h2>Candidate SHAs</h2>";
if height(R.sha) == 0
    H(end+1) = "<p>No candidate SHA in this simulated run.</p>";
else
    H(end+1) = "<table>" + row(["ID", "Events", "Mean score", "Max score", "Area (m²)", "Centroid E (m)", "Centroid N (m)", "Label"], "th");
    for k = 1:height(R.sha)
        H(end+1) = row([R.sha.id(k), R.sha.n_events(k), num(R.sha.mean_score(k), 2), num(R.sha.max_score(k), 2), ...
            num(R.sha.area_m2(k), 1), num(R.sha.centroid_xy(k, 1), 1), num(R.sha.centroid_xy(k, 2), 1), R.sha.label(k)]); %#ok<AGROW>
    end
    H(end) = H(end) + "</table>";
end

H(end+1) = "<h2>Suspected anomalies (SIMULATION, VIRTUAL coordinates)</h2>";
if isempty(E.east_m)
    H(end+1) = "<p>" + esc(mgv22.wording().no_detection) + "</p>";
else
    H(end+1) = "<table>" + row(["Label", "Event", "E (m)", "N (m)", "Score", "Uncertainty (m)", "Basis", ...
        "VIRTUAL lat", "VIRTUAL lon", "VIRTUAL MGRS"], "th");
    for k = 1:numel(E.east_m)
        H(end+1) = row(["VIRTUAL SIMULATION", E.event_id(k), num(E.east_m(k), 2), num(E.north_m(k), 2), ...
            num(E.model_score(k), 3), num(E.uncertainty_m(k), 2), E.detection_basis(k), latlonCell(lla, k, 1, ok), ...
            latlonCell(lla, k, 2, ok), mgrs(k)]); %#ok<AGROW>
    end
    H(end) = H(end) + "</table>";
end
H(end+1) = "<p class=""note"">" + esc(mgv22.wording().suspected) + "</p></body></html>";
h = strjoin(H, newline);
end

% ---------------------------------------------------------------- helpers

function r = row(cells, tag)
if nargin < 2, tag = "td"; end
r = "<tr><" + tag + ">" + strjoin(esc(string(cells)), "</" + tag + "><" + tag + ">") + "</" + tag + "></tr>";
end

function s = esc(s)
s = replace(string(s), ["&", "<", ">", """"], ["&amp;", "&lt;", "&gt;", "&quot;"]);
end

function s = num(v, d)
if ~isfinite(v), s = "n/a"; else, s = string(sprintf(['%.' num2str(d) 'f'], v)); end
end

function s = latlonCell(lla, k, c, ok)
if ok, s = string(sprintf('%.7f', lla(k, c))); else, s = "n/a"; end
end

function s = csvCell(v)
s = string(v);
if contains(s, [",", """", newline]), s = """" + replace(s, """", """""") + """"; end
end

function s = polyText(P)
if isempty(P), s = "n/a"; return; end
s = strjoin(compose("(%.1f, %.1f)", P(:, 1), P(:, 2)), " ");
end

function s = originText(o)
o = double(o(:)');
s = string(sprintf('[%.6f, %.6f, %.1f]', o(1), o(2), o(3)));
end

function writeText(file, lines)
fid = fopen(file, 'w', 'n', 'UTF-8');
if fid < 0, error('mgv22:defence:WriteFailed', 'Cannot write %s.', file); end
c = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', strjoin(string(lines), newline));
end

function p = absPath(p)
old = cd(p); c = onCleanup(@() cd(old)); p = pwd;
end

function root = repoRoot(folder)
% walk up looking for .git (a folder, or a file in a git worktree)
root = ''; d = folder;
while true
    if isfolder(fullfile(d, '.git')) || isfile(fullfile(d, '.git')), root = d; return; end
    up = fileparts(d);
    if strcmp(up, d) || isempty(up), return; end
    d = up;
end
end
