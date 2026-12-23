// The booster flies from 4 km to the arms and hangs there. One script serves the
// flight as flown, the one with every engine and the one in wind.
const WORLD = "/BoosterCatch";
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
    let out = catch_checks::outputs(WORLD + "/Vehicle/Engines", ["failed_engines"]).failed_engines;
    let wind = catch_checks::outputs(WORLD + "/Vehicle/Aero", ["wind_x"]).wind_x;
    let name = if out < 0.5 { "BoosterCaughtAllEngines" } else if wind > 0.5 { "BoosterCaughtInWind" } else { "BoosterCaught" };
    let sequence = if out < 0.5 { [13, 5, 3] } else { [12, 5, 2] };
    catch_checks::judge(this.source, name, this.log, "booster", sequence, "BOOSTER CATCH", "STARSHIP_BOOSTER");
}
