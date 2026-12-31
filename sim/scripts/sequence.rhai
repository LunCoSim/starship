// Who steers the ship when: a behaviour tree over the phases of ShipFlight.mo. While engines burn they swivel and hold
// the ship on its path. In space without engines the gas jets turn it, and in the fall the flaps take over as soon as
// the air pushes hard enough; AttitudePilot.mo flies each of them.
const THICK_PA = 100.0;      // air load at which the flaps steer better than the jets

fn scene_root() { for w in ["/Launch", "/Orbit", "/Return"] { let id = find_path(w + "/Pilot"); if id != () && id > 0 { return w; } } "" }

fn simulation_dependencies(me, ctx) {
    let flight = find_path(scene_root() + "/ShipFlight"); let pilot = find_path(scene_root() + "/Pilot");
    #{ modelica_entities: [flight], entity_reads: [flight], entity_writes: [pilot], query_reads: ["ReadPorts"], required_inputs: [] }
}

fn flight(name) { port_map(find_path(scene_root() + "/ShipFlight"), [name])[name] }

fn steer(who) {
    let on = |name| if who == name { 1.0 } else { 0.0 };
    write_ports(find_path(scene_root() + "/Pilot"), [["held_on", on.call("engines")], ["jets_on", on.call("jets")], ["flaps_on", on.call("flaps")]]);
    emit("ship.steered_by", #{ who: who });
}

fn past(phase) { let p = flight("phase_out"); p != () && p > phase - 0.5 }

/// A part of the flight that ends with phase `last`; one that is already over when the scene starts is left at once.
fn part(who, last) { sel([check(|me| past(last)), seq([once(|me| steer(who)), wait_until(|me| past(last))])]) }

fn task(me, ctx) {
    seq([
        part("engines", 2),      // on the booster, then the burn to orbit
        part("jets", 3),         // coasting up
        part("engines", 4),      // insertion burn
        part("jets", 5),         // in orbit: round to fly tail first
        part("engines", 6),      // deorbit burn
        once(|me| steer("jets")),        // round again, belly to the air that comes
        wait_until(|me| { let q = flight("dynamic_pressure_pa"); q != () && q > THICK_PA }),
        once(|me| steer("flaps"))
    ])
}
