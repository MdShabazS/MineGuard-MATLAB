function G = gridRef(lat, lon)
%GRIDREF WGS84 latitude/longitude to UTM and MGRS grid references (V22-T15), base MATLAB.
%   G = mgv22.defence.gridRef(lat, lon)
%   lat, lon   vectors of the same length, degrees (WGS84). Latitude 80S..84N, longitude -180..180.
%   G          struct with column fields (one row per point):
%              lat, lon        degrees
%              zone            UTM zone number (Norway 32V and Svalbard 31X..37X exceptions applied)
%              band            latitude band letter C..X (I and O excluded)
%              hemisphere      "N" or "S"
%              easting, northing  metres (false easting 500 000 m, southern false northing 10 000 000 m)
%              utm_text        e.g. "43P 669842 E 1677456 N"
%              mgrs            10-digit (1 m) MGRS, e.g. "43P FT 69842 77456"
%              latlon_text     e.g. "15.16820° N, 76.85040° E"
%              sim_label           "VIRTUAL (simulation origin)" on every output
%   Transverse Mercator by the Krüger n-series to n^4 (sub-millimetre inside a zone, far below the 1 m
%   requirement). MGRS 100 km squares use the standard AA lettering (column set by zone mod 6 / row offset
%   for even zones). Points outside 80S..84N throw mgv22:GridRefOutOfRange.
%   These references describe a SIMULATION origin placed for presentation only, never a surveyed point.
arguments
    lat (:,1) double {mustBeFinite}
    lon (:,1) double {mustBeFinite}
end
if numel(lat) ~= numel(lon)
    error('mgv22:GridRefSize', 'lat and lon must have the same number of elements.');
end
if any(lat < -80 | lat > 84)
    error('mgv22:GridRefOutOfRange', 'UTM/MGRS covers latitude 80S..84N only (polar UPS is not supported).');
end
if any(lon < -180 | lon > 180)
    error('mgv22:GridRefOutOfRange', 'Longitude must be within -180..180 degrees.');
end
bands = 'CDEFGHJKLMNPQRSTUVWX';
bi = min(floor((lat + 80) / 8) + 1, 20);      % X spans 72..84N
band = string(bands(bi)');
zone = floor((lon + 180) / 6) + 1;
zone(zone > 60) = 60;
% Norway / Svalbard exceptions (standard UTM/MGRS)
zone(band == "V" & lon >= 3 & lon < 12) = 32;
sv = band == "X";
zone(sv & lon >= 0 & lon < 9) = 31;
zone(sv & lon >= 9 & lon < 21) = 33;
zone(sv & lon >= 21 & lon < 33) = 35;
zone(sv & lon >= 33 & lon < 42) = 37;

lon0 = (zone - 1) * 6 - 180 + 3;
[E, N] = tmForward(lat, lon - lon0);
hemi = repmat("N", numel(lat), 1);
s = lat < 0;
hemi(s) = "S";
N(s) = N(s) + 10e6;

mgrs = strings(numel(lat), 1);
utmText = strings(numel(lat), 1);
llText = strings(numel(lat), 1);
for k = 1:numel(lat)
    mgrs(k) = sprintf('%d%s %s %05d %05d', zone(k), band(k), square100k(zone(k), E(k), N(k)), ...
        mod(floor(E(k)), 100000), mod(floor(N(k)), 100000));
    utmText(k) = sprintf('%d%s %.0f E %.0f N', zone(k), band(k), floor(E(k)), floor(N(k)));
    llText(k) = latlonText(lat(k), lon(k));
end
G = struct('lat', lat, 'lon', lon, 'zone', zone, 'band', band, 'hemisphere', hemi, ...
    'easting', E, 'northing', N, 'utm_text', utmText, 'mgrs', mgrs, 'latlon_text', llText, ...
    'sim_label', "VIRTUAL (simulation origin)");
end

function [E, N] = tmForward(latDeg, dlonDeg)
% Krüger series (Karney 2011, eq. 7-9), WGS84, k0 = 0.9996, false easting 500 km.
a = 6378137; f = 1 / 298.257223563; k0 = 0.9996;
n = f / (2 - f);
e = sqrt(f * (2 - f));
A = a / (1 + n) * (1 + n^2/4 + n^4/64);
al = [n/2 - 2*n^2/3 + 5*n^3/16 + 41*n^4/180, ...
      13*n^2/48 - 3*n^3/5 + 557*n^4/1440, ...
      61*n^3/240 - 103*n^4/140, ...
      49561*n^4/161280];
phi = deg2rad(latDeg); lam = deg2rad(dlonDeg);
t = sinh(atanh(sin(phi)) - e * atanh(e * sin(phi)));
xi = atan2(t, cos(lam));
eta = atanh(sin(lam) ./ sqrt(1 + t.^2));
x = eta; y = xi;
for j = 1:4
    x = x + al(j) * cos(2*j*xi) .* sinh(2*j*eta);
    y = y + al(j) * sin(2*j*xi) .* cosh(2*j*eta);
end
E = 500000 + k0 * A * x;
N = k0 * A * y;
end

function sq = square100k(zone, E, N)
% Standard (AA) MGRS 100 km lettering.
set6 = mod(zone - 1, 6) + 1;
colSets = {'ABCDEFGH', 'JKLMNPQR', 'STUVWXYZ'};
cols = colSets{mod(set6 - 1, 3) + 1};
rows = 'ABCDEFGHJKLMNPQRSTUV';
c = floor(E / 100000);                     % 1..8 inside a zone
c = min(max(c, 1), 8);
r = mod(floor(N / 100000), 20);
if mod(set6, 2) == 0, r = mod(r + 5, 20); end
sq = [cols(c) rows(r + 1)];
end

function s = latlonText(lat, lon)
ns = 'N'; if lat < 0, ns = 'S'; end
ew = 'E'; if lon < 0, ew = 'W'; end
s = sprintf('%.5f%s %s, %.5f%s %s', abs(lat), char(176), ns, abs(lon), char(176), ew);
end
