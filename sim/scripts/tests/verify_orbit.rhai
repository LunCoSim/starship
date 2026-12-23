// The ship from the moment the booster is caught to orbit.
const WORLD = "/Orbit";
const NAMES = ["phase_out", "apogee_now_m", "perigee_now_m", "cutoff_time_s", "clock_s", "propellant_kg"];
const END_S = 200.0;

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
    if f.phase_out < 3.5 && this.t < END_S { return; }
    this.done = true;
    print("MISSION ORBIT: " + f);
    catch_checks::report(this.source, [
        catch_checks::requirement("SS-014", "OrbitReached", "orbit", "OrbitOfFlight15", #{ highErrorKm: (f.apogee_now_m / 1000.0 - 278.0).abs(), lowErrorKm: (f.perigee_now_m / 1000.0 - 276.0).abs() }),
        catch_checks::requirement("SS-015", "OrbitReached", "shipTimes", "CloseToFlight15", #{ firstErrorS: (f.cutoff_time_s - 489.0).abs(), secondErrorS: (f.clock_s - 1590.0).abs() }),
    ], "ORBIT", "STARSHIP_ORBIT");
}
