// The deorbit burn and the turn after it at true speed: the gas jets alone turn the ship from tail first to belly first.
const WORLD = "/Return";
const TURN_S = 200.0;      // watched after the burn

fn simulation_dependencies(me, ctx) { mission_checks::dependencies(WORLD, ["ShipFlight", "Pilot"]) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.t = 0.0; this.done = false; this.first = (); this.off = 0.0; this.blown = 0.0; this.angle = 0.0;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let f = mission_checks::read(WORLD + "/ShipFlight", ["phase_out", "nose_x", "nose_y", "nose_z"]);
    let p = mission_checks::read(WORLD + "/Pilot", ["pitch_deg", "yaw_deg", "roll_deg", "gas_used_kg", "jet_flow_kgs"]);
    if f == () || p == () || f.phase_out < 5.5 { return; }
    if this.first == () { this.first = #{ nose: [f.nose_x, f.nose_y, f.nose_z], gas: p.gas_used_kg }; }
    this.t += dt();
    let off = sqrt(p.pitch_deg * p.pitch_deg + p.yaw_deg * p.yaw_deg + p.roll_deg * p.roll_deg);
    if off > this.off { this.off = off; }
    if p.jet_flow_kgs > 0.1 { this.blown += dt(); }
    let n = this.first.nose;
    let same = max(-1.0, min(1.0, n[0] * f.nose_x + n[1] * f.nose_y + n[2] * f.nose_z));
    this.angle = max(this.angle, acos(same) * 57.29577951);
    if this.t < TURN_S { return; }
    this.done = true;
    let r = #{ turnedDeg: this.angle, offDeg: this.off, gasKg: p.gas_used_kg - this.first.gas, blownShare: this.blown / this.t };
    print("TURN: " + r);
    catch_checks::report(this.source, [catch_checks::requirement("SS-023", "ShipTurnedByGas", "turnInSpace", "TurnedByGas", r)], "TURN", "STARSHIP_TURN");
}
