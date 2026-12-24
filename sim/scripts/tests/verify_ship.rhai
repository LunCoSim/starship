// The ship falls belly first, flips and hangs in the arms, in calm air, in wind
// and with a light ship.
const WORLD = "/ShipCatch";
const END_S = 110.0;

fn simulation_dependencies(me, ctx) { catch_checks::dependencies(WORLD) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.log = catch_checks::fresh();
    this.done = false;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    this.log = catch_checks::watch(this.log, WORLD, dt());
    if this.log.held < 60.0 && this.log.t < END_S { return; }
    this.done = true;
    let wind = catch_checks::outputs(WORLD + "/Vehicle/Aero", ["wind_x"]).wind_x;
    let mass = catch_checks::outputs(WORLD + "/Vehicle/Engines", ["mass_kg", "propellant_kg"]);
    let name = if wind > 0.5 { "ShipCaughtInWind" }
        else if mass.mass_kg - mass.propellant_kg < 120000.0 { "ShipCaughtLight" } else { "ShipCaught" };
    // Two engines at lowest throttle push a light ship harder than its profile asks, so it goes from three to one.
    let sequence = if name == "ShipCaughtLight" { [3, 1] } else { [3, 2, 1] };
    catch_checks::judge(this.source, name, this.log, "ship", sequence, "SHIP CATCH", "STARSHIP_SHIP");
}
