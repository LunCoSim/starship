//!@capability lunco.shadow-receiver.surface.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::view};
import lunco::shaders::pbr_lit::{lit_n};
import lunco::shaders::sun_direction::{scene_sun};

//! Stainless steel hull: rings welded one on another, a little uneven. Local frame: metres, +Y to the nose.
//!@default base_color 0.09,0.095,0.105
//!@default ring_m     1.83
//!@default roughness  0.09
//!@default metallic   0.95
//! Polished steel shows its surroundings. They are not drawn again for it: the mirror picture is a
//! plain one of a blue sky, a pale horizon and dull ground, `mirror` candela per square metre bright.
//!@default mirror     17000.0
//! Cold propellant frosts the steel from `frost_from_m` to `frost_to_m` along the hull: thinly at any time (`frost`),
//! and white while the tanks hold propellant, `propellant_kg` of `full_kg` from the flight model. The frost forms
//! from the damp air on the ground and thins where the air does (`air_pressure_pa`). How much, by eye from films.
//!@default frost_from_m 0.0
//!@default frost_to_m   0.0
//!@default frost        0.0
//!@default propellant_kg   0.0
//!@default full_kg         1.0
//!@default air_pressure_pa 0.0
struct Material {
    base_color: vec3<f32>,
    ring_m: f32,
    roughness: f32,
    metallic: f32,
    mirror: f32,
    frost_from_m: f32,
    frost_to_m: f32,
    frost: f32,
    propellant_kg: f32,
    full_kg: f32,
    air_pressure_pa: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

fn hash(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(12.9898, 78.233)))*43758.547); }
fn noise(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f*f*(3.0 - 2.0*f);
    return mix(mix(hash(i), hash(i + vec2(1.0,0.0)), u.x), mix(hash(i + vec2(0.0,1.0)), hash(i + vec2(1.0,1.0)), u.x), u.y);
}
@fragment
fn fragment(input: VertexOutput, @builtin(front_facing) front: bool) -> @location(0) vec4<f32> {
    let p = (mesh_functions::get_local_from_world(input.instance_index)*input.world_position).xyz;
    let around = atan2(p.x, p.z)*4.5; let up = p.y/mat.ring_m; let pixel = max(fwidth(p.y), 0.0005);
    let ring = floor(up); let off = abs(fract(up + 0.5) - 0.5)*mat.ring_m;
    // Weld lines fade out before they get thinner than a pixel.
    let weld = (1.0 - smoothstep(0.02, 0.05 + pixel, off))*clamp(0.09/pixel, 0.0, 1.0);
    let sheet = hash(vec2<f32>(ring, floor(around/7.07 + hash(vec2<f32>(ring, 3.0))*4.0)));
    let brushed = noise(vec2<f32>(around*0.7, p.y*0.25 + ring*7.0)); let grime = noise(vec2<f32>(around*2.2, p.y*0.12));
    let color = mat.base_color*(0.90 + 0.13*sheet)*(0.97 + 0.04*brushed)*(1.0 - 0.10*smoothstep(0.55, 0.9, grime))*(1.0 - 0.18*weld);
    // Thin steel buckles slightly between the welds: broken reflections, no change of shape.
    let wave = (noise(vec2<f32>(around*0.8 + 9.0, p.y*1.1)) - 0.5)*0.012 + sin(up*6.2831853)*0.012;
    let n = normalize(input.world_normal);
    let axis = normalize((mesh_functions::get_world_from_local(input.instance_index)*vec4<f32>(0.0, 1.0, 0.0, 0.0)).xyz);
    let edge_noise = (noise(vec2<f32>(around*1.3, p.y*0.5)) - 0.5)*2.4 + (noise(vec2<f32>(around*5.0, p.y*2.0)) - 0.5)*0.8;
    let band = smoothstep(mat.frost_from_m - 0.8, mat.frost_from_m + 0.8, p.y + edge_noise)*(1.0 - smoothstep(mat.frost_to_m - 0.8, mat.frost_to_m + 0.8, p.y + edge_noise));
    let patches = noise(vec2<f32>(around*3.0, p.y*0.9));
    // A tank stays cold, and frosted, until it is nearly empty; in thin air a quarter of the frost is left.
    let cold = smoothstep(0.02, 0.3, mat.propellant_kg/max(mat.full_kg, 1.0))*(0.25 + 0.75*smoothstep(200.0, 30000.0, mat.air_pressure_pa));
    // Frost runs down the hull in streaks and is thinner on the welds.
    let streaks = noise(vec2<f32>(around*9.0, p.y*0.07 + 3.0));
    let iced = band*(0.15*mat.frost*(0.55 + 0.6*patches) + cold*(0.58 + 0.24*patches + 0.2*streaks)*(1.0 - 0.25*weld));
    let bent = normalize(n + axis*wave*(1.0 - weld));
    let eye = normalize(view.world_position.xyz - input.world_position.xyz);
    let back = reflect(-eye, bent); let high = back.y;
    // A mirror cylinder shows the horizon as a thin bright line, clear blue above it and dark land below: each ring of
    // sheet leans a little, so each shows its own piece of that picture.
    let above = mix(mix(vec3<f32>(1.5, 1.5, 1.5), vec3<f32>(0.17, 0.34, 0.78), smoothstep(0.0, 0.09, high)), vec3<f32>(0.04, 0.11, 0.36), smoothstep(0.09, 0.7, high));
    // Below the horizon the steel shows the land: pale haze at the horizon, then patches of green and brown that get
    // larger and darker towards straight down. The patches are noise, not the real ground.
    let spot = back.xz/(0.25 - high); let land = noise(spot*2.2)*0.6 + noise(spot*6.0 + 3.0)*0.4;
    let ground = mix(vec3<f32>(0.07, 0.10, 0.065), vec3<f32>(0.30, 0.26, 0.20), smoothstep(0.3, 0.75, land));
    let below = mix(mix(vec3<f32>(0.62, 0.62, 0.62), ground, smoothstep(0.0, 0.07, -high)), ground*0.35, smoothstep(0.25, 0.95, -high));
    let around_it = mix(below, above, smoothstep(-0.015, 0.015, high));
    let glance = 0.42 + 0.95*pow(1.0 - clamp(dot(bent, eye), 0.0, 1.0), 3.0);
    let to_sun = scene_sun().direction;
    // The mirror picture is not lit by anything, so the side away from the sun is darkened here: it sees the dark half of its surroundings.
    let shade = mix(0.07, 1.0, smoothstep(-0.2, 0.4, dot(n, to_sun)));
    // Polished steel: the sun itself shows in it, as a narrow bright line along the hull.
    // On a cylinder that line runs the whole length: wherever the hull faces halfway between the sun and the eye, seen across the axis.
    let half_way = normalize(to_sun + eye); let across = half_way - axis*dot(half_way, axis);
    let line = pow(max(dot(n, normalize(across + vec3<f32>(1.0e-5))), 0.0), 70.0)*smoothstep(0.05, 0.4, length(across));
    let glint = pow(max(dot(back, to_sun), 0.0), 140.0)*9.0 + pow(max(dot(back, to_sun), 0.0), 12.0)*0.5 + line*3.0;
    let shine = (around_it + vec3<f32>(1.0, 0.97, 0.9)*glint)*glance*shade*mat.mirror*mat.metallic*(1.0 - 0.6*weld)*(0.85 + 0.3*sheet)*select(0.0, 1.0, front);
    let ice = clamp(iced, 0.0, 1.0);
    return lit_n(input, front, bent, mix(color, vec3<f32>(0.9, 0.93, 0.96), ice), clamp(mat.roughness + 0.10*(brushed - 0.5) + 0.25*weld + 0.6*ice, 0.1, 1.0), mat.metallic*(1.0 - 0.9*ice), shine*(1.0 - 0.88*ice));
}
