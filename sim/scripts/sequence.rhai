// Who steers each stage when: a behaviour tree over the phases of ShipFlight.mo and LaunchFlight.mo. While engines burn
// they swivel and hold the stage on its path. In space without engines gas jets turn it, and in the fall the ship's
// flaps or the booster's grid fins take over as soon as the air pushes hard enough. AttitudePilot.mo flies the ship's,
// BoosterPilot.mo the booster's.
const THICK_PA = 100.0;      // air load at which the ship's flaps steer better than its jets
const FINS_PA = 700.0;       // the same for the booster's grid fins, which are far smaller for its mass

fn scene_root() { for w in ["/Launch", "/Orbit", "/Return"] { let id = find_path(w + "/Pilot"); if id != () && id > 0 { return w; } } "" }

fn simulation_dependencies(me, ctx) {
    let flights = [find_path(scene_root() + "/ShipFlight")]; let pilots = [find_path(scene_root() + "/Pilot")];
    if with_booster() { flights.push(find_path(scene_root() + "/BoosterFlight")); pilots.push(find_path(scene_root() + "/BoosterPilot")); }
    #{ modelica_entities: flights, entity_reads: flights, entity_writes: pilots, query_reads: ["ReadPorts"], required_inputs: [] }
}

fn with_booster() { scene_root() == "/Launch" }

fn flight(name) { port_map(find_path(scene_root() + "/ShipFlight"), [name])[name] }
fn booster(name) { port_map(find_path(scene_root() + "/BoosterFlight"), [name])[name] }

/// The booster's engines, jets and fins may work together: its jets help the engines through the turn.
fn steer_booster(engines, jets, fins) {
    write_ports(find_path(scene_root() + "/BoosterPilot"), [["engines_on", engines], ["jets_on", jets], ["fins_on", fins]]);
    emit("booster.steered_by", #{ engines: engines, jets: jets, fins: fins });
}
fn booster_past(phase) { let p = booster("phase_out"); p != () && p > phase - 0.5 }

fn steer(who) {
    let on = |name| if who == name { 1.0 } else { 0.0 };
    write_ports(find_path(scene_root() + "/Pilot"), [["held_on", on.call("engines")], ["jets_on", on.call("jets")], ["flaps_on", on.call("flaps")]]);
    emit("ship.steered_by", #{ who: who });
}

fn past(phase) { let p = flight("phase_out"); p != () && p > phase - 0.5 }

/// A part of the flight that ends with phase `last`; one that is already over when the scene starts is left at once.
fn part(who, last) { sel([check(|me| past(last)), seq([once(|me| steer(who)), wait_until(|me| past(last))])]) }

fn booster_task() {
    seq([
        once(|me| steer_booster(1.0, 0.0, 0.0)),      // with the ship on top
        wait_until(|me| booster_past(2)),
        once(|me| steer_booster(1.0, 1.0, 0.0)),      // the turn after separation, and boostback
        wait_until(|me| booster_past(4)),
        once(|me| steer_booster(0.0, 1.0, 0.0)),      // coasting: round again, tail to the air that comes
        wait_until(|me| { let q = booster("dynamic_pressure_pa"); q != () && booster("climb_mps") < 0.0 && q > FINS_PA }),
        once(|me| steer_booster(0.0, 0.0, 1.0))
    ])
}

fn ship_task() {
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

fn task(me, ctx) { if with_booster() { par_all([ship_task(), booster_task()]) } else { ship_task() } }
