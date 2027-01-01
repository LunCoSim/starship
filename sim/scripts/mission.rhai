// @timing presentation
// What the viewer sees of the far flight. The point-mass models in sim/models
// say how high and how far the vehicle is and where its nose points; this
// script puts it there over LunCoSim's Earth, fades the sky, runs the panel and
// opens the next part of the mission. Nothing here changes the flight.
const RIDE = 67.3;           // m, between the two stages' reference points while they fly together
const DEG = 57.29577951;       // degrees in a radian
const RADIUS = 6373900.0;     // the models' Earth radius at the pad
// As in OrbitCoast.mo: the Earth's gravity (m3/s2) and turning (rad/s), and the cosine and sine of the pad's latitude.
const GRAVITY = 3.986004418e14;
const SPIN = 7.292115e-5;
const PAD_COS = 0.898819;
const PAD_SIN = 0.438321;

fn known(id) { id != () && id > 0 }

fn check(what, reply) {
    if reply.ok != true { notify_kind(what + " rejected: " + reply.to_string(), "error"); }
}

fn about_x(angle) { quat_from_axis_angle(vec3(1.0, 0.0, 0.0), angle) }
fn about_y(angle) { quat_from_axis_angle(vec3(0.0, 1.0, 0.0), angle) }
fn about_z(angle) { quat_from_axis_angle(vec3(0.0, 0.0, 1.0), angle) }
fn turn(path, q) { let id = find_path(path); if known(id) { set_local_rotation(id, quat_array(q)); } }

fn on_start(me, ctx) {
    this.world = "/Return";
    for w in ["/Launch", "/Orbit", "/Coast"] { if known(find_path(w)) { this.world = w; } }
    this.both = this.world == "/Launch";
    this.stack = this.world + (if this.both { "/Rig/Stack" } else { "/Stack" });
    this.stage = if this.both { "Booster" } else { "Ship" };       // the one the camera and the panel follow
    this.view = if this.both { "Pad" } else { this.chase() };
    this.opened = false; this.left = false; this.sea = true; this.country = true;
    this.shown_at = -1.0; this.done_at = -1.0; this.sun_at = -1.0e9;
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
        4 | 5 if this.world == "/Coast" => if f.clock_s > 2087.0 && f.clock_s < 4510.0 { "In orbit: releasing 24 satellites" } else { "In orbit" },
        0 => "On the booster", 1 => "Ship: burn to orbit", 2 => "Ship: coasting up", 3 => "Ship: insertion burn", 4 => "In orbit",
        5 => "Deorbit burn", 6 => if f.height_m > 120000.0 { "Falling out of orbit" } else if f.mach > 1.2 { "Reentry" } else { "Belly-first fall" },
        _ => "Ship: landing next"
    }
}

/// What the stage that is not followed does meanwhile.
fn other_text(booster, ship) {
    if !this.both { return if this.world == "/Coast" { "Orbit " + (ship.orbits.floor().to_int() + 1) + " of 15" } else { "Booster 23: caught at T+00:06:29" }; }
    if booster.phase_out < 1.5 { return "Booster 23 and Ship 43 fly together"; }
    let o = if this.stage == "Booster" { ship } else { booster };
    let name = if this.stage == "Booster" { "Ship 43" } else { "Booster 23" };
    name + ": " + fixed_text(o.height_m / 1000.0, 0) + " km up, " + fixed_text(o.range_m / 1000.0, 0) + " km away"
}

fn show(f, booster, ship) {
    let lit = f.engines_lit.round().to_int();
    let orbiting = this.stage == "Ship";
    let values = #{
        vehicle: #{ Text: if this.both && booster.phase_out < 1.5 { "Starship Flight 16" } else if orbiting { "Ship 43" } else { "Booster 23" } },
        phase: #{ Text: this.phase_text(f, !orbiting) },
        other: #{ Text: this.other_text(booster, ship) },
        clock: #{ Text: mission_clock(f.clock_s) },
        height_label: #{ Text: "Height" }, height: #{ Text: fixed_text(f.height_m / 1000.0, 1) + " km" },
        speed: #{ Text: fixed_text(f.speed_mps, 0) + " m/s" },
        mach: #{ Text: if f.height_m > 100000.0 { "-" } else { fixed_text(f.mach, 2) } },
        offset_label: #{ Text: "Distance from tower" }, offset: #{ Text: fixed_text(f.range_m.abs() / 1000.0, 1) + " km" },
        tilt_label: #{ Text: "Nose from vertical" }, tilt: #{ Text: fixed_text(f.pitch_deg, 0) + " deg" },
        engines: #{ Text: if lit > 0 { `${lit} at ${fixed_text(f.throttle_out * 100.0, 0)} %` } else { "off" } },
        thrust: #{ Text: fixed_text(f.thrust_n / 1.0e6, 1) + " MN" },
        propellant: #{ Text: fixed_text(f.propellant_kg / 1000.0, 0) + " t" },
        gforce: #{ Text: fixed_text(f.load_factor, 2) + " g" },
        burn_label: #{ Text: "Air load" }, burn: #{ Text: fixed_text(f.dynamic_pressure_pa / 1000.0, 1) + " kPa" },
        engine_title: #{ Text: "Engines" }, tower_title: #{ Text: "Path" },
        arms_label: #{ Text: if orbiting { "Highest point" } else { "Climb rate" } },
        arms: #{ Text: if orbiting { fixed_text(f.apogee_now_m / 1000.0, 0) + " km" } else { fixed_text(f.climb_mps, 0) + " m/s" } },
        rails_label: #{ Text: if orbiting { "Lowest point" } else { "Speed downrange" } },
        rails: #{ Text: if orbiting { if f.perigee_now_m < 0.0 { "below ground" } else { fixed_text(f.perigee_now_m / 1000.0, 0) + " km" } } else { fixed_text(f.downrange_mps, 0) + " m/s" } },
        wind_label: #{ Text: "Time-lapse" }, wind: #{ Text: fixed_text(f.pace, 0) + " x" },
        left_button: #{ Text: "Real time" }, right_button: #{ Text: "Time-lapse" },
        view_two: #{ Text: "Pad" }, view_three: #{ Text: "Globe" }
    };
    if this.world == "/Return" && f.phase_out > 5.5 {
        let heat = port_map(find_path("/Return/Stack/Ship/Body/Reentry/Shield"), ["surface_k", "steel_k"]);
        if heat.steel_k != () {
            values.arms_label = #{ Text: "Tile face" }; values.arms = #{ Text: fixed_text(heat.surface_k - 273.15, 0) + " C" };
            values.rails_label = #{ Text: "Steel behind it" }; values.rails = #{ Text: fixed_text(heat.steel_k - 273.15, 0) + " C" };
        }
    }
    check("Panel", cmd("SetRuntimeUiValues", #{ namespace: "starship", values: values }));
}

/// What the far flight's models give, as a start for the next model of the kind of ShipFlight.
fn flight_start(f) {
    [["start_clock_s", f.clock_s], ["propellant_start_kg", f.propellant_kg],
     ["start_x_m", f.place_x_m], ["start_y_m", f.place_y_m], ["start_z_m", f.place_z_m],
     ["start_vx_mps", f.velocity_x_mps], ["start_vy_mps", f.velocity_y_mps], ["start_vz_mps", f.velocity_z_mps]]
}

/// From the pad's axes, which turn with the Earth, to axes that stand still: the pad's meridian at liftoff, east of it,
/// north. `turned` is the Earth's turn since liftoff (rad).
fn still(v, turned) {
    let out = PAD_COS * v.y + PAD_SIN * v.z;
    vec3(cos(turned) * out - sin(turned) * v.x, sin(turned) * out + cos(turned) * v.x, PAD_SIN * v.y - PAD_COS * v.z)
}

/// The same place and speed as the orbit that OrbitCoast.mo follows; `orbit_elements` of tools/build_scenes.py is the same sum.
fn orbit_start(f) {
    let turned = SPIN * f.clock_s;
    let p = still(vec3(f.place_x_m, f.place_y_m + RADIUS, f.place_z_m), turned);
    let v = still(vec3(f.velocity_x_mps, f.velocity_y_mps, f.velocity_z_mps), turned) + vcross(vec3(0.0, 0.0, SPIN), p);
    let momentum = vcross(p, v);
    let size = vlen(momentum);
    let node = atan(momentum.x, -momentum.y);
    let rising = vec3(cos(node), sin(node), 0.0);
    let further = vcross(vnorm(momentum), rising);
    let eccentricity = vcross(v, momentum) * (1.0 / GRAVITY) - vnorm(p);
    [["start_clock_s", f.clock_s], ["propellant_start_kg", f.propellant_kg], ["start_momentum", size],
     ["start_ex", vdot(eccentricity, rising)], ["start_ey", vdot(eccentricity, further)],
     ["start_inclination_rad", acos(momentum.z / size)], ["start_node_rad", node],
     ["start_angle_rad", atan(vdot(p, further), vdot(p, rising))]]
}

/// The next part starts as this one ended. `off` is how far the hull stands off its path's attitude. The far flight has
/// no rate of turn of the hull, so a landing starts without one. A scene opened on its own starts from its own numbers.
fn next_part(f, off) {
    if this.world == "/Launch" { this.open_from("sim/scenes/mission_booster_catch.usda", landing_start("/BoosterCatch", f, off)); }
    else if this.world == "/Orbit" { this.open_from("sim/scenes/coast.usda", #{ start_parameters: [#{ path: "/Coast/ShipFlight", values: orbit_start(f) }] }); }
    else if this.world == "/Coast" { this.open_from("sim/scenes/return.usda", #{ start_parameters: [#{ path: "/Return/ShipFlight", values: flight_start(f) }] }); }
    else { this.open_from("sim/scenes/ship_catch.usda", landing_start("/ShipCatch", f, off)); }
}

fn landing_start(world, f, off) {
    let vehicle = world + "/Vehicle";
    #{
        start_bodies: [#{ path: vehicle, position: [f.place_x_m, f.place_y_m, f.place_z_m], rotation: quat_array(attitude(f) * off),
            velocity: [f.velocity_x_mps, f.velocity_y_mps, f.velocity_z_mps] }],
        start_parameters: [#{ path: vehicle + "/Engines", values: [["initial_propellant_kg", f.propellant_kg]] }]
    }
}

fn flight(stage) {
    let names = ["clock_s", "pace", "height_m", "range_m", "climb_mps", "downrange_mps", "speed_mps", "mach", "dynamic_pressure_pa", "thrust_n", "throttle_out", "engines_lit", "propellant_kg", "load_factor", "pitch_deg", "phase_out",
        "place_x_m", "place_y_m", "place_z_m", "velocity_x_mps", "velocity_y_mps", "velocity_z_mps", "nose_x", "nose_y", "nose_z", "back_x", "back_y", "back_z", "heading_x", "heading_y", "heading_z"];
    if stage == "Ship" { names += ["apogee_now_m", "perigee_now_m", if this.world == "/Coast" { "orbits" } else { "heating_w_m2" }]; }
    let f = port_map(find_path(this.world + "/" + stage + "Flight"), names);
    if f.phase_out == () || f.height_m == () || f.height_m < 1.0 { return (); }
    f
}

fn move_to(path, at, rotation) {
    let id = find_path(path);
    if known(id) { check(path, cmd("TransformEntity", #{ entity_id: id, translation: at, rotation: quat_array(rotation) })); }
}

/// The camera on a hull looks down along it from where tools/build_scenes.py puts it, and shakes with the hull and its
/// bracket. An object can be turned on its parent but not shifted, so the shift, some millimetres, is shown as the turn
/// that moves the picture of a hull 15 m away as far.
fn shake_onboard(stage, model) {
    let s = port_map(find_path(this.world + "/" + model), ["shake_x_m", "shake_z_m", "turn_x_deg", "turn_z_deg"]);
    if s.turn_z_deg == () { return; }
    turn(this.stack + "/" + stage + "/Body/" + stage + "Onboard", about_x(s.turn_x_deg / DEG - s.shake_z_m / 15.0) * about_z(s.turn_z_deg / DEG + s.shake_x_m / 15.0) * about_y(40.0 / DEG) * about_x(-72.0 / DEG));
}

/// The turn whose +Y runs along `y` and whose +Z comes closest to `z`.
fn facing(y, z) { quat_from_directions(vec3(0.0, 1.0, 0.0), y, vec3(0.0, 0.0, 1.0), z) }

/// How far a hull stands off the attitude that its path asks for, from its autopilot.
fn stands_off(pilot) {
    if pilot.roll_deg == () { return quat_identity(); }
    about_x(pilot.pitch_deg / DEG) * about_z(pilot.yaw_deg / DEG) * about_y(pilot.roll_deg / DEG)
}

/// Along the Earth's axis to the south, seen from 25.997 degrees north where +Z is south.
fn south_pole() { vec3(0.0, -0.438324, 0.898817) }

/// The attitude that a stage's path asks for.
fn attitude(f) { facing(vec3(f.nose_x, f.nose_y, f.nose_z), vec3(f.back_x, f.back_y, f.back_z)) }

/// Put a stage where its model says; the cameras that travel with it stay level and look across its path.
/// `off` is how far the hull stands off the attitude its path asks for, in its own axes.
fn place(stage, f, off) {
    let at = [f.place_x_m, f.place_y_m, f.place_z_m];
    let up = vnorm(vec3(at[0], at[1] + RADIUS, at[2]));
    let aside = vcross(vec3(f.heading_x, f.heading_y, f.heading_z), up);
    let level = facing(up, aside);
    let hull = attitude(f) * off;
    let path = this.stack + "/" + stage;
    move_to(path, at, level);
    turn(path + "/Body", quat_inverse(level) * hull);
    turn(path + "/Compass", quat_inverse(level) * facing(up, south_pole()));
    // Where the side camera stands, counted from south towards east.
    let south = vnorm(vcross(vcross(up, south_pole()), up));
    #{ at: at, level: level, hull: hull, side: atan(vdot(aside, vcross(up, south)), vdot(aside, south)) }
}

/// The sun over the pad, from the date and the time of day of the flight (21 December, liftoff 21:13 UTC).
fn sun(clock) {
    let h = (41.6 + clock * 15.0 / 3600.0) / 57.29578;
    let across = 0.91746;  let north = -0.39783;       // cosine and sine of the sun's 23.44 degrees south
    let x = across * cos(h);
    let s = [-across * sin(h), 0.898819 * x + 0.438321 * north, 0.438321 * x - 0.898819 * north];
    turn(this.world + "/Sun", about_y(atan(s[0], s[2])) * about_x(-asin(s[1])));
}

fn on_tick(me, ctx) {
    if this.left { return; }
    let w = this.world;
    let ship = this.flight("Ship");
    let booster = if this.both { this.flight("Booster") } else { () };
    if ship == () || (this.both && booster == ()) { return; }
    let f = if this.stage == "Ship" { ship } else { booster };
    let lead = if this.both { booster } else { ship };

    // The carrier of all stages goes first; see tools/build_scenes.py.
    move_to(this.stack, [lead.place_x_m, lead.place_y_m, lead.place_z_m], quat_identity());
    let b = if this.both { port_map(find_path(w + "/BoosterPilot"), ["pitch_deg", "yaw_deg", "roll_deg", "swivel_x_deg", "swivel_z_deg", "fin_east_deg", "fin_west_deg", "fin_south_deg"]) } else { #{ roll_deg: () } };
    let booster_at = if this.both { this.place("Booster", booster, stands_off(b)) } else { () };
    // Until staging the ship stands on the booster. Its own model follows the booster to within a metre,
    // so it leaves from where it is drawn.
    if this.both && booster.phase_out < 1.5 {
        for a in ["x", "y", "z"] {
            for n in ["nose_", "heading_"] { ship[n + a] = booster[n + a]; }
            ship["place_" + a + "_m"] = booster["place_" + a + "_m"] + RIDE * booster["nose_" + a];
        }
    }
    // The ship has inertia of its own: its autopilot turns it with engines, gas jets or flaps and never holds it quite still.
    let p = if w == "/Coast" { #{ roll_deg: () } } else { port_map(find_path(w + "/Pilot"), ["forward_right_deg", "forward_left_deg", "aft_right_deg", "aft_left_deg", "pitch_deg", "yaw_deg", "roll_deg"]) };
    let steered = p.roll_deg != () && ship.phase_out > 0.5;
    let off = if steered { stands_off(p) } else { quat_identity() };
    let ship_at = this.place("Ship", ship, off);
    let here = if this.stage == "Ship" { ship_at } else { booster_at };
    let at = here.at;
    this.side = here.side;
    if (f.clock_s - this.sun_at).abs() > 20.0 { this.sun_at = f.clock_s; this.sun(f.clock_s); }
    let folds = if steered { [p.aft_right_deg, p.aft_left_deg, p.forward_right_deg, p.forward_left_deg] } else { [45.0, 45.0, 45.0, 45.0] };
    let i = 0;
    for flap in [["AftEast", -1.0], ["AftWest", 1.0], ["ForwardEast", -1.0], ["ForwardWest", 1.0]] { turn(this.stack + "/Ship/Body/Shape/" + flap[0], about_y(flap[1] * folds[i] / DEG)); i += 1; }
    // Until they part, both stages shake as one hull.
    let apart = !this.both || booster.phase_out > 1.5;
    this.shake_onboard("Ship", if apart { "ShipShake" } else { "ShipStackShake" });
    if this.both { this.shake_onboard("Booster", if apart { "BoosterShake" } else { "BoosterStackShake" }); }
    // Its engines swivel to steer, and in the fall its grid fins turn, as BoosterPilot.mo says.
    if b.roll_deg != () {
        turn(this.stack + "/Booster/Body/Shape/FinEast", about_x(b.fin_east_deg / DEG));
        turn(this.stack + "/Booster/Body/Shape/FinWest", about_x(b.fin_west_deg / DEG));
        turn(this.stack + "/Booster/Body/Shape/FinSouth", about_z(b.fin_south_deg / DEG));
        let swivel = about_x(-b.swivel_x_deg / DEG) * about_z(-b.swivel_z_deg / DEG);
        for i in 0..13 { turn(this.stack + "/Booster/Body/Shape/Gimbal/E" + i, swivel); }
        // The flame leans with the engines that swivel, 13 at most.
        let share = if booster.engines_lit > 13.0 { 13.0 / booster.engines_lit } else { 1.0 };
        turn(this.stack + "/Booster/Body/Glow", about_x(-share * b.swivel_x_deg / DEG) * about_z(-share * b.swivel_z_deg / DEG));
    }

    // From space: a camera straight above and a marker large enough to see.
    if this.view == "Globe" {
        move_to(w + "/Above", at, here.level);
        move_to(w + "/Marker", at, here.hull);
    }

    // Leaving the ship: 90 m above it at first, then away, slowly at the start and at the end, to 9000 km in 4.4 s,
    // where the whole Earth is in the picture; from 19.5 s it drifts on by a fortieth each second. The ship stays in sight for the first third of the way, which takes
    // nearly half the time. North is up, so the ship flies to the right, as on a map.
    if this.view == "Pull" {
        let now_s = clock_snapshot().world_sim_s;
        let u = (now_s - 15.1) / 4.4;
        let u = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u };
        let u = u * sqrt(sqrt(u));
        let far = 90.0 * exp(11.5 * u * u * (3.0 - 2.0 * u)) * (1.0 + 0.025 * (if now_s > 19.5 { now_s - 19.5 } else { 0.0 }));
        let up = vnorm(vec3(at[0], at[1] + RADIUS, at[2]));
        move_to(w + "/Out", vec3_array(vec3_from(at) + up * far), facing(up, vcross(south_pole(), up)));
    }
    let whole = this.view == "Globe" || this.view == "Pull";

    // The flat sea around the pad would hide the round Earth.
    let sea = f.height_m < 2500.0 && !whole;
    if sea != this.sea { this.sea = sea; move_to(w + "/Starbase/Horizon", [0.0, if sea { 0.0 } else { -200000.0 }, 0.0], quat_identity()); }
    // From 45 km up LunCoSim's own Earth is the better picture, and the maps around the pad would show as squares on it.
    let country = f.height_m < 45000.0 && !whole;
    if this.country != country {
        this.country = country;
        for map in ["GroundPad", "GroundNear", "GroundFar", "GroundRegion", "GroundCountry", "GroundWide"] {
            move_to(w + "/Starbase/" + map, [0.0, if country { 0.0 } else { -200000.0 }, 0.0], quat_identity());
        }
    }

    // The pad camera follows the vehicle from the ground.
    let dx = at[0] - 620.0; let dy = at[1] + 20.0 - 9.0; let dz = at[2] - 520.0;
    // It shakes on its legs once the sound and the waves in the ground arrive.
    let legs = if this.both { port_map(find_path(w + "/PadLegs"), ["shake_x_m", "shake_y_m", "turn_x_deg", "turn_y_deg"]) } else { #{ turn_y_deg: () } };
    if legs.turn_y_deg == () { legs = #{ shake_x_m: 0.0, shake_y_m: 0.0, turn_x_deg: 0.0, turn_y_deg: 0.0 }; }
    move_to(w + "/Pad", [620.0 + legs.shake_x_m, 9.0 + legs.shake_y_m, 520.0], about_y(atan(-dx, -dz) + legs.turn_y_deg / DEG) * about_x(atan(dy, sqrt(dx * dx + dz * dz)) + legs.turn_x_deg / DEG));
    // A second camera stands close to the mount and looks up the stack.
    let cx = at[0] - 150.0; let cy = at[1] + 10.0 - 5.0; let cz = at[2] - 215.0;
    turn(w + "/Close", about_y(atan(-cx, -cz)) * about_x(atan(cy, sqrt(cx * cx + cz * cz))));
    // From the pad the vehicle is soon too small to see.
    if this.view == "Pad" && this.both && f.height_m > 2200.0 { this.look(this.chase()); }

    if !this.opened { this.opened = true; this.look(this.view); }
    if is_unattended() { return; }
    let now = clock_snapshot().world_sim_s;
    // A window picks its own first camera while the scene loads.
    if now < 1.0 { this.look(this.view); }
    // Each part ends by opening the next one: the booster's landing, the ship's climb, its orbits, its reentry, its landing.
    let over = if w == "/Orbit" { ship.phase_out > 3.5 } else if w == "/Coast" { ship.phase_out > 4.5 } else if this.both { booster.phase_out > 4.5 } else { ship.phase_out > 6.5 };
    if over {
        if this.done_at < 0.0 { this.done_at = now; }
        if now - this.done_at > (if w == "/Orbit" { 10.0 } else { 0.1 }) { this.left = true; this.next_part(lead, if this.both { stands_off(b) } else { off }); return; }
    }
    if now >= this.shown_at && now < this.shown_at + 0.1 { return; }
    this.shown_at = now;
    this.show(f, booster, ship);
}

/// A window follows with the avatar, which the mouse turns; a recording uses the fixed camera.
fn chase() { if is_unattended() { "Track" } else { "Follow" } }

fn look(name) {
    this.view = name;
    if name != "Globe" { move_to(this.world + "/Marker", [0.0, -RADIUS, 0.0], quat_identity()); }
    // Follow keeps its directions on the Earth: level, north stays north. Ride turns with the stage.
    if name == "Follow" || name == "Ride" {
        let id = find_path(this.stack + "/" + this.stage + (if name == "Ride" { "/Body" } else { "/Compass" }));
        if !known(id) { return; }
        check("Camera", cmd("ObserveAvatar", #{}));
        check("Camera", cmd("FollowTarget", #{ target: id }));
        check("Camera", cmd("SetCameraFollow", #{ distance_m: if this.both { 330.0 } else { 130.0 }, height_m: 0.0, yaw_rad: if name == "Ride" { 0.0 } else { this.side }, pitch_rad: -0.12, mode: "body", damping: 0.0 }));
        return;
    }
    let camera = if name == "Track" || name == "Onboard" { this.stage + name } else { name };
    check("Camera", cmd(if is_unattended() { "SetActiveCamera" } else { "SetUserCamera" }, #{ name: camera }));
}

fn open(path) { this.open_from(path, #{}); }

/// `start` holds `start_bodies` and `start_parameters` of OpenTwinScene.
fn open_from(path, start) {
    start.twin_id = query("ReadActiveTwinContract", #{}).twin_id;
    start.relative_path = path;
    check("Scene", cmd("OpenTwinScene", start));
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
            if this.both { this.stage = if this.stage == "Ship" { "Booster" } else { "Ship" }; this.look(this.chase()); }
            else { notify("The booster is already back on the tower."); }
        },
        "starship.free" => this.look("Follow"),
        "starship.ride" => this.look("Ride"),
        "starship.calm" => { write_ports(find_path(this.world + (if this.both { "/BoosterFlight" } else { "/ShipFlight" })), [["warp", 1.0]]); },
        "starship.windy" => { write_ports(find_path(this.world + (if this.both { "/BoosterFlight" } else { "/ShipFlight" })), [["warp", 0.0]]); },
        _ => {}
    }
}
