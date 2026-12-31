// @timing presentation
// What the viewer sees around the flight: arms, engine gimbal and flaps turn as
// the models say, the tracking camera follows the vehicle, the panel shows the
// numbers. Nothing here changes the flight: that is in sim/models.
// Where the scenes put the tracking camera.
const CAM = [215.0, 14.0, 175.0];
const BEACH = [900.0, 6.0, 330.0];   // long lens on the ground
const DEG = 57.29577951;       // degrees in a radian

// `find_path` gives -1 for a prim that is not there.
fn known(id) { id != () && id > 0 }

fn root() { if known(find_path("/ShipCatch")) { "/ShipCatch" } else { "/BoosterCatch" } }

fn check(what, reply) {
    if reply.ok != true { notify_kind(what + " rejected: " + reply.to_string(), "error"); }
}

// Turn by `angle` radians about X, Y or Z: [x, y, z, w].
fn about_x(angle) { [sin(angle / 2.0), 0.0, 0.0, cos(angle / 2.0)] }
fn about_y(angle) { [0.0, sin(angle / 2.0), 0.0, cos(angle / 2.0)] }
fn about_z(angle) { [0.0, 0.0, sin(angle / 2.0), cos(angle / 2.0)] }

// `a` after `b`.
fn quat_mul(a, b) {
    [a[3]*b[0] + a[0]*b[3] + a[1]*b[2] - a[2]*b[1],
     a[3]*b[1] - a[0]*b[2] + a[1]*b[3] + a[2]*b[0],
     a[3]*b[2] + a[0]*b[1] - a[1]*b[0] + a[2]*b[3],
     a[3]*b[3] - a[0]*b[0] - a[1]*b[1] - a[2]*b[2]]
}

fn turn(path, q) {
    let id = find_path(path);
    if known(id) { set_local_rotation(id, q); }
}

fn on_start(me, ctx) {
    this.world = root();
    this.ship = this.world == "/ShipCatch";
    this.view = "Track";
    this.opened = false;
    this.shown_at = -1.0;
    this.rest = 0.0;       // extra fold of the flaps under power (rad)
    this.go_on = param(me, "go_on", 0.0) > 0.5;
    this.caught_at = -1.0;
    this.aim = 0.0;        // height the tracking camera looks at
    subscribe("runtime.ui.action");
}

fn phase_text(p, h, caught, missed, ship) {
    if missed > 0.5 { return "Missed the arms"; }
    if p > 3.5 { return if caught > 0.5 { "Caught, engines off" } else { "Engines off" }; }
    if p < 0.5 { return if ship { "Belly-first fall" } else { "Engines-first fall" }; }
    if ship && p < 1.5 { return "Flip and landing burn"; }
    if h < 25.0 { return "Between the arms"; }
    "Landing burn"
}

fn show(v, g, e, a, r, l) {
    let speed = sqrt(v.velocity_x * v.velocity_x + v.velocity_y * v.velocity_y + v.velocity_z * v.velocity_z);
    let burn = if g.burn_time_s <= 0.0 { "-" } else { fixed_text(g.burn_time_s, 1) + " s" };
    let lit = e.engines_lit.round().to_int();
    let values = #{
        vehicle: #{ Text: if this.ship { "Ship 43" } else { "Booster 23" } },
        phase: #{ Text: phase_text(g.phase_out, g.height_to_catch_m, r.caught, r.missed, this.ship) },
        // Mission time at which sim/scenes/launch.usda and return.usda hand over.
        clock: #{ Text: mission_clock((if this.ship { 81106.0 } else { 360.0 }) + clock_snapshot().world_sim_s) },
        other: #{ Text: if this.ship { "Booster 23: caught 22 hours ago" } else { "Ship 43: still burning to orbit" } },
        height_label: #{ Text: "Height above catch" }, offset_label: #{ Text: "Offset from arms" }, tilt_label: #{ Text: "Tilt" },
        burn_label: #{ Text: "Burn time" }, engine_title: #{ Text: "Landing burn" }, tower_title: #{ Text: "Tower" },
        arms_label: #{ Text: "Arm opening" }, rails_label: #{ Text: "Load on rails" }, wind_label: #{ Text: "Wind from west" },
        left_button: #{ Text: "No wind" }, right_button: #{ Text: "10 m/s wind" }, view_two: #{ Text: "Arms" }, view_three: #{ Text: "Above" },
        height: #{ Text: fixed_text(g.height_to_catch_m, 1) + " m" },
        speed: #{ Text: fixed_text(speed, 1) + " m/s" },
        mach: #{ Text: fixed_text(a.mach, 2) },
        offset: #{ Text: fixed_text(g.miss_m, 1) + " m" },
        tilt: #{ Text: fixed_text(g.tilt_deg, 1) + " deg" },
        engines: #{ Text: if lit > 0 { `${lit} at ${fixed_text(e.throttle_out * 100.0, 0)} %` } else { "off" } },
        thrust: #{ Text: fixed_text(e.thrust_n / 1.0e6, 1) + " MN" },
        propellant: #{ Text: fixed_text(e.propellant_kg / 1000.0, 1) + " t" },
        gforce: #{ Text: fixed_text(l.load_factor, 2) + " g" },
        burn: #{ Text: burn },
        arms: #{ Text: fixed_text(r.arm_angle_deg, 0) + " deg" },
        rails: #{ Text: fixed_text(r.load_n / 1.0e6, 2) + " MN" },
        wind: #{ Text: fixed_text(a.wind_x, 0) + " m/s" }
    };
    check("Panel", cmd("SetRuntimeUiValues", #{ namespace: "starship", values: values }));
}

fn on_tick(me, ctx) {
    let at = this.world + "/Vehicle";
    let v = port_map(find_path(at), ["position_x", "position_y", "position_z", "velocity_x", "velocity_y", "velocity_z", "quat_x", "quat_y", "quat_z", "quat_w"]);
    let g = port_map(find_path(at + "/Guidance"), ["phase_out", "height_to_catch_m", "miss_m", "tilt_deg", "burn_time_s", "surface_x_cmd", "surface_z_cmd", "roll_cmd"]);
    let e = port_map(find_path(at + "/Engines"), ["engines_lit", "throttle_out", "thrust_n", "propellant_kg", "gimbal_x_rad", "gimbal_z_rad"]);
    let a = port_map(find_path(at + "/Aero"), ["mach", "wind_x", "surface_x", "surface_z", "surface_roll"]);
    let r = port_map(find_path(at + "/Arms"), ["arm_angle_rad", "arm_angle_deg", "load_n", "caught", "missed"]);
    let l = port_map(find_path(at + "/Loads"), ["load_factor"]);
    if v.position_y == () || g.phase_out == () || e.engines_lit == () || a.mach == () || r.arm_angle_rad == () || l.load_factor == () { return; }

    turn(this.world + "/Starbase/ArmEast", about_y(r.arm_angle_rad));
    turn(this.world + "/Starbase/ArmWest", about_y(-r.arm_angle_rad));
    let gimbal = quat_mul(about_x(e.gimbal_z_rad), about_z(-e.gimbal_x_rad));
    // Every landing engine swivels on its own pivot: all the same way to steer, and each up to 3 degrees round the
    // stage's axis for roll (LandingEngines.mo). The engines stand as in tools/build_scenes.py: three in the
    // middle, and round them the booster's ten.
    let roll = if g.roll_cmd == () { 0.0 } else { -0.0523 * (if g.roll_cmd > 1.0 { 1.0 } else if g.roll_cmd < -1.0 { -1.0 } else { g.roll_cmd }) };
    let count = if this.ship { 3 } else { 13 };
    for i in 0..count {
        let a = if i < 3 { 1.5707963 + 2.0943951 * i } else { 0.31415927 + 0.62831853 * (i - 3) };
        turn(at + "/Shape/Gimbal/E" + i, quat_mul(gimbal, [cos(a) * sin(roll / 2.0), 0.0, sin(a) * sin(roll / 2.0), cos(roll / 2.0)]));
    }
    if !this.ship {
        // Grid fins: each turns about its own arm to where its drive has brought it, up to 20 degrees; the two on the
        // sides turn against each other for roll. A fin turned about x sends the rising air to the south and is itself
        // pushed to the north, above the centre of mass: that turns the stage the other way about x.
        turn(at + "/Shape/FinEast", about_x(-0.35 * a.surface_x + 0.12 * a.surface_roll));
        turn(at + "/Shape/FinWest", about_x(-0.35 * a.surface_x - 0.12 * a.surface_roll));
        turn(at + "/Shape/FinSouth", about_z(-0.35 * a.surface_z));
    }
    if this.ship {
        // Flaps: where their drives have brought them, 25 degrees in the middle and up to 32 to each side, as in
        // LunCoSim's AttitudePilot. A flap that folds catches less air: the front pair spread and the rear pair folded
        // raise the nose, one side folded lets that side sink. Once the ship is upright all fold to 45 degrees.
        let rest = if g.phase_out > 0.5 && g.tilt_deg < 45.0 { 0.35 } else { 0.0 };
        this.rest += 0.03 * (rest - this.rest);
        let aft = 0.44 + this.rest + 0.56 * a.surface_x;
        let fore = 0.44 + this.rest - 0.56 * a.surface_x;
        let side = 0.25 * a.surface_roll;
        turn(at + "/Shape/AftEast", about_y(-aft - side));
        turn(at + "/Shape/AftWest", about_y(aft - side));
        turn(at + "/Shape/ForwardEast", about_y(-fore - side));
        turn(at + "/Shape/ForwardWest", about_y(fore - side));
    }

    // The camera on board shakes with the hull; its place and aim are those of tools/build_scenes.py. An object can be
    // turned on its parent but not shifted, so the shift, some millimetres, is shown as the turn that moves the picture
    // of a hull 15 m away as far.
    let s = port_map(find_path(at + "/Shake"), ["shake_x_m", "shake_z_m", "turn_x_deg", "turn_z_deg"]);
    if s.turn_z_deg != () {
        let aim = if this.ship { about_x(-80.0 / DEG) } else { quat_mul(about_y(40.0 / DEG), about_x(-78.0 / DEG)) };
        turn(at + "/Onboard", quat_mul(quat_mul(about_x(s.turn_x_deg / DEG - s.shake_z_m / 15.0), about_z(s.turn_z_deg / DEG + s.shake_x_m / 15.0)), aim));
    }

    // The tracking camera comes down with the vehicle and stops on the ground, framing vehicle and arms.
    let low = 98.0;
    this.aim = if v.position_y > low { v.position_y } else { low };
    let up = if this.aim - 170.0 > CAM[1] { this.aim - 170.0 } else { CAM[1] };
    let dx = v.position_x * 0.5 - CAM[0]; let dy = this.aim - up; let dz = v.position_z * 0.5 - CAM[2];
    let camera = find_path(this.world + "/Rig/Track");
    if known(camera) {
        // Sound is heard where the camera is; on the ground it also shakes the camera on its legs.
        write_ports(find_path(this.world + "/TrackSound"), [["listener_y_m", up]]);
        let legs = port_map(find_path(this.world + "/TrackLegs"), ["shake_x_m", "shake_y_m", "turn_x_deg", "turn_y_deg"]);
        if up > CAM[1] || legs.turn_y_deg == () { legs = #{ shake_x_m: 0.0, shake_y_m: 0.0, turn_x_deg: 0.0, turn_y_deg: 0.0 }; }
        check("Camera", cmd("TransformEntity", #{ entity_id: camera, translation: [CAM[0] + legs.shake_x_m, up + legs.shake_y_m, CAM[2]],
            rotation: quat_mul(about_y(atan(-dx, -dz) + legs.turn_y_deg / DEG), about_x(atan(dy, sqrt(dx * dx + dz * dz)) + legs.turn_x_deg / DEG)) }));
    }

    // The long lens on the beach stays where it is and turns after the vehicle. Noise, boom and ground shake it.
    let beach = find_path(this.world + "/Rig/Beach");
    if known(beach) {
        let legs = port_map(find_path(this.world + "/BeachLegs"), ["shake_x_m", "shake_y_m", "turn_x_deg", "turn_y_deg"]);
        if legs.turn_y_deg == () { legs = #{ shake_x_m: 0.0, shake_y_m: 0.0, turn_x_deg: 0.0, turn_y_deg: 0.0 }; }
        let bx = v.position_x - BEACH[0]; let by = this.aim - BEACH[1]; let bz = v.position_z - BEACH[2];
        check("Camera", cmd("TransformEntity", #{ entity_id: beach, translation: [BEACH[0] + legs.shake_x_m, BEACH[1] + legs.shake_y_m, BEACH[2]],
            rotation: quat_mul(about_y(atan(-bx, -bz) + legs.turn_y_deg / DEG), about_x(atan(by, sqrt(bx * bx + bz * bz)) + legs.turn_x_deg / DEG)) }));
    }

    // A camera that flies with the stage: it starts above and beside it, swings round it and comes down towards it, with the ground behind.
    // Its path is chosen for the picture.
    let sweep = find_path(this.world + "/Rig/Sweep");
    if known(sweep) {
        let t = clock_snapshot().world_sim_s; let ang = 0.5 + 0.32 * t; let far = if t < 8.0 { 118.0 - 5.0 * t } else { 78.0 };
        let rise = if t < 5.0 { 95.0 - 11.0 * t } else { 40.0 };
        let px = v.position_x + far * sin(ang); let py = v.position_y + rise; let pz = v.position_z + far * cos(ang);
        let sx = v.position_x - px; let sy = v.position_y + 4.0 - py; let sz = v.position_z - pz;
        check("Camera", cmd("TransformEntity", #{ entity_id: sweep, translation: [px, if py > 4.0 { py } else { 4.0 }, pz],
            rotation: quat_mul(about_y(atan(-sx, -sz)), about_x(atan(sy, sqrt(sx * sx + sz * sz)))) }));
    }

    // The flame takes its size and brightness from the engines' model, through the scene.
    turn(at + "/Exhausts", gimbal);

    if !this.opened { this.opened = true; check("Camera", cmd(if is_unattended() { "SetActiveCamera" } else { "SetUserCamera" }, #{ name: this.view })); }
    if is_unattended() { return; }
    let now = clock_snapshot().world_sim_s;
    if now < 1.0 { this.look(this.view); }
    // In the whole mission the ship's flight to orbit follows the booster's catch.
    if this.go_on && r.caught > 0.5 {
        if this.caught_at < 0.0 { this.caught_at = now; }
        if now - this.caught_at > 12.0 { this.go_on = false; open("sim/scenes/orbit.usda"); return; }
    }
    if now >= this.shown_at && now < this.shown_at + 0.1 { return; }
    this.shown_at = now;
    this.show(v, g, e, a, r, l);
}


fn look(name) {
    this.view = name;
    if name != "Follow" && name != "Ride" { check("Camera", cmd(if is_unattended() { "SetActiveCamera" } else { "SetUserCamera" }, #{ name: name })); return; }
    // The avatar follows and the mouse turns it. Follow keeps its directions; Ride turns with the stage.
    check("Camera", cmd("ObserveAvatar", #{}));
    check("Camera", cmd("FollowTarget", #{ target: find_path(this.world + "/Vehicle") }));
    check("Camera", cmd("SetCameraFollow", #{ distance_m: if this.ship { 130.0 } else { 180.0 }, height_m: 0.0, pitch_rad: -0.12, mode: if name == "Ride" { "body" } else { "stabilized" }, damping: 0.0 }));
}

fn open(path) {
    let id = query("ReadActiveTwinContract", #{}).twin_id;
    check("Scene", cmd("OpenTwinScene", #{ twin_id: id, relative_path: path }));
}

fn on_event(me, evt, ctx) {
    if evt.name != "runtime.ui.action" { return; }
    switch evt.value.action {
        "starship.restart" => check("Restart", cmd("RestartScene", #{ reset_document: false })),
        "starship.launch" => open("sim/scenes/launch.usda"),
        "starship.orbit" => open("sim/scenes/orbit.usda"),
        "starship.return" => open("sim/scenes/return.usda"),
        "starship.booster" => open("sim/scenes/booster_catch.usda"),
        "starship.ship" => open("sim/scenes/ship_catch.usda"),
        "starship.track" => this.look("Track"),
        "starship.catch" => this.look("Catch"),
        "starship.above" => this.look("Above"),
        "starship.onboard" => this.look("Onboard"),
        "starship.other" => notify(if this.ship { "The booster was caught 22 hours ago." } else { "The ship is on its way to orbit: press Orbit." }),
        "starship.free" => this.look("Follow"),
        "starship.ride" => this.look("Ride"),
        "starship.calm" => { write_ports(find(this.world + "/Vehicle/Aero"), [["wind_x", 0.0]]); },
        "starship.windy" => { write_ports(find(this.world + "/Vehicle/Aero"), [["wind_x", 10.0]]); },
        _ => {}
    }
}
