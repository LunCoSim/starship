// The ship from its deorbit burn to the start of its landing.
const WORLD = "/Return";
const NAMES = ["phase_out", "height_m", "range_m", "climb_mps", "downrange_mps", "clock_s", "propellant_kg", "entry_time_s", "transonic_time_s", "handover_time_s", "largest_load", "largest_heating_w_m2"];
const END_S = 260.0;

fn simulation_dependencies(me, ctx) { mission_checks::dependencies(WORLD, ["ShipFlight"]) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.t = 0.0; this.done = false;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let f = mission_checks::read(WORLD + "/ShipFlight", NAMES);
    if f == () { return; }
    this.t += dt();
    if f.phase_out < 6.5 && this.t < END_S { return; }
    this.done = true;
    print("MISSION RETURN: " + f);
    // ship_catch.usda starts 1.7 km up and 90 m short of the arms, falling at 90 m/s and sliding at 15 m/s.
    let gap = mission_checks::gap(1700.0, -90.0, 90.0, 15.0, f);
    catch_checks::report(this.source, [
        catch_checks::requirement("SS-011", "ShipReturned", "boosterReturn", "ArrivesWhereLandingStarts", #{ metres: gap.metres, speedMps: gap.mps }),
        catch_checks::requirement("SS-016", "ShipReturned", "reentry", "ReentryLikeFlight15", #{ errorS: (f.handover_time_s - f.entry_time_s - 1290.0).abs(), loadG: f.largest_load }),
        catch_checks::requirement("SS-017", "ShipReturned", "propellantHandover", "SamePropellant", #{ tonnes: (f.propellant_kg / 1000.0 - 30.0).abs() }),
    ], "RETURN", "STARSHIP_RETURN");
}
