//!@capability lunco.volume-depth.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::{view, globals}};
@if((DEPTH_PREPASS))
import bevy_pbr::prepass::utils::prepass_depth;
import bevy_pbr::render::view_transformations::{frag_coord_to_ndc, position_ndc_to_world};

//! Hot air round Starship in reentry, drawn by marching each pixel's ray through a box.
//! Local frame: the ship's, in metres. +Y to the nose, tiles on -Z.
//!
//! Three parts: a thin bright layer in front of the tiled side, a wake of hot gas that streams off
//! the edges, and the glow of the tiles themselves where a ray ends on them.
//!
//! The flight sets the brightness, through connections in the scene. The hot air shines in
//! proportion to the heating that ShipFlight.mo works out (Sutton and Graves), full at
//! `peak_heating_w_m2`. The tiles shine as a black body at the temperature that HeatShield.mo gives
//! their outer face: Wien's law at 610, 550 and 465 nm, with the colour it has at `peak_tile_k`.
//! That the air's light goes with the heating, its colours and the brightness at the peak are set by eye.

//!@default heating_w_m2       181400.0
//!@default peak_heating_w_m2  181400.0
//!@default tile_k             1376.0
//!@default peak_tile_k        1376.0
//!@default attack_deg  51.0
//!@default brightness  1.0
//!@default steps       30.0
struct Material {
    heating_w_m2: f32,
    peak_heating_w_m2: f32,
    tile_k: f32,
    peak_tile_k: f32,
    attack_deg: f32,
    brightness: f32,
    steps: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;
const LOW = vec3<f32>(-16.0, -70.0, -12.0);
const HIGH = vec3<f32>(16.0, 38.0, 78.0);
// The layer ends inside the box, or the box would show as straight edges.
const REACH = 6.8;
const WAKE_STEPS = 28.0;

/// The heating as a share of its peak.
fn heat() -> f32 { return clamp(mat.heating_w_m2/max(mat.peak_heating_w_m2, 1.0), 0.0, 1.2); }
/// A black body at the tiles' temperature against one at the peak, in red, green and blue.
/// 23587, 26160 and 30942 K are hc/(k*wavelength); the colour is that of a black body at 1376 K.
fn tile_light() -> vec3<f32> {
    let t = max(mat.tile_k, 200.0);
    return vec3<f32>(1.0, 0.259, 0.0186)*exp(-vec3<f32>(23587.0, 26160.0, 30942.0)*(1.0/t - 1.0/max(mat.peak_tile_k, 200.0)));
}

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

/// Radius of the hull at a height above the centre of mass.
fn hull(y: f32) -> f32 {
    let k = clamp((y - 17.5)/13.6, 0.0, 1.0);
    return 4.5*sqrt(max(0.0004, 1.0 - pow(k, 2.2)));
}
fn slab(p: vec3<f32>, middle: vec3<f32>, half: vec3<f32>) -> f32 {
    let q = abs(p - middle) - half;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}
/// Which way the hull faces here.
fn outward(p: vec3<f32>) -> vec3<f32> { return normalize(vec3<f32>(p.x, clamp(p.y - 12.0, 0.0, 30.0)*0.12, p.z)); }
/// Distance to the ship, near enough for a glow.
fn ship(p: vec3<f32>) -> f32 {
    let y = clamp(p.y, -21.0, 31.1);
    let body = length(vec2<f32>(max(0.0, length(p.xz) - hull(y)), p.y - y));
    let m = vec3<f32>(abs(p.x), p.y, p.z);
    return min(body, min(slab(m, vec3<f32>(6.3, -14.0, 0.0), vec3<f32>(1.9, 5.2, 0.25)), slab(m, vec3<f32>(4.6, 24.6, 0.9), vec3<f32>(1.3, 2.6, 0.25))));
}
/// Light for each metre in the layer round the hull.
fn layer(p: vec3<f32>, d: f32, wind: vec3<f32>) -> vec3<f32> {
    // How much of the wind this side faces.
    let facing = smoothstep(-0.25, 0.75, -dot(outward(p), wind));
    if d > REACH || facing < 0.01 { return vec3<f32>(0.0); }
    let thick = 0.7 + 0.5*noise(vec3<f32>(p.x*0.5, p.y*0.5, p.z*0.5 - globals.time*9.0));
    return (vec3<f32>(1.0, 0.62, 0.36)*exp(-d/(0.4*thick))*0.75 + vec3<f32>(1.0, 0.27, 0.13)*exp(-d/(1.3*thick))*0.30
        + vec3<f32>(0.85, 0.15, 0.26)*exp(-d/(3.0*thick))*0.055)*facing*(1.0 - smoothstep(0.4*REACH, REACH, d));
}
/// Light for each metre in the wake. `q` is a point as (x, height where its air left the hull, metres
/// down the wind since). Detail finer than `step` fades out: sampled too thinly it shows as ripples.
fn wake(q: vec3<f32>, step: f32) -> vec3<f32> {
    let y = q.y; let s = q.z; let side = abs(q.x); let t = globals.time;
    let edge = hull(clamp(y, -21.0, 31.1)) + 3.0*smoothstep(-21.0, -18.0, y)*(1.0 - smoothstep(-10.0, -7.0, y)) + 0.05*s;
    let w = 0.8 + 0.055*s;
    if side > edge + 2.2*w { return vec3<f32>(0.0); }
    let fine = mix(0.5, noise(vec3<f32>(q.x*1.1, y*1.3, s*0.16 - t*9.0)), 1.0 - smoothstep(0.35, 1.0, step));
    let coarse = mix(0.5, noise(vec3<f32>(q.x*0.45, y*0.6, s*0.07 - t*5.0)), 1.0 - smoothstep(0.9, 2.5, step));
    let streak = coarse*0.65 + fine*0.35;
    let sheet = exp(-pow((side - edge)/w, 2.0)); let fill = 1.0 - smoothstep(0.2, 1.1, side/edge);
    let ends = smoothstep(-26.0, -20.0, y)*(1.0 - smoothstep(29.0, 34.0, y));
    let run = exp(-s/(6.0 + 13.0*heat()))*(1.0 - smoothstep(45.0, 70.0, s))*smoothstep(1.0, 7.0, s)*ends*smoothstep(0.2, 0.85, streak);
    return (mix(vec3<f32>(1.0, 0.36, 0.17), vec3<f32>(0.72, 0.2, 0.46), clamp(s/45.0, 0.0, 1.0))*sheet*0.26 + vec3<f32>(0.8, 0.26, 0.36)*fill*0.03)*run;
}

@fragment
fn fragment(input: VertexOutput, @builtin(front_facing) front: bool) -> @location(0) vec4<f32> {
    // Without the scene's depth the volume would shine through solid parts.
    @if((!DEPTH_PREPASS)) return vec4<f32>(0.0);
    @if((DEPTH_PREPASS)) return shade(input, front, prepass_depth(input.position, 0u));
}

fn shade(input: VertexOutput, front: bool, depth: f32) -> vec4<f32> {
    let inverse = mesh_functions::get_local_from_world(input.instance_index);
    let ndc = frag_coord_to_ndc(input.position);
    let near_world = position_ndc_to_world(vec3<f32>(ndc.xy, 1.0));
    let eye = (inverse*vec4<f32>(near_world, 1.0)).xyz;
    // The scene is built in metres and never scaled, so local lengths are metres.
    let ray = normalize((inverse*vec4<f32>(near_world - view.world_position, 0.0)).xyz);
    var solid = 1.0e30;
    if depth > 0.0 { solid = dot((inverse*vec4<f32>(position_ndc_to_world(vec3<f32>(ndc.xy, depth)), 1.0)).xyz - eye, ray); }

    let safe = select(vec3<f32>(-1.0), vec3<f32>(1.0), ray >= vec3<f32>(0.0))*max(abs(ray), vec3<f32>(1.0e-6));
    let a = (LOW - eye)/safe; let b = (HIGH - eye)/safe; let near = min(a, b); let far = max(a, b);
    let from_m = max(0.0, max(near.x, max(near.y, near.z))); let to_m = min(solid, min(far.x, min(far.y, far.z)));
    let inside = all(eye > LOW) && all(eye < HIGH);
    let share = heat(); let hot = tile_light();
    // Nothing to see: the air gives no light and the tiles are below a dull red.
    if front == inside || to_m <= from_m || (share <= 0.002 && hot.x < 0.002) { return vec4<f32>(0.0); }
    let tilt = radians(mat.attack_deg); let wind = vec3<f32>(0.0, -cos(tilt), sin(tilt));
    let start = jitter(input.position.xy); var light = vec3<f32>(0.0);
    // The layer: long steps far from the ship, short ones close to it.
    let n = clamp(mat.steps, 12.0, 96.0); let even = (to_m - from_m)/n;
    var at = from_m + start*min(even, 1.0);
    for (var i = 0.0; i < n; i += 1.0) {
        if at >= to_m { break; }
        let p = eye + ray*at; let d = ship(p); let step = min(max(d - REACH, clamp(d*0.4, 0.3, 2.0)), to_m - at);
        light += layer(p, d, wind)*step; at += step;
    }
    // The wake: even steps through the slanted box that holds it. The steps must not follow the hull's
    // distance, or its contours show in the gas.
    let e = vec3<f32>(eye.x, eye.y - wind.y*eye.z/wind.z, eye.z/wind.z);
    let r = vec3<f32>(ray.x, ray.y - wind.y*ray.z/wind.z, ray.z/wind.z);
    let slant = select(vec3<f32>(-1.0), vec3<f32>(1.0), r >= vec3<f32>(0.0))*max(abs(r), vec3<f32>(1.0e-6));
    let c = (vec3<f32>(-16.0, -26.0, 1.0) - e)/slant; let d = (vec3<f32>(16.0, 34.0, 70.0) - e)/slant; let first = min(c, d); let last = max(c, d);
    let in_m = max(from_m, max(first.x, max(first.y, first.z))); let out_m = min(to_m, min(last.x, min(last.y, last.z)));
    if out_m > in_m {
        let count = clamp(ceil((out_m - in_m)/0.8), 4.0, WAKE_STEPS); let step = (out_m - in_m)/count;
        for (var i = 0.0; i < count; i += 1.0) { light += wake(e + r*(in_m + (i + start)*step), step)*step; }
    }
    light *= share;
    if solid <= to_m {
        let p = eye + ray*solid;
        if ship(p) < 0.4 { light += hot*smoothstep(0.0, 0.9, -dot(outward(p), wind))*(0.25 + 0.3*noise(p*0.35)); }
    }
    return vec4<f32>(light*mat.brightness, 0.0);
}
