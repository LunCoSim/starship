// Shared by the mission's verification cases: fly a point-mass model to its end
// and compare it with Flight 15 and with the start of the landing scene that follows.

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

/// How far apart two arrivals are: (metres, metres per second), each the largest of two axes.
fn gap(height, along, down_speed, along_speed, f) {
    let worst = |a, b| if a.abs() > b.abs() { a.abs() } else { b.abs() };
    #{ metres: worst.call(f.height_m - height, f.range_m - along), mps: worst.call(f.climb_mps + down_speed, f.downrange_mps - along_speed) }
}
