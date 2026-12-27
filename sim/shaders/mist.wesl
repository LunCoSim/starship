//!@capability lunco.medium.v1
import bevy_pbr::render::mesh_view_bindings::globals;
import lunco::shaders::medium::MediumSample;
import lunco::shaders::mist_field::{Mist, fog, fog_reach};
import lunco::shaders::sun_direction::{scene_sun, sun_in_object, sun_past_objects};
import lunco::shaders::volume::{VolumeLight, VolumeRay, no_light};
import lunco::shaders::volume_resolution::volume_march_start;

//! Fog off a hull full of cold propellant, in a Cylinder on Y round the hull, in metres and without scale: radius
//! `bound_m`, height `wall_m` + `below_m`. Its upper face is the top of the frosted wall, and the wall ends
//! `below_m` above its lower face. The hull's axis is the Cylinder's, nose up.
//!
//! TankFog.mo says what there is (docs/MODEL.md): `fog_per_m`, the light lost in each metre of the thickest fog;
//! `layer_m`, the thickness of the layer of cooled air at the wall's lower end; `stream_mps`, its speed towards the
//! tail; `edge`, the share of the layer that holds fog; and `trail_m`, how far the fog lasts past the wall. A
//! breeze (`wind_x_mps`, `wind_z_mps`, in the hull's axes) presses the layer flat on the side it blows on and
//! carries fog off the other side. LunCoSim's mist_field.wesl makes the fog of them; its billows are as large as
//! the layer is thick. Picture only.
//!
//! `light_along` is the rasterizer's picture: in the sun the fog is as bright as a white surface that faces it, and
//! the shade and the light of the sky are by eye. The path tracer takes the fog from `medium_at`. No model says how
//! far the fog has moved: the billows go with the scene's time in the rasterizer and stand still in the path tracer.

//!@default radius_m   4.5
//!@default bound_m    15.0
//!@default wall_m     10.0
//!@default below_m    3.0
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
    wall_m: f32,
    below_m: f32,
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

const PI = 3.14159265359;
/// Light of the sky in the fog against that of the sun.
const SKY = vec3<f32>(0.5, 0.58, 0.72)*0.17;

fn jitter(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(12.9898, 78.233)))*43758.547); }

/// The fog `t` seconds into the scene.
fn mist_of(m: Material, t: f32) -> Mist {
    let wind = vec2<f32>(m.wind_x_mps, m.wind_z_mps);
    return Mist(m.fog_per_m, m.layer_m, m.stream_mps, m.edge, m.trail_m, wind, t*max(m.stream_mps, 0.5), t*length(wind),
        m.radius_m, m.wall_m, m.below_m, max(m.layer_m, 0.7));
}
/// Height of the bound's centre over the lower end of the wall, from where heights count.
fn raise(m: Material) -> vec3<f32> { return vec3<f32>(0.0, 0.5*(m.wall_m - m.below_m), 0.0); }

/// Water droplets take almost nothing of the light, and scatter it mostly onward.
fn medium_at(position: vec3<f32>, m: Material) -> MediumSample {
    return MediumSample(fog(position + raise(m), mist_of(m, 0.0)), 0.85, vec3<f32>(1.0), vec3<f32>(0.0));
}

fn medium_majorant(m: Material) -> f32 { return max(m.fog_per_m, 0.0); }

fn light_along(ray: VolumeRay) -> VolumeLight {
    if mat.fog_per_m < 0.003 || mat.layer_m <= 0.0 { return no_light(); }
    let mist = mist_of(mat, globals.time); let eye = ray.start + raise(mat); let toward = ray.direction;
    // The samples are spent where there can be fog: the layer with its billows, and what the breeze carries off.
    let outer = min(mat.bound_m, fog_reach(mist));
    let a = max(dot(toward.xz, toward.xz), 1.0e-9); let b = dot(eye.xz, toward.xz); let c = dot(eye.xz, eye.xz) - outer*outer;
    let h = b*b - a*c; if h <= 0.0 { return no_light(); }
    let y = select(-1.0, 1.0, toward.y >= 0.0)*max(abs(toward.y), 1.0e-6);
    let y0 = (-mat.below_m - eye.y)/y; let y1 = (mat.wall_m - eye.y)/y;
    let from_m = max(0.0, max((-b - sqrt(h))/a, min(y0, y1))); let to_m = min(ray.solid_m, min((-b + sqrt(h))/a, max(y0, y1)));
    if to_m <= from_m { return no_light(); }

    let sun = scene_sun(); let to_sun = sun_in_object(sun, ray.local_from_world); let white = sun.illuminance/PI;
    let n = clamp(mat.steps, 8.0, 64.0); let d = (to_m - from_m)/n;
    var at = from_m + d*volume_march_start(ray.pixel, jitter(ray.pixel), globals.time); var light = vec3<f32>(0.0); var clear = 1.0;
    for (var i = 0.0; i < n; i += 1.0) {
        let p = eye + toward*at; let g = fog(p, mist);
        if g > 0.0 {
            // White on the side that faces the sun, blue-grey on the other: the fog shades itself.
            let side = dot(vec3<f32>(p.x, 0.0, p.z)/max(length(p.xz), 1.0e-3), to_sun);
            let direct = (0.5 + 0.5*smoothstep(-0.5, 0.6, side))*sun_past_objects(sun, ray.world_start + ray.world_direction*at, ray.pixel);
            let part = 1.0 - exp(-g*d);
            light += white*(direct + SKY)*part*clear; clear *= 1.0 - part;
            if clear < 0.02 { break; }
        }
        at += d;
    }
    return VolumeLight(light, 1.0 - clear, 0.5*(from_m + to_m));
}
