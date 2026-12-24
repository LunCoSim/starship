//!@capability lunco.volume-depth.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::{view, globals}};
import super::air::{sunward};
@if((DEPTH_PREPASS))
import bevy_pbr::prepass::utils::prepass_depth;
import bevy_pbr::render::view_transformations::{frag_coord_to_ndc, position_ndc_to_world};

//! Fog off a hull full of cold propellant, drawn by marching each pixel's ray through a cylinder round the hull.
//! Local frame: metres, the hull's axis on +Y, nose up. The frosted wall reaches from `from_m` to `to_m`.
//!
//! TankFog.mo says what there is (docs/MODEL.md): `fog_per_m`, the light lost in each metre of the thickest fog;
//! `layer_m`, the thickness of the layer of cooled air at the wall's lower end; `stream_mps`, its speed towards the
//! tail; `edge`, the share of the layer that holds fog; and `trail_m`, how far the fog lasts past the wall. Here:
//! the layer starts at the top of the wall and thickens down it (power 0.7 of the distance, between a falling
//! layer's 0.7 and a swept one's 0.8); the fog in it is thickest at the wall and gone at `edge`; past the wall the
//! layer widens by a tenth of a metre for each metre and thins. A breeze (`wind_x_mps`, `wind_z_mps`, in the hull's
//! axes) presses the layer flat on the side it blows on and carries fog off the other side, falling as it goes.
//! The billows and wisps are noise that moves with the fog; their sizes are set by eye. Picture only.

//!@default radius_m   4.5
//!@default bound_m    15.0
//!@default from_m     0.0
//!@default to_m       10.0
//!@default low_m      -10.0
//!@default wind_x_mps 0.0
//!@default wind_z_mps 0.0
//!@default steps      40.0
//!@default fog_per_m  0.0
//!@default layer_m    0.0
//!@default stream_mps 0.0
//!@default edge       0.0
//!@default trail_m    0.0
struct Material {
    radius_m: f32,
    bound_m: f32,
    from_m: f32,
    to_m: f32,
    low_m: f32,
    wind_x_mps: f32,
    wind_z_mps: f32,
    steps: f32,
    fog_per_m: f32,
    layer_m: f32,
    stream_mps: f32,
    edge: f32,
    trail_m: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

fn hash(p: vec3<f32>) -> f32 { return fract(sin(dot(p, vec3<f32>(12.9898, 78.233, 37.719)))*43758.547); }
fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f*f*(3.0 - 2.0*f);
    return mix(mix(mix(hash(i), hash(i + vec3<f32>(1.0, 0.0, 0.0)), u.x), mix(hash(i + vec3<f32>(0.0, 1.0, 0.0)), hash(i + vec3<f32>(1.0, 1.0, 0.0)), u.x), u.y),
               mix(mix(hash(i + vec3<f32>(0.0, 0.0, 1.0)), hash(i + vec3<f32>(1.0, 0.0, 1.0)), u.x), mix(hash(i + vec3<f32>(0.0, 1.0, 1.0)), hash(i + vec3<f32>(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}
fn jitter(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(12.9898, 78.233)))*43758.547); }

/// Fog in a layer `thick` metres thick at `off` metres from the wall, as a share of the thickest: most at the
/// wall, none at `edge` of the layer. A layer thinner than the samples can show is drawn wider and as much fainter.
fn layer(off: f32, thick: f32) -> f32 {
    let drawn = max(thick, 0.7);
    return pow(max(0.0, 1.0 - off/(drawn*max(mat.edge, 0.05))), 1.3)*thick/drawn;
}

/// Light lost in each metre at a point (1/m).
fn fog(p: vec3<f32>) -> f32 {
    let wall = max(mat.to_m - mat.from_m, 1.0); let down = mat.to_m - p.y;
    let r = length(p.xz); let off = r - mat.radius_m;
    if off < 0.0 || down <= 0.0 || p.y < mat.low_m { return 0.0; }
    let t = globals.time; let fall = max(mat.stream_mps, 0.5);
    let wind = vec2<f32>(mat.wind_x_mps, mat.wind_z_mps); let breeze = length(wind);
    let lee = wind/max(breeze, 1.0e-3); let blown = breeze/(breeze + fall);
    // Billows the size of the layer and finer wisps, both carried down the hull with the fog.
    let around = atan2(p.z, p.x)*mat.radius_m; let size = max(mat.layer_m, 0.7);
    let q = vec3<f32>(around, p.y + t*fall, off);
    let billow = noise(q*vec3<f32>(0.22, 0.09, 0.5)/size*1.6)*0.65 + noise(q*vec3<f32>(0.7, 0.3, 1.2)/size*1.6 + 9.0)*0.35;
    // On the wall, and below it.
    let past = max(down - wall, 0.0);
    let grown = mat.layer_m*pow(min(down, wall)/wall, 0.7);
    let facing = dot(p.xz/max(r, 1.0e-3), lee);
    let thick = (grown*(1.0 - 0.7*max(0.0, -facing)*blown) + 0.1*past)*(0.35 + 1.5*billow);
    let lasts = 1.0 - smoothstep(0.35, 1.0, past/max(mat.trail_m, 0.5));
    var sum = layer(off, thick)*grown/max(grown + 0.1*past, 1.0e-3)*lasts;
    // Off the side that the breeze leaves: a point there got its fog from the wall, higher up by the fall on the way.
    let along = dot(p.xz, lee); let across2 = r*r - along*along;
    if breeze > 0.2 && along > 0.0 && across2 < mat.radius_m*mat.radius_m {
        let gone = along - sqrt(mat.radius_m*mat.radius_m - across2);
        let from_down = down - gone*fall/breeze;
        if gone > 0.0 && from_down > 0.0 && from_down < wall {
            let source = mat.layer_m*pow(from_down/wall, 0.7); let wide = source + 0.25*gone;
            let carried = vec3<f32>(p.x - wind.x*t, p.y + t*fall, p.z - wind.y*t);
            let wisp = noise(carried*vec3<f32>(0.45, 0.16, 0.45))*0.6 + noise(carried*vec3<f32>(1.3, 0.5, 1.3) + 5.0)*0.4;
            let side = 1.0 - smoothstep(0.55, 1.0, across2/(mat.radius_m*mat.radius_m));
            sum += 0.4*source/wide*side*(1.0 - smoothstep(0.3, 1.0, gone/max(0.4*mat.trail_m, 0.5)))*smoothstep(0.36, 0.7, wisp)*smoothstep(0.0, 0.6, gone);
        }
    }
    return mat.fog_per_m*sum;
}

@fragment
fn fragment(input: VertexOutput, @builtin(front_facing) front: bool) -> @location(0) vec4<f32> {
    @if((!DEPTH_PREPASS)) return vec4<f32>(0.0);
    @if((DEPTH_PREPASS)) return shade(input, front, prepass_depth(input.position, 0u));
}

fn shade(input: VertexOutput, front: bool, depth: f32) -> vec4<f32> {
    if mat.fog_per_m < 0.003 || mat.layer_m <= 0.0 { return vec4<f32>(0.0); }
    let inverse = mesh_functions::get_local_from_world(input.instance_index);
    let ndc = frag_coord_to_ndc(input.position);
    let near_world = position_ndc_to_world(vec3<f32>(ndc.xy, 1.0));
    let eye = (inverse*vec4<f32>(near_world, 1.0)).xyz;
    let ray = normalize((inverse*vec4<f32>(near_world - view.world_position, 0.0)).xyz);
    var solid = 1.0e30;
    if depth > 0.0 { solid = dot((inverse*vec4<f32>(position_ndc_to_world(vec3<f32>(ndc.xy, depth)), 1.0)).xyz - eye, ray); }
    let top = mat.to_m + 2.0;
    // The samples are spent where there can be fog: the layer with its billows, and what the breeze carries off.
    let breeze = length(vec2<f32>(mat.wind_x_mps, mat.wind_z_mps));
    let outer = min(mat.bound_m, mat.radius_m + 1.0 + 2.0*max(mat.layer_m, 0.7) + 0.4*mat.trail_m*breeze/(breeze + max(mat.stream_mps, 0.5)) + 0.1*min(mat.trail_m, mat.from_m - mat.low_m));
    let a = max(dot(ray.xz, ray.xz), 1.0e-9); let b = dot(eye.xz, ray.xz); let c = dot(eye.xz, eye.xz) - outer*outer;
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
        let p = eye + ray*at; let g = fog(p);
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
