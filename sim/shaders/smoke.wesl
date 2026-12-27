//!@capability lunco.medium.v1
import bevy_pbr::render::mesh_view_bindings::globals;
import lunco::shaders::medium::MediumSample;
import lunco::shaders::smoke_field::{CLOCK_S, Smoke, SmokePoint, cloud, is_there, reach_now, sheet_glow, sheet_height, shrink, swelling, thickest};
import lunco::shaders::sun_direction::{scene_sun, sun_in_object, sun_in_site, sun_past_objects};
import lunco::shaders::volume::{VolumeLight, VolumeRay, no_light};
import lunco::shaders::volume_resolution::volume_march_start;

//! Dust and steam that the exhaust raises round the mount, and the puffs of cold gas on the ship's hull.
//! A Cylinder on Y of radius `bound_m` and height `top_m`, in metres and without scale, holds the cloud. The
//! source is the middle of its lower face, which lies on the ground or on the hull.
//!
//! LunCoSim's smoke_field.wesl gives the shape of the cloud and of the flame on the ground. `dust` (0 to 1, from
//! GroundDust.mo) sets how far the cloud has spread and how thick it is: white steam at the mount, sand-coloured
//! dust further out (`sand`, 0 to 1), lit orange from inside while the engines burn (`thrust_n` of
//! `full_thrust_n`). EnginePlume.mo says where the flame is: `jet_m`, the radius of the jet, which keeps a shaft
//! through the cloud clear; and `splash_m`, the radius of the flame that spreads over the ground from where the
//! jet meets it. Shape, speed and colour are set by eye from films of launches (docs/MODEL.md).
//!
//! `light_along` is the rasterizer's picture. In the sun the cloud is as bright as a white surface that faces it;
//! how the cloud shades itself, and the light of the sky and of the flame in it, are by eye. The path tracer
//! takes the cloud and the flame on the ground from `medium_at` and works out the light itself. No model gives a
//! clock for the billows: they move with the scene's time in the rasterizer and stand still in the path tracer.

//!@default bound_m    420.0
//!@default top_m      150.0
//!@default dust       0.0
//!@default thickness  0.09
//!@ui      fire_luminance_cd_m2 0 500000 "Luminance of the flame on the ground at full thrust"
//!@default fire_luminance_cd_m2 123000.0
//!@default steps      64.0
//!@default sand       0.0
//!@default thrust_n   0.0
//!@default full_thrust_n 1.0
//!@default jet_m      0.0
//!@default splash_m   0.0
//!@engine  site_frame_rotation
//!@default site_frame_rotation 0,0,0,1
struct Material {
    bound_m: f32,
    top_m: f32,
    dust: f32,
    thickness: f32,
    fire_luminance_cd_m2: f32,
    steps: f32,
    sand: f32,
    thrust_n: f32,
    full_thrust_n: f32,
    jet_m: f32,
    splash_m: f32,
    /// The rotation from render axes to the site's, for the height of the sun.
    site_frame_rotation: vec4<f32>,
}
@group(constants::MATERIAL_BIND_GROUP) @binding(0) var<uniform> mat: Material;

const PI = 3.14159265359;
const FIRE = vec3<f32>(1.0, 0.5, 0.17);
/// Light of the sky in the cloud against that of the sun.
const SKY = vec3<f32>(0.5, 0.58, 0.72)*0.23;

/// Plain grain: a pattern with a direction would show as hatching on the cloud's edge.
fn jitter(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(12.9898, 78.233)))*43758.547); }

/// The cloud `t` seconds into the scene.
fn smoke_of(m: Material, t: f32) -> Smoke {
    let burning = sqrt(clamp(m.thrust_n/max(m.full_thrust_n, 1.0), 0.0, 1.0));
    return Smoke(m.dust, m.bound_m, m.thickness, vec2<f32>(0.0), fract(t/CLOCK_S), m.jet_m, m.splash_m, m.fire_luminance_cd_m2*burning, FIRE);
}
/// Share of sand in the cloud at a point.
fn sandy(at: SmokePoint, m: Material) -> f32 { return m.sand*smoothstep(0.08, 0.5, at.out); }

/// Water droplets take almost nothing of the light that they scatter, dust a few hundredths and more of the blue.
/// The values are those of LunCoSim's smoke.wesl.
fn medium_at(position: vec3<f32>, m: Material) -> MediumSample {
    let p = position + vec3<f32>(0.0, 0.5*m.top_m, 0.0);
    let smoke = smoke_of(m, 0.0); let at = cloud(p, smoke); let sand = sandy(at, m);
    var glow = vec3<f32>(0.0);
    if is_there(smoke) && p.y < sheet_height(length(p.xz)) { glow = sheet_glow(p.xz, smoke); }
    return MediumSample(at.extinction, mix(0.85, 0.72, sand), mix(vec3<f32>(1.0), vec3<f32>(0.97, 0.95, 0.92), sand), glow);
}

fn medium_majorant(m: Material) -> f32 { return thickest(smoke_of(m, 0.0)); }

fn light_along(ray: VolumeRay) -> VolumeLight {
    let smoke = smoke_of(mat, globals.time);
    if !is_there(smoke) { return no_light(); }
    // Heights are counted from the Cylinder's lower face.
    let eye = ray.start + vec3<f32>(0.0, 0.5*mat.top_m, 0.0); let toward = ray.direction;
    // The samples are spent on the cylinder that holds the cloud as it is now, not on the whole bound.
    let reach = reach_now(smoke); let top = min(mat.top_m, 140.0*swelling(smoke));
    let a = max(dot(toward.xz, toward.xz), 1.0e-9); let b = dot(eye.xz, toward.xz); let c = dot(eye.xz, eye.xz) - reach*reach;
    let h = b*b - a*c; if h <= 0.0 { return no_light(); }
    let y = select(-1.0, 1.0, toward.y >= 0.0)*max(abs(toward.y), 1.0e-6);
    let y0 = -eye.y/y; let y1 = (top - eye.y)/y;
    let from_m = max(0.0, max((-b - sqrt(h))/a, min(y0, y1))); let to_m = min(ray.solid_m, min((-b + sqrt(h))/a, max(y0, y1)));
    if to_m <= from_m { return no_light(); }

    let sun = scene_sun(); let to_sun = sun_in_object(sun, ray.local_from_world);
    let height = sun_in_site(sun, mat.site_frame_rotation).y;
    let white = sun.illuminance/PI; let day = smoothstep(-0.02, 0.05, height);
    let sky = white*SKY*clamp(3.0*height + 0.25, 0.0, 1.0);
    let k = shrink(smoke); let n = clamp(mat.steps, 8.0, 96.0); let d = (to_m - from_m)/n;
    var at = from_m + d*volume_march_start(ray.pixel, jitter(ray.pixel), globals.time); var light = vec3<f32>(0.0); var clear = 1.0;
    for (var i = 0.0; i < n; i += 1.0) {
        let p = eye + toward*at; let g = cloud(p, smoke);
        if g.extinction > 0.0 {
            // The thickness of cloud that the sunlight came through is summed over three looks, each twice as far
            // as the one before: one look alone gives shade with hard, straight edges. Deep in the cloud, where
            // little of this light gets out, the looks are skipped.
            var direct = 0.0;
            if clear > 0.2 && day > 0.0 {
                var shaded = 0.0; var away = 0.0; var stretch = 8.0/k;
                for (var j = 0; j < 3; j += 1) { away += stretch; shaded += cloud(p + to_sun*away, smoke).extinction*stretch; stretch *= 2.0; }
                direct = day*exp(-1.7*shaded)*sun_past_objects(sun, ray.world_start + ray.world_direction*at, ray.pixel);
            }
            let body = mix(vec3<f32>(1.0, 0.97, 0.93), vec3<f32>(0.84, 0.66, 0.47), sandy(g, mat));
            // The flame on the ground lights the cloud as far as it reaches; one that ends above the ground lights nothing.
            let lit = mat.dust*smoothstep(0.0, 10.0, mat.splash_m)*exp(-length(p)/max(0.75*mat.splash_m, 8.0));
            let part = 1.0 - exp(-g.extinction*d);
            light += (body*(white*direct + sky*(0.6 + 0.4*g.high)) + smoke.fire_color*smoke.fire_luminance_cd_m2*lit)*part*clear;
            clear *= 1.0 - part;
            if clear < 0.03 { break; }
        }
        at += d;
    }
    // The flame that spreads over the ground, seen through what cloud lies in front of it.
    if mat.splash_m > 1.0 && toward.y < -0.01 && clear > 0.03 {
        let to_ground = (0.6 - eye.y)/toward.y; let ground = eye + toward*to_ground;
        if to_ground > 0.0 && ray.solid_m > to_ground - 4.0 {
            light += sheet_glow(ground.xz, smoke)*sheet_height(length(ground.xz))/max(-toward.y, 0.25)*clear;
        }
    }
    return VolumeLight(light, 1.0 - clear, 0.5*(from_m + to_m));
}
