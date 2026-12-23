//!@capability lunco.shadow-receiver.surface.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput};
import lunco::shaders::pbr_lit::{lit_n};

//! Stainless steel hull: rings welded one on another, a little uneven. Local frame: metres, +Y to the nose.
//!@default base_color 0.82,0.83,0.85
//!@default ring_m     1.83
//!@default roughness  0.34
//!@default metallic   0.55
struct Material {
    base_color: vec3<f32>,
    ring_m: f32,
    roughness: f32,
    metallic: f32,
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
    let color = mat.base_color*(0.90 + 0.13*sheet)*(0.94 + 0.08*brushed)*(1.0 - 0.10*smoothstep(0.55, 0.9, grime))*(1.0 - 0.34*weld);
    // Thin steel buckles slightly between the welds: broken reflections, no change of shape.
    let wave = (noise(vec2<f32>(around*0.8 + 9.0, p.y*1.1)) - 0.5)*0.05 + sin(up*6.2831853)*0.022;
    let n = normalize(input.world_normal);
    let axis = normalize((mesh_functions::get_world_from_local(input.instance_index)*vec4<f32>(0.0, 1.0, 0.0, 0.0)).xyz);
    return lit_n(input, front, normalize(n + axis*wave*(1.0 - weld)), color, clamp(mat.roughness + 0.10*(brushed - 0.5) + 0.25*weld, 0.1, 1.0), mat.metallic, vec3<f32>(0.0));
}
