import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::view};
import super::air::{scatter, jitter};

//! The sky and the stars on the inside of a far sphere round the Earth, from the ground to space:
//! blue by day, black in space with a blue rim, red where the sun is low. Opaque, so flames and hot
//! gas are drawn over it; haze.wesl veils the ground. Local frame: the Earth's centre, metres.
//! Brightness and the random stars are set by eye.
//!@default brightness 13.0
//!@default stars      1.0
//!@default steps      18.0
struct Material {
    brightness: f32,
    stars: f32,
    steps: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

fn hash(p: vec3<f32>) -> f32 {
    var q = fract(p*0.1031); q += dot(q, q.zyx + 31.32);
    return fract((q.x + q.y)*q.z);
}
fn starlight(ray: vec3<f32>) -> vec3<f32> {
    let q = ray*170.0; let cell = floor(q); let h = hash(cell);
    let spot = vec3<f32>(hash(cell + 7.0), hash(cell + 13.0), hash(cell + 29.0))*0.6 + 0.2;
    let near = 1.0 - smoothstep(0.03, 0.12, length(fract(q) - spot));
    return mix(vec3<f32>(1.0, 0.85, 0.7), vec3<f32>(0.75, 0.85, 1.0), hash(cell + 41.0))*near*step(0.972, h)*pow(fract(h*311.0), 3.0)*0.9;
}
@fragment
fn fragment(input: VertexOutput) -> @location(0) vec4<f32> {
    let inverse = mesh_functions::get_local_from_world(input.instance_index);
    let eye = (inverse*vec4<f32>(view.world_position, 1.0)).xyz;
    let ray = normalize((inverse*vec4<f32>(input.world_position.xyz - view.world_position, 0.0)).xyz);
    let air = scatter(eye, ray, 1.0e30, inverse, jitter(input.position.xy), mat.steps);
    // The rim of the air is far brighter than a camera can hold: bring it down softly, keeping its blue.
    let raw = air.light*mat.brightness; let light = raw/(1.0 + 0.55*max(raw.r, max(raw.g, raw.b))); let dark = 1.0 - clamp(dot(light, vec3<f32>(0.55)), 0.0, 1.0);
    return vec4<f32>(light + starlight(ray)*air.through*dark*dark*mat.stars, 1.0);
}
