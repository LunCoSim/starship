// The ship from the moment the booster is caught to orbit.
const WORLD = "/Orbit";
const NAMES = ["phase_out", "apogee_now_m", "perigee_now_m", "inclination_deg", "cutoff_time_s", "insertion_start_s", "insertion_end_s", "clock_s", "propellant_kg"];
const END_S = 200.0;

fn simulation_dependencies(me, ctx) { mission_checks::dependencies(WORLD, ["ShipFlight"]) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.t = 0.0; this.done = false;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let f = mission_checks::read(WORLD + "/ShipFlight", NAMES + mission_checks::state());
    if f == () { return; }
    this.t += dt();
    if f.phase_out < 3.5 && this.t < END_S { return; }
    this.done = true;
    print("MISSION ORBIT: " + f);
    // coast.usda starts with COAST of tools/build_scenes.py, with 32.892 t of propellant.
    let gap = mission_checks::gap(f, [6181505.9, -5165401.8, 2126064.9], [1246.808, -7205.236, 478.984]);
    catch_checks::report(this.source, [
        catch_checks::requirement("SS-013", "OrbitReached", "stagingHandover", "SameClimb", #{ metres: gap.metres, speedMps: gap.mps, shipKm: 275.0 }),
        catch_checks::requirement("SS-017", "OrbitReached", "propellantHandover", "SamePropellant", #{ tonnes: (f.propellant_kg / 1000.0 - 32.892).abs() }),
        catch_checks::requirement("SS-014", "OrbitReached", "orbit", "OrbitOfFlight16", #{ highErrorKm: (f.apogee_now_m / 1000.0 - 275.0).abs(), lowErrorKm: (f.perigee_now_m / 1000.0 - 275.0).abs(), tiltErrorDeg: (f.inclination_deg - 30.49).abs() }),
        catch_checks::requirement("SS-015", "OrbitReached", "shipTimes", "CloseToFlight16", #{ firstErrorS: (f.cutoff_time_s - 488.0).abs(), secondErrorS: (f.insertion_end_s - 1576.0).abs() }),
    ], "ORBIT", "STARSHIP_ORBIT");
}
