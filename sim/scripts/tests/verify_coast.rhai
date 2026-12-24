// The 14 orbits between the insertion burn and the deorbit burn.
const WORLD = "/Coast";
const NAMES = ["phase_out", "clock_s", "orbits", "apogee_now_m", "perigee_now_m", "inclination_deg", "latitude_deg", "propellant_kg"];
const END_S = 120.0;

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
    if f.phase_out < 4.5 && this.t < END_S { return; }
    this.done = true;
    print("MISSION COAST: " + f);
    // return.usda starts with ENTRY of tools/build_scenes.py. One turn: from one rising crossing of the equator to the next.
    let gap = mission_checks::gap(f, [962518.9, -12927152.9, 542039.1], [-7244.455, -1069.294, -146.719]);
    let turn_min = (f.clock_s - 1568.501) / f.orbits / 60.0;
    catch_checks::report(this.source, [
        catch_checks::requirement("SS-013", "OrbitKept", "stagingHandover", "SameClimb", #{ metres: gap.metres, speedMps: gap.mps, shipKm: 275.0 }),
        catch_checks::requirement("SS-017", "OrbitKept", "propellantHandover", "SamePropellant", #{ tonnes: (f.propellant_kg / 1000.0 - 32.892).abs() }),
        catch_checks::requirement("SS-019", "OrbitKept", "timeRoundTheEarth", "TurnLikeFlight16", #{ errorMin: (turn_min - 89.59).abs(), turns: f.orbits }),
    ], "COAST", "STARSHIP_COAST");
}
