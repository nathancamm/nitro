use ardia_theme::winter_icon::WinterIconPalette;
use image::RgbaImage;

use super::*;
use crate::winter_icon::rasterize_svg_rgba;

const VIEW: (f32, f32, f32) = (-70.0, 66.0, 1080.0);
const FOLD: [(f32, f32); 2] = [(583.0, 393.0), (858.7, 122.4)];

fn layer_image(color: ProfileColor, dark: bool, layer: MarkLayer, side: u32) -> RgbaImage {
    let svg = WinterIconPalette::from_theme(color.spec().swatch, dark)
        .render_mark_layer_svg(layer.into());
    rasterize_svg_rgba(&svg, side).expect("the layer renders")
}

fn over(bottom: [u8; 4], top: [u8; 4]) -> [f32; 4] {
    let [ba, ta] = [bottom[3], top[3]].map(|alpha| f32::from(alpha) / 255.0);
    let alpha = ta + ba * (1.0 - ta);
    let channel = |at: usize| {
        (f32::from(top[at]) * ta + f32::from(bottom[at]) * ba * (1.0 - ta)) / alpha.max(0.001)
    };
    [channel(0), channel(1), channel(2), alpha]
}

fn luminance([r, g, b, _]: [f32; 4]) -> f32 {
    (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
}

#[test]
fn every_layer_waits_behind_the_bar_and_the_whole_mark_rests_above_it() {
    let spring = INTRO_SPRING.snapshot();
    for dark in [false, true] {
        for layer in MarkLayer::PAINT_ORDER {
            let image = layer_image(ProfileColor::Plum, dark, layer, MARK_SIZE as u32);
            let rows = |least: u8| {
                let seen = (0..image.height())
                    .filter(|y| (0..image.width()).any(|x| image.get_pixel(x, *y)[3] > least));
                seen.fold((f32::INFINITY, 0.0_f32), |(top, bottom), y| {
                    (top.min(y as f32), bottom.max(y as f32 + 1.0))
                })
            };
            let (_, start) = intro_offsets(spring, layer, 0.0);
            assert!(rows(8).0 + start >= MARK_ABOVE_BAR, "{layer:?} peeks out");
            assert!(rows(200).1 < MARK_ABOVE_BAR - 4.0, "{layer:?} is cut off");
        }
    }
}

#[test]
fn the_two_halves_of_the_arrow_meet_without_a_seam() {
    for side in [50, 100, 200, 400] {
        for dark in [false, true] {
            let [back, front] = [MarkLayer::Back, MarkLayer::Front]
                .map(|layer| layer_image(ProfileColor::Blue, dark, layer, side));
            let shown = |x: f32, y: f32| {
                let at = |value: f32, from: f32| ((value - from) * side as f32 / VIEW.2) as u32;
                let (x, y) = (at(x, VIEW.0), at(y, VIEW.1));
                over(back.get_pixel(x, y).0, front.get_pixel(x, y).0)
            };
            for step in 1..=4 {
                let along = step as f32 / 10.0;
                let [x, y] = [
                    FOLD[0].0 + (FOLD[1].0 - FOLD[0].0) * along,
                    FOLD[0].1 + (FOLD[1].1 - FOLD[0].1) * along,
                ];
                let gap = VIEW.2 / side as f32 * 1.5;
                let [above, on, below] =
                    [-gap, 0.0, gap].map(|move_by| shown(x + move_by, y + move_by));
                let said = format!("{side} px, dark {dark}, {along}: {above:?} {on:?} {below:?}");
                assert!([above, on, below].iter().all(|at| at[3] > 0.99), "{said}");
                let middle = (luminance(above) + luminance(below)) / 2.0;
                assert!((luminance(on) - middle).abs() < 0.03, "{said}");
            }
        }
    }
}

#[test]
fn the_arrow_stands_out_from_light_and_dark_pages_in_every_colour() {
    for color in ProfileColor::ALL {
        for dark in [false, true] {
            let body = layer_image(color, dark, MarkLayer::Front, 200);
            let solid = body.pixels().filter(|pixel| pixel[3] == 255);
            let shades: Vec<f32> = solid
                .map(|pixel| luminance(pixel.0.map(f32::from)))
                .collect();
            let mean = shades.iter().sum::<f32>() / shades.len() as f32;
            assert!(
                if dark { mean > 0.6 } else { mean < 0.25 },
                "{color:?} {mean}"
            );
        }
    }
}
