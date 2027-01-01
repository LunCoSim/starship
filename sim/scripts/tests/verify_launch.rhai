// Liftoff and staging, then both stages at once: the booster falls back to its
// landing while the ship burns on towards orbit.
const WORLD = "/Launch";
const NAMES = ["phase_out", "clock_s", "engines_lit", "nose_x", "nose_y", "nose_z", "propellant_kg", "largest_q_pa", "largest_q_time_s", "staging_height_m", "staging_speed_mps", "staging_range_m", "boostback_end_s", "highest_m", "handover_time_s"];
const END_S = 240.0;

fn simulation_dependencies(me, ctx) { mission_checks::dependencies(WORLD, ["BoosterFlight", "ShipFlight", "BoosterPilot"]) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.t = 0.0; this.done = false;
    this.lit = (); this.parted = (); this.engines = 0.0; this.all = (); this.nose = (); this.turned = 0.0; this.off = 0.0;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let f = mission_checks::read(WORLD + "/BoosterFlight", NAMES + mission_checks::state());
    if f == () { return; }
    let ship = mission_checks::read(WORLD + "/ShipFlight", ["phase_out", "clock_s", "height_m", "propellant_kg", "engines_lit"] + mission_checks::state());
    if ship == () { return; }
    let pilot = mission_checks::read(WORLD + "/BoosterPilot", ["pitch_deg", "yaw_deg", "roll_deg", "gas_used_kg", "fins_moved_deg"]);
    if pilot == () { return; }
    this.t += dt();
    if this.lit == () && ship.engines_lit > 5.5 { this.lit = ship.clock_s; }
    if this.parted == () && ship.phase_out > 0.5 { this.parted = ship.clock_s; this.engines = f.engines_lit; this.nose = [f.nose_x, f.nose_y, f.nose_z]; }
    if this.parted != () {
        if this.all == () && f.engines_lit > 32.5 { this.all = f.clock_s; }
        let same = this.nose[0] * f.nose_x + this.nose[1] * f.nose_y + this.nose[2] * f.nose_z;
        this.turned = max(this.turned, acos(max(-1.0, min(1.0, same))) * 57.29577951);
        this.off = max(this.off, sqrt(pilot.pitch_deg * pilot.pitch_deg + pilot.yaw_deg * pilot.yaw_deg + pilot.roll_deg * pilot.roll_deg));
    }
    // The ship flies on while the booster lands: watch it until the catch, 389 s after liftoff.
    if (f.phase_out < 4.5 || ship.clock_s < 389.0) && this.t < END_S { return; }
    this.done = true;
    print("MISSION LAUNCH: " + f + " ship " + ship);
    let staged = #{ shipLitBeforeS: this.parted - this.lit, boosterEngines: this.engines, partErrorS: (this.parted - 140.0).abs(), allLitAfterS: this.all - this.parted };
    let held = #{ turnedDeg: this.turned, offDeg: this.off, gasKg: pilot.gas_used_kg, finTravelDeg: pilot.fins_moved_deg };
    print("STAGING: " + staged + " booster " + held);
    // booster_catch.usda starts 4 km up, 25 m east and 110 m south, falling at 390 m/s; orbit.usda with CLIMB of tools/build_scenes.py.
    let gap = mission_checks::gap(f, [25.0, 4000.0, 110.0], [-2.0, -390.0, -5.0]);
    let climb = mission_checks::gap(ship, [685200.0, 97294.9, 211059.5], [4131.830, -405.192, 1302.420]);
    catch_checks::report(this.source, [
        catch_checks::requirement("SS-011", "LaunchFlown", "boosterReturn", "ArrivesWhereLandingStarts", #{ metres: gap.metres, speedMps: gap.mps }),
        catch_checks::requirement("SS-012", "LaunchFlown", "boosterTimes", "CloseToFlight16", #{ firstErrorS: (f.boostback_end_s - 182.0).abs(), secondErrorS: (f.handover_time_s - 361.0).abs() }),
        catch_checks::requirement("SS-013", "LaunchFlown", "stagingHandover", "SameClimb", #{ metres: climb.metres, speedMps: climb.mps, shipKm: ship.height_m / 1000.0 }),
        catch_checks::requirement("SS-017", "LaunchFlown", "propellantHandover", "SamePropellant", #{ tonnes: (f.propellant_kg / 1000.0 - 75.0).abs() }),
        catch_checks::requirement("SS-018", "LaunchFlown", "largestAirLoad", "AirLoadLikeFlight16", #{ errorS: (f.largest_q_time_s - 58.0).abs(), kpa: f.largest_q_pa / 1000.0 }),
        catch_checks::requirement("SS-024", "LaunchFlown", "hotStaging", "HotStaged", staged),
        catch_checks::requirement("SS-025", "LaunchFlown", "boosterSteering", "BoosterHeld", held),
    ], "LAUNCH", "STARSHIP_LAUNCH");
}
