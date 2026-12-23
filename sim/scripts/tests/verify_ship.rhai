// The ship falls belly first, flips and hangs in the arms, in calm air and in wind.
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
    let name = if wind > 0.5 { "ShipCaughtInWind" } else { "ShipCaught" };
    catch_checks::judge(this.source, name, this.log, "ship", [3, 2, 1], "SHIP CATCH", "STARSHIP_SHIP");
}
