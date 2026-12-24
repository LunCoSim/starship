//!@capability lunco.shadow-receiver.surface.v1
import bevy_pbr::render::{mesh_functions, forward_io::VertexOutput};
import lunco::shaders::pbr_lit::{lit_n};

//! Hexagonal black tiles with narrow gaps. Local frame: metres, +Y to the nose.
//! `flat` = 1 lays the pattern on the XY plane (flaps), 0 wraps it round the hull.
//!@default base_color 0.034,0.035,0.040
//!@default tile_m     0.30
//!@default flat       0.0
//!@default roughness  0.46
struct Material {
    base_color: vec3<f32>,
    tile_m: f32,
    flat: f32,
    roughness: f32,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

fn hash(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(12.9898, 78.233)))*43758.547); }
@fragment
fn fragment(input: VertexOutput, @builtin(front_facing) front: bool) -> @location(0) vec4<f32> {
    let p = (mesh_functions::get_local_from_world(input.instance_index)*input.world_position).xyz;
    let q = vec2<f32>(mix(atan2(p.x, -p.z)*4.53, p.x, mat.flat), p.y)/mat.tile_m;
    // Nearest centre of two shifted grids: the cells are hexagons, one unit across.
    let grid = vec2<f32>(1.0, 1.7320508); let a = floor(q/grid) + 0.5; let b = floor((q - grid*0.5)/grid) + 1.0;
    let da = q - a*grid; let db = q - b*grid; let first = dot(da, da) < dot(db, db);
    let d = abs(select(db, da, first)); let cell = select(b + 0.37, a, first);
    let edge = 0.5 - max(d.x, dot(d, vec2<f32>(0.5, 0.8660254)));
    let pixel = max(length(fwidth(p))/mat.tile_m, 0.001);
    let gap = (1.0 - smoothstep(0.015, 0.03 + pixel, edge))*clamp(0.10/pixel, 0.0, 1.0);
    let detail = clamp(0.8/pixel, 0.0, 1.0); let tone = hash(cell); let area = hash(floor(cell/vec2<f32>(11.0, 7.0)));
    // From far the single tiles vanish: what stays are the rows they are laid in, patches of newer and older tiles, and a few pale ones.
    let row = abs(fract(p.y/1.8) - 0.5); let wide = max(length(fwidth(p))/1.8, 0.0005);
    let seam = (1.0 - smoothstep(0.004, 0.006 + wide, 0.5 - row))*clamp(0.02/wide, 0.0, 1.0);
    let patch_tone = hash(floor(vec2<f32>(q.x/9.0, p.y/1.8))); let pale = step(0.992, tone)*detail;
    let color = mat.base_color*(1.0 + detail*(tone - 0.5)*0.9 + (area - 0.5)*0.35 + (patch_tone - 0.5)*0.5 + 2.5*pale)*(1.0 - 0.75*gap)*(1.0 - 0.45*seam);
    let lean = (vec3<f32>(hash(cell + 1.0), hash(cell + 2.0), hash(cell + 3.0)) - 0.5)*0.05*detail;
    return lit_n(input, front, normalize(normalize(input.world_normal) + lean), color, clamp(mat.roughness + (tone - 0.5)*0.2*detail + 0.2*gap, 0.1, 1.0), 0.0, vec3<f32>(0.0));
}
