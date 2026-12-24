//!@capability lunco.volume-depth.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::{view, globals}};
import super::air::{sunward};
@if((DEPTH_PREPASS))
import bevy_pbr::prepass::utils::prepass_depth;
import bevy_pbr::render::view_transformations::{frag_coord_to_ndc, position_ndc_to_world};

//! Vapour that streams off a hull full of cold propellant: damp air turns to fog on the frosted steel and
//! runs down it, towards the tail. Drawn by marching each pixel's ray through a cylinder round the hull.
//! Local frame: metres, the hull's axis on +Y, nose up. The fog lies on the hull from `from_m` to `to_m`
//! (the frosted part) and trails below it to `low_m`. There is as much of it as the tanks are full
//! (`propellant_kg` of `full_kg`, from the flight model) and as the air is thick (`air_pressure_pa`): thin
//! air holds little water. Picture only. Its thickness, speed and shape are set by eye from films of launches.

//!@default radius_m   4.5
//!@default bound_m    15.0
//!@default from_m     0.0
//!@default to_m       10.0
//!@default low_m      -10.0
//!@default thickness  0.09
//!@default fall_mps   9.0
//!@default steps      28.0
//!@default propellant_kg   0.0
//!@default full_kg         1.0
//!@default air_pressure_pa 0.0
struct Material {
    radius_m: f32,
    bound_m: f32,
    from_m: f32,
    to_m: f32,
    low_m: f32,
    thickness: f32,
    fall_mps: f32,
    steps: f32,
    propellant_kg: f32,
    full_kg: f32,
    air_pressure_pa: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

fn hash(p: vec3<f32>) -> f32 { return fract(sin(dot(p, vec3<f32>(12.9898, 78.233, 37.719)))*43758.547); }
fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f*f*(3.0 - 2.0*f);
    return mix(mix(mix(hash(i), hash(i + vec3<f32>(1.0, 0.0, 0.0)), u.x), mix(hash(i + vec3<f32>(0.0, 1.0, 0.0)), hash(i + vec3<f32>(1.0, 1.0, 0.0)), u.x), u.y),
               mix(mix(hash(i + vec3<f32>(0.0, 0.0, 1.0)), hash(i + vec3<f32>(1.0, 0.0, 1.0)), u.x), mix(hash(i + vec3<f32>(0.0, 1.0, 1.0)), hash(i + vec3<f32>(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}
fn jitter(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(12.9898, 78.233)))*43758.547); }

/// How much vapour there is at all, 0 to 1.
fn amount() -> f32 {
    return smoothstep(0.02, 0.3, mat.propellant_kg/max(mat.full_kg, 1.0))*pow(clamp(mat.air_pressure_pa/101325.0, 0.0, 1.0), 0.7);
}

/// Thickness of the vapour at a point (1/m).
fn fog(p: vec3<f32>) -> f32 {
    let r = length(p.xz); let off = r - mat.radius_m;
    if off < 0.0 || p.y > mat.to_m + 2.0 || p.y < mat.low_m { return 0.0; }
    // Nothing at the top of the frost, more and wider on the way down, fading out below the frosted part.
    let down = clamp((mat.to_m - p.y)/max(mat.to_m - mat.from_m, 1.0), 0.0, 1.0);
    let width = 0.6 + 4.2*down + 3.0*smoothstep(mat.from_m, mat.low_m, p.y);
    let tail = 1.0 - smoothstep(mat.from_m, mat.low_m, p.y);
    // Wisps that run down the hull: the pattern is taken from further up as time goes on.
    let q = vec3<f32>(p.x, p.y + globals.time*mat.fall_mps, p.z);
    let wisp = noise(q*vec3<f32>(0.55, 0.11, 0.55))*0.6 + noise(q*vec3<f32>(1.5, 0.3, 1.5) + 11.0)*0.4;
    return mat.thickness*exp(-off/width)*smoothstep(0.0, 0.12, down)*tail*smoothstep(0.34, 0.7, wisp);
}

@fragment
fn fragment(input: VertexOutput, @builtin(front_facing) front: bool) -> @location(0) vec4<f32> {
    @if((!DEPTH_PREPASS)) return vec4<f32>(0.0);
    @if((DEPTH_PREPASS)) return shade(input, front, prepass_depth(input.position, 0u));
}

fn shade(input: VertexOutput, front: bool, depth: f32) -> vec4<f32> {
    let much = amount();
    if much < 0.01 { return vec4<f32>(0.0); }
    let inverse = mesh_functions::get_local_from_world(input.instance_index);
    let ndc = frag_coord_to_ndc(input.position);
    let near_world = position_ndc_to_world(vec3<f32>(ndc.xy, 1.0));
    let eye = (inverse*vec4<f32>(near_world, 1.0)).xyz;
    let ray = normalize((inverse*vec4<f32>(near_world - view.world_position, 0.0)).xyz);
    var solid = 1.0e30;
    if depth > 0.0 { solid = dot((inverse*vec4<f32>(position_ndc_to_world(vec3<f32>(ndc.xy, depth)), 1.0)).xyz - eye, ray); }
    let top = mat.to_m + 2.0;
    let a = max(dot(ray.xz, ray.xz), 1.0e-9); let b = dot(eye.xz, ray.xz); let c = dot(eye.xz, eye.xz) - mat.bound_m*mat.bound_m;
    let h = b*b - a*c; if h <= 0.0 { return vec4<f32>(0.0); }
    let y = select(-1.0, 1.0, ray.y >= 0.0)*max(abs(ray.y), 1.0e-6);
    let y0 = (mat.low_m - eye.y)/y; let y1 = (top - eye.y)/y;
    let from_m = max(0.0, max((-b - sqrt(h))/a, min(y0, y1))); let to_m = min(solid, min((-b + sqrt(h))/a, max(y0, y1)));
    let within = dot(eye.xz, eye.xz) < mat.bound_m*mat.bound_m && eye.y > mat.low_m && eye.y < top;
    if front == within || to_m <= from_m { return vec4<f32>(0.0); }
    let n = clamp(mat.steps, 8.0, 64.0); let d = (to_m - from_m)/n;
    // The stack climbs through the damp air in daylight, so the vapour is always lit by the sun.
    let sun = normalize((inverse*vec4<f32>(sunward(), 0.0)).xyz);
    var at = from_m + d*jitter(input.position.xy); var light = vec3<f32>(0.0); var clear = 1.0;
    for (var i = 0.0; i < n; i += 1.0) {
        let p = eye + ray*at; let g = fog(p)*much;
        if g > 0.0 {
            // White on the side that faces the sun, blue-grey on the other.
            let side = dot(normalize(vec3<f32>(p.x, 0.0, p.z)), sun);
            let white = vec3<f32>(1.0, 0.98, 0.95)*0.92*(0.5 + 0.5*smoothstep(-0.5, 0.6, side)) + vec3<f32>(0.5, 0.58, 0.72)*0.16;
            let part = 1.0 - exp(-g*d);
            light += white*part*clear; clear *= 1.0 - part;
            if clear < 0.02 { break; }
        }
        at += d;
    }
    return vec4<f32>(light, 1.0 - clear);
}
