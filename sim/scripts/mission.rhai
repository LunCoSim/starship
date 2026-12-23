// @timing presentation
// What the viewer sees of the far flight. The point-mass models in sim/models
// say how high and how far the vehicle is and where its nose points; this
// script puts it there over LunCoSim's Earth, fades the sky, runs the panel and
// opens the next part of the mission. Nothing here changes the flight.
const RADIUS = 6373900.0;     // the models' Earth radius at the pad

fn known(id) { id != () && id > 0 }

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

fn about_x(angle) { [sin(angle / 2.0), 0.0, 0.0, cos(angle / 2.0)] }
fn about_y(angle) { [0.0, sin(angle / 2.0), 0.0, cos(angle / 2.0)] }
fn about_z(angle) { [0.0, 0.0, sin(angle / 2.0), cos(angle / 2.0)] }
fn quat_mul(a, b) {
    [a[3]*b[0] + a[0]*b[3] + a[1]*b[2] - a[2]*b[1],
     a[3]*b[1] - a[0]*b[2] + a[1]*b[3] + a[2]*b[0],
     a[3]*b[2] + a[0]*b[1] - a[1]*b[0] + a[2]*b[3],
     a[3]*b[3] - a[0]*b[0] - a[1]*b[1] - a[2]*b[2]]
}
fn turn(path, q) { let id = find_path(path); if known(id) { set_local_rotation(id, q); } }

fn fixed(value, digits) {
    let k = if digits == 0 { 1.0 } else if digits == 1 { 10.0 } else { 100.0 };
    let r = (value * k).round() / k;
    if digits == 0 { "" + r.to_int() } else { "" + r }
}
fn clock_text(t) {
    let s = t.abs().floor().to_int();
    let two = |n| if n < 10 { "0" + n } else { "" + n };
    (if t < 0.0 { "T-" } else { "T+" }) + two.call(s / 3600) + ":" + two.call(s / 60 % 60) + ":" + two.call(s % 60)
}

fn on_start(me, ctx) {
    this.world = if known(find_path("/Launch")) { "/Launch" } else if known(find_path("/Orbit")) { "/Orbit" } else { "/Return" };
    this.both = this.world == "/Launch";
    this.stage = if this.both { "Booster" } else { "Ship" };       // the one the camera and the panel follow
    this.view = if this.both { "Pad" } else { "Track" };
    this.opened = false; this.left = false; this.sea = true;
    this.shown_at = -1.0; this.air = -1.0; this.refused = 0; this.space = false; this.done_at = -1.0;
    subscribe("runtime.ui.action");
}

fn phase_text(f, booster) {
    let p = f.phase_out.round().to_int();
    if booster {
        return switch p {
            0 => "On the pad",
            1 => if f.engines_lit < 0.5 { "Hot staging" } else if f.clock_s < 50.0 || f.mach > 2.0 { "Ascent" } else { "Ascent, largest air load" },
            2 => "Hot staging", 3 => "Booster: boostback burn",
            4 => if f.climb_mps > 0.0 { "Booster: coasting up" } else { "Booster: falling back" }, _ => "Booster: landing next" };
    }
    switch p {
        0 => "On the booster", 1 => "Ship: burn to orbit", 2 => "Ship: coasting up", 3 => "Ship: insertion burn", 4 => "In orbit",
        5 => "Deorbit burn", 6 => if f.height_m > 120000.0 { "Falling out of orbit" } else if f.mach > 1.2 { "Reentry" } else { "Belly-first fall" },
        _ => "Ship: landing next"
    }
}

/// What the stage that is not followed does meanwhile.
fn other_text(booster, ship) {
    if !this.both { return "Booster 23: caught at T+00:06:49"; }
    if booster.phase_out < 1.5 { return "Booster 23 and Ship 43 fly together"; }
    let o = if this.stage == "Booster" { ship } else { booster };
    let name = if this.stage == "Booster" { "Ship 43" } else { "Booster 23" };
    name + ": " + fixed(o.height_m / 1000.0, 0) + " km up, " + fixed(o.range_m / 1000.0, 0) + " km away"
}

fn show(f, booster, ship) {
    let lit = f.engines_lit.round().to_int();
    let orbiting = this.stage == "Ship";
    let values = #{
        vehicle: #{ Text: if this.both && booster.phase_out < 1.5 { "Starship Flight 16" } else if orbiting { "Ship 43" } else { "Booster 23" } },
        phase: #{ Text: this.phase_text(f, !orbiting) },
        other: #{ Text: this.other_text(booster, ship) },
        clock: #{ Text: clock_text(f.clock_s) },
        height_label: #{ Text: "Height" }, height: #{ Text: fixed(f.height_m / 1000.0, 1) + " km" },
        speed: #{ Text: fixed(f.speed_mps, 0) + " m/s" },
        mach: #{ Text: if f.height_m > 100000.0 { "-" } else { fixed(f.mach, 2) } },
        offset_label: #{ Text: "Distance from tower" }, offset: #{ Text: fixed(f.range_m.abs() / 1000.0, 1) + " km" },
        tilt_label: #{ Text: "Nose from vertical" }, tilt: #{ Text: fixed(f.pitch_deg, 0) + " deg" },
        engines: #{ Text: if lit > 0 { `${lit} at ${fixed(f.throttle_out * 100.0, 0)} %` } else { "off" } },
        thrust: #{ Text: fixed(f.thrust_n / 1.0e6, 1) + " MN" },
        propellant: #{ Text: fixed(f.propellant_kg / 1000.0, 0) + " t" },
        gforce: #{ Text: fixed(f.load_factor, 2) + " g" },
        burn_label: #{ Text: "Air load" }, burn: #{ Text: fixed(f.dynamic_pressure_pa / 1000.0, 1) + " kPa" },
        engine_title: #{ Text: "Engines" }, tower_title: #{ Text: "Path" },
        arms_label: #{ Text: if orbiting { "Highest point" } else { "Climb rate" } },
        arms: #{ Text: if orbiting { fixed(f.apogee_now_m / 1000.0, 0) + " km" } else { fixed(f.climb_mps, 0) + " m/s" } },
        rails_label: #{ Text: if orbiting { "Lowest point" } else { "Speed downrange" } },
        rails: #{ Text: if orbiting { if f.perigee_now_m < 0.0 { "below ground" } else { fixed(f.perigee_now_m / 1000.0, 0) + " km" } } else { fixed(f.downrange_mps, 0) + " m/s" } },
        wind_label: #{ Text: "Time-lapse" }, wind: #{ Text: fixed(f.pace, 0) + " x" },
        left_button: #{ Text: "Real time" }, right_button: #{ Text: "Time-lapse" },
        view_two: #{ Text: "Pad" }, view_three: #{ Text: "Globe" }
    };
    check("Panel", cmd("SetRuntimeUiValues", #{ namespace: "starship", values: values }));
}

fn next_part() {
    if this.world == "/Launch" { this.open("sim/scenes/mission_booster_catch.usda"); }
    else if this.world == "/Orbit" { this.open("sim/scenes/return.usda"); }
    else { this.open("sim/scenes/ship_catch.usda"); }
}

fn flight(stage) {
    let names = ["clock_s", "pace", "height_m", "range_m", "climb_mps", "downrange_mps", "speed_mps", "mach", "dynamic_pressure_pa", "thrust_n", "throttle_out", "engines_lit", "propellant_kg", "load_factor", "pitch_deg", "phase_out"];
    if stage == "Ship" { names += ["apogee_now_m", "perigee_now_m"]; }
    let f = ports(find_path(this.world + "/" + stage + "Flight"), names);
    if f.phase_out == () || f.height_m == () || f.height_m < 1.0 { return (); }
    f
}

fn move_to(path, at, rotation) {
    let id = find_path(path);
    if known(id) { check(path, cmd("TransformEntity", #{ entity_id: id, translation: at, rotation: rotation })); }
}

/// Put a stage over the round Earth, in the pad's own axes; returns its place.
fn place(stage, f) {
    let a = f.range_m / RADIUS;
    let r = RADIUS + f.height_m;
    let at = [r * sin(a), r * cos(a) - RADIUS, 0.0];
    move_to(this.world + "/" + stage, at, about_z(-a));
    turn(this.world + "/" + stage + "/Body", about_z(-f.pitch_deg / 57.29578));
    at
}

fn on_tick(me, ctx) {
    if this.left { return; }
    let w = this.world;
    let ship = this.flight("Ship");
    let booster = if this.both { this.flight("Booster") } else { () };
    if ship == () || (this.both && booster == ()) { return; }
    let f = if this.stage == "Ship" { ship } else { booster };

    let ship_at = this.place("Ship", ship);
    let booster_at = if this.both { this.place("Booster", booster) } else { () };
    let at = if this.stage == "Ship" { ship_at } else { booster_at };
    let falling = ship.phase_out > 5.5;
    let aft = if falling { 0.35 } else { 1.2 };
    for flap in [["AftEast", -aft], ["AftWest", aft], ["ForwardEast", -aft], ["ForwardWest", aft]] { turn(w + "/Ship/Body/Shape/" + flap[0], about_y(flap[1])); }

    // From space: a camera straight above and a marker large enough to see.
    if this.view == "Globe" {
        let a = f.range_m / RADIUS;
        move_to(w + "/Above", at, about_z(-a));
        move_to(w + "/Marker", at, about_z(-a));
    }

    // Less air overhead, darker sky.
    let air = if this.view == "Globe" { 0.0 } else { exp(-f.height_m / 14000.0) };
    if this.refused < 20 && (air - this.air).abs() > 0.01 {
        let id = find_path(w + "/SkyBackdrop");
        // Refused while the shader still loads, and in a window always.
        if known(id) && cmd("SetObjectProperty", #{ entity_id: id, property: "air", value: "" + air }).ok == true { this.air = air; }
        else { this.refused += 1; }
    }
    let space = air < 0.12;
    // Sent again in the first second: the scene may still be loading.
    if space != this.space || clock_snapshot().world_sim_s < 1.0 { this.space = space; move_to(w + "/Space", [0.0, if space { -RADIUS } else { 1.0e9 }, 0.0], [0.0, 0.0, 0.0, 1.0]); }
    // The flat sea around the pad would hide the round Earth.
    let sea = f.height_m < 2500.0 && this.view != "Globe";
    if sea != this.sea { this.sea = sea; move_to(w + "/Starbase/Horizon", [0.0, if sea { 0.0 } else { -200000.0 }, 0.0], [0.0, 0.0, 0.0, 1.0]); }

    // The pad camera follows the vehicle from the ground.
    let dx = at[0] - 620.0; let dy = at[1] + 20.0 - 9.0; let dz = -520.0;
    turn(w + "/Pad", quat_mul(about_y(atan(-dx, -dz)), about_x(atan(dy, sqrt(dx * dx + dz * dz)))));
    // From the pad the vehicle is soon too small to see.
    if this.view == "Pad" && this.both && f.height_m > 2200.0 { this.look("Track"); }

    if !this.opened { this.opened = true; this.look(this.view); }
    if is_unattended() { return; }
    let now = clock_snapshot().world_sim_s;
    // A window picks its own first camera while the scene loads.
    if now < 1.0 { this.look(this.view); }
    glow(w + "/ShipGlow", ship_at, about_z(-ship.range_m / RADIUS - ship.pitch_deg / 57.29578), 22.0, ship.engines_lit);
    if this.both { glow(w + "/BoosterGlow", booster_at, about_z(-booster.range_m / RADIUS - booster.pitch_deg / 57.29578), 27.0, booster.engines_lit); }
    // Each part ends by opening the next one: the booster's landing, the ship's climb, its reentry, its landing.
    let over = if w == "/Orbit" { ship.phase_out > 3.5 } else if this.both { booster.phase_out > 4.5 } else { ship.phase_out > 6.5 };
    if over {
        if this.done_at < 0.0 { this.done_at = now; }
        if now - this.done_at > (if w == "/Orbit" { 20.0 } else { 0.1 }) { this.left = true; this.next_part(); return; }
    }
    if now >= this.shown_at && now < this.shown_at + 0.1 { return; }
    this.shown_at = now;
    this.show(f, booster, ship);
}

/// The plain flame that windows show, put `down` metres below the reference point `at`.
fn glow(path, at, q, down, lit) {
    let id = find_path(path);
    if !known(id) { return; }
    let n = [2.0 * (q[0]*q[1] - q[3]*q[2]), 1.0 - 2.0 * (q[0]*q[0] + q[2]*q[2]), 2.0 * (q[1]*q[2] + q[3]*q[0])];
    let place = if lit > 0.5 { [at[0] - down * n[0], at[1] - down * n[1], at[2] - down * n[2]] } else { [0.0, -1.0e9, 0.0] };
    check("Flame", cmd("TransformEntity", #{ entity_id: id, translation: place, rotation: q }));
}

fn look(name) {
    this.view = name;
    if name != "Globe" { move_to(this.world + "/Marker", [0.0, -RADIUS, 0.0], [0.0, 0.0, 0.0, 1.0]); }
    let camera = if name == "Track" || name == "Onboard" { this.stage + name } else { name };
    check("Camera", cmd("SetActiveCamera", #{ name: camera }));
}

fn open(path) {
    let id = query("ReadActiveTwinContract", #{}).twin_id;
    check("Scene", cmd("OpenTwinScene", #{ twin_id: id, relative_path: path }));
}

fn on_event(me, evt, ctx) {
    if evt.name != "runtime.ui.action" { return; }
    switch evt.value.action {
        "starship.restart" => check("Restart", cmd("RestartScene", #{ reset_document: false })),
        "starship.launch" => this.open("sim/scenes/launch.usda"),
        "starship.booster" => this.open("sim/scenes/booster_catch.usda"),
        "starship.orbit" => this.open("sim/scenes/orbit.usda"),
        "starship.return" => this.open("sim/scenes/return.usda"),
        "starship.ship" => this.open("sim/scenes/ship_catch.usda"),
        "starship.track" => this.look("Track"),
        "starship.catch" => this.look("Pad"),
        "starship.above" => this.look("Globe"),
        "starship.onboard" => this.look("Onboard"),
        "starship.other" => {
            if this.both { this.stage = if this.stage == "Ship" { "Booster" } else { "Ship" }; this.look("Track"); }
            else { notify("The booster is already back on the tower."); }
        },
        "starship.free" => this.look("Avatar"),
        "starship.calm" => { write_ports(find_path(this.world + (if this.both { "/BoosterFlight" } else { "/ShipFlight" })), [["warp", 1.0]]); },
        "starship.windy" => { write_ports(find_path(this.world + (if this.both { "/BoosterFlight" } else { "/ShipFlight" })), [["warp", 0.0]]); },
        _ => {}
    }
}
