// Liftoff and staging, then both stages at once: the booster falls back to its
// landing while the ship burns on towards orbit.
const WORLD = "/Launch";
const NAMES = ["phase_out", "height_m", "range_m", "climb_mps", "downrange_mps", "clock_s", "propellant_kg", "largest_q_pa", "largest_q_time_s", "staging_height_m", "staging_climb_mps", "staging_downrange_mps", "staging_range_m", "boostback_end_s", "highest_m", "handover_time_s"];
const END_S = 240.0;

fn simulation_dependencies(me, ctx) { mission_checks::dependencies(WORLD, ["BoosterFlight", "ShipFlight"]) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.t = 0.0; this.done = false;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let f = mission_checks::read(WORLD + "/BoosterFlight", NAMES);
    if f == () { return; }
    let ship = mission_checks::read(WORLD + "/ShipFlight", ["phase_out", "clock_s", "height_m", "range_m", "climb_mps", "downrange_mps", "propellant_kg"]);
    if ship == () { return; }
    this.t += dt();
    // The ship flies on while the booster lands: watch it until the catch, 409 s after liftoff.
    if (f.phase_out < 4.5 || ship.clock_s < 409.0) && this.t < END_S { return; }
    this.done = true;
    print("MISSION LAUNCH: " + f + " ship " + ship);
    // booster_catch.usda starts 4 km up, 25 m east, falling at 390 m/s; orbit.usda with the ship's state below.
    let gap = mission_checks::gap(4000.0, 25.0, 390.0, -2.0, f);
    let split = [ship.height_m - 136658.0, ship.range_m - 842754.0, (ship.climb_mps - 119.6) * 100.0, (ship.downrange_mps - 4857.2) * 100.0, (ship.propellant_kg - 451191.0) / 5.0];
    let apart = 0.0; for s in split { if s.abs() > apart { apart = s.abs(); } }
    catch_checks::report(this.source, [
        catch_checks::requirement("SS-011", "LaunchFlown", "boosterReturn", "ArrivesWhereLandingStarts", #{ metres: gap.metres, speedMps: gap.mps }),
        catch_checks::requirement("SS-012", "LaunchFlown", "boosterTimes", "CloseToFlight15", #{ firstErrorS: (f.boostback_end_s - 182.0).abs(), secondErrorS: (f.handover_time_s - 370.0).abs() }),
        catch_checks::requirement("SS-013", "LaunchFlown", "stagingHandover", "SameClimb", #{ metres: apart, shipKm: ship.height_m / 1000.0 }),
        catch_checks::requirement("SS-017", "LaunchFlown", "propellantHandover", "SamePropellant", #{ tonnes: (f.propellant_kg / 1000.0 - 75.0).abs() }),
    ], "LAUNCH", "STARSHIP_LAUNCH");
}
