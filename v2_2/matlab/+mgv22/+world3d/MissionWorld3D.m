classdef MissionWorld3D < handle
    %MISSIONWORLD3D 3D mission world: plan the route, take off, watch the simulated sensors scan (V22-T13). SIMULATION ONLY.
    %   app = mgv22.world3d.MissionWorld3D()
    %   app = mgv22.world3d.MissionWorld3D(Preset="TRAINING_FIELD_A", Visible="on", RenderEvery=4, Speed="1x")
    %
    %   PLAN    click the terrain to set the take-off point ("Set take-off") and the field corners ("Draw field",
    %           then "Finish"); set altitude, line spacing, heading, speed and the number of synthetic targets;
    %           "Plan route" validates it (mgv21.scenario.validateSurvey) and draws the route in 3D.
    %   FLY     "LOCK & TAKE OFF" locks PRIVATE random synthetic targets (mgv21.placement.lockScenario) and runs the
    %           real V2 pipeline: MissionEngine -> SensorSystem (private surface features) -> frozen AnomalyDetector.
    %           Live: RGB image, thermal image, LiDAR range image, camera frustum and footprints on the terrain,
    %           accumulated LiDAR point cloud, RGB coverage, telemetry and HUD; 3D quadcopter posed from the engine.
    %   RESULT  suspected anomalies as 3D marks ("SUSPECTED anomaly (SIMULATION)"). The "Evaluation" box reveals the
    %           synthetic targets and the T10 statistics; before that the truth is never drawn.
    %   Scriptable for tests: setTakeoff(xy), addCorner(xy), finishField(), setGrid(...), plan(), fly(MaxTicks=n),
    %   setCamera(mode), setEvaluation(tf), results(). The world is VIRTUAL (no real imagery or elevation).

    properties (SetAccess = private)
        Figure = []; Axes3D = []; AxRGB = []; AxThermal = []; AxLidar = []
        Controls = struct(); Banner = []; StatusText = []; TelemetryText = []; ResultText = []; Hud = []
        Preset = "TRAINING_FIELD_A"; World = []; Pub = []; Report = []; Survey = []
        Phase (1,1) string = "PLAN"           % PLAN | PLANNED | FLYING | DONE
        TakeoffXY = zeros(0, 2); Corners = zeros(0, 2)
        Terrain = []; Drone = []; Pad = []; FieldLine = []; CornerMarks = []; RouteLine = []; RouteCurtain = []
        Frustum = []; FootRGB = []; FootThermal = []; Cloud = []; Scan = []; Coverage = gobjects(0); Marks = gobjects(0)
        TruthMarks = gobjects(0); ImRGB = []; ImThermal = []; ImLidar = []
        Events = []                            % public suspected events (last read)
        ShownMarks = 0                         % suspected marks passing the display filter
        Ticks = 0; CoverageFraction = 0; CloudPoints = 0; LastTimings = struct()
        Evaluation = []                        % PRIVATE statistics, filled after the run; shown only with Evaluation on
        Camera (1,1) string = "Orbit"
        DroneScale = 6                          % the quadcopter is drawn 6x its size so it is visible over the field
    end
    properties (Access = private)
        Priv = []; Eng = []; Sys = []; Det = []
        PickMode = ""; Stop = false; Paused = false; Speed = "1x"; RenderEvery = 4
        LidarBuf = zeros(0, 3); LidarSeq = uint64(0)
        CovGrid = struct(); CovCount = 0
    end
    properties (Constant)
        BannerText = "VIRTUAL 3D MISSION WORLD — SIMULATED DRONE AND SENSORS — suspected anomalies are indirect evidence, NOT verified mines — not for operational use"
    end

    methods
        function obj = MissionWorld3D(opts)
            arguments
                opts.Preset (1,1) string = "TRAINING_FIELD_A"
                opts.Visible (1,1) string {mustBeMember(opts.Visible, ["on","off"])} = "on"
                opts.RenderEvery (1,1) double {mustBeInteger, mustBePositive} = 4
                opts.Speed (1,1) string {mustBeMember(opts.Speed, ["1x","2x","Max"])} = "1x"
            end
            obj.Preset = opts.Preset; obj.RenderEvery = opts.RenderEvery; obj.Speed = opts.Speed;
            s0 = mgv21.scenario.defaultSurvey(obj.Preset);
            pub0 = mgv21.scenario.buildPublicMission(obj.Preset, s0);
            obj.World = mgv21.scenario.buildWorld(pub0);
            obj.Survey = s0;
            obj.buildUi(opts.Visible);
            obj.drawWorld();
            obj.TakeoffXY = double(s0.home_enu_m(:)'); obj.Corners = double(s0.polygon_enu_m);
            obj.drawPlanMarks();
            obj.status("Plan: set the take-off point and the field corners on the terrain (or keep the default), set the grid, then Plan route.");
        end

        % ------------------------------------------------------------------ plan
        function setTakeoff(obj, xy)
            obj.requirePlanning();
            obj.TakeoffXY = double(xy(1:2)); obj.invalidatePlan(); obj.drawPlanMarks();
            obj.status(sprintf("Take-off set at E %.1f m, N %.1f m. ", xy(1), xy(2)) + "Now draw the field or Plan route.");
        end

        function startField(obj)
            obj.requirePlanning();
            obj.Corners = zeros(0, 2); obj.invalidatePlan(); obj.drawPlanMarks(); obj.setPick("corner");
            obj.status("Click the field corners on the terrain (3 to 12, in order around the field), then press Finish.");
        end

        function addCorner(obj, xy)
            obj.requirePlanning();
            if size(obj.Corners, 1) >= 12, obj.status("At most 12 corners. Press Finish.", true); return; end
            obj.Corners(end+1, :) = double(xy(1:2)); obj.drawPlanMarks();
            obj.status(sprintf("%d corner(s). Keep clicking, then Finish.", size(obj.Corners, 1)));
        end

        function finishField(obj)
            obj.setPick("");
            if size(obj.Corners, 1) < 3, obj.status("A field needs at least 3 corners.", true); return; end
            obj.drawPlanMarks(); obj.status(sprintf("Field with %d corners. Set the grid, then Plan route.", size(obj.Corners, 1)));
        end

        function setGrid(obj, opts)
            arguments
                obj
                opts.Altitude double = []
                opts.Spacing double = []
                opts.Heading double = []
                opts.Speed double = []
                opts.Targets double = []
                opts.Seed double = []
            end
            C = obj.Controls; map = struct('Altitude', 'alt', 'Spacing', 'spacing', 'Heading', 'heading', 'Speed', 'speed', 'Targets', 'targets', 'Seed', 'seed');
            for f = string(fieldnames(opts))'
                if ~isempty(opts.(f)), C.(map.(f)).Value = opts.(f); end
            end
            obj.invalidatePlan();
        end

        function rep = plan(obj)
            %PLAN Validate the operator's survey with the V2.1 rules and draw the route in 3D.
            obj.requirePlanning(); obj.setPick("");
            C = obj.Controls;
            s = obj.Survey; s.boundary_kind = "POLYGON"; s.polygon_enu_m = obj.Corners; s.home_enu_m = obj.TakeoffXY;
            s.alt_agl_m = C.alt.Value; s.line_spacing_m = C.spacing.Value; s.heading_deg = C.heading.Value; s.speed_mps = C.speed.Value;
            try
                [s, rep] = mgv21.scenario.validateSurvey(s, obj.Preset, obj.World);
                obj.Pub = mgv21.scenario.buildPublicMission(obj.Preset, s);
            catch err
                obj.invalidatePlan();
                obj.status("Route refused: " + string(err.message), true);
                rethrow(err);
            end
            obj.Survey = s; obj.Report = rep; obj.Corners = double(s.polygon_enu_m); obj.Phase = "PLANNED";
            obj.drawPlanMarks(); obj.drawRoute();
            obj.Controls.fly.Enable = "on";
            obj.status(sprintf("Route planned: %d lines, %.0f m of survey path, about %.0f s of flight, field %.0f m². Press LOCK & TAKE OFF.", ...
                rep.n_lines, rep.survey_length_m, rep.est_flight_s, rep.area_m2));
        end

        % ------------------------------------------------------------------ fly
        function fly(obj, opts)
            %FLY Lock private synthetic targets and fly the real V2 pipeline, drawing the live sensor data.
            arguments
                obj
                opts.MaxTicks (1,1) double {mustBePositive} = inf
                opts.AutoChase (1,1) logical = true
            end
            if obj.Phase ~= "PLANNED", error('mgv22:NotPlanned', 'Plan a valid route before take-off.'); end
            C = obj.Controls; pub = obj.Pub; w = obj.World;
            n = round(C.targets.Value);
            if n == 0
                spec = mgv21.placement.defaultPlacement("NONE");
            else
                spec = mgv21.placement.defaultPlacement("RANDOM"); spec.count = n; spec.seed = round(C.seed.Value); spec.visible_fraction = 0.75;
            end
            obj.Priv = mgv21.placement.lockScenario(spec, pub, w);          % PRIVATE: never drawn before evaluation
            env = mgv2.sensors.defaultEnvironment(pub.environment_mode);
            obj.Eng = mgv2.engine.MissionEngine(pub.mission, mgv2.scene.terrainProvider(w));
            obj.Sys = mgv2.sensors.SensorSystem(w, pub.mission, Environment=env, SurfaceFeatures=obj.Priv.surface_features);
            obj.Det = mgv2.detect.AnomalyDetector(w, pub.mission); obj.Det.attach(obj.Sys);
            obj.Sys.attach(obj.Eng);
            obj.resetFlightGraphics();
            obj.Phase = "FLYING"; obj.Stop = false; obj.Paused = false; obj.setFlyingControls(true);
            obj.status("LOCKED: synthetic targets are hidden. Taking off… (simulated sensors live)");
            if opts.AutoChase, obj.setCamera("Chase"); end
            eng = obj.Eng; eng.start(); t0 = tic; sim0 = eng.time();
            while ~obj.Stop && eng.TickId < opts.MaxTicks && isvalid(obj) && obj.isOpen()
                if obj.Paused, drawnow; pause(0.05); t0 = tic; sim0 = eng.time(); continue; end
                if ~eng.step(), break; end
                if mod(eng.TickId, obj.RenderEvery) == 0
                    obj.render(false);
                    if obj.Speed ~= "Max"
                        rate = 1 + (obj.Speed == "2x");
                        lag = (eng.time() - sim0) / rate - toc(t0);
                        if lag > 0, pause(lag); end
                    end
                end
            end
            if ~isvalid(obj) || ~obj.isOpen(), return; end
            if ~eng.isTerminal(), eng.abort("stopped from the 3D mission world", "OPERATOR_ABORT"); end
            obj.render(true);
            obj.finish();
        end

        function pauseResume(obj)
            if obj.Phase ~= "FLYING", return; end
            obj.Paused = ~obj.Paused;
            obj.Controls.pause.Text = char(string(ifelse(obj.Paused, "Resume", "Pause")));
            obj.status(ifelse(obj.Paused, "Paused.", "Flying…"));
        end

        function abortFlight(obj)
            if obj.Phase == "FLYING", obj.Stop = true; end
        end

        function newPlan(obj)
            %NEWPLAN Back to planning, keeping the take-off point and the field.
            if obj.Phase == "FLYING", return; end
            obj.setEvaluation(false); obj.resetFlightGraphics(); obj.clearMarks();
            obj.Priv = []; obj.Eng = []; obj.Sys = []; obj.Det = []; obj.Events = []; obj.Evaluation = [];
            obj.Phase = "PLAN"; obj.setFlyingControls(false); obj.Controls.evaluation.Enable = "off"; obj.Controls.fly.Enable = "off";
            obj.ResultText.Text = 'Results appear after the flight.'; obj.drawPlanMarks();
            if ~isempty(obj.RouteLine) && isgraphics(obj.RouteLine), delete([obj.RouteLine obj.RouteCurtain]); end
            obj.RouteLine = []; obj.RouteCurtain = [];
            obj.status("Plan again: move the take-off or the field, change the grid, then Plan route.");
        end

        % ------------------------------------------------------------------ view and results
        function setCamera(obj, mode)
            mode = string(mode);
            if ~ismember(mode, ["Orbit", "Chase", "Top-down"]), error('mgv22:InvalidCamera', 'Camera must be Orbit, Chase or Top-down.'); end
            obj.Camera = mode; obj.Controls.camera.Value = char(mode);
            ax = obj.Axes3D;
            if mode == "Orbit"
                camva(ax, 'auto'); view(ax, -35, 30); axis(ax, obj.worldLimits());
            elseif mode == "Top-down"
                view(ax, 0, 90); axis(ax, obj.worldLimits());
            end
            if mode ~= "Orbit" && obj.Phase ~= "PLAN" && ~isempty(obj.Eng), obj.followCamera(obj.Eng.snapshot()); end
        end

        function setEvaluation(obj, tf)
            %SETEVALUATION Reveal (true) or hide the synthetic targets and the statistics. Only after the flight.
            h = obj.TruthMarks(isgraphics(obj.TruthMarks)); if ~isempty(h), delete(h); end
            obj.TruthMarks = gobjects(0);
            obj.Controls.evaluation.Value = logical(tf) && obj.Phase == "DONE";
            if ~(tf && obj.Phase == "DONE" && ~isempty(obj.Evaluation)), obj.updateResultText(false); return; end
            E = obj.Evaluation; T = E.targets; ax = obj.Axes3D;
            z = obj.zAt(T.x_east_m, T.y_north_m) + 0.15;
            obj.TruthMarks(1) = plot3(ax, T.x_east_m, T.y_north_m, z, 'x', 'MarkerSize', 14, 'LineWidth', 2.5, 'Color', [0.2 1 0.35], ...
                'DisplayName', 'SYNTHETIC target (evaluation only)', 'PickableParts', 'none');
            for k = 1:height(T)
                tag = "T" + k; if T.matched(k), tag = tag + " ✓"; end
                obj.TruthMarks(end+1) = text(ax, T.x_east_m(k), T.y_north_m(k), z(k) + 1.8, tag, 'Color', [0.2 1 0.35], ...
                    'FontWeight', 'bold', 'FontSize', 9, 'HorizontalAlignment', 'center', 'PickableParts', 'none');
            end
            obj.updateResultText(true);
        end

        function r = results(obj)
            ev = obj.Events; if isempty(ev), ev = struct('x_est_m', {}, 'y_est_m', {}, 'model_score', {}); end
            r = struct('phase', obj.Phase, 'ticks', obj.Ticks, 'suspected', numel(ev), 'coverage', obj.CoverageFraction, ...
                'cloud_points', obj.CloudPoints, 'events', ev, 'pub', obj.Pub, 'report', obj.Report, 'takeoff', obj.TakeoffXY, 'corners', obj.Corners);
        end

        function tf = isOpen(obj)
            tf = ~isempty(obj.Figure) && isvalid(obj.Figure);
        end

        function delete(obj)
            obj.Stop = true;
            if obj.isOpen(), delete(obj.Figure); end
            obj.Priv = [];
        end
    end

    methods (Access = private)
        % ------------------------------------------------------------------ UI
        function buildUi(obj, visible)
            bg = [0.08 0.10 0.13]; panel = [0.12 0.14 0.18]; fg = [0.93 0.96 0.98];
            fig = uifigure('Name', 'MineGuard — 3D mission world (SIMULATION ONLY)', 'Position', [40 40 1560 930], ...
                'Color', bg, 'Visible', 'off', 'Tag', 'mgv22_world3d');
            theme(fig, "dark");
            fig.CloseRequestFcn = @(~, ~) delete(obj);
            obj.Figure = fig;
            g = uigridlayout(fig, [2 1], 'RowHeight', {32, '1x'}, 'Padding', 6, 'RowSpacing', 6, 'BackgroundColor', bg);
            obj.Banner = uilabel(g, 'Text', obj.BannerText, 'FontWeight', 'bold', 'FontColor', 'w', ...
                'BackgroundColor', [0.45 0.08 0.08], 'HorizontalAlignment', 'center');
            body = uigridlayout(g, [1 2], 'ColumnWidth', {'1x', 480}, 'Padding', 0, 'ColumnSpacing', 6, 'BackgroundColor', bg);
            left = uigridlayout(body, [2 1], 'RowHeight', {'1x', 26}, 'Padding', 0, 'RowSpacing', 2, 'BackgroundColor', [0.50 0.68 0.88]);
            obj.Axes3D = uiaxes(left, 'Color', 'none', 'BackgroundColor', [0.50 0.68 0.88], 'XColor', fg, 'YColor', fg, 'ZColor', fg, 'Tag', 'world3d_axes');
            obj.StatusText = uilabel(left, 'Text', '', 'FontColor', [1 0.85 0.45], 'FontWeight', 'bold', 'BackgroundColor', bg);
            right = uigridlayout(body, [4 1], 'RowHeight', {300, '1x', 70, 104}, 'Padding', 0, 'RowSpacing', 6, 'BackgroundColor', bg);
            obj.buildControls(right, panel, fg);
            sens = uigridlayout(right, [2 2], 'Padding', 4, 'RowSpacing', 4, 'ColumnSpacing', 4, 'BackgroundColor', panel);
            obj.AxRGB = obj.sensorAxes(sens, 'Simulated RGB camera (nadir)', fg);
            obj.AxThermal = obj.sensorAxes(sens, 'Simulated thermal (LWIR, K)', fg);
            obj.AxLidar = obj.sensorAxes(sens, 'Simulated LiDAR range image (m)', fg);
            info = uigridlayout(sens, [1 1], 'Padding', 4, 'BackgroundColor', [0.05 0.06 0.08]);
            obj.TelemetryText = uilabel(info, 'Text', 'Telemetry appears after take-off.', 'FontColor', fg, 'FontName', 'Menlo', 'FontSize', 11, ...
                'VerticalAlignment', 'top', 'WordWrap', 'on');
            leg = uilabel(right, 'Text', sprintf(['3D: yellow star = VIRTUAL take-off pad · orange = VIRTUAL field · cyan = planned route\n', ...
                'white lines = RGB camera frustum · blue/red = RGB/thermal footprints · dots = simulated LiDAR cloud\n', ...
                'red rings = SUSPECTED anomaly (SIMULATION) · green × = SYNTHETIC target (evaluation only) · drone drawn 6× size']), ...
                'FontColor', [0.75 0.82 0.9], 'FontSize', 11, 'WordWrap', 'on', 'VerticalAlignment', 'top');
            leg.Layout.Row = 3;
            obj.ResultText = uilabel(right, 'Text', 'Results appear after the flight.', 'FontColor', fg, 'FontSize', 12, ...
                'WordWrap', 'on', 'VerticalAlignment', 'top', 'BackgroundColor', panel);
            obj.ResultText.Layout.Row = 4;
            fig.Visible = visible;
        end

        function ax = sensorAxes(~, parent, ttl, fg)
            ax = uiaxes(parent, 'Color', [0 0 0], 'XColor', 'none', 'YColor', 'none');
            ax.Toolbar.Visible = 'off'; disableDefaultInteractivity(ax);
            title(ax, ttl, 'Color', fg, 'FontSize', 10, 'FontWeight', 'normal');
            axis(ax, 'image'); ax.YDir = 'reverse';
        end

        function buildControls(obj, parent, panel, fg)
            p = uigridlayout(parent, [9 4], 'RowHeight', {24, 24, 24, 24, 24, 24, 28, 28, 24}, 'ColumnWidth', {'1x', '1x', '1x', '1x'}, ...
                'Padding', 6, 'RowSpacing', 5, 'ColumnSpacing', 6, 'BackgroundColor', panel);
            lab = @(txt, r, c) obj.place(uilabel(p, 'Text', txt, 'FontColor', fg), r, c);
            C = struct();
            ttl = uilabel(p, 'Text', 'MISSION PLAN (VIRTUAL FIELD)', 'FontWeight', 'bold', 'FontColor', [0.55 0.8 1]); ttl.Layout.Row = 1; ttl.Layout.Column = [1 4];
            C.takeoff = obj.place(uibutton(p, 'Text', 'Set take-off (click)', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.beginTakeoff())), 2, [1 2]);
            C.field = obj.place(uibutton(p, 'Text', 'Draw field (click corners)', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.startField())), 2, [3 4]);
            C.finish = obj.place(uibutton(p, 'Text', 'Finish field', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.finishField())), 3, [3 4]);
            C.undo = obj.place(uibutton(p, 'Text', 'Undo corner', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.undoCorner())), 3, [1 2]);
            lab('Altitude AGL [m]', 4, 1); C.alt = obj.place(uieditfield(p, 'numeric', 'Value', obj.Survey.alt_agl_m, 'Limits', [2 120]), 4, 2);
            lab('Line spacing [m]', 4, 3); C.spacing = obj.place(uieditfield(p, 'numeric', 'Value', obj.Survey.line_spacing_m, 'Limits', [1 60]), 4, 4);
            lab('Heading [deg]', 5, 1); C.heading = obj.place(uieditfield(p, 'numeric', 'Value', obj.Survey.heading_deg, 'Limits', [0 360]), 5, 2);
            lab('Speed [m/s]', 5, 3); C.speed = obj.place(uieditfield(p, 'numeric', 'Value', obj.Survey.speed_mps, 'Limits', [0.5 20]), 5, 4);
            lab('Synthetic targets', 6, 1); C.targets = obj.place(uieditfield(p, 'numeric', 'Value', 6, 'Limits', [0 30], 'RoundFractionalValues', 'on'), 6, 2);
            lab('Target seed', 6, 3); C.seed = obj.place(uieditfield(p, 'numeric', 'Value', 1, 'Limits', [0 1e6], 'RoundFractionalValues', 'on'), 6, 4);
            for f = ["alt", "spacing", "heading", "speed"], C.(f).ValueChangedFcn = @(~, ~) obj.invalidatePlan(); end
            C.plan = obj.place(uibutton(p, 'Text', 'Plan route', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.plan())), 7, 1);
            C.fly = obj.place(uibutton(p, 'Text', 'LOCK & TAKE OFF', 'FontWeight', 'bold', 'Enable', 'off', 'BackgroundColor', [0.15 0.45 0.2], ...
                'FontColor', 'w', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.fly())), 7, 2);
            C.pause = obj.place(uibutton(p, 'Text', 'Pause', 'Enable', 'off', 'ButtonPushedFcn', @(~, ~) obj.pauseResume()), 7, 3);
            C.abort = obj.place(uibutton(p, 'Text', 'Abort', 'Enable', 'off', 'ButtonPushedFcn', @(~, ~) obj.abortFlight()), 7, 4);
            C.camera = obj.place(uidropdown(p, 'Items', {'Orbit', 'Chase', 'Top-down'}, 'Value', 'Orbit', ...
                'ValueChangedFcn', @(src, ~) obj.guard(@() obj.setCamera(src.Value))), 8, 1);
            C.speedSel = obj.place(uidropdown(p, 'Items', {'1x', '2x', 'Max'}, 'Value', char(obj.Speed), ...
                'ValueChangedFcn', @(src, ~) obj.setSpeed(src.Value)), 8, 2);
            C.evaluation = obj.place(uicheckbox(p, 'Text', 'Evaluation', 'Enable', 'off', 'FontColor', fg, ...
                'ValueChangedFcn', @(src, ~) obj.guard(@() obj.setEvaluation(src.Value))), 8, 3);
            C.again = obj.place(uibutton(p, 'Text', 'New plan', 'Enable', 'off', 'ButtonPushedFcn', @(~, ~) obj.guard(@() obj.newPlan())), 8, 4);
            C.lidar = obj.place(uicheckbox(p, 'Text', 'LiDAR cloud', 'Value', true, 'FontColor', fg, ...
                'ValueChangedFcn', @(src, ~) obj.showCloud(src.Value)), 9, 1);
            C.inField = obj.place(uicheckbox(p, 'Text', 'Inside field only', 'Value', false, 'FontColor', fg, ...
                'ValueChangedFcn', @(~, ~) obj.redrawMarks()), 9, 2);
            lab('Min score', 9, 3);
            C.minScore = obj.place(uislider(p, 'Limits', [0 1], 'Value', 0, 'MajorTicks', [], 'MinorTicks', [], ...
                'ValueChangedFcn', @(~, ~) obj.redrawMarks()), 9, 4);
            obj.Controls = C;
        end

        function showCloud(obj, tf)
            if ~isempty(obj.Cloud) && isgraphics(obj.Cloud), obj.Cloud.Visible = char(string(ifelse(tf, "on", "off"))); end
        end

        function h = place(~, h, r, c)
            h.Layout.Row = r; h.Layout.Column = c;
        end

        function setSpeed(obj, v), obj.Speed = string(v); end

        function setFlyingControls(obj, flying)
            C = obj.Controls; on = @(tf) char(string(ifelse(tf, "on", "off")));
            for f = ["takeoff", "field", "finish", "undo", "alt", "spacing", "heading", "speed", "targets", "seed", "plan", "fly"]
                C.(f).Enable = on(~flying);
            end
            C.pause.Enable = on(flying); C.abort.Enable = on(flying); C.again.Enable = on(~flying && obj.Phase == "DONE");
            C.pause.Text = 'Pause';
            if ~flying && obj.Phase ~= "PLANNED", C.fly.Enable = 'off'; end
        end

        % ------------------------------------------------------------------ world drawing
        function drawWorld(obj)
            w = obj.World; ax = obj.Axes3D;
            obj.Terrain = patch(ax, 'Vertices', w.V, 'Faces', w.F, 'FaceVertexCData', w.vertex_rgb, 'FaceColor', 'interp', ...
                'EdgeColor', 'none', 'DisplayName', 'VIRTUAL terrain', 'ButtonDownFcn', @(~, ev) obj.onTerrainClick(ev));
            hold(ax, 'on');
            O = w.objects; [sx, sy, sz] = sphere(10);
            for k = 1:height(O)
                r = O.radius_m(k); h = max(O.height_m(k), 0.15);
                if O.kind(k) == "bush", zz = O.z_base_m(k) + h * (sz + 1) / 2; else, zz = O.z_base_m(k) + h * (sz + 0.6) / 1.6; end
                surf(ax, O.x_east_m(k) + r * sx, O.y_north_m(k) + r * sy, zz, 'FaceColor', O.rgb(k, :), 'EdgeColor', 'none', ...
                    'PickableParts', 'none', 'HitTest', 'off');
            end
            for k = 1:numel(w.landmarks)                     % survey marker poles
                L = w.landmarks(k); z0 = L.z;
                plot3(ax, [L.xy(1) L.xy(1)], [L.xy(2) L.xy(2)], [z0 z0 + 2.2], '-', 'Color', L.color, 'LineWidth', 4, 'PickableParts', 'none');
            end
            axis(ax, 'equal'); axis(ax, obj.worldLimits()); view(ax, -35, 30);
            xlabel(ax, 'East [m] (VIRTUAL)'); ylabel(ax, 'North [m]'); zlabel(ax, 'Up [m]');
            lighting(ax, 'gouraud'); material(obj.Terrain, 'dull'); light(ax, 'Position', [-60 -40 80], 'Style', 'local'); light(ax, 'Position', [80 60 120]);
            grid(ax, 'off'); ax.Box = 'off'; axis(ax, 'off');
            obj.Hud = text(ax, 0.01, 0.98, 0, '', 'Units', 'normalized', 'Color', 'w', 'FontWeight', 'bold', 'FontName', 'Menlo', ...
                'BackgroundColor', [0 0 0 0.55], 'VerticalAlignment', 'top', 'PickableParts', 'none');
            obj.Drone = obj.makeDrone(ax);
            obj.placeDrone(obj.TakeoffOrHome(), eye(3));
            % sensor images (empty until take-off)
            obj.ImRGB = image(obj.AxRGB, zeros(240, 320, 3, 'uint8'));
            obj.ImThermal = imagesc(obj.AxThermal, zeros(120, 160)); colormap(obj.AxThermal, hot(256)); colorbar(obj.AxThermal, 'Color', 'w');
            obj.ImLidar = imagesc(obj.AxLidar, zeros(23, 180)); colormap(obj.AxLidar, turbo(256)); colorbar(obj.AxLidar, 'Color', 'w');
            axis(obj.AxRGB, 'image'); axis(obj.AxThermal, 'image'); axis(obj.AxLidar, 'normal'); axis(obj.AxLidar, 'tight');
        end

        function L = worldLimits(obj)
            w = obj.World; L = [w.x(1) w.x(end) w.y(1) w.y(end) min(w.Z(:)) - 1 max(w.Z(:)) + 30];
        end

        function xy = TakeoffOrHome(obj)
            xy = obj.TakeoffXY; if isempty(xy), xy = double(obj.Survey.home_enu_m(:)'); end
        end

        function z = zAt(obj, x, y)
            w = obj.World; z = interp2(w.x, w.y, w.Z, x, y, 'linear', NaN);
            z(isnan(z)) = min(w.Z(:));
        end

        function T = makeDrone(obj, ax)
            %MAKEDRONE Quadcopter model in body FLU (x forward), drawn DroneScale times its size.
            T = hgtransform(ax, 'PickableParts', 'none');
            dark = [0.18 0.19 0.21]; arm = [0.30 0.31 0.33];
            obj.box(T, [0 0 0], [0.32 0.20 0.09], dark);                      % body
            obj.box(T, [0.05 0 0.06], [0.14 0.12 0.04], [0.85 0.35 0.1]);     % top cover
            obj.box(T, [0.06 0 -0.07], [0.07 0.07 0.06], [0.05 0.05 0.05]);   % camera gimbal (nadir sensors)
            for a = [45 135 225 315]
                c = [cosd(a) sind(a)] * 0.20;
                obj.box(T, [c / 2 0.01], [0.27 0.035 0.03], arm, a);         % arm
                [x, y, z] = cylinder(0.025, 12); surf(x + c(1), y + c(2), 0.01 + z * 0.06, 'Parent', T, 'FaceColor', [0.1 0.1 0.1], 'EdgeColor', 'none');
                th = linspace(0, 2 * pi, 28); col = [0.7 0.7 0.75]; if a < 180, col = [0.95 0.25 0.2]; end   % front rotors red
                patch(T, 'XData', c(1) + 0.12 * cos(th), 'YData', c(2) + 0.12 * sin(th), 'ZData', 0.075 + 0 * th, 'FaceColor', col, ...
                    'FaceAlpha', 0.45, 'EdgeColor', [0.2 0.2 0.2]);
            end
            for leg = [-1 1]
                plot3(T, [-0.08 0.10], leg * [0.09 0.09], [-0.12 -0.12], '-', 'Color', dark, 'LineWidth', 2);
            end
        end

        function box(~, parent, c, sz, col, yawDeg)
            if nargin < 6, yawDeg = 0; end
            [X, Y, Z] = ndgrid([-0.5 0.5] * sz(1), [-0.5 0.5] * sz(2), [-0.5 0.5] * sz(3));
            V = [X(:) Y(:) Z(:)] * [cosd(yawDeg) sind(yawDeg) 0; -sind(yawDeg) cosd(yawDeg) 0; 0 0 1] + c;
            F = [1 3 4 2; 5 6 8 7; 1 2 6 5; 3 7 8 4; 1 5 7 3; 2 4 8 6];
            patch(parent, 'Vertices', V, 'Faces', F, 'FaceColor', col, 'EdgeColor', 'none');
        end

        function placeDrone(obj, p, R)
            if numel(p) == 2, p = [p obj.zAt(p(1), p(2)) + 0.15 * obj.DroneScale]; end
            M = eye(4); M(1:3, 1:3) = R * obj.DroneScale; M(1:3, 4) = p(:);
            obj.Drone.Matrix = M;
        end

        % ------------------------------------------------------------------ plan drawing and picking
        function beginTakeoff(obj)
            obj.requirePlanning(); obj.setPick("takeoff");
            obj.status("Click the terrain where the drone should take off (outside the field).");
        end

        function undoCorner(obj)
            if ~isempty(obj.Corners), obj.Corners(end, :) = []; obj.invalidatePlan(); obj.drawPlanMarks(); end
        end

        function setPick(obj, mode)
            obj.PickMode = string(mode); ax = obj.Axes3D;
            if obj.PickMode == "", enableDefaultInteractivity(ax); else, disableDefaultInteractivity(ax); end
        end

        function onTerrainClick(obj, ev)
            if obj.PickMode == "" || ~(obj.Phase == "PLAN" || obj.Phase == "PLANNED"), return; end
            p = ev.IntersectionPoint;
            if obj.PickMode == "takeoff"
                obj.setPick(""); obj.setTakeoff(p(1:2));
            elseif obj.PickMode == "corner"
                obj.addCorner(p(1:2));
            end
        end

        function drawPlanMarks(obj)
            ax = obj.Axes3D;
            h = [obj.Pad obj.FieldLine obj.CornerMarks]; h = h(isgraphics(h)); if ~isempty(h), delete(h); end
            if ~isempty(obj.TakeoffXY)
                t = obj.TakeoffXY; z = obj.zAt(t(1), t(2));
                th = linspace(0, 2 * pi, 40);
                obj.Pad = patch(ax, t(1) + 1.6 * cos(th), t(2) + 1.6 * sin(th), z + 0.08 + 0 * th, [0.98 0.81 0.25], 'FaceAlpha', 0.85, ...
                    'EdgeColor', 'k', 'DisplayName', 'VIRTUAL take-off pad', 'PickableParts', 'none');
                if obj.Phase ~= "FLYING", obj.placeDrone(t, eye(3)); end
            end
            P = obj.Corners;
            if ~isempty(P)
                obj.CornerMarks = plot3(ax, P(:, 1), P(:, 2), obj.zAt(P(:, 1), P(:, 2)) + 0.4, 'o', 'MarkerSize', 8, ...
                    'MarkerFaceColor', [1 0.55 0.1], 'MarkerEdgeColor', 'k', 'PickableParts', 'none');
                if size(P, 1) >= 2
                    Q = obj.densify(P, size(P, 1) >= 3);
                    obj.FieldLine = plot3(ax, Q(:, 1), Q(:, 2), obj.zAt(Q(:, 1), Q(:, 2)) + 0.3, '-', 'Color', [1 0.77 0.12], ...
                        'LineWidth', 3, 'DisplayName', 'VIRTUAL field', 'PickableParts', 'none');
                end
            end
        end

        function Q = densify(~, P, closed)
            if closed, P = [P; P(1, :)]; end
            Q = zeros(0, 2);
            for k = 1:size(P, 1) - 1
                n = max(2, ceil(norm(P(k+1, :) - P(k, :)) / 0.5));
                t = linspace(0, 1, n)'; Q = [Q; P(k, :) + t .* (P(k+1, :) - P(k, :))]; %#ok<AGROW>
            end
        end

        function drawRoute(obj)
            ax = obj.Axes3D; m = obj.Pub.mission;
            h = [obj.RouteLine obj.RouteCurtain]; h = h(isgraphics(h)); if ~isempty(h), delete(h); end
            route = mgv2.mission.buildRoute(m, mgv2.mission.planSurvey(m));
            Q = obj.densify(route.xy, false); z = obj.zAt(Q(:, 1), Q(:, 2)) + m.alt_agl_setpoint_m;
            obj.RouteLine = plot3(ax, Q(:, 1), Q(:, 2), z, '--', 'Color', [0.1 0.9 0.95], 'LineWidth', 1.8, ...
                'DisplayName', 'VIRTUAL planned route', 'PickableParts', 'none');
            k = 1:6:size(Q, 1); zg = obj.zAt(Q(k, 1), Q(k, 2));
            X = [Q(k, 1) Q(k, 1) nan(numel(k), 1)]'; Y = [Q(k, 2) Q(k, 2) nan(numel(k), 1)]'; Z = [zg z(k) nan(numel(k), 1)]';
            obj.RouteCurtain = plot3(ax, X(:), Y(:), Z(:), '-', 'Color', [0.1 0.9 0.95 0.25], 'LineWidth', 0.8, 'PickableParts', 'none');
        end

        function invalidatePlan(obj)
            if obj.Phase == "PLANNED", obj.Phase = "PLAN"; end
            if isfield(obj.Controls, 'fly'), obj.Controls.fly.Enable = 'off'; end
        end

        function requirePlanning(obj)
            if ~(obj.Phase == "PLAN" || obj.Phase == "PLANNED")
                error('mgv22:NotPlanning', 'Planning is possible before take-off only (press New plan after a flight).');
            end
        end

        % ------------------------------------------------------------------ flight drawing
        function resetFlightGraphics(obj)
            h = [obj.Frustum obj.FootRGB obj.FootThermal obj.Cloud obj.Scan obj.Coverage(:)']; h = h(isgraphics(h)); if ~isempty(h), delete(h); end
            obj.Coverage = gobjects(0); obj.LidarBuf = zeros(0, 3); obj.LidarSeq = uint64(0); obj.CloudPoints = 0;
            ax = obj.Axes3D;
            obj.Cloud = scatter3(ax, NaN, NaN, NaN, 2, NaN, 'filled', 'MarkerFaceAlpha', 0.55, 'DisplayName', 'Simulated LiDAR point cloud', 'PickableParts', 'none', ...
                'Visible', char(string(ifelse(obj.Controls.lidar.Value, "on", "off"))));
            obj.Scan = scatter3(ax, NaN, NaN, NaN, 4, [1 1 1], 'filled', 'MarkerFaceAlpha', 0.9, 'PickableParts', 'none');
            obj.Frustum = plot3(ax, NaN, NaN, NaN, '-', 'Color', [1 1 1 0.8], 'LineWidth', 1, 'PickableParts', 'none');
            obj.FootRGB = plot3(ax, NaN, NaN, NaN, '-', 'Color', [0.35 0.7 1], 'LineWidth', 2, 'DisplayName', 'Simulated RGB footprint', 'PickableParts', 'none');
            obj.FootThermal = plot3(ax, NaN, NaN, NaN, '-', 'Color', [1 0.35 0.25], 'LineWidth', 2, 'DisplayName', 'Simulated thermal footprint', 'PickableParts', 'none');
            colormap(ax, turbo(256)); ax.CLim = [min(obj.World.Z(:)) max(obj.World.Z(:)) + 2];
            P = obj.Corners; c = 1;
            if isempty(P), P = obj.Survey.polygon_enu_m; end
            xs = (min(P(:, 1)) + c / 2):c:max(P(:, 1)); ys = (min(P(:, 2)) + c / 2):c:max(P(:, 2));
            [GX, GY] = meshgrid(xs, ys);
            obj.CovGrid = struct('GX', GX, 'GY', GY, 'in', inpolygon(GX, GY, P(:, 1), P(:, 2)), 'seen', false(size(GX)));
            obj.CovCount = 0; obj.CoverageFraction = 0; obj.Ticks = 0;
            obj.clearMarks();
        end

        function render(obj, final)
            t0 = tic;
            eng = obj.Eng; sys = obj.Sys; s = eng.snapshot(); p = double(s.position_enu_m(:)');
            R = mgv2.frames.quatToRotm(double(s.orientation_quat(:)'));
            obj.placeDrone(p, R); obj.Ticks = double(eng.TickId);
            rgb = sys.latest("RGB_NADIR");
            if ~isempty(rgb) && rgb.valid
                obj.ImRGB.CData = rgb.image_rgb_uint8;
                fp = rgb.footprint_enu_m;
                if size(fp, 1) >= 3 && all(isfinite(fp), 'all')
                    Q = obj.densify(fp, true); obj.setLine(obj.FootRGB, Q, obj.zAt(Q(:, 1), Q(:, 2)) + 0.12);
                    H = rgb.corner_hits_enu_m; ok = rgb.corner_valid;
                    if all(ok)
                        X = [repmat(p(1), 4, 1) H(:, 1) nan(4, 1)]'; Y = [repmat(p(2), 4, 1) H(:, 2) nan(4, 1)]'; Z = [repmat(p(3), 4, 1) H(:, 3) nan(4, 1)]';
                        set(obj.Frustum, 'XData', X(:), 'YData', Y(:), 'ZData', Z(:));
                    end
                    obj.paintCoverage(fp);
                end
            end
            th = sys.latest("THERMAL_LWIR");
            if ~isempty(th) && th.valid
                K = th.temperature_K; K(~th.valid_pixel_mask) = NaN;
                obj.ImThermal.CData = K; clim(obj.AxThermal, [th.display_min_K th.display_max_K]);
                fp = th.footprint_enu_m;
                if size(fp, 1) >= 3 && all(isfinite(fp), 'all'), Q = obj.densify(fp, true); obj.setLine(obj.FootThermal, Q, obj.zAt(Q(:, 1), Q(:, 2)) + 0.14); end
            end
            li = sys.latest("LIDAR_TERRAIN");
            if ~isempty(li) && li.valid && li.sample_seq ~= obj.LidarSeq
                obj.LidarSeq = li.sample_seq;
                Pts = li.points_enu_m(li.valid_ray_mask, :);
                set(obj.Scan, 'XData', Pts(:, 1), 'YData', Pts(:, 2), 'ZData', Pts(:, 3));
                obj.LidarBuf = [obj.LidarBuf; Pts(1:4:end, :)];
                if size(obj.LidarBuf, 1) > 60000, obj.LidarBuf = obj.LidarBuf(end-59999:end, :); end
                B = obj.LidarBuf;
                if final || mod(double(li.sample_seq), 3) == 0, set(obj.Cloud, 'XData', B(:, 1), 'YData', B(:, 2), 'ZData', B(:, 3), 'CData', B(:, 3)); end
                obj.CloudPoints = size(B, 1);
                rr = double(li.ranges_m); rr(~li.valid_ray_mask) = NaN; sh = li.organized_shape;
                if prod(sh) == numel(rr), obj.ImLidar.CData = reshape(rr, sh); clim(obj.AxLidar, [li.min_range_m max(li.min_range_m + 1, max(rr, [], 'omitnan'))]); end
            end
            if final || mod(obj.Ticks, 4 * obj.RenderEvery) == 0, obj.refreshEvents(); end
            nav = sys.latest("VIRTUAL_GNSS_INS");
            obj.Hud.String = sprintf(' %s  t %5.1f s  ALT %4.1f m AGL  SPD %4.1f m/s  HDG %3.0f°  COVER %3.0f%%  SUSPECTED %d  LiDAR pts %d ', ...
                string(s.phase), s.t_s, s.altitude_agl_m, norm(s.velocity_enu_mps(1:2)), s.heading_deg, 100 * obj.CoverageFraction, numel(obj.Events), obj.CloudPoints);
            if ~isempty(nav)
                obj.TelemetryText.Text = sprintf(['PHASE   %s\nTICK    %d\nE/N/U   %.1f / %.1f / %.1f m\nAGL     %.1f m\nSPEED   %.1f m/s\n', ...
                    'HEADING %.0f deg\nGNSS    %s (VIRTUAL)\nLAT/LON %.6f / %.6f\nSIGMA   %.2f m\nWIND    %.1f m/s'], string(s.phase), s.tick_id, p, ...
                    s.altitude_agl_m, norm(s.velocity_enu_mps), s.heading_deg, string(nav.fix_type), nav.virtual_lat_deg, nav.virtual_lon_deg, ...
                    norm(nav.position_sigma_m), norm(s.wind_enu_mps));
            end
            if obj.Camera ~= "Orbit", obj.followCamera(s); end
            obj.LastTimings.render_ms = 1000 * toc(t0);
            drawnow limitrate;
        end

        function setLine(~, h, Q, z)
            set(h, 'XData', Q(:, 1), 'YData', Q(:, 2), 'ZData', z);
        end

        function paintCoverage(obj, fp)
            G = obj.CovGrid; if isempty(fieldnames(G)), return; end
            new = inpolygon(G.GX, G.GY, fp(:, 1), fp(:, 2)) & ~G.seen;
            G.seen = G.seen | new; obj.CovGrid = G;
            obj.CoverageFraction = nnz(G.seen & G.in) / max(nnz(G.in), 1);
            obj.CovCount = obj.CovCount + 1;
            if mod(obj.CovCount, 6) == 0 && numel(obj.Coverage) < 400      % translucent trail of what the RGB camera saw
                obj.Coverage(end+1) = patch(obj.Axes3D, fp(:, 1), fp(:, 2), obj.zAt(fp(:, 1), fp(:, 2)) + 0.05, [0.35 0.7 1], ...
                    'FaceAlpha', 0.10, 'EdgeColor', 'none', 'PickableParts', 'none');
            end
        end

        function refreshEvents(obj)
            E = obj.Det.events(); n = numel(E);
            ev = repmat(struct('event_id', "", 'x_est_m', 0, 'y_est_m', 0, 'model_score', 0), n, 1);
            for k = 1:n
                ev(k).event_id = string(E(k).event_id); ev(k).x_est_m = E(k).x_est_m; ev(k).y_est_m = E(k).y_est_m; ev(k).model_score = E(k).model_score;
            end
            mgv21.scenario.assertPublic(ev, "events");
            same = numel(obj.Events) == n && (n == 0 || isequal([obj.Events.x_est_m], [ev.x_est_m]));
            obj.Events = ev;
            if same && ~isempty(obj.Marks), return; end
            obj.redrawMarks();
        end

        function redrawMarks(obj)
            %REDRAWMARKS Draw the suspected marks that pass the DISPLAY filter (score, inside field). The detector and
            %   the event list are not changed; the HUD and results always give the full count.
            obj.clearMarks(); ev = obj.Events; n = numel(ev);
            if n == 0, return; end
            ax = obj.Axes3D; th = linspace(0, 2 * pi, 30); C = obj.Controls;
            keep = [ev.model_score]' >= C.minScore.Value;
            if C.inField.Value && size(obj.Corners, 1) >= 3
                keep = keep & inpolygon([ev.x_est_m]', [ev.y_est_m]', obj.Corners(:, 1), obj.Corners(:, 2));
            end
            idx = find(keep)'; showLabels = numel(idx) <= 30;
            for k = idx
                x = ev(k).x_est_m; y = ev(k).y_est_m; z = obj.zAt(x, y); r = 0.7 + 0.8 * min(max(ev(k).model_score, 0), 1);
                obj.Marks(end+1) = plot3(ax, x + r * cos(th), y + r * sin(th), z + 0.18 + 0 * th, '-', 'Color', [1 0.15 0.15], 'LineWidth', 2.2, ...
                    'PickableParts', 'none');
                obj.Marks(end+1) = plot3(ax, [x x], [y y], [z z + 2.4], '-', 'Color', [1 0.15 0.15 0.7], 'LineWidth', 1.2, 'PickableParts', 'none');
                if showLabels
                    obj.Marks(end+1) = text(ax, x, y, z + 2.9, "S" + k, 'Color', [1 0.6 0.6], 'FontSize', 8, 'FontWeight', 'bold', ...
                        'HorizontalAlignment', 'center', 'PickableParts', 'none');
                end
            end
            if ~isempty(obj.Marks), obj.Marks(1).DisplayName = 'SUSPECTED anomaly (SIMULATION)'; end
            obj.ShownMarks = numel(idx);
            if obj.Phase == "DONE", obj.updateResultText(obj.Controls.evaluation.Value); end
        end

        function clearMarks(obj)
            h = obj.Marks(isgraphics(obj.Marks)); if ~isempty(h), delete(h); end
            obj.Marks = gobjects(0);
        end

        function followCamera(obj, s)
            ax = obj.Axes3D; p = double(s.position_enu_m(:)');
            if obj.Camera == "Chase"
                f = [cos(s.yaw_rad) sin(s.yaw_rad) 0];
                camtarget(ax, p); campos(ax, p - 30 * f + [0 0 14]); camva(ax, 45);
            elseif obj.Camera == "Top-down"
                camtarget(ax, [p(1:2) p(3) - 10]); campos(ax, [p(1) p(2) - 0.01 p(3) + 70]); camva(ax, 45); camup(ax, [0 1 0]);
            end
        end

        % ------------------------------------------------------------------ results
        function finish(obj)
            obj.refreshEvents();
            obj.Phase = "DONE"; obj.setFlyingControls(false);
            obj.setCamera("Orbit");                     % show the whole mapped field after landing
            ev = obj.Events; truth = obj.Priv.truth;
            R = mgv21.evaluation.evaluateRun(ev, truth, obj.Eng.Phase);          % PRIVATE, shown only with Evaluation on
            T = truth.targets; nT = height(T);
            matched = false(nT, 1); matched(R.matched_target_index) = true;
            visible = T.surface_signature == "VISIBLE_DISTURBANCE";
            nV = nnz(visible); tp = nnz(matched & visible);
            if nV > 0, [lo, hi] = mgv22.evaluation.clopperPearson(tp, nV); else, lo = NaN; hi = NaN; end
            isTP = false(numel(ev), 1); isTP(R.matched_event_index) = true;
            inF = false(numel(ev), 1);
            if ~isempty(ev), inF = inpolygon([ev.x_est_m]', [ev.y_est_m]', obj.Corners(:, 1), obj.Corners(:, 2)); end
            area = polyarea(obj.Corners(:, 1), obj.Corners(:, 2));
            fa = mgv22.evaluation.falseAlarmRate(nnz(inF & ~isTP), area);
            obj.Evaluation = struct('targets', table(double(T.x_east_m), double(T.y_north_m), string(T.surface_signature), matched, ...
                'VariableNames', ["x_east_m", "y_north_m", "surface_signature", "matched"]), 'tp_visible', tp, 'n_visible', nV, ...
                'ci', [lo hi], 'fa', fa, 'n_targets', nT, 'fp_in_field', nnz(inF & ~isTP));
            obj.Controls.evaluation.Enable = 'on'; obj.Controls.again.Enable = 'on';
            obj.updateResultText(false);
            obj.status(sprintf("Flight %s after %d ticks. %d suspected anomalies mapped. Tick Evaluation to compare with the hidden synthetic targets.", ...
                string(obj.Eng.Phase), obj.Ticks, numel(ev)));
        end

        function updateResultText(obj, withEval)
            if obj.Phase ~= "DONE", return; end
            w = mgv22.wording(); n = numel(obj.Events);
            txt = sprintf('%d suspected anomalies (showing %d with the display filter) · RGB coverage of the field %.0f %%. %s', n, obj.ShownMarks, 100 * obj.CoverageFraction, w.suspected);
            if n == 0, txt = txt + " " + w.no_detection; end
            if withEval && ~isempty(obj.Evaluation)
                E = obj.Evaluation;
                if E.n_visible > 0, ci = sprintf('%.0f–%.0f %%', 100 * E.ci(1), 100 * E.ci(2)); else, ci = 'n/a'; end
                f = E.fa;
                txt = txt + sprintf("\nEVALUATION (synthetic targets, simulation): %d of %d targets with a visible signature matched (95 %% interval %s); %d false alarms in the field = %.1f per ha (95 %% interval %.1f–%.1f).", ...
                    E.tp_visible, E.n_visible, ci, E.fp_in_field, f.per_ha, f.lo_per_ha, f.hi_per_ha);
            end
            obj.ResultText.Text = char(txt);
        end

        function status(obj, msg, isError)
            if nargin < 3, isError = false; end
            if ~obj.isOpen(), return; end
            obj.StatusText.Text = char(msg);
            obj.StatusText.FontColor = ifelse(isError, [1 0.45 0.45], [1 0.85 0.45]);
        end

        function guard(obj, fcn)
            try
                fcn();
            catch err
                if obj.isOpen(), obj.status(string(err.message), true); end
            end
        end
    end
end

function v = ifelse(c, a, b)
if c, v = a; else, v = b; end
end
