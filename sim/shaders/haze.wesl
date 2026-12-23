//!@capability lunco.volume-depth.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput, mesh_view_bindings::view};
@if((DEPTH_PREPASS))
import bevy_pbr::prepass::utils::prepass_depth;
import bevy_pbr::render::view_transformations::{frag_coord_to_ndc, position_ndc_to_world};
import super::air::{scatter, jitter};

//! Air between the camera and distant ground: a blue veil that grows with distance. The sky behind
//! it is drawn by sky.wesl. Local frame: the Earth's centre, metres.
//!@default brightness 7.0
//!@default steps      10.0
struct Material {
    brightness: f32,
    steps: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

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

    // Nothing to veil in the sky, and nothing worth it close by.
    if front || solid > 2.0e7 || solid < 300.0 { return vec4<f32>(0.0); }
    let air = scatter(eye, ray, solid, inverse, jitter(input.position.xy), mat.steps);
    return vec4<f32>(air.light*mat.brightness, 1.0 - dot(air.through, vec3<f32>(0.3333)));
}
