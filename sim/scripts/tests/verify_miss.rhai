// The ship's engines do not light: it must miss, and the twin must say so.
const WORLD = "/ShipCatch";
const END_S = 22.0;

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
    let failed = 0;
    if !this.log.missed { failed += 1; }
    if this.log.caught { failed += 1; }
    print("SHIP MISS: missed " + this.log.missed + ", caught " + this.log.caught);
    catch_checks::report(this.source, [catch_checks::requirement("SS-010", "MissIsReported", "missReported", "NoFailedChecks", #{ failedChecks: failed })],
        "SHIP MISS", "STARSHIP_MISS");
}
