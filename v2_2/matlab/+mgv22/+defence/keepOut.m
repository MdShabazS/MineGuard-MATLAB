function K = keepOut(routeXY, zones)
%KEEPOUT Check a planned route against keep-out zones (V22-T15), base MATLAB.
%   K = mgv22.defence.keepOut(routeXY, zones)
%   routeXY  N-by-2 ENU route vertices in flight order (metres)
%   zones    cell array of M-by-2 ENU polygons (M >= 3), or one M-by-2 matrix
%   K fields: any_conflict (logical), conflict (1-by-Z logical, per zone), first_point (1-by-2 first point along
%   the route that touches or enters a zone, [] if none), first_zone (index, 0 if none), sim_label.
%   A conflict is a route vertex inside or on a zone (inpolygon) or a route segment crossing a zone edge.
%   A plan with any_conflict = true must be refused by the caller.
arguments
    routeXY (:,2) double {mustBeFinite}
    zones
end
if ~iscell(zones), zones = {zones}; end
nz = numel(zones);
for z = 1:nz
    P = zones{z};
    if ~(isnumeric(P) && size(P, 2) == 2 && size(P, 1) >= 3 && all(isfinite(P), 'all'))
        error('mgv22:InvalidKeepOut', 'Keep-out zone %d must be an M-by-2 finite polygon with M >= 3.', z);
    end
end
conflict = false(1, nz);
bestS = Inf; firstPt = []; firstZone = 0;
nr = size(routeXY, 1);
for z = 1:nz
    P = double(zones{z});
    [in, on] = inpolygon(routeXY(:,1), routeXY(:,2), P(:,1), P(:,2));
    inside = in | on;
    Q = [P; P(1,:)];
    for k = 1:nr
        if inside(k)                                   % vertex k is in the zone: position k-1 along the route
            conflict(z) = true;
            if k - 1 < bestS, bestS = k - 1; firstPt = routeXY(k,:); firstZone = z; end
            break
        end
        if k == nr, break; end
        A = routeXY(k,:); B = routeXY(k+1,:);
        tBest = Inf;
        for j = 1:size(P, 1)
            t = segHit(A, B, Q(j,:), Q(j+1,:));
            if t < tBest, tBest = t; end
        end
        if isfinite(tBest)
            conflict(z) = true;
            s = (k - 1) + tBest;
            if s < bestS, bestS = s; firstPt = A + tBest * (B - A); firstZone = z; end
            break
        end
    end
end
K = struct('any_conflict', any(conflict), 'conflict', conflict, 'first_point', firstPt, ...
    'first_zone', firstZone, 'sim_label', "SIMULATION planning constraint (keep-out zones)");
end

function t = segHit(A, B, C, D)
% parameter t in [0,1] along AB where it meets segment CD, Inf if they do not meet
r = B - A; s = D - C; den = r(1)*s(2) - r(2)*s(1);
q = C - A;
if abs(den) < 1e-12
    t = Inf;
    if abs(q(1)*r(2) - q(2)*r(1)) > 1e-9, return; end    % parallel, not collinear
    rr = dot(r, r);
    if rr == 0, return; end
    t0 = dot(q, r) / rr; t1 = dot(D - A, r) / rr;
    lo = max(0, min(t0, t1)); hi = min(1, max(t0, t1));
    if lo <= hi, t = lo; end
    return
end
t = (q(1)*s(2) - q(2)*s(1)) / den;
u = (q(1)*r(2) - q(2)*r(1)) / den;
if t < 0 || t > 1 || u < 0 || u > 1, t = Inf; end
end
