// The ship from its deorbit burn to the start of its landing.
const WORLD = "/Return";
const NAMES = ["phase_out", "height_m", "clock_s", "propellant_kg", "interface_time_s", "entry_height_m", "transonic_time_s", "handover_time_s", "largest_load", "largest_heating_w_m2", "dynamic_pressure_pa"];
// The tile at the hottest place, in the reentry glow of the ship.
const SHIELD = "Stack/Ship/Body/Reentry/Shield";
const HEAT = ["surface_k", "steel_k"];
// Who steers, how far the hull is off its path's attitude, what its flaps do and what gas it has used.
const PILOT = ["pitch_deg", "yaw_deg", "roll_deg", "forward_right_deg", "aft_right_deg", "gas_used_kg", "jet_flow_kgs"];
const END_S = 330.0;

fn simulation_dependencies(me, ctx) { mission_checks::dependencies(WORLD, ["ShipFlight", SHIELD, "Pilot"]) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.t = 0.0; this.done = false;
    this.heat = #{ largest_surface_k: 0.0, largest_steel_k: 0.0 };
    this.space = 0.0; this.air = 0.0; this.moved = 0.0; this.fold = (); this.thick_s = 0.0;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let f = mission_checks::read(WORLD + "/ShipFlight", NAMES + mission_checks::state());
    let now = mission_checks::read(WORLD + "/" + SHIELD, HEAT);
    let pilot = mission_checks::read(WORLD + "/Pilot", PILOT);
    if f == () || now == () || pilot == () { return; }
    let off = sqrt(pilot.pitch_deg * pilot.pitch_deg + pilot.yaw_deg * pilot.yaw_deg + pilot.roll_deg * pilot.roll_deg);
    // The flaps get ten seconds to settle after they take over. Below 2 km the path model steers hard for the place
    // where the landing scene starts, harder than a hull can follow.
    if f.phase_out > 5.5 && f.dynamic_pressure_pa > 100.0 { this.thick_s += dt(); }
    if this.thick_s == 0.0 && off > this.space { this.space = off; }
    if this.thick_s > 10.0 && f.height_m > 2000.0 {
        if off > this.air { this.air = off; }
        if this.fold != () { this.moved += abs(pilot.aft_right_deg - this.fold); }
        this.fold = pilot.aft_right_deg;
    }
    this.heat.largest_surface_k = max(this.heat.largest_surface_k, now.surface_k);
    this.heat.largest_steel_k = max(this.heat.largest_steel_k, now.steel_k);
    this.t += dt();
    if f.phase_out < 6.5 && this.t < END_S { return; }
    this.done = true;
    let heat = this.heat;
    let steering = #{ spaceDeg: this.space, airDeg: this.air, flapTravelDeg: this.moved, gasKg: pilot.gas_used_kg };
    print("STEERING: " + steering);
    print("MISSION RETURN: " + f + " tile " + heat);
    // ship_catch.usda starts 1.7 km up and 90 m north, falling at 90 m/s and sliding south at 15 m/s.
    let gap = mission_checks::gap(f, [6.0, 1700.0, -90.0], [0.0, -90.0, 15.0]);
    catch_checks::report(this.source, [
        catch_checks::requirement("SS-011", "ShipReturned", "boosterReturn", "ArrivesWhereLandingStarts", #{ metres: gap.metres, speedMps: gap.mps }),
        catch_checks::requirement("SS-016", "ShipReturned", "reentry", "ReentryLikeFlight16", #{ heightErrorKm: (f.entry_height_m / 1000.0 - 81.0).abs(), slowErrorS: (f.transonic_time_s - 80947.0).abs(), landErrorS: (f.handover_time_s - 81101.0).abs(), loadG: f.largest_load }),
        catch_checks::requirement("SS-017", "ShipReturned", "propellantHandover", "SamePropellant", #{ tonnes: (f.propellant_kg / 1000.0 - 30.0).abs() }),
        catch_checks::requirement("SS-020", "ShipReturned", "heatShield", "ShieldHolds", #{ tileK: heat.largest_surface_k, steelK: heat.largest_steel_k }),
        catch_checks::requirement("SS-022", "ShipReturned", "steering", "HeldByItsPilot", #{ spaceDeg: steering.spaceDeg, airDeg: steering.airDeg, flapTravelDeg: steering.flapTravelDeg }),
    ], "RETURN", "STARSHIP_RETURN");
}
