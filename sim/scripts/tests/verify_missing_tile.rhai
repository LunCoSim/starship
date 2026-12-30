// A tile is missing at the hottest place: the steel must overheat, and the twin must say so.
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
    print("MISSING TILE: " + f + " tile " + heat);
    let failed = if heat.largest_steel_k > 1090.0 { 0 } else { 1 };
    catch_checks::report(this.source, [catch_checks::requirement("SS-021", "MissingTileIsReported", "overheatingReported", "NoFailedChecks", #{ failedChecks: failed })],
        "MISSING TILE", "STARSHIP_TILE");
}
