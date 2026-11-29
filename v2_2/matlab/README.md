# V2.2 MATLAB code (`v2_2/matlab`)

SIMULATION only. Every mark is a **suspected anomaly** from simulated sensors over a VIRTUAL field; the route over the BITM campus is virtual and no detection capability is shown ([V22-T10](../docs/V22_T10_EVALUATION_AND_WORDING.md)).

## Setup

From the repository root in MATLAB R2026b (UAV Toolbox required):

```matlab
mineguard_setup;   % adds matlab/, v2/matlab, v2/enhancements, v2_1/matlab and v2_2/matlab to the path
```

## Entry points

| Command | What opens | Task |
|---|---|---|
| `app = mgv22MissionWorld3D();` | 3D Mission World: draw the survey area, place take-off, set the flight grid, fly with live simulated sensors, suspected-anomaly map and evaluation. Options: `Preset=`, `Speed="1x"`/`"2x"`/`"Max"`, `RenderEvery=` | V22-T13/T14 |
| `v = mgv22FieldSurvey();` | Draw any field on the BITM satellite view and fly a simulated survey of it | V22-T11 |
| `v = mgv22CutFillMap();` | Cut/fill and relief map on a SIMULATED LiDAR survey placed at BITM (`DemoFeatures=true` adds synthetic craters and a trench) | V22-T9/T12 |
| `mgv21MissionControl` | V2.1 mission control; its **BITM VIEWS (V2.2, OPTIONAL)** section opens the satellite view, field survey, cut/fill, relief map and 3D mission world | V22-T6 |

## Packages (`+mgv22`)

| Package | Content |
|---|---|
| `+world3d` | `MissionWorld3D` (3D mission world app) |
| `+sat` | `SatellitePreview`, `MissionOverlay` (VIRTUAL route on the basemap), `basemapSource` |
| `+field` | `FieldSurveyView`, `surveyPlan`, `runSurvey` |
| `+cutfill` | `CutFillView`, plane fit, clipping, volumes, profile, survey surface |
| `+relief` | local trend, relief anomaly, feature finding, synthetic features, simulated soil movement |
| `+evaluation` | `clopperPearson`, `falseAlarmRate`, `detectionCurve` |
| `+geo` | `enuToWgs84`, `wgs84ToEnu` |
| `+ui` | `SiteViews` (BITM VIEWS buttons in V2.1 mission control) |
| `siteConfig.m`, `wording.m` | BITM site settings and the standard result wording |

No map tiles or screenshots are committed ([V22-T3](../docs/V22_T3_MAP_SOURCE_AND_LOCATION.md)). Tests: [../tests/README.md](../tests/README.md).
