//!@capability lunco.volume-depth.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::{view, globals}};
import super::air::{sunward};
@if((DEPTH_PREPASS))
import bevy_pbr::prepass::utils::prepass_depth;
import bevy_pbr::render::view_transformations::{frag_coord_to_ndc, position_ndc_to_world};

//! Dust and steam that the exhaust raises round the mount, drawn by marching each pixel's ray through
//! a low cylinder on the ground. Local frame: metres, the mount's centre on the ground at the origin, +Y up.
//! `dust` (0 to 1, from GroundDust.mo) sets how far the cloud has spread and how thick it is. The cloud
//! runs outwards along the ground and billows up at its edge. Its shape, speed and colour are set by eye.

//!@default bound_m    300.0
//!@default top_m      130.0
//!@default dust       0.0
//!@default thickness  0.06
//!@default brightness 1.0
//!@default fire       1.0
//!@default steps      40.0
struct Material {
    bound_m: f32,
    top_m: f32,
    dust: f32,
    thickness: f32,
    brightness: f32,
    fire: f32,
    steps: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

fn hash(p: vec3<f32>) -> f32 { return fract(sin(dot(p, vec3<f32>(12.9898, 78.233, 37.719)))*43758.547); }
fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f*f*(3.0 - 2.0*f);
    return mix(mix(mix(hash(i), hash(i + vec3<f32>(1.0, 0.0, 0.0)), u.x), mix(hash(i + vec3<f32>(0.0, 1.0, 0.0)), hash(i + vec3<f32>(1.0, 1.0, 0.0)), u.x), u.y),
               mix(mix(hash(i + vec3<f32>(0.0, 0.0, 1.0)), hash(i + vec3<f32>(1.0, 0.0, 1.0)), u.x), mix(hash(i + vec3<f32>(0.0, 1.0, 1.0)), hash(i + vec3<f32>(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}
fn jitter(p: vec2<f32>) -> f32 { return fract(52.9829189*fract(dot(p, vec2(0.06711056, 0.00583715)))); }

/// The billows at a point (already to scale), carried `age` seconds outwards along `way` and upwards; `seed` tells one carrying from the next.
fn puffs(p: vec3<f32>, way: vec2<f32>, age: f32, seed: f32) -> f32 {
    let q = vec3<f32>(p.x - way.x*age*14.0, p.y - age*2.5, p.z - way.y*age*14.0) + seed*17.3;
    return noise(q*0.022)*0.55 + noise(q*0.055 + 7.0)*0.3 + noise(q*0.14 + 19.0)*0.15;
}

/// Thickness of the cloud at a point (1/m), and how high the point is in the cloud (0 at the ground, 1 at its top).
fn cloud(p: vec3<f32>) -> vec2<f32> {
    let r = length(p.xz); let reach = mat.bound_m*(0.14 + 0.46*mat.dust);
    if r > reach || p.y < 0.0 { return vec2<f32>(0.0); }
    // A smaller cloud is the same cloud to scale: `k` is how many times smaller than the 300 m one.
    let k = 300.0/mat.bound_m;
    let out = r/reach; let roof = (16.0 + 95.0*out*(1.0 - out*out))*(0.35 + 0.65*mat.dust)/k;
    if p.y > roof*1.5 { return vec2<f32>(0.0); }
    let way = p.xz/max(r, 1.0);
    // Billows run outwards and rise as they go. The pattern is carried for 7 s at a time, in two copies half a
    // period apart that fade into each other: carried without end it would be drawn out into rings.
    let period = 7.0; let ta = fract(globals.time/period); let tb = fract(globals.time/period + 0.5);
    let billow = mix(puffs(p*k, way, ta*period, floor(globals.time/period)), puffs(p*k, way, tb*period, floor(globals.time/period + 0.5) + 31.0), abs(1.0 - 2.0*ta));
    // Thick on the ground and thinner upwards, with an uneven top and edge.
    let low = 1.0 - clamp(p.y/roof, 0.0, 1.0);
    let shape = (1.0 - smoothstep(0.5, 1.0, out + (0.5 - billow)*0.6))*(1.0 - smoothstep(roof*0.3, roof*1.2, p.y + (0.5 - billow)*roof*1.2));
    return vec2<f32>(mat.thickness*k*mat.dust*shape*smoothstep(0.3, 0.62, billow + 0.3*low + 0.1*(1.0 - out)), clamp(p.y/roof, 0.0, 1.0));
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
    let a = max(dot(ray.xz, ray.xz), 1.0e-9); let b = dot(eye.xz, ray.xz); let c = dot(eye.xz, eye.xz) - mat.bound_m*mat.bound_m;
    let h = b*b - a*c; if h <= 0.0 { return vec4<f32>(0.0); }
    let y = select(-1.0, 1.0, ray.y >= 0.0)*max(abs(ray.y), 1.0e-6);
    let y0 = -eye.y/y; let y1 = (mat.top_m - eye.y)/y;
    let from_m = max(0.0, max((-b - sqrt(h))/a, min(y0, y1))); let to_m = min(solid, min((-b + sqrt(h))/a, max(y0, y1)));
    let within = dot(eye.xz, eye.xz) < mat.bound_m*mat.bound_m && eye.y > 0.0 && eye.y < mat.top_m;
    if front == within || to_m <= from_m { return vec4<f32>(0.0); }
    let n = clamp(mat.steps, 8.0, 96.0); let d = (to_m - from_m)/n;
    let sun = normalize((inverse*vec4<f32>(sunward(), 0.0)).xyz); let day = clamp(sun.y*3.0 + 0.25, 0.08, 1.0);
    var at = from_m + d*jitter(input.position.xy); var light = vec3<f32>(0.0); var clear = 1.0;
    for (var i = 0.0; i < n; i += 1.0) {
        let p = eye + ray*at; let g = cloud(p);
        if g.x > 0.0 {
            // Bright where the sun reaches: at the top and on the sunward side; the flames light its heart.
            let k = 300.0/mat.bound_m; let toward = cloud(p + sun*14.0/k).x; let lit = (0.25 + 0.75*g.y)*exp(-toward*70.0/k)*day + 0.13*day;
            let fire = vec3<f32>(1.0, 0.5, 0.2)*3.0*mat.fire*mat.dust*mat.dust*exp(-length(p)*k/30.0);
            let part = 1.0 - exp(-g.x*d);
            light += (vec3<f32>(0.86, 0.83, 0.79)*lit + fire)*mat.brightness*part*clear; clear *= 1.0 - part;
            if clear < 0.02 { break; }
        }
        at += d;
    }
    return vec4<f32>(light, 1.0 - clear);
}
