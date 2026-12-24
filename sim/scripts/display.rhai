// @timing presentation
// What the viewer sees around the flight: arms, engine gimbal and flaps turn as
// the models say, the tracking camera follows the vehicle, the panel shows the
// numbers. Nothing here changes the flight: that is in sim/models.
// Where the scenes put the tracking camera.
const CAM = [215.0, 14.0, 175.0];

// `find_path` gives -1 for a prim that is not there.
fn known(id) { id != () && id > 0 }

fn root() { if known(find_path("/ShipCatch")) { "/ShipCatch" } else { "/BoosterCatch" } }

fn check(what, reply) {
    if reply.ok != true { notify_kind(what + " rejected: " + reply.to_string(), "error"); }
}

fn ports(prim, names) {
    let values = #{};
    let record = if !known(prim) { () } else { read_ports(prim, names) };
    if record == () || record.ports == () { return values; }
    for port in record.ports { values[port.name] = port.value; }
    values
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

fn fixed(value, digits) {
    let k = if digits == 0 { 1.0 } else if digits == 1 { 10.0 } else { 100.0 };
    let r = (value * k).round() / k;
    if digits == 0 { "" + r.to_int() } else { "" + r }
}

fn on_start(me, ctx) {
    this.world = root();
    this.ship = this.world == "/ShipCatch";
    this.view = "Pad";
    this.opened = false;
    this.shown_at = -1.0;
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

fn clock_text(t) {
    let s = t.floor().to_int();
    let two = |n| if n < 10 { "0" + n } else { "" + n };
    "T+" + two.call(s / 3600) + ":" + two.call(s / 60 % 60) + ":" + two.call(s % 60)
}

fn show(v, g, e, a, r, l) {
    let speed = sqrt(v.velocity_x * v.velocity_x + v.velocity_y * v.velocity_y + v.velocity_z * v.velocity_z);
    let burn = if g.burn_time_s <= 0.0 { "-" } else { fixed(g.burn_time_s, 1) + " s" };
    let lit = e.engines_lit.round().to_int();
    let values = #{
        vehicle: #{ Text: if this.ship { "Ship 43" } else { "Booster 23" } },
        phase: #{ Text: phase_text(g.phase_out, g.height_to_catch_m, r.caught, r.missed, this.ship) },
        // Mission time at which sim/scenes/launch.usda and return.usda hand over.
        clock: #{ Text: clock_text((if this.ship { 81107.0 } else { 361.0 }) + clock_snapshot().world_sim_s) },
        other: #{ Text: if this.ship { "Booster 23: caught 22 hours ago" } else { "Ship 43: still burning to orbit" } },
        height_label: #{ Text: "Height above catch" }, offset_label: #{ Text: "Offset from arms" }, tilt_label: #{ Text: "Tilt" },
        burn_label: #{ Text: "Burn time" }, engine_title: #{ Text: "Landing burn" }, tower_title: #{ Text: "Tower" },
        arms_label: #{ Text: "Arm opening" }, rails_label: #{ Text: "Load on rails" }, wind_label: #{ Text: "Wind from west" },
        left_button: #{ Text: "No wind" }, right_button: #{ Text: "10 m/s wind" }, view_two: #{ Text: "Arms" }, view_three: #{ Text: "Above" },
        height: #{ Text: fixed(g.height_to_catch_m, 1) + " m" },
        speed: #{ Text: fixed(speed, 1) + " m/s" },
        mach: #{ Text: fixed(a.mach, 2) },
        offset: #{ Text: fixed(g.miss_m, 1) + " m" },
        tilt: #{ Text: fixed(g.tilt_deg, 1) + " deg" },
        engines: #{ Text: if lit > 0 { `${lit} at ${fixed(e.throttle_out * 100.0, 0)} %` } else { "off" } },
        thrust: #{ Text: fixed(e.thrust_n / 1.0e6, 1) + " MN" },
        propellant: #{ Text: fixed(e.propellant_kg / 1000.0, 1) + " t" },
        gforce: #{ Text: fixed(l.load_factor, 2) + " g" },
        burn: #{ Text: burn },
        arms: #{ Text: fixed(r.arm_angle_deg, 0) + " deg" },
        rails: #{ Text: fixed(r.load_n / 1.0e6, 2) + " MN" },
        wind: #{ Text: fixed(a.wind_x, 0) + " m/s" }
    };
    check("Panel", cmd("SetRuntimeUiValues", #{ namespace: "starship", values: values }));
}

fn on_tick(me, ctx) {
    let at = this.world + "/Vehicle";
    let v = ports(find_path(at), ["position_x", "position_y", "position_z", "velocity_x", "velocity_y", "velocity_z", "quat_x", "quat_y", "quat_z", "quat_w"]);
    let g = ports(find_path(at + "/Guidance"), ["phase_out", "height_to_catch_m", "miss_m", "tilt_deg", "burn_time_s", "surface_x_cmd", "surface_z_cmd"]);
    let e = ports(find_path(at + "/Engines"), ["engines_lit", "throttle_out", "thrust_n", "propellant_kg", "gimbal_x_rad", "gimbal_z_rad"]);
    let a = ports(find_path(at + "/Aero"), ["mach", "wind_x"]);
    let r = ports(find_path(at + "/Arms"), ["arm_angle_rad", "arm_angle_deg", "load_n", "caught", "missed"]);
    let l = ports(find_path(at + "/Loads"), ["load_factor"]);
    if v.position_y == () || g.phase_out == () || e.engines_lit == () || a.mach == () || r.arm_angle_rad == () || l.load_factor == () { return; }

    print("TLM," + clock_snapshot().world_sim_s + "," + (if this.ship { "Ship" } else { "Booster" }) + "," + ((if this.ship { 81107.0 } else { 361.0 }) + clock_snapshot().world_sim_s) + "," + v.position_y + "," + sqrt(v.velocity_x*v.velocity_x + v.velocity_y*v.velocity_y + v.velocity_z*v.velocity_z) + "," + e.engines_lit + ",1.0," + g.phase_out + "," + r.caught + ",x," + (1.0 - 2.0*(v.quat_x*v.quat_x + v.quat_z*v.quat_z)));
    print("TLM," + clock_snapshot().world_sim_s + "," + (if this.ship { "Ship" } else { "Booster" }) + "," + ((if this.ship { 81107.0 } else { 361.0 }) + clock_snapshot().world_sim_s) + "," + v.position_y + "," + sqrt(v.velocity_x*v.velocity_x + v.velocity_y*v.velocity_y + v.velocity_z*v.velocity_z) + "," + e.engines_lit + ",1.0," + g.phase_out + "," + r.caught + ",x," + (1.0 - 2.0*(v.quat_x*v.quat_x + v.quat_z*v.quat_z)));
    turn(this.world + "/Starbase/ArmEast", about_y(r.arm_angle_rad));
    turn(this.world + "/Starbase/ArmWest", about_y(-r.arm_angle_rad));
    let gimbal = quat_mul(about_x(e.gimbal_z_rad), about_z(-e.gimbal_x_rad));
    turn(at + "/Shape/Gimbal", gimbal);
    if !this.ship {
        // Grid fins: each turns about its own arm, as far as the guidance asks, up to 20 degrees.
        let fx = if g.surface_x_cmd == () { 0.0 } else { 0.35 * g.surface_x_cmd };
        let fz = if g.surface_z_cmd == () { 0.0 } else { 0.35 * g.surface_z_cmd };
        turn(at + "/Shape/FinEast", about_x(fx));
        turn(at + "/Shape/FinWest", about_x(fx));
        turn(at + "/Shape/FinSouth", about_z(fz));
    }
    if this.ship {
        // Flaps: spread in the fall, moving with the demand; folded back under power.
        let falling = g.phase_out < 0.5;
        let aft = if falling { 0.35 - 0.3 * g.surface_x_cmd } else { 0.5 };
        let fore = if falling { 0.35 + 0.3 * g.surface_x_cmd } else { 0.5 };
        turn(at + "/Shape/AftEast", about_y(-aft));
        turn(at + "/Shape/AftWest", about_y(aft));
        turn(at + "/Shape/ForwardEast", about_y(-fore));
        turn(at + "/Shape/ForwardWest", about_y(fore));
    }

    // The tracking camera comes down with the vehicle and stops on the ground, framing vehicle and arms.
    let low = 98.0;
    this.aim = if v.position_y > low { v.position_y } else { low };
    let up = if this.aim - 170.0 > CAM[1] { this.aim - 170.0 } else { CAM[1] };
    let dx = v.position_x * 0.5 - CAM[0]; let dy = this.aim - up; let dz = v.position_z * 0.5 - CAM[2];
    let camera = find_path(this.world + "/Rig/Track");
    if known(camera) {
        check("Camera", cmd("TransformEntity", #{ entity_id: camera, translation: [CAM[0], up, CAM[2]],
            rotation: quat_mul(about_y(atan(-dx, -dz)), about_x(atan(dy, sqrt(dx * dx + dz * dz)))) }));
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
