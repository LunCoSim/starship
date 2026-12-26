//!@capability lunco.volume-depth.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::{view, globals}};
import super::air::{sunward};
@if((DEPTH_PREPASS))
import bevy_pbr::prepass::utils::prepass_depth;
import bevy_pbr::render::view_transformations::{frag_coord_to_ndc, position_ndc_to_world};

//! Dust and steam that the exhaust raises round the mount, drawn by marching each pixel's ray through
//! a low cylinder on the ground. Local frame: metres, the mount's centre on the ground at the origin, +Y up.
//! `dust` (0 to 1, from GroundDust.mo) sets how far the cloud has spread and how thick it is. The cloud
//! swells outwards along the ground and billows up at its edge: white steam at the mount, sand-coloured
//! dust further out (`sand`, 0 to 1), lit orange from inside while the engines burn (`thrust_n` of
//! `full_thrust_n`). Its shape, speed and colour are set by eye from films of launches (docs/MODEL.md).
//!
//! EnginePlume.mo says where the flame is: `jet_m`, the radius of the jet, which keeps a shaft through the cloud
//! clear; and `splash_m`, the radius of the flame that spreads over the ground from where the jet meets it. That
//! flame is a sheet a few metres thick (a tenth of its distance from the centre, as a jet along a wall widens),
//! brightest at the centre, drawn out into streaks that run outwards; it lights the cloud from inside as far as
//! it reaches. Its colour, brightness and the streaks' speed are by eye.

//!@default bound_m    420.0
//!@default top_m      150.0
//!@default dust       0.0
//!@default thickness  0.09
//!@default brightness 1.0
//!@default fire       1.0
//!@default steps      64.0
//!@default sand       0.0
//!@default thrust_n   0.0
//!@default full_thrust_n 1.0
//!@default jet_m      0.0
//!@default splash_m   0.0
//!@default turned     0.0
struct Material {
    bound_m: f32,
    top_m: f32,
    dust: f32,
    thickness: f32,
    brightness: f32,
    fire: f32,
    steps: f32,
    sand: f32,
    thrust_n: f32,
    full_thrust_n: f32,
    jet_m: f32,
    splash_m: f32,
    turned: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

fn hash(p: vec3<f32>) -> f32 { return fract(sin(dot(p, vec3<f32>(12.9898, 78.233, 37.719)))*43758.547); }
fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f*f*(3.0 - 2.0*f);
    return mix(mix(mix(hash(i), hash(i + vec3<f32>(1.0, 0.0, 0.0)), u.x), mix(hash(i + vec3<f32>(0.0, 1.0, 0.0)), hash(i + vec3<f32>(1.0, 1.0, 0.0)), u.x), u.y),
               mix(mix(hash(i + vec3<f32>(0.0, 0.0, 1.0)), hash(i + vec3<f32>(1.0, 0.0, 1.0)), u.x), mix(hash(i + vec3<f32>(0.0, 1.0, 1.0)), hash(i + vec3<f32>(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}
// Plain grain: a pattern with a direction would show as hatching on the cloud's edge.
fn jitter(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(12.9898, 78.233)))*43758.547); }

/// The lumps of the cloud at a point (already to scale), `age` seconds into one swelling; `seed` tells one
/// swelling from the next. The whole pattern grows outwards from the mount and rises, so a lump keeps its
/// round shape as it goes. Each layer of noise is folded about its middle, which gives round lumps with
/// sharp folds between them, as steam and dust have.
fn puffs(p: vec3<f32>, age: f32, seed: f32) -> f32 {
    let s = exp(-(age - 3.5)*0.13);
    let q = vec3<f32>(p.x*s, p.y*s - age*3.0, p.z*s) + seed*17.3;
    // Each layer of noise is turned its own way, so that the noise's square cells do not line up with each other
    // or with the ground, where they showed as square patches from above.
    // The point is first pushed about by a slow noise, which bends the cells' straight sides.
    let w = q + 70.0*(vec3<f32>(noise(q*0.019 + 3.1), noise(q*0.019 + 11.7), noise(q*0.019 + 23.3)) - 0.5);
    let a = vec3<f32>(0.866*w.x - 0.5*w.z, w.y, 0.5*w.x + 0.866*w.z);
    let q1 = vec3<f32>(a.x, 0.94*a.y - 0.342*a.z, 0.342*a.y + 0.94*a.z);
    let q2 = vec3<f32>(0.8*w.y + 0.6*w.z, -0.8*w.x + 0.36*w.y - 0.48*w.z, -0.6*w.x - 0.48*w.y + 0.64*w.z);
    let q3 = vec3<f32>(0.8*q2.y + 0.6*q2.z, -0.8*q2.x + 0.36*q2.y - 0.48*q2.z, -0.6*q2.x - 0.48*q2.y + 0.64*q2.z);
    let q4 = vec3<f32>(0.8*q3.y + 0.6*q3.z, -0.8*q3.x + 0.36*q3.y - 0.48*q3.z, -0.6*q3.x - 0.48*q3.y + 0.64*q3.z);
    return abs(2.0*noise(q1*0.011) - 1.0)*0.48 + abs(2.0*noise(q2*0.027 + 7.0) - 1.0)*0.28 + abs(2.0*noise(q3*0.068 + 19.0) - 1.0)*0.16 + abs(2.0*noise(q4*0.17 + 5.0) - 1.0)*0.08;
}

/// Thickness of the cloud at a point (1/m), how high the point is in the cloud (0 at the ground, 1 at its top),
/// and how far out it is (0 at the mount, 1 at the cloud's edge).
fn cloud(p: vec3<f32>) -> vec3<f32> {
    let r = length(p.xz); let reach = mat.bound_m*(0.12 + 0.6*mat.dust);
    if r > reach || p.y < 0.0 { return vec3<f32>(0.0); }
    // A smaller cloud is the same cloud to scale: `k` is how many times smaller than the 420 m one.
    let k = 420.0/mat.bound_m;
    let out = r/reach; let roof = (50.0 + 230.0*out*(1.0 - out*out))*(0.35 + 0.65*mat.dust)/k;
    if p.y > roof { return vec3<f32>(0.0); }
    // The pattern swells for 7 s at a time, in two copies half a period apart that fade into each other.
    let period = 7.0; let ta = fract(globals.time/period); let tb = fract(globals.time/period + 0.5);
    let lump = mix(puffs(p*k, ta*period, floor(globals.time/period)), puffs(p*k, tb*period, floor(globals.time/period + 0.5) + 31.0), abs(1.0 - 2.0*ta));
    // Full at the mount on the ground, nothing at the edge and at the top; the lumps decide where it ends, so the
    // surface is lumps and folds, not a smooth dome.
    let high = p.y/roof; let full = 1.0 - max(out*out, high);
    // The jet keeps its own shaft clear.
    let shaft = smoothstep(1.2, 3.0, r/max(mat.jet_m, 0.01));
    return vec3<f32>(mat.thickness*k*mat.dust*shaft*smoothstep(0.0, 0.22, full + 0.95*lump - 0.74), clamp(high*2.0, 0.0, 1.0), out);
}

@fragment
fn fragment(input: VertexOutput, @builtin(front_facing) front: bool) -> @location(0) vec4<f32> {
    @if((!DEPTH_PREPASS)) return vec4<f32>(0.0);
    @if((DEPTH_PREPASS)) return shade(input, front, prepass_depth(input.position, 0u));
}

fn shade(input: VertexOutput, front: bool, depth: f32) -> vec4<f32> {
    if mat.dust < 0.01 { return vec4<f32>(0.0); }
    let inverse = mesh_functions::get_local_from_world(input.instance_index);
    let ndc = frag_coord_to_ndc(input.position);
    let near_world = position_ndc_to_world(vec3<f32>(ndc.xy, 1.0));
    let eye = (inverse*vec4<f32>(near_world, 1.0)).xyz;
    let ray = normalize((inverse*vec4<f32>(near_world - view.world_position, 0.0)).xyz);
    var solid = 1.0e30;
    if depth > 0.0 { solid = dot((inverse*vec4<f32>(position_ndc_to_world(vec3<f32>(ndc.xy, depth)), 1.0)).xyz - eye, ray); }
    // The samples are spent on the cylinder that holds the cloud as it is now, not on the whole mesh.
    let reach = mat.bound_m*(0.12 + 0.6*mat.dust); let top = min(mat.top_m, 140.0*(0.35 + 0.65*mat.dust)*mat.bound_m/420.0);
    let a = max(dot(ray.xz, ray.xz), 1.0e-9); let b = dot(eye.xz, ray.xz); let c = dot(eye.xz, eye.xz) - reach*reach;
    let h = b*b - a*c; if h <= 0.0 { return vec4<f32>(0.0); }
    let y = select(-1.0, 1.0, ray.y >= 0.0)*max(abs(ray.y), 1.0e-6);
    let y0 = -eye.y/y; let y1 = (top - eye.y)/y;
    let from_m = max(0.0, max((-b - sqrt(h))/a, min(y0, y1))); let to_m = min(solid, min((-b + sqrt(h))/a, max(y0, y1)));
    let within = dot(eye.xz, eye.xz) < mat.bound_m*mat.bound_m && eye.y > 0.0 && eye.y < mat.top_m;
    if front == within || to_m <= from_m { return vec4<f32>(0.0); }
    let n = clamp(mat.steps, 8.0, 96.0); let d = (to_m - from_m)/n;
    // How high the sun stands is read from the cloud's own axis, which is upright on the ground. A puff on a hull is
    // turned (`turned` 1): it is drawn in full daylight.
    let sun = normalize((inverse*vec4<f32>(sunward(), 0.0)).xyz); let day = mix(clamp(sun.y*3.0 + 0.25, 0.08, 1.0), 1.0, mat.turned);
    var at = from_m + d*jitter(input.position.xy); var light = vec3<f32>(0.0); var clear = 1.0;
    for (var i = 0.0; i < n; i += 1.0) {
        let p = eye + ray*at; let g = cloud(p);
        if g.x > 0.0 {
            // Pale in the sun, blue-grey where the cloud shades itself (one look towards the sun), orange where the flames light it from inside.
            // Deep in the cloud, where little of this light gets out, the look towards the sun is skipped.
            // The thickness of cloud the sunlight came through is summed over three looks, each twice as far as the one
            // before: one look alone gave shade with hard, straight edges.
            let k = 420.0/mat.bound_m; var shaded = 3.0;
            if clear > 0.2 {
                shaded = 0.0; var reach_m = 0.0; var stretch = 8.0/k;
                for (var j = 0; j < 3; j += 1) { reach_m += stretch; shaded += cloud(p + sun*reach_m).x*stretch; stretch *= 2.0; }
            }
            let body = mix(vec3<f32>(1.0, 0.97, 0.93), vec3<f32>(0.84, 0.66, 0.47), mat.sand*smoothstep(0.08, 0.5, g.z));
            let white = body*(0.86*day*exp(-shaded*1.7) + vec3<f32>(0.5, 0.58, 0.72)*0.2*day*(0.6 + 0.4*g.y));
            let burning = sqrt(clamp(mat.thrust_n/max(mat.full_thrust_n, 1.0), 0.0, 1.0));
            // The flame on the ground lights the cloud as far as it reaches; a flame that ends above the ground lights nothing.
            let fire = vec3<f32>(1.0, 0.5, 0.17)*3.4*mat.fire*burning*mat.dust*smoothstep(0.0, 10.0, mat.splash_m)*exp(-length(p)/max(0.75*mat.splash_m, 8.0));
            let part = 1.0 - exp(-g.x*d);
            light += (white + fire)*mat.brightness*part*clear; clear *= 1.0 - part;
            if clear < 0.03 { break; }
        }
        at += d;
    }
    // The flame that spreads over the ground, seen through what cloud lies in front of it.
    if mat.splash_m > 1.0 && ray.y < -0.01 && clear > 0.03 {
        let to_ground = (0.6 - eye.y)/ray.y; let g = eye + ray*to_ground; let r = length(g.xz);
        if to_ground > 0.0 && solid > to_ground - 4.0 && r < mat.splash_m {
            let burning = sqrt(clamp(mat.thrust_n/max(mat.full_thrust_n, 1.0), 0.0, 1.0));
            let out = r/mat.splash_m; let around = atan2(g.z, g.x);
            // Streaks run outwards at some 150 m/s and break up further out.
            let streak = noise(vec3<f32>(around*7.0, (r - globals.time*150.0)*0.05, 1.0))*0.6 + noise(vec3<f32>(around*19.0 + 3.0, (r - globals.time*220.0)*0.11, 5.0))*0.4;
            let sheet = (2.0 + 0.1*r)/max(-ray.y, 0.25);
            let glow = (1.0 - smoothstep(0.25, 1.0, out + 0.5*(streak - 0.5)*out))*(0.35 + 1.3*streak*streak)*sheet*0.22;
            light += mix(vec3<f32>(1.0, 0.36, 0.09), vec3<f32>(1.0, 0.86, 0.6), clamp(1.0 - out*1.6, 0.0, 1.0))*glow*mat.fire*burning*mat.brightness*clear;
            clear *= 1.0 - clamp(0.6*glow, 0.0, 0.9);
        }
    }
    return vec4<f32>(light, 1.0 - clear);
}
