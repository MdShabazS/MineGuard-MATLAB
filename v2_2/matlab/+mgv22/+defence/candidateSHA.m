function S = candidateSHA(ev, opts)
%CANDIDATESHA Group public suspected events into candidate SHA polygons (V22-T16).
%   S = mgv22.defence.candidateSHA(ev)
%   S = mgv22.defence.candidateSHA(ev, LinkRadiusM=6, MinEvents=2, BufferM=2.5, MinScore=0, AreaPolygon=P)
%
%   ev    struct array of PUBLIC suspected events with fields x_est_m, y_est_m, model_score
%         (local ENU metres). Only these three fields are read; nothing else (and never truth).
%   opts  LinkRadiusM  single-linkage distance: events closer than this join one group (default 6 m)
%         MinEvents    a group needs at least this many events to become a polygon (default 2)
%         BufferM      buffer around the events when building the polygon (default 2.5 m)
%         MinScore     events with a lower model_score are ignored (default 0)
%         AreaPolygon  optional N-by-2 survey polygon; only events inside (or on the edge) are used
%
%   Method: pairwise distances, adjacency within LinkRadiusM, connected components (graph/conncomp),
%   then the convex hull of circles of radius BufferM sampled around each event (a buffered hull).
%   A group smaller than MinEvents becomes a small circular area only when its best score >= 0.9
%   (for a lone event: a circle of radius BufferM); other small groups are ignored.
%
%   S  table, one row per candidate SHA, ordered by n_events then max_score (both descending):
%      id ("SHA-01"), n_events, mean_score, max_score, area_m2, centroid_xy (1x2), polygon (cell, K-by-2
%      closed ring), event_index (cell, indices into ev), label.
%
%   Basis: IMAS 07.11 / NTS - indirect evidence can only suggest a SUSPECTED hazardous area that is
%   recommended for technical survey. Simulation only; base MATLAB.
arguments
    ev struct
    opts.LinkRadiusM (1,1) double {mustBePositive, mustBeFinite} = 6
    opts.MinEvents (1,1) double {mustBeInteger, mustBePositive} = 2
    opts.BufferM (1,1) double {mustBePositive, mustBeFinite} = 2.5
    opts.MinScore (1,1) double {mustBeFinite} = 0
    opts.AreaPolygon double = zeros(0, 2)
end
label = "CANDIDATE SHA — recommended for technical survey (SIMULATION, indirect evidence)";
S = emptyTable();
if isempty(ev), return; end
need = ["x_est_m", "y_est_m", "model_score"];
missing = need(~isfield(ev, need));
if ~isempty(missing)
    error('mgv22:defence:BadEvents', 'Events need fields x_est_m, y_est_m and model_score (missing: %s).', strjoin(missing, ', '));
end
x = double([ev.x_est_m]'); y = double([ev.y_est_m]'); s = double([ev.model_score]');
if numel(x) ~= numel(ev) || numel(y) ~= numel(ev) || numel(s) ~= numel(ev)
    error('mgv22:defence:BadEvents', 'Each event needs scalar x_est_m, y_est_m and model_score.');
end
keep = isfinite(x) & isfinite(y) & isfinite(s) & s >= opts.MinScore;
P = opts.AreaPolygon;
if ~isempty(P)
    if size(P, 2) ~= 2 || size(P, 1) < 3 || any(~isfinite(P(:)))
        error('mgv22:defence:BadArea', 'AreaPolygon must be a finite N-by-2 polygon with at least 3 vertices.');
    end
    keep = keep & inpolygon(x, y, P(:, 1), P(:, 2));
end
idx = find(keep);
if isempty(idx), return; end
xk = x(idx); yk = y(idx); sk = s(idx);

% single linkage: connected components of the "within LinkRadiusM" graph
D = hypot(xk - xk', yk - yk');
A = D <= opts.LinkRadiusM;
A(1:numel(xk)+1:end) = false;
bins = conncomp(graph(A));

rows = cell(0, 1);
for b = 1:max(bins)
    m = find(bins == b);
    n = numel(m);
    if n < opts.MinEvents && max(sk(m)) < 0.9, continue; end
    ring = bufferedHull(xk(m), yk(m), opts.BufferM);
    [cx, cy, a] = ringCentroid(ring);
    rows{end+1, 1} = {n, mean(sk(m)), max(sk(m)), a, [cx cy], {ring}, {idx(m)'}}; %#ok<AGROW>
end
if isempty(rows), return; end
R = vertcat(rows{:});
n_events = cell2mat(R(:, 1)); mean_score = cell2mat(R(:, 2)); max_score = cell2mat(R(:, 3));
area_m2 = cell2mat(R(:, 4)); centroid_xy = vertcat(R{:, 5});
polygon = vertcat(R{:, 6}); event_index = vertcat(R{:, 7});
[~, order] = sortrows([n_events max_score], [-1 -2]);
k = numel(order);
id = compose("SHA-%02d", (1:k)');
S = table(id, n_events(order), mean_score(order), max_score(order), area_m2(order), centroid_xy(order, :), ...
    polygon(order), event_index(order), repmat(label, k, 1), 'VariableNames', ...
    ["id", "n_events", "mean_score", "max_score", "area_m2", "centroid_xy", "polygon", "event_index", "label"]);
end

function S = emptyTable()
S = table(strings(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 1), zeros(0, 2), cell(0, 1), cell(0, 1), ...
    strings(0, 1), 'VariableNames', ["id", "n_events", "mean_score", "max_score", "area_m2", "centroid_xy", ...
    "polygon", "event_index", "label"]);
end

function ring = bufferedHull(x, y, r)
% convex hull of circles of radius r sampled around each point; closed counter-clockwise ring
t = linspace(0, 2*pi, 33)'; t(end) = [];
px = x(:)' + r * cos(t); py = y(:)' + r * sin(t);
px = px(:); py = py(:);
h = convhull(px, py);
ring = [px(h) py(h)];
end

function [cx, cy, a] = ringCentroid(ring)
xr = ring(:, 1); yr = ring(:, 2);
xs = circshift(xr, -1); ys = circshift(yr, -1);
c = xr .* ys - xs .* yr;
a2 = sum(c);
a = abs(a2) / 2;
cx = sum((xr + xs) .* c) / (3 * a2);
cy = sum((yr + ys) .* c) / (3 * a2);
end
