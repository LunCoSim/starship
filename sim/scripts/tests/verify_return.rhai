// The ship from its deorbit burn to the start of its landing.
const WORLD = "/Return";
const NAMES = ["phase_out", "height_m", "clock_s", "propellant_kg", "interface_time_s", "entry_height_m", "transonic_time_s", "handover_time_s", "largest_load", "largest_heating_w_m2"];
// The tile at the hottest place, in the reentry glow of the ship.
const SHIELD = "Stack/Ship/Body/Reentry/Shield";
const HEAT = ["surface_k", "steel_k"];
const END_S = 330.0;

fn simulation_dependencies(me, ctx) { mission_checks::dependencies(WORLD, ["ShipFlight", SHIELD]) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.t = 0.0; this.done = false;
    this.heat = #{ largest_surface_k: 0.0, largest_steel_k: 0.0 };
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let f = mission_checks::read(WORLD + "/ShipFlight", NAMES + mission_checks::state());
    let now = mission_checks::read(WORLD + "/" + SHIELD, HEAT);
    if f == () || now == () { return; }
    this.heat.largest_surface_k = max(this.heat.largest_surface_k, now.surface_k);
    this.heat.largest_steel_k = max(this.heat.largest_steel_k, now.steel_k);
    this.t += dt();
    if f.phase_out < 6.5 && this.t < END_S { return; }
    this.done = true;
    let heat = this.heat;
    print("MISSION RETURN: " + f + " tile " + heat);
    // ship_catch.usda starts 1.7 km up and 90 m north, falling at 90 m/s and sliding south at 15 m/s.
    let gap = mission_checks::gap(f, [6.0, 1700.0, -90.0], [0.0, -90.0, 15.0]);
    catch_checks::report(this.source, [
        catch_checks::requirement("SS-011", "ShipReturned", "boosterReturn", "ArrivesWhereLandingStarts", #{ metres: gap.metres, speedMps: gap.mps }),
        catch_checks::requirement("SS-016", "ShipReturned", "reentry", "ReentryLikeFlight16", #{ heightErrorKm: (f.entry_height_m / 1000.0 - 81.0).abs(), slowErrorS: (f.transonic_time_s - 80947.0).abs(), landErrorS: (f.handover_time_s - 81101.0).abs(), loadG: f.largest_load }),
        catch_checks::requirement("SS-017", "ShipReturned", "propellantHandover", "SamePropellant", #{ tonnes: (f.propellant_kg / 1000.0 - 30.0).abs() }),
        catch_checks::requirement("SS-020", "ShipReturned", "heatShield", "ShieldHolds", #{ tileK: heat.largest_surface_k, steelK: heat.largest_steel_k }),
    ], "RETURN", "STARSHIP_RETURN");
}
