// Shared by the mission's verification cases: fly a point-mass model to its end
// and compare it with the flight and with the start of the landing scene that follows.

fn dependencies(world, flights) {
    let ids = [];
    for name in flights { ids.push(find_path(world + "/" + name)); }
    #{ modelica_entities: ids, entity_reads: ids, entity_writes: [], query_reads: ["ReadPorts", "AnalyzeSysml", "ReadActiveTwinContract"],
       required_inputs: [#{ owner: "sysml.twin-analysis", identity: twin_source_identity() }] }
}

/// Model outputs `names`, or `()` until the model reports all of them.
fn read(world, names) {
    let f = catch_checks::outputs(world, names);
    for n in names { if f[n] == () { return (); } }
    f
}

/// The outputs `gap` needs.
fn state() { ["place_x_m", "place_y_m", "place_z_m", "velocity_x_mps", "velocity_y_mps", "velocity_z_mps"] }

/// How far apart a flight and a wanted place and velocity are, in metres and metres per second.
fn gap(f, place, velocity) {
    let far = |a, b, c| sqrt(a * a + b * b + c * c);
    #{ metres: far.call(f.place_x_m - place[0], f.place_y_m - place[1], f.place_z_m - place[2]),
       mps: far.call(f.velocity_x_mps - velocity[0], f.velocity_y_mps - velocity[1], f.velocity_z_mps - velocity[2]) }
}
