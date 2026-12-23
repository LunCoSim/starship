//!@capability lunco.volume-depth.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::{view, globals}};
@if((DEPTH_PREPASS))
import bevy_pbr::prepass::utils::prepass_depth;
import bevy_pbr::render::view_transformations::{frag_coord_to_ndc, position_ndc_to_world};

//! Exhaust of a cluster of methane engines, drawn by marching each pixel's ray through a cylinder.
//! Local frame: metres, nozzle exit at the origin, gas along -Y.
//!
//! Near the ground the jets are squeezed by the air: a narrow column with shock diamonds, a pale
//! root and an orange, ragged edge where the gas burns with air. In thin air the gas spreads into a
//! wide, faint blue fan.
//!
//! The flight model sets the flame, through connections in the scene: the engines that burn give its
//! width and length, the thrust its brightness, the pressure of the air its shape. `radius_m` and
//! `length_m` are those of all `full_engines` together. A cluster of n engines has n times the exit
//! area, so its radius goes with the square root of n; the length goes with the cube root, between
//! separate jets (no change) and one merged jet (square root). The shape goes from the column to
//! the fan as the logarithm of the pressure falls from 101325 Pa to 403 Pa (38 km). The exponent of
//! the length, the lower pressure, colours and brightness are set by eye from pictures.

//!@default radius_m   3.6
//!@default length_m   110.0
//!@default bound_m    12.0
//!@default full_engines   1.0
//!@default full_thrust_n  1.0
//!@default engines        1.0
//!@default thrust_n       1.0
//!@default air_pressure_pa 101325.0
//!@default brightness 1.0
//!@default steps      36.0
struct Material {
    radius_m: f32,
    length_m: f32,
    bound_m: f32,
    full_engines: f32,
    full_thrust_n: f32,
    engines: f32,
    thrust_n: f32,
    air_pressure_pa: f32,
    brightness: f32,
    steps: f32,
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

/// The flame that the flight model's values give, worked out once for a pixel.
struct Jet {
    radius: f32,    // of the burning cluster at the nozzles (m)
    length: f32,    // (m)
    reach: f32,     // widest radius of the gas (m)
    air: f32,       // 1 at the ground, 0 in space
    throttle: f32,  // thrust of a burning engine against its full thrust
}
fn jet() -> Jet {
    let part = clamp(mat.engines/max(mat.full_engines, 1.0e-6), 0.0, 1.0);
    let air = clamp(1.0 + log(max(mat.air_pressure_pa, 1.0e-3)/101325.0)/(2.4*2.302585), 0.0, 1.0);
    let radius = mat.radius_m*sqrt(part);
    var throttle = 0.0;
    if part > 0.003 { throttle = clamp(mat.thrust_n/(max(mat.full_thrust_n, 1.0e-6)*part), 0.0, 1.2); }
    return Jet(radius, mat.length_m*pow(part, 1.0/3.0), min(mat.bound_m, radius*(2.6 + 9.0*(1.0 - air))), air, throttle);
}

/// Light (rgb) and opacity (a) for each metre at a point.
fn gas(p: vec3<f32>, j: Jet) -> vec4<f32> {
    let r0 = j.radius; let z = -p.y; let s = z/j.length;
    if s <= 0.0 || s >= 1.0 { return vec4<f32>(0.0); }
    let t = globals.time;
    let r = length(p.xz);
    // Radius of the plume: almost straight in air, a wide fan in space.
    let wide = mix(j.reach*0.92*pow(s, 0.62) + r0*(1.0 - s), r0*(1.0 + 0.10*sin(min(s*9.0, 1.57)) + 1.25*s), j.air);
    if r > wide*1.25 { return vec4<f32>(0.0); }
    // Turbulence moves with the gas and grows downstream.
    let flow = vec3<f32>(p.x, p.y + t*mix(60.0, 95.0, j.air), p.z)/r0;
    let rough = noise(flow*vec3<f32>(0.85, 0.38, 0.85))*0.55 + noise(flow*vec3<f32>(2.2, 1.0, 2.2))*0.30 + noise(flow*vec3<f32>(5.5, 2.6, 5.5))*0.15;
    let ragged = clamp(s*2.6, 0.0, 1.0)*j.air;
    let x = r/(wide*(1.0 + 1.5*(rough - 0.5)*ragged));
    if x >= 1.0 { return vec4<f32>(0.0); }
    let body = 1.0 - smoothstep(0.35, 1.0, x);
    let fade = (1.0 - smoothstep(0.35, 0.95, s + 0.6*(rough - 0.5)*ragged));
    // Shock diamonds: bright knots along the axis, fading downstream.
    let cell = fract(z/(r0*(2.4 + 1.6*s))); let knot = exp(-pow((cell - 0.5)/0.17, 2.0))*exp(-r*r/(r0*r0*0.22))*exp(-9.0*s);
    let core = exp(-x*x*5.0)*exp(-2.4*s);
    let dense = vec3<f32>(1.0, 0.36, 0.085)*body*(0.12 + 1.75*rough*rough + 0.35*rough)*fade*(1.0 - 0.35*exp(-s*16.0))
        + vec3<f32>(1.0, 0.72, 0.42)*core*2.0 + vec3<f32>(0.95, 0.85, 1.0)*knot*3.0
        + vec3<f32>(0.30, 0.42, 1.0)*exp(-s*22.0)*body*1.2;
    let shell = exp(-pow((x - 0.8)/0.16, 2.0));
    let thin = (vec3<f32>(0.22, 0.38, 1.0)*(0.25*body + 0.35*shell) + vec3<f32>(0.75, 0.8, 1.0)*exp(-x*x*9.0)*1.2)*pow(r0/wide, 1.3)*(1.0 - s)*(1.0 - s)*(0.55 + 0.9*rough)*1.5;
    let light = mix(thin*0.30, dense*0.85, j.air)*mat.brightness*j.throttle;
    return vec4<f32>(light/r0, j.air*body*fade*(1.0 - smoothstep(0.35, 0.8, s))*0.9*j.throttle/r0);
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

    let j = jet();
    if j.throttle <= 0.0 { return vec4<f32>(0.0); }
    // Where the ray is inside the cylinder that holds the flame as it is now.
    let a = max(dot(ray.xz, ray.xz), 1.0e-9); let b = dot(eye.xz, ray.xz); let c = dot(eye.xz, eye.xz) - j.reach*j.reach;
    let h = b*b - a*c; if h <= 0.0 { return vec4<f32>(0.0); }
    let y = select(-1.0, 1.0, ray.y >= 0.0)*max(abs(ray.y), 1.0e-6);
    let y0 = -eye.y/y; let y1 = (-j.length - eye.y)/y;
    let from_m = max(0.0, max((-b - sqrt(h))/a, min(y0, y1))); let to_m = min(solid, min((-b + sqrt(h))/a, max(y0, y1)));
    // The mesh is the largest flame. One face for each pixel: the front one, or the back one with
    // the camera inside the mesh.
    let within = dot(eye.xz, eye.xz) < mat.bound_m*mat.bound_m && eye.y < 0.0 && eye.y > -mat.length_m;
    if front == within || to_m <= from_m { return vec4<f32>(0.0); }
    let n = clamp(mat.steps, 8.0, 96.0); let d = (to_m - from_m)/n;
    var at = from_m + d*jitter(input.position.xy); var light = vec3<f32>(0.0); var clear = 1.0;
    for (var i = 0.0; i < n; i += 1.0) {
        let g = gas(eye + ray*at, j);
        light += g.rgb*d*clear; clear *= exp(-g.a*d); at += d;
        if clear < 0.02 { break; }
    }
    return vec4<f32>(light, 1.0 - clear);
}
