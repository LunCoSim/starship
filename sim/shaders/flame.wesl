//!@capability lunco.medium.v1
import bevy_pbr::render::mesh_view_bindings::globals;
import lunco::shaders::medium::MediumSample;
import lunco::shaders::volume::{VolumeLight, VolumeRay, no_light};
import lunco::shaders::volume_resolution::volume_march_start;

//! Exhaust of a cluster of methane engines, drawn by marching each pixel's ray through a cylinder.
//! The Cylinder is on Y, in metres and without scale, `length_m` high. Its upper face lies in the nozzles' exit:
//! below, places count from the middle of that face, and the gas goes along -Y.
//!
//! Near the ground the jets are squeezed by the air: a narrow column with shock diamonds, a pale
//! root and an orange, ragged edge where the gas burns with air. In thin air nothing holds the gas: it flies
//! straight on from the nozzles, so its density falls with the square of the distance, and it has no outline. A
//! bright root fades into a wide, soft glow, and only where the plume meets the air is there a faint shell.
//!
//! The models set the flame, through connections in the scene. The flight model: the engines that burn and
//! their thrust, which is the flame's brightness. EnginePlume.mo (docs/MODEL.md), from the gas at the nozzles
//! and the air's pressure: `jet_widen`, the radius of the jet at the air's pressure against its radius at the
//! exit; `jet_length_m`, the length of the flame that shows; `cell_m`, the spacing of the shock diamonds in one
//! engine's jet; and `nozzle_height_m`, the height of the nozzles above the ground, where the flame ends and
//! spreads. `radius_m` is the radius of all `full_engines` at the nozzles and `air_length_m` the longest flame
//! in air; in space the gas fills the Cylinder. A cluster of n engines has n times the exit area, so its
//! radius goes with the square root of n.
//! In space: `fan_power`, how the density falls beside the axis; `shock_m` and `barrel_m`, how far below the nozzles and
//! how far beside the axis the air stops the gas; `glow`, its light against that at full throttle.
//! The shape goes from the column to the fan as `jet_widen` goes from 1 to 9 (some 60 km up). The merged jet's
//! diamonds are sqrt(n) times as far apart as one engine's. Colours, brightness and the fan's outline are set by
//! eye from pictures.
//!
//! `luminance_cd_m2` is the luminance of a value of 1 below: white in the pictures of the scenes' cameras (f/11,
//! 1/250 s, ISO 100).
//!
//! The path tracer takes the gas from `medium_at`. What is not in it: the white discs in the engines' mouths, which
//! are thinner than its samples find; and the `veil`, because there the cloud itself hides the flame. The flame's
//! tongues in air move with the scene's time in the rasterizer and stand still in the path tracer.

//! The gas moves: eddies drift down the flame at some 300 m/s, streaks run down it faster, and the
//! flame flickers as its engines do (see `out_0`). These speeds are set by eye.
//!
//! Near the nozzles every burning engine has its own jet: a bright core with shock diamonds in air, a
//! bell of thin gas in space. The engines stand in up to three rings (`ring_count` engines at
//! `ring_radius_m`, the first at angle `ring_phase`), and light from the innermost ring outwards,
//! as the stages do. `nozzle_m` is the exit radius of one engine. One to three engines in air are drawn as the
//! films of a ship in the tower's arms show them (docs/REFERENCES.md 39): separate lilac jets with cone-shaped
//! blue-white diamonds, a white disc in each burning engine's mouth, and a ball of orange fire for the moment an
//! engine starts or stops. Downstream the jets merge into
//! the cluster's flame. How fast a jet widens and where the jets merge are set by eye.

//!@default ring_count     1.0 0.0 0.0
//!@default ring_radius_m  0.0 0.0 0.0
//!@default ring_phase     0.0 0.0 0.0
//!@default nozzle_m   0.65
//!@default radius_m   3.6
//!@default length_m   110.0
//!@default air_length_m 110.0
//!@default bound_m    12.0
//!@default full_engines   1.0
//!@default full_thrust_n  1.0
//!@default engines        1.0
//!@default thrust_n       1.0
//!@default jet_widen       0.0
//!@default jet_length_m    0.0
//!@default cell_m          4.0
//!@default fan_power       4.1
//!@default shock_m         1000.0
//!@default barrel_m        400.0
//!@default glow            1.0
//!@default nozzle_height_m 1000000.0
//!@ui      luminance_cd_m2 0 200000 "Luminance of a value of 1"
//!@default luminance_cd_m2 36300.0
//!@default steps      36.0
//! Near the ground the exhaust raises a cloud (smoke.wesl) and the flame inside it is not seen from the side:
//! `veil` is how much of that cloud there is (0 to 1). Seen from above, down the jet, it shows: the jet has blown
//! the cloud aside.
//!@default veil            0.0
//! Gas left in the engines burns off under them for a few seconds after the last has stopped: `burn_off`,
//! EnginePlume.mo's, is near 1 as it stops and fades to 0.
//!@default burn_off        0.0
//! The engines never burn evenly, and what is r away left them r/`exit_mps` ago. LunCo.Propulsion.UnsteadyCluster says
//! how much gas left when: `out_0` now, `out_1` `since_s` ago and each next one 0.05 s before that, against a full
//! cluster of which `share_out` burns now; `lean_x_n` and `lean_z_n` say how much more of it left on the side of +x
//! and +z. So a start, a stop and every unevenness run out through the plume. Gas that leaves in one direction is
//! mostly one engine's and differs from the rest by `uneven`; `clock_s` gives it its own lumps, how large is set by eye.
//! `veil_m`, EnginePlume.mo's, is the light that the frozen part of the exhaust stops far out. It shows in sunlight,
//! which is taken as coming from everywhere.
//!@default veil_m          0.0
//!@default exit_mps        3175.0
//!@default clock_s         0.0
//!@default since_s         0.0
//!@default share_out       1.0
//!@default uneven          0.0
//!@default out_0         1.0
//!@default lean_x_0         0.0
//!@default lean_z_0         0.0
//!@default out_1         1.0
//!@default lean_x_1         0.0
//!@default lean_z_1         0.0
//!@default out_2         1.0
//!@default lean_x_2         0.0
//!@default lean_z_2         0.0
//!@default out_3         1.0
//!@default lean_x_3         0.0
//!@default lean_z_3         0.0
//!@default out_4         1.0
//!@default lean_x_4         0.0
//!@default lean_z_4         0.0
//!@default out_5         1.0
//!@default lean_x_5         0.0
//!@default lean_z_5         0.0
struct Material {
    ring_count: vec3<f32>,
    ring_radius_m: vec3<f32>,
    ring_phase: vec3<f32>,
    nozzle_m: f32,
    radius_m: f32,
    length_m: f32,
    air_length_m: f32,
    bound_m: f32,
    full_engines: f32,
    full_thrust_n: f32,
    engines: f32,
    thrust_n: f32,
    jet_widen: f32,
    jet_length_m: f32,
    cell_m: f32,
    fan_power: f32,
    shock_m: f32,
    barrel_m: f32,
    glow: f32,
    nozzle_height_m: f32,
    luminance_cd_m2: f32,
    steps: f32,
    veil: f32,
    burn_off: f32,
    veil_m: f32,
    exit_mps: f32,
    clock_s: f32,
    since_s: f32,
    share_out: f32,
    uneven: f32,
    out_0: f32,
    lean_x_0: f32,
    lean_z_0: f32,
    out_1: f32,
    lean_x_1: f32,
    lean_z_1: f32,
    out_2: f32,
    lean_x_2: f32,
    lean_z_2: f32,
    out_3: f32,
    lean_x_3: f32,
    lean_z_3: f32,
    out_4: f32,
    lean_x_4: f32,
    lean_z_4: f32,
    out_5: f32,
    lean_x_5: f32,
    lean_z_5: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

fn hash(p: vec3<f32>) -> f32 {
    var q = fract(p*0.1031); q += dot(q, q.zyx + 31.32);
    return fract((q.x + q.y)*q.z);
}
/// Smooth noise from 0 to 1.
fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f*f*(3.0 - 2.0*f);
    return mix(mix(mix(hash(i), hash(i + vec3(1.0,0.0,0.0)), u.x), mix(hash(i + vec3(0.0,1.0,0.0)), hash(i + vec3(1.0,1.0,0.0)), u.x), u.y),
               mix(mix(hash(i + vec3(0.0,0.0,1.0)), hash(i + vec3(1.0,0.0,1.0)), u.x), mix(hash(i + vec3(0.0,1.0,1.0)), hash(i + vec3(1.0,1.0,1.0)), u.x), u.y), u.z);
}
/// Moves the first sample of each pixel, so few samples do not show as bands.
fn jitter(p: vec2<f32>) -> f32 { return fract(52.9829189*fract(dot(p, vec2(0.06711056, 0.00583715)))); }

/// The flame that the flight model's values give, worked out once for a ray.
struct Jet {
    radius: f32,    // of the burning cluster at the nozzles (m)
    length: f32,    // (m)
    reach: f32,     // widest radius of the gas (m)
    air: f32,       // 1 at the ground, 0 in space
    throttle: f32,  // thrust of a burning engine against its full thrust
}
/// What the engines blew out `flown` seconds ago: how much (x), and how much more on the side of +x (y) and +z (z).
fn let_out(flown: f32, m: Material) -> vec3<f32> {
    let a = vec3<f32>(m.out_0, m.lean_x_0, m.lean_z_0); let b = vec3<f32>(m.out_1, m.lean_x_1, m.lean_z_1);
    if flown < m.since_s { return mix(a, b, flown/max(m.since_s, 1.0e-4)); }
    let c = vec3<f32>(m.out_2, m.lean_x_2, m.lean_z_2); let d = vec3<f32>(m.out_3, m.lean_x_3, m.lean_z_3);
    let e = vec3<f32>(m.out_4, m.lean_x_4, m.lean_z_4); let f = vec3<f32>(m.out_5, m.lean_x_5, m.lean_z_5);
    let k = (flown - m.since_s)/0.05;
    if k < 1.0 { return mix(b, c, k); }
    if k < 2.0 { return mix(c, d, k - 1.0); }
    if k < 3.0 { return mix(d, e, k - 2.0); }
    return mix(e, f, min(k - 3.0, 1.0));
}
/// The unevenness of the gas that left `flown` seconds ago, against what burns now.
fn flickering(flown: f32, m: Material) -> f32 { return clamp(let_out(flown, m).x/max(m.share_out, 0.05), 0.0, 1.5); }
/// 1 where the air squeezes the jet or just holds it, 0 where the jet has spread to nine times its exit radius.
fn air_of(m: Material) -> f32 { return clamp(1.0 - log(max(m.jet_widen, 1.0))/2.1972, 0.0, 1.0); }
/// 0 for a few engines, 1 for a large cluster, whose jets touch at once.
fn cluster(m: Material) -> f32 { return smoothstep(3.0, 20.0, m.engines); }
fn jet(m: Material) -> Jet {
    let part = clamp(m.engines/max(m.full_engines, 1.0e-6), 0.0, 1.0);
    let air = air_of(m);
    let radius = m.radius_m*sqrt(part);
    var throttle = 0.0;
    // Until the plume's model runs its values are 0, and there is no flame.
    if part > 0.003 && m.jet_widen > 0.0 { throttle = clamp(m.thrust_n/(max(m.full_thrust_n, 1.0e-6)*part), 0.0, 1.2); }
    // The innermost engines' own jets, and the fire of one that starts or stops, reach further out than the merged flame.
    // In air the flame that shows ends; in space the gas fills the cylinder and fades towards its end.
    let length = mix(m.length_m, clamp(m.jet_length_m, 1.0, min(m.air_length_m, m.length_m)), smoothstep(0.0, 0.5, air));
    let own = m.ring_radius_m.x + 3.2*m.nozzle_m + 0.04*length;
    return Jet(radius, length, min(m.bound_m, max(max(radius*max(2.6, 1.3*m.jet_widen), own), 1.15*m.barrel_m*(1.0 - air))), air, throttle);
}

/// The burning engines' own jets at a point: x the cores, y the shock diamonds, z the engines' mouths (1 inside the
/// exit of an engine that burns), w the ragged fire of an engine that is just starting or stopping.
fn jets(p: vec3<f32>, z: f32, air: f32, m: Material) -> vec4<f32> {
    let re = m.nozzle_m;
    // A jet widens slowly in air and fast in space.
    // In air that is thicker than the gas at the exit the jet draws in a little below the nozzle (EnginePlume.mo's `widen`).
    let rj = re*(mix(1.0, clamp(m.jet_widen, 0.72, 1.0), air*clamp(z/re, 0.0, 1.0)) + mix(0.75, 0.035, air)*z/re);
    let angle = atan2(p.z, p.x); var lit = m.engines; var sum = vec4<f32>(0.0);
    var count = m.ring_count; var ring_m = m.ring_radius_m; var phase = m.ring_phase;
    let few = air*(1.0 - cluster(m));
    for (var k = 0; k < 3; k += 1) {
        let n = count[k];
        if n < 0.5 { continue; }
        let here = clamp(lit, 0.0, n); lit -= n;
        if here <= 0.001 { continue; }
        // The engine of this ring that is nearest in angle, and its two neighbours.
        let turn = (angle - phase[k])/6.2831853*n; let first = floor(turn + 0.5);
        for (var o = -1.0; o <= 1.0; o += 1.0) {
            let index = first + o; let number = index - n*floor(index/n);
            let on = clamp(here - number, 0.0, 1.0);
            if on <= 0.0 { continue; }
            let a = phase[k] + index*6.2831853/n;
            let d = length(p.xz - ring_m[k]*vec2<f32>(cos(a), sin(a)));
            // In air the jet of a single engine has a clear edge; in space, and in a large cluster whose jets
            // touch at once, it thins out sideways.
            let x = d/rj; let core = mix(exp(-x*x*2.6), exp(-x*x*x*x*3.2), few)*(re/rj)*(re/rj);
            let cell = fract(z/max(m.cell_m, 0.5)); let blob = exp(-pow((cell - 0.55)/0.16, 2.0))*exp(-d*d/(re*re*0.2));
            // In air a diamond is a bright cone: widest just behind the shock that ends a cell, drawn to a point
            // downstream. The first stands a third of a cell below the exit (reference 39).
            let c = fract(z/max(m.cell_m, 0.5) - 0.33); let w = rj*(0.62*(1.0 - c) + 0.07);
            let cone = exp(-d*d/(w*w))*(1.0 - c)*smoothstep(0.0, 0.1, c)*step(0.33*m.cell_m, z);
            // An engine that is starting or stopping burns rich for a moment: a ball of ragged fire under its nozzle.
            let fire = 4.0*on*(1.0 - on)*exp(-d*d/(re*re*(5.0 + 2.2*z/re)))*exp(-z/(4.5*re))*smoothstep(-0.2, 1.5, z/re);
            sum += vec4<f32>(on*core, on*mix(blob, cone, few), on*(1.0 - smoothstep(0.82, 0.97, d/re)), fire);
        }
    }
    return sum;
}

/// Radius of the gas that the air holds together only loosely: it opens from the nozzles' rim to its widest place, about
/// half way to the shock that ends the free expansion.
fn barrel(z: f32, j: Jet, foot: f32, m: Material) -> f32 {
    let open = clamp(1.0 - z/(0.55*max(m.shock_m, 1.0)), 0.0, 1.0);
    return j.radius*(1.0 + 3.0*foot) + m.barrel_m*sqrt(1.0 - open*open);
}
/// Light that the frozen part of a steady exhaust stops in a metre, `far` from the nozzles, at an angle to the axis with the
/// cosine `straight`. The gas has to cool on its way before grains grow.
fn grains(straight: f32, far: f32, m: Material) -> f32 { return m.veil_m*pow(straight, m.fan_power)/((far + 30.0)*(far + 30.0)); }

/// Light for each metre, in cluster radii, of the gas that expands freely, `z` below the nozzles and `r` beside the axis.
/// `foot` is 1 where something solid stops it, and spreads it there. Unevenness flies out with the gas.
fn fan(p: vec3<f32>, r: f32, z: f32, j: Jet, foot: f32, m: Material) -> vec3<f32> {
    // All streamlines come from one point a radius above the exit.
    let across = r/(1.0 + 1.3*foot); let along = z + j.radius;
    let far2 = (across*across + along*along)/(j.radius*j.radius);
    let dense = pow(along/sqrt(across*across + along*along), mix(m.fan_power, 1.6, foot))/far2;
    let x = r/barrel(z, j, foot, m);
    let inside = 1.0 - smoothstep(0.8, 1.06, x); let shell = exp(-pow((x - 0.93)/0.09, 2.0))*(1.0 - exp(-z/(4.0*j.radius)));
    let far = sqrt(across*across + along*along); let flown = far/max(m.exit_mps, 1.0);
    let then = let_out(flown, m); let side = p.xz/max(r, 1.0e-3)*min(1.0, 1.5*across/far);
    let much = max(0.0, then.x*(1.0 + dot(then.yz, side)));
    // Where neighbouring jets meet the gas is denser: rays that waver. Lumps are looked up by the gas's direction and by
    // when it left the nozzles, so they fly outwards with it.
    let way = p.xz/along; let left = m.clock_s - flown;
    let ray = noise(vec3<f32>(way*7.0, 1.0 + 1.3*left))*0.6 + noise(vec3<f32>(way*19.0, 5.0 + 2.1*left))*0.4;
    let lump = noise(vec3<f32>(way*1.3 + 13.0, left*7.0))*0.8 + noise(vec3<f32>(way*4.5 + 29.0, left*12.0))*0.2;
    // This noise has a root mean square of about 0.15.
    let own = clamp(1.0 + m.uneven*(lump - 0.5)/0.15, 0.1, 2.5);
    let rays = mix(1.0, 0.35 + 1.3*ray, clamp(z/(3.0*j.radius), 0.0, 1.0))*own;
    // Nothing is cut off at the bound of the cylinder.
    let kept = (1.0 - smoothstep(0.15, 1.0, z/m.length_m))*(1.0 - smoothstep(0.12, 0.98, r/m.bound_m));
    // Close to the nozzles molecules still meet and give light by themselves, with the square of the density. Further out
    // what shows is the cooled gas and its frozen grains, with the density. Colours and shares by eye from photographs of
    // rocket stages (docs/REFERENCES.md 46).
    let hot = vec3<f32>(0.86, 0.88, 1.0)*3.4*dense*dense*m.glow*flickering(flown, m)*mix(1.0, own, 0.5);
    let cool = vec3<f32>(0.80, 0.88, 1.0)*0.45*grains(along/far, far, m)*much*rays*j.radius;
    return ((hot + cool)*inside + vec3<f32>(0.55, 0.72, 1.0)*0.5*dense*shell*j.throttle*much)*kept*(1.0 + 1.4*foot);
}

/// The most light that the flame can lose in a metre.
fn soot(j: Jet, m: Material) -> f32 { return j.air*0.9*mix(0.08, 1.0, cluster(m))*j.throttle/j.radius; }

/// Light (rgb) and light lost (a) for each metre at a point, `t` seconds into the scene. `steep` is the upright part
/// of the line of sight. The air and the space part of the light are worked out only
/// where they show.
fn gas(p: vec3<f32>, j: Jet, steep: f32, m: Material, t: f32) -> vec4<f32> {
    let r0 = j.radius; let z = -p.y; let s = z/j.length;
    // The flame ends at the ground; near it the stage stands upright, so the way along the flame is the way down.
    let ground = m.nozzle_height_m;
    if s <= 0.0 || s >= 1.0 || z > ground { return vec4<f32>(0.0); }
    // Where the jet meets the ground it is stopped, spreads and glows hotter: `foot` is 1 there.
    let foot = exp(-(ground - z)/(1.6*r0));
    // The merged jet's shock cells; over the first, air that is thicker than the gas squeezes the jet.
    let cells = max(m.cell_m*sqrt(max(m.engines, 1.0)), 1.0);
    let squeeze = mix(1.0, min(m.jet_widen, 1.0), clamp(z/cells, 0.0, 1.0));
    let r = length(p.xz);
    // Radius of the plume: almost straight in air; in space `fan` has its own soft edge.
    // In air the flame draws in to a tip over its last half, unless the ground stops it first.
    let tip = 1.0 - smoothstep(0.45, 1.0, s);
    let wide = mix(min(barrel(z, j, foot, m), j.reach), r0*((squeeze + 0.10*sin(min(s*9.0, 1.57)) + 1.25*s)*mix(0.2 + 0.8*tip, 1.0, foot) + 1.5*foot), j.air);
    // A few engines' own jets stand outside the merged flame's outline and are not cut by it.
    let many = cluster(m); let apart = j.air*(1.0 - many) > 0.01;
    if r > wide*1.25 && !apart && j.air > 0.5 { return vec4<f32>(0.0); }
    // Turbulence moves with the gas and grows downstream.
    let flow = vec3<f32>(p.x, p.y + t*mix(260.0, 340.0, j.air), p.z)/r0;
    // In air the gas draws its lumps out into long tongues, so the flame's edge waves gently and has no knots.
    var tongue = 0.5;
    if j.air > 0.0 || m.veil > 0.02 { tongue = noise(flow*vec3<f32>(0.7, 0.10, 0.7))*0.6 + noise(flow*vec3<f32>(1.9, 0.26, 1.9))*0.4; }
    // The edge of the flame is smooth for a few metres below the nozzles and wavy from there on.
    let ragged = clamp(s*2.6 + z/(5.0*r0), 0.0, 1.0)*j.air;
    let x = r/(wide*(1.0 + 0.45*(tongue - 0.5)*ragged));
    if x >= 1.0 && !apart && j.air >= 1.0 { return vec4<f32>(0.0); }
    // Streaks run down the flame.
    let around = atan2(p.z, p.x);
    let streak = noise(vec3<f32>(around*3.0, (z - t*1400.0)/(r0*7.0), r/r0*1.5))*0.6 + noise(vec3<f32>(around*9.0 + 5.0, (z - t*2100.0)/(r0*3.0), 2.0))*0.4;
    let body = 1.0 - smoothstep(0.35, 1.0, x);
    // In air the flame is bright along the supersonic core, three quarters of the length that shows, and fades beyond it.
    let fade = (1.0 - smoothstep(mix(0.35, 0.4, j.air), 1.0, s + 0.2*(tongue - 0.5)*ragged));
    var lined = vec3<f32>(0.0);
    if j.air > 0.0 {
        // Shock diamonds: bright knots along the axis, fading downstream.
        let cell = fract(z/cells); let knot = exp(-pow((cell - 0.5)/0.17, 2.0))*exp(-r*r/(r0*r0*0.22))*exp(-5.0*s);
        let core = exp(-x*x*5.0)*exp(-2.4*s);
        // Methane burns clean: at the nozzles the gas is a clear blue-violet, and where it has mixed and burns with air
        // the flame is orange. A few engines give a paler, thinner flame than a large cluster. By eye from photographs
        // of a landing booster (docs/REFERENCES.md 31).
        // One to three engines leave no orange flame in daylight: each jet is a clear lilac column with blue-white
        // diamonds, and the gas between and beyond them a faint pink haze (reference 39).
        let dense = mix(vec3<f32>(0.95, 0.62, 0.86)*0.3, vec3<f32>(1.0, 0.36, 0.085), many)*body*(0.42 + 0.66*tongue)*fade*(1.0 - 0.35*exp(-s*16.0))
            + mix(vec3<f32>(1.0, 0.84, 0.66), vec3<f32>(1.0, 0.72, 0.42), many)*core*2.0 + vec3<f32>(0.95, 0.85, 1.0)*knot*3.0
            + vec3<f32>(0.30, 0.42, 1.0)*exp(-s*22.0)*body*1.2;
        // Streaks run down the dense flame too, so that it reads as gas in motion from any side.
        lined = dense*(0.72 + 0.56*streak);
    }
    var thin = vec3<f32>(0.0); var rough = 0.5;
    if j.air < 1.0 { thin = fan(p, r, z, j, foot, m); }
    if m.engines != floor(m.engines) { rough = noise(flow*vec3<f32>(0.85, 0.38, 0.85))*0.6 + noise(flow*vec3<f32>(2.2, 1.0, 2.2))*0.4; }
    // The engines' own jets, until they have merged: past ten times that length less than e^-4.5 of a faint light is left.
    let merge = m.nozzle_m*mix(55.0, mix(42.0, 22.0, many), j.air);
    var own = vec4<f32>(0.0);
    if z < 10.0*merge { own = jets(p, z, j.air, m); }
    let near = exp(-z/merge);
    // A jet leaves its nozzle blue-violet and turns orange as it takes in air.
    let young = exp(-z/(merge*0.45));
    // A few engines' jets stay lilac and turn pink as they thin; a large cluster's turn orange as they take in air.
    let hot = (mix(mix(vec3<f32>(1.0, 0.56, 0.82), vec3<f32>(0.62, 0.5, 1.0), young), vec3<f32>(1.0, 0.78, 0.5), many)*own.x*mix(4.2, 3.6, many)
        + mix(vec3<f32>(0.72, 0.86, 1.0)*14.0, vec3<f32>(0.95, 0.9, 1.0)*4.5, many)*own.y*exp(-z/(merge*0.5)))*near
        + vec3<f32>(1.0, 0.5, 0.13)*own.w*smoothstep(0.25, 0.62, rough)*5.0;
    let cold = (vec3<f32>(0.55, 0.68, 1.0)*own.x*5.5 + vec3<f32>(1.0, 0.75, 0.9)*own.x*own.x*6.0)*exp(-z/(merge*2.2));
    // Where the jets are still apart the cluster's own glow is weak; a large cluster's jets touch at the nozzles.
    let joined = 1.0 - mix(0.92, 0.5, many)*near;
    // Inside the cloud round the mount the flame is hidden from the side; the cloud glows there instead. Seen from
    // above, down the jet (`steep`), nothing hides it.
    let top = 50.0*(0.35 + 0.65*m.veil);
    let hidden = smoothstep(0.02, 0.12, m.veil)*(1.0 - smoothstep(0.6*top, 1.3*top, ground - z + 6.0*(tongue - 0.5)));
    let seen = 1.0 - hidden*(1.0 - smoothstep(0.5, 0.75, steep));
    // Gas that has spread out is thinner, and higher up there is less air for it to burn with.
    let thinned = min(1.0, 2.0*r0/wide);
    let burnt = (lined*0.85*thinned*thinned*mix(vec3<f32>(0.75, 0.85, 1.0), vec3<f32>(1.0), smoothstep(0.2, 0.8, j.air))*joined + hot*r0/m.nozzle_m*0.35*(0.8 + 0.4*streak))*j.throttle*flickering(z/1400.0, m)*(1.0 + 1.4*foot)*max(tip*tip, foot);
    let free = thin + cold*r0/m.nozzle_m*0.35*j.throttle*flickering(z/max(m.exit_mps, 1.0), m);
    let light = mix(free, burnt, j.air)*seen;
    return vec4<f32>(light/r0, soot(j, m)*thinned*thinned*body*fade*(1.0 - smoothstep(0.5, 0.95, s))*seen);
}

/// The gas left in the engines, burning off under them in air: slow, ragged orange flames that rise and waver
/// (reference 39), in the lower part of a ball. `much` is how much there is, 0 to 1.
struct Leftover { much: f32, centre: vec3<f32>, size: f32 }
fn leftover(m: Material) -> Leftover {
    let size = m.ring_radius_m.x + 3.0*m.nozzle_m;
    return Leftover(m.burn_off*air_of(m), vec3<f32>(0.0, -0.4*size, 0.0), size);
}
/// Its light (rgb) and light lost (a) for each metre at a point, `t` seconds into the scene.
fn burning(p: vec3<f32>, l: Leftover, m: Material, t: f32) -> vec4<f32> {
    let q = (p - l.centre)/l.size;
    if l.much < 0.01 || p.y > 0.0 || dot(q, q) > 1.0 { return vec4<f32>(0.0); }
    let w = vec3<f32>(p.x, p.y - t*3.0, p.z)/m.nozzle_m;
    let lump = noise(w*0.55)*0.6 + noise(w*1.3 + 9.0)*0.4;
    let dense = smoothstep(0.42, 0.7, lump*(1.0 - dot(q, q)) + 0.25*l.much)*l.much;
    return vec4<f32>(mix(vec3<f32>(1.0, 0.33, 0.06), vec3<f32>(1.0, 0.62, 0.2), lump)*1.6, 0.6)*dense;
}

/// The nozzles' exit over the middle of the bound.
fn raise(m: Material) -> vec3<f32> { return vec3<f32>(0.0, 0.5*m.length_m, 0.0); }

fn medium_at(position: vec3<f32>, m: Material) -> MediumSample {
    let p = position - raise(m); let j = jet(m); var g = vec4<f32>(0.0);
    // Looked at from straight above, the veil hides nothing.
    if j.throttle <= 0.0 { g = burning(p, leftover(m), m, 0.0); }
    else if length(p.xz) < j.reach { g = gas(p, j, 1.0, m, 0.0); }
    return MediumSample(g.a, 0.0, vec3<f32>(0.0), g.rgb*m.luminance_cd_m2);
}

fn medium_majorant(m: Material) -> f32 {
    let j = jet(m);
    if j.throttle <= 0.0 { return 0.6*max(leftover(m).much, 0.0); }
    return soot(j, m);
}

/// The leftover gas along one line of sight.
fn leftover_along(ray: VolumeRay, eye: vec3<f32>, grain: f32) -> VolumeLight {
    let l = leftover(mat);
    if l.much < 0.01 { return no_light(); }
    let oc = eye - l.centre; let b = dot(oc, ray.direction); let h = b*b - dot(oc, oc) + l.size*l.size;
    if h <= 0.0 { return no_light(); }
    let from_m = max(0.0, -b - sqrt(h)); let to_m = min(ray.solid_m, -b + sqrt(h));
    if to_m <= from_m { return no_light(); }
    let d = (to_m - from_m)/12.0; var light = vec3<f32>(0.0); var clear = 1.0;
    for (var i = 0.0; i < 12.0; i += 1.0) {
        let g = burning(eye + ray.direction*(from_m + d*(i + grain)), l, mat, globals.time);
        light += g.rgb*d*clear; clear *= exp(-g.a*d);
    }
    return VolumeLight(light*mat.luminance_cd_m2, 1.0 - clear, 0.5*(from_m + to_m));
}

fn light_along(ray: VolumeRay) -> VolumeLight {
    let eye = ray.start - raise(mat); let toward = ray.direction; let solid = ray.solid_m;
    let grain = volume_march_start(ray.pixel, jitter(ray.pixel), globals.time);
    let j = jet(mat);
    if j.throttle <= 0.0 { return leftover_along(ray, eye, grain); }
    // Where the ray is inside the cylinder that holds the flame as it is now.
    let a = max(dot(toward.xz, toward.xz), 1.0e-9); let b = dot(eye.xz, toward.xz); let c = dot(eye.xz, eye.xz) - j.reach*j.reach;
    let h = b*b - a*c; if h <= 0.0 { return no_light(); }
    let y = select(-1.0, 1.0, toward.y >= 0.0)*max(abs(toward.y), 1.0e-6);
    let y0 = -eye.y/y; let y1 = (-j.length - eye.y)/y;
    let from_m = max(0.0, max((-b - sqrt(h))/a, min(y0, y1))); let to_m = min(solid, min((-b + sqrt(h))/a, max(y0, y1)));
    if to_m <= from_m { return no_light(); }
    let n = clamp(mat.steps, 8.0, 96.0); let d = (to_m - from_m)/n;
    // In space the light sits close to the nozzles in a plume hundreds of metres wide: short steps where the ray passes
    // next to them, long ones far off, x = near + scale*sinh(u).
    let spread = j.air < 0.5; let near = clamp(-dot(eye, toward), from_m, to_m); let scale = j.radius;
    let u0 = asinh((from_m - near)/scale); let du = (asinh((to_m - near)/scale) - u0)/n;
    var light = vec3<f32>(0.0); var clear = 1.0;
    for (var i = 0.0; i < n; i += 1.0) {
        let u = u0 + (i + grain)*du; let at = select(from_m + d*(i + grain), near + scale*sinh(u), spread);
        let step_m = select(d, scale*cosh(u)*du, spread);
        let g = gas(eye + toward*at, j, abs(toward.y), mat, globals.time);
        light += g.rgb*step_m*clear; clear *= exp(-g.a*step_m);
        if clear < 0.02 { break; }
    }
    // Looking up into a burning engine one sees the gas in its bell, far brighter than the jet outside: a white
    // disc that fills the exit (reference 39). It lies in the exit plane and shows where nothing solid is in front.
    if toward.y > 0.02 && y0 > 0.0 && y0 < solid {
        let disc = eye + toward*y0; let mouth = jets(vec3<f32>(disc.x, 0.0, disc.z), 0.0, j.air, mat).z;
        light += vec3<f32>(1.0, 0.97, 0.94)*mouth*j.throttle*j.air*clear*6.0; clear *= 1.0 - mouth*j.air*min(j.throttle*4.0, 1.0);
    }
    return VolumeLight(light*mat.luminance_cd_m2, 1.0 - clear, 0.5*(from_m + to_m));
}
