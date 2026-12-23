// Shared by the verification cases in sim/scripts/tests: watch a whole flight
// from the models' outputs, then judge it against requirements/starship.sysml.

/// Outputs `names` of the program or body at `path`.
fn outputs(path, names) {
    let values = #{};
    let record = query("ReadPorts", #{ api_id: find_path(path), port_names: names });
    if record == () || record.ports == () { return values; }
    for port in record.ports { values[port.name] = port.value; }
    values
}

fn dependencies(world) {
    let ids = [];
    for name in ["Guidance", "Engines", "Aero", "Arms", "Loads"] { ids.push(find_path(world + "/Vehicle/" + name)); }
    #{ modelica_entities: ids, entity_reads: ids + [find_path(world + "/Vehicle")], entity_writes: [],
       query_reads: ["ReadPorts", "AnalyzeSysml", "ReadActiveTwinContract"],
       required_inputs: [#{ owner: "sysml.twin-analysis", identity: twin_source_identity() }] }
}

/// An empty flight log.
fn fresh() {
    #{ t: 0.0, held: 0.0, peak: 0.0, swing: 0.0, near: 1.0e9, burnt_out: (), lit: [], steady: 0, last_lit: -1,
       missed: false, caught: false, offset: (), cutoff: (), shake: 0.0, last_v: () }
}

/// One step of the flight added to `log`; `()` until every model reports.
fn watch(log, world, step) {
    let g = outputs(world + "/Vehicle/Guidance", ["phase_out", "tilt_deg", "catch_speed_mps", "catch_time_s", "height_to_catch_m"]);
    let e = outputs(world + "/Vehicle/Engines", ["engines_lit", "propellant_kg", "mass_kg"]);
    let a = outputs(world + "/Vehicle/Arms", ["load_n", "caught", "missed", "tower_clearance_m", "pin_miss_m"]);
    let v = outputs(world + "/Vehicle", ["velocity_x", "velocity_y", "velocity_z"]);
    if v.velocity_x == () || g.phase_out == () || e.engines_lit == () || a.load_n == () || e.mass_kg == () { return log; }
    log.t += step;
    if a.tower_clearance_m < log.near { log.near = a.tower_clearance_m; }
    // An engine count belongs to the sequence once it has held for half a second.
    let lit = e.engines_lit.round().to_int();
    if lit == log.last_lit { log.steady += 1; } else { log.steady = 0; log.last_lit = lit; }
    if lit > 0 && log.steady == 30 && (log.lit.len() == 0 || log.lit[log.lit.len() - 1] != lit) { log.lit.push(lit); }
    let weights = a.load_n / (e.mass_kg * 9.80665);
    if weights > log.peak { log.peak = weights; }
    if a.missed > 0.5 { log.missed = true; }
    log.height = g.height_to_catch_m;
    if g.phase_out > 3.5 {
        if log.cutoff == () { log.cutoff = #{ propellant_t: e.propellant_kg / 1000.0 }; }
        log.speed = g.catch_speed_mps;
        log.burn = g.catch_time_s;
        if g.tilt_deg > log.swing { log.swing = g.tilt_deg; }
        log.since = if log.since == () { step } else { log.since + step };
        // The rails may bounce in the first two seconds; after that they hold.
        if a.caught > 0.5 { log.caught = true; log.held += step; log.offset = a.pin_miss_m; }
        else if log.since > 2.0 { log.held = 0.0; }
        // A hanging vehicle barely accelerates; a contact that buzzes shows here.
        if log.held > 50.0 && log.last_v != () {
            for axis in ["velocity_x", "velocity_y", "velocity_z"] {
                let pull = (v[axis] - log.last_v[axis]).abs() / step;
                if pull > log.shake { log.shake = pull; }
            }
        }
        log.last_v = v;
    }
    log
}

fn requirement(id, verification, name, constraint, values) {
    sysml_requirements::constraint_check(id, "starship", "Starship::" + name,
        "Starship::" + verification, "Starship::" + constraint, values, "derived", 0.0)
}

/// Judge a caught flight. `stage` is "booster" or "ship"; `sequence` the engine counts.
fn judge(source, verification, log, stage, sequence, title, channel) {
    let known = |x, other| if x == () { other } else { x };
    let same = "" + log.lit == "" + sequence;
    let checks = [
        if stage == "booster" { requirement("SS-001", verification, "boosterBurn", "BoosterBurnTime", #{ burnS: known.call(log.burn, 0.0) }) }
        else { requirement("SS-002", verification, "shipBurn", "ShipBurnTime", #{ burnS: known.call(log.burn, 0.0) }) },
        requirement("SS-003", verification, "softCatch", "CatchSpeed", #{ speedMps: known.call(log.speed, 999.0) }),
        requirement("SS-004", verification, "onTheRails", "RailsHold", #{ heldS: log.held, offsetM: known.call(log.offset, 999.0), shakeMps2: log.shake }),
        requirement("SS-005", verification, "railLoad", "PeakLoad", #{ weights: log.peak }),
        requirement("SS-006", verification, "swing", "SwingAngle", #{ degrees: log.swing }),
        requirement("SS-007", verification, "propellantMargin", "PropellantLeft", #{ tonnes: if log.cutoff == () { 0.0 } else { log.cutoff.propellant_t } }),
        requirement("SS-008", verification, "towerClearance", "ClearOfTower", #{ metres: log.near }),
        requirement("SS-009", verification, "engineSequence", "NoFailedChecks", #{ failedChecks: if same { 0 } else { 1 } }),
    ];
    print(title + ": burn " + log.burn + " s, catch at " + log.speed + " m/s, offset " + log.offset + " m, held " + log.held + " s, shake " + log.shake + " m/s2, peak load "
        + log.peak + " weights, swing " + log.swing + " deg, engines " + log.lit + ", propellant left " + log.cutoff + ", tower " + log.near + " m");
    report(source, checks, title, channel);
}

fn report(source, checks, title, channel) {
    let result = sysml_requirements::evaluate(source, checks);
    if result.non_pass_results == () { result.non_pass_results = []; }
    report_structured_verdict(result, title, channel);
}
