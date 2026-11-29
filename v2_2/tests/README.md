# V2.2 tests (`v2_2/tests`)

MATLAB function-based tests. Each suite adds the paths it needs (`v2/matlab`, `v2/enhancements`, `v2_1/matlab`, `v2_2/matlab`) with `PathFixture` and opens hidden windows. GitHub CI does **not** run MATLAB; run the tests on a licensed MATLAB R2026b machine and record the result in the task's evidence file.

## Run

From the repository root:

```matlab
results = runtests('v2_2/tests');            % all V2.2 suites
table(results)                                % pass/fail per test
runtests('v2_2/tests/testV22World3D.m')       % one suite
runtests({'v2_1/tests','v2_2/tests'})         % V2.1 + V2.2 regression (as in the V22-T6/T14 evidence)
```

Code check on a changed file: `checkcode('v2_2/matlab/mgv22MissionWorld3D.m')` (expect 0 messages).

## Suites

| Suite | Covers | Task |
|---|---|---|
| `testV22Geo` | WGS84 <-> ENU conversion (pure maths) | V22-T4 |
| `testV22SatellitePreview` | site file, credits/status, satellite preview window | V22-T4 |
| `testV22MissionOverlay` | VIRTUAL route and drone overlay on the preview | V22-T5 |
| `testV22CutFillMath`, `testV22CutFill` | outline, clipping, plane fit, volumes, profile; cut/fill view | V22-T9 |
| `testV22EvaluationStats` | Clopper-Pearson and Poisson intervals, detection curve | V22-T10 |
| `testV22Wording` | standard wording; no forbidden result words in user-visible text | V22-T10 |
| `testV22FieldPlan`, `testV22FieldRun`, `testV22FieldSurvey` | drawn field to survey plan, headless survey, field-survey window | V22-T11 |
| `testV22Relief`, `testV22ReliefFeatures`, `testV22ReliefRecovery` | relief-anomaly layer, synthetic features, recovery on realistic terrain | V22-T12 |
| `testV22SatelliteTab` | BITM VIEWS in V2.1 mission control, offline fallback | V22-T6 |
| `testV22World3D` | 3D mission world: planning, short real flight, suspected marks, truth hidden until evaluation | V22-T13/T14 |

Some suites fly a short simulated mission and take a minute or more. A test that was not run is recorded as NOT RUN, never PASS.
