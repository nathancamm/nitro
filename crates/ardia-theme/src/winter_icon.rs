use crate::color::{Hsl, RgbaColor};
use crate::profile_theme::ProfileLook;

pub const SQUIRCLE_PATH: &str = "M 395.4 0 L 628.6 0 C 695.1 0 769.5 0 821.3 10.6 C 916.4 28.3 995.7 107.6 1013.4 202.7 C 1024 254.5 1024 328.9 1024 395.4 L 1024 628.6 C 1024 695.1 1024 769.5 1013.4 821.3 C 995.7 916.4 916.4 995.7 821.3 1013.4 C 769.5 1024 695.1 1024 628.6 1024 L 395.4 1024 C 328.9 1024 254.5 1024 202.7 1013.4 C 107.6 995.7 28.3 916.4 10.6 821.3 C 0 769.5 0 695.1 0 628.6 L 0 395.4 C 0 328.9 0 254.5 10.6 202.7 C 28.3 107.6 107.6 28.3 202.7 10.6 C 254.5 0 328.9 0 395.4 0 Z";

pub const BODY_PATH: &str = "M101 469C332 403 569 270 803 132C849 104 877 120 864 160C805 348 742 523 670 661Q641 712 632 672L583 393L93 504Q38 517 101 469Z";

pub const BACK_PATH: &str = "M101 469C332 403 569 270 803 132C849 104 877 120 864 160L640 440L583 393L93 504Q38 517 101 469Z";

pub const FRONT_PATH: &str =
    "M858.7 122.4C867.4 128.9 869.9 142 864 160C805 348 742 523 670 661Q641 712 632 672L583 393Z";

pub const SUN_PATH: &str =
    "M154 846L503 470Q534 437 542 481L581 700C489 809 322 885 169 891Q114 894 154 846Z";

const MARK_VIEWBOX: &str = "-70 66 1080 1080";

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum WinterMarkLayer {
    Sun,
    Back,
    Front,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct WinterIconThemeKey {
    pub r: u8,
    pub g: u8,
    pub b: u8,
    pub dark: bool,
}

impl WinterIconThemeKey {
    pub fn from_rgba(color: RgbaColor, dark: bool) -> Self {
        let [r, g, b, _] = color.to_u8();
        Self { r, g, b, dark }
    }

    pub fn accent(self) -> RgbaColor {
        RgbaColor::rgb8(self.r, self.g, self.b)
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WinterIconPalette {
    pub dark: bool,
    pub neutral: bool,
    pub plate: [String; 3],
    pub plate_hi: String,
    pub plate_lo: String,
    pub front: [String; 4],
    pub front_rim_hi: String,
    pub back_shadow: String,
    pub front_shadow: String,
    pub sun: [String; 4],
    pub sun_mid_rim: String,
    pub sun_shadow: String,
}

fn wrap_hue(hue: f32) -> f32 {
    hue.rem_euclid(1.0)
}

fn hsl_hex(hue: f32, saturation: f32, lightness: f32) -> String {
    RgbaColor::from_hsl(
        Hsl {
            h: wrap_hue(hue),
            s: saturation.clamp(0.0, 1.0),
            l: lightness.clamp(0.0, 1.0),
        },
        1.0,
    )
    .to_hex_rgb()
}

pub fn theme_seed(look: &ProfileLook<'_>, dark: bool) -> Option<(RgbaColor, bool)> {
    if let Some(theme) = look.theme {
        return Some((theme.resolved(dark).accent(), dark));
    }
    if look.color.spec().is_neutral() {
        return None;
    }
    Some((look.color.spec().swatch, dark))
}

#[derive(Clone, Copy)]
struct TileParts {
    squircle: bool,
    plate: bool,
    marks: bool,
}

impl TileParts {
    const SQUIRCLE: Self = Self {
        squircle: true,
        plate: true,
        marks: true,
    };
    const FULL_BLEED: Self = Self {
        squircle: false,
        plate: true,
        marks: true,
    };
    const PLATE: Self = Self {
        squircle: false,
        plate: true,
        marks: false,
    };
    const MARKS: Self = Self {
        squircle: false,
        plate: false,
        marks: true,
    };
}

impl WinterIconPalette {
    pub fn from_theme(accent: RgbaColor, dark: bool) -> Self {
        let hsl = accent.to_hsl();
        let neutral = hsl.s < 0.06;
        let hue = hsl.h;
        let front_hue = wrap_hue(hue - 0.025);
        let sat = if neutral {
            0.0
        } else {
            hsl.s.clamp(0.22, 0.55)
        };
        let s_plate = if neutral { 0.0 } else { (sat * 0.72).min(0.36) };
        let s_front = if neutral { 0.0 } else { (sat * 1.04).min(0.50) };
        let s_dark_plate = if neutral { 0.0 } else { (sat * 0.80).min(0.42) };
        let s_dark_back = if neutral { 0.0 } else { (sat * 0.66).min(0.36) };

        let (sun, sun_mid_rim, sun_shadow) = match (neutral, dark) {
            (false, false) => (
                ["#FFB248", "#FF5621", "#FF2330", "#D8044F"],
                "#A5123A",
                "#7A1B22",
            ),
            (false, true) => (
                ["#FFF679", "#FF9326", "#FF4024", "#EF0B51"],
                "#B31A3C",
                "#4D1010",
            ),
            (true, false) => (
                ["#FFFFFF", "#C3CCD6", "#98A3B0", "#76818F"],
                "#66707C",
                "#4E5661",
            ),
            (true, true) => (
                ["#F5F8FB", "#C2CBD5", "#909BA9", "#6E7987"],
                "#5E6874",
                "#232830",
            ),
        };
        let sun = sun.map(str::to_owned);
        let sun_mid_rim = sun_mid_rim.to_owned();
        let sun_shadow = sun_shadow.to_owned();

        if dark {
            Self {
                dark: true,
                neutral,
                plate: [
                    hsl_hex(hue, s_dark_plate, 0.14),
                    hsl_hex(hue, s_dark_plate, 0.10),
                    hsl_hex(hue, s_dark_plate, 0.06),
                ],
                plate_hi: hsl_hex(hue, s_dark_plate * 0.65, 0.30),
                plate_lo: hsl_hex(hue, s_dark_plate, 0.04),
                front: [
                    hsl_hex(hue, s_dark_back * 0.60, 0.98),
                    hsl_hex(hue, s_dark_back * 0.80, 0.94),
                    hsl_hex(front_hue, s_dark_back, 0.86),
                    hsl_hex(front_hue, s_dark_back, 0.70),
                ],
                front_rim_hi: hsl_hex(hue, s_dark_back, 0.52),
                back_shadow: hsl_hex(hue, s_dark_plate, 0.03),
                front_shadow: hsl_hex(hue, s_dark_plate, 0.02),
                sun,
                sun_mid_rim,
                sun_shadow,
            }
        } else {
            Self {
                dark: false,
                neutral,
                plate: [
                    hsl_hex(hue, s_plate, 0.83),
                    hsl_hex(hue, s_plate, 0.76),
                    hsl_hex(hue, s_plate, 0.69),
                ],
                plate_hi: hsl_hex(hue, s_plate * 0.55, 0.96),
                plate_lo: hsl_hex(hue, s_plate, 0.48),
                front: [
                    hsl_hex(front_hue, s_front, 0.33),
                    hsl_hex(front_hue, s_front * 0.96, 0.24),
                    hsl_hex(hue, s_front * 0.94, 0.16),
                    hsl_hex(hue, s_front * 0.88, 0.10),
                ],
                front_rim_hi: hsl_hex(hue, s_plate * 0.65, 0.92),
                back_shadow: hsl_hex(hue, s_plate * 0.98, 0.28),
                front_shadow: hsl_hex(hue, (s_front * 0.82).min(0.42), 0.17),
                sun,
                sun_mid_rim,
                sun_shadow,
            }
        }
    }

    pub fn render_svg(&self) -> String {
        self.render_svg_with_size(1024)
    }

    pub fn render_svg_with_size(&self, size: u32) -> String {
        self.render_tile(size, TileParts::SQUIRCLE)
    }

    pub fn render_full_bleed_svg(&self, size: u32) -> String {
        self.render_tile(size, TileParts::FULL_BLEED)
    }

    pub fn render_plate_svg(&self, size: u32) -> String {
        self.render_tile(size, TileParts::PLATE)
    }

    pub fn render_marks_svg(&self, size: u32) -> String {
        self.render_tile(size, TileParts::MARKS)
    }

    fn render_tile(&self, size: u32, parts: TileParts) -> String {
        let [p0, p1, p2] = &self.plate;
        let plate_hi = &self.plate_hi;
        let plate_lo = &self.plate_lo;

        let (
            glow_top,
            glow_mid,
            glow_bot,
            rim_top,
            rim_hi,
            rim_mid,
            rim_lo,
            rim_bot,
            bevel_top,
            bevel_bot,
        ) = if self.dark {
            (0.22, 0.04, 0.30, 0.52, 0.24, 0.20, 0.18, 0.42, 0.24, 0.20)
        } else {
            (0.34, 0.06, 0.16, 0.95, 0.52, 0.22, 0.45, 0.85, 0.46, 0.38)
        };

        let back_defs = self.back_defs();
        let front_defs = self.front_defs();
        let sun_defs = self.sun_defs();
        let filter_defs = self.filter_defs(true);
        let plate_body = if parts.plate {
            r##"<rect width="1024" height="1024" fill="url(#plate-bg)"/><rect width="1024" height="1024" fill="url(#plate-glow)"/>"##
        } else {
            ""
        };
        let marks_body = if parts.marks {
            [
                self.sun_elements(),
                self.back_elements(),
                self.front_elements(),
            ]
            .concat()
        } else {
            String::new()
        };
        let (group_open, rim_body) = if parts.squircle {
            (
                r##"<g clip-path="url(#tile-clip)">"##,
                format!(
                    concat!(
                        r##"<path d="{squircle}" stroke="url(#tile-inner-bevel)" stroke-width="22" filter="url(#rim-glow)"/>"##,
                        r##"<path d="{squircle}" stroke="url(#tile-rim-top)" stroke-width="8"/>"##,
                    ),
                    squircle = SQUIRCLE_PATH,
                ),
            )
        } else {
            ("<g>", String::new())
        };

        format!(
            concat!(
                r##"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="{size}" height="{size}" fill="none">"##,
                r##"<defs>"##,
                r##"<clipPath id="tile-clip"><path d="{squircle}"/></clipPath>"##,
                r##"<linearGradient id="plate-bg" x1="512" y1="0" x2="512" y2="1024" gradientUnits="userSpaceOnUse">"##,
                r##"<stop offset="0%" stop-color="{p0}"/>"##,
                r##"<stop offset="52%" stop-color="{p1}"/>"##,
                r##"<stop offset="100%" stop-color="{p2}"/>"##,
                r##"</linearGradient>"##,
                r##"<radialGradient id="plate-glow" cx="50%" cy="6%" r="72%">"##,
                r##"<stop offset="0%" stop-color="{plate_hi}" stop-opacity="{glow_top}"/>"##,
                r##"<stop offset="55%" stop-color="{plate_hi}" stop-opacity="{glow_mid}"/>"##,
                r##"<stop offset="100%" stop-color="{plate_lo}" stop-opacity="{glow_bot}"/>"##,
                r##"</radialGradient>"##,
                r##"<linearGradient id="tile-rim-top" x1="220" y1="0" x2="800" y2="1024" gradientUnits="userSpaceOnUse">"##,
                r##"<stop offset="0%" stop-color="#FFFFFF" stop-opacity="{rim_top}"/>"##,
                r##"<stop offset="22%" stop-color="#FFFFFF" stop-opacity="{rim_hi}"/>"##,
                r##"<stop offset="52%" stop-color="{plate_lo}" stop-opacity="{rim_mid}"/>"##,
                r##"<stop offset="82%" stop-color="#FFFFFF" stop-opacity="{rim_lo}"/>"##,
                r##"<stop offset="100%" stop-color="#FFFFFF" stop-opacity="{rim_bot}"/>"##,
                r##"</linearGradient>"##,
                r##"<linearGradient id="tile-inner-bevel" x1="512" y1="0" x2="512" y2="1024" gradientUnits="userSpaceOnUse">"##,
                r##"<stop offset="0%" stop-color="#FFFFFF" stop-opacity="{bevel_top}"/>"##,
                r##"<stop offset="14%" stop-color="#FFFFFF" stop-opacity="0"/>"##,
                r##"<stop offset="86%" stop-color="{plate_lo}" stop-opacity="0"/>"##,
                r##"<stop offset="100%" stop-color="#FFFFFF" stop-opacity="{bevel_bot}"/>"##,
                r##"</linearGradient>"##,
                r##"{back_defs}{front_defs}{sun_defs}{filter_defs}"##,
                r##"</defs>"##,
                r##"{group_open}{plate_body}{marks_body}{rim_body}"##,
                r##"</g>"##,
                r##"</svg>"##,
            ),
            size = size,
            squircle = SQUIRCLE_PATH,
            p0 = p0,
            p1 = p1,
            p2 = p2,
            plate_hi = plate_hi,
            plate_lo = plate_lo,
            glow_top = glow_top,
            glow_mid = glow_mid,
            glow_bot = glow_bot,
            rim_top = rim_top,
            rim_hi = rim_hi,
            rim_mid = rim_mid,
            rim_lo = rim_lo,
            rim_bot = rim_bot,
            bevel_top = bevel_top,
            bevel_bot = bevel_bot,
            back_defs = back_defs,
            front_defs = front_defs,
            sun_defs = sun_defs,
            filter_defs = filter_defs,
            group_open = group_open,
            plate_body = plate_body,
            marks_body = marks_body,
            rim_body = rim_body,
        )
    }

    pub fn render_mark_layer_svg(&self, layer: WinterMarkLayer) -> String {
        let (layer_defs, layer_body) = match layer {
            WinterMarkLayer::Sun => (self.sun_defs(), self.sun_elements()),
            WinterMarkLayer::Back => (self.back_defs(), self.back_elements()),
            WinterMarkLayer::Front => (self.front_defs(), self.front_elements()),
        };
        let filter_defs = self.filter_defs(false);
        format!(
            concat!(
                r##"<svg xmlns="http://www.w3.org/2000/svg" viewBox="{viewbox}" width="256" height="256" fill="none">"##,
                r##"<defs>{layer_defs}{filter_defs}</defs>"##,
                r##"{layer_body}"##,
                r##"</svg>"##,
            ),
            viewbox = MARK_VIEWBOX,
            layer_defs = layer_defs,
            filter_defs = filter_defs,
            layer_body = layer_body,
        )
    }

    fn filter_defs(&self, with_rim_glow: bool) -> String {
        let (back_op, front_op, sun_op) = if self.dark {
            (0.32, 0.42, 0.30)
        } else {
            (0.20, 0.30, 0.24)
        };
        let rim = if with_rim_glow {
            r##"<filter id="rim-glow" x="-6%" y="-6%" width="112%" height="112%"><feGaussianBlur stdDeviation="4"/></filter>"##
        } else {
            ""
        };
        format!(
            concat!(
                r##"<filter id="back-shadow" x="-12%" y="-12%" width="124%" height="132%"><feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="{back_sh}" flood-opacity="{back_op}"/></filter>"##,
                r##"<filter id="front-shadow" x="-12%" y="-12%" width="124%" height="132%"><feDropShadow dx="0" dy="18" stdDeviation="20" flood-color="{front_sh}" flood-opacity="{front_op}"/></filter>"##,
                r##"<filter id="sun-shadow" x="-18%" y="-18%" width="136%" height="144%"><feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="{sun_sh}" flood-opacity="{sun_op}"/></filter>"##,
                r##"{rim}"##,
            ),
            back_sh = self.back_shadow,
            front_sh = self.front_shadow,
            sun_sh = self.sun_shadow,
            back_op = back_op,
            front_op = front_op,
            sun_op = sun_op,
            rim = rim,
        )
    }

    fn body_defs(&self, id: &str, path: &str) -> String {
        let [f0, f1, f2, f3] = &self.front;
        let rim = &self.front_rim_hi;
        let (rim_top, rim_mid, rim_bot) = if self.dark {
            (0.10, 0.24, 0.70)
        } else {
            (0.62, 0.16, 0.40)
        };
        format!(
            concat!(
                r##"<clipPath id="{id}-clip"><path d="{path}"/></clipPath>"##,
                r##"<linearGradient id="{id}-glass" x1="72" y1="118" x2="619" y2="874" gradientUnits="userSpaceOnUse">"##,
                r##"<stop offset="0%" stop-color="{f0}"/>"##,
                r##"<stop offset="36%" stop-color="{f1}"/>"##,
                r##"<stop offset="73%" stop-color="{f2}"/>"##,
                r##"<stop offset="100%" stop-color="{f3}"/>"##,
                r##"</linearGradient>"##,
                r##"<linearGradient id="{id}-rim" x1="72" y1="118" x2="619" y2="874" gradientUnits="userSpaceOnUse">"##,
                r##"<stop offset="0%" stop-color="{rim}" stop-opacity="{rim_top}"/>"##,
                r##"<stop offset="55%" stop-color="{rim}" stop-opacity="{rim_mid}"/>"##,
                r##"<stop offset="100%" stop-color="{rim}" stop-opacity="{rim_bot}"/>"##,
                r##"</linearGradient>"##,
            ),
            id = id,
            path = path,
            f0 = f0,
            f1 = f1,
            f2 = f2,
            f3 = f3,
            rim = rim,
            rim_top = rim_top,
            rim_mid = rim_mid,
            rim_bot = rim_bot,
        )
    }

    fn body_elements(&self, id: &str, path: &str) -> String {
        let edge_op = if self.dark { 0.90 } else { 0.30 };
        format!(
            concat!(
                r##"<g filter="url(#{id}-shadow)"><path d="{path}" fill="url(#{id}-glass)"/></g>"##,
                r##"<g clip-path="url(#{id}-clip)">"##,
                r##"<path d="{body}" stroke="url(#{id}-rim)" stroke-width="9" stroke-linejoin="round"/>"##,
                r##"<path d="{body}" stroke="#FFFFFF" stroke-opacity="{edge_op}" stroke-width="2.5" stroke-linejoin="round"/>"##,
                r##"</g>"##,
            ),
            id = id,
            path = path,
            body = BODY_PATH,
            edge_op = edge_op,
        )
    }

    fn back_defs(&self) -> String {
        self.body_defs("back", BACK_PATH)
    }

    fn back_elements(&self) -> String {
        self.body_elements("back", BACK_PATH)
    }

    fn front_defs(&self) -> String {
        self.body_defs("front", FRONT_PATH)
            + r##"<clipPath id="front-side"><path d="M920 57L583 393L0 525V1200H1200V57Z"/></clipPath>"##
    }

    fn front_elements(&self) -> String {
        format!(
            r##"<g clip-path="url(#front-side)">{}</g>"##,
            self.body_elements("front", FRONT_PATH)
        )
    }

    fn sun_defs(&self) -> String {
        let [s0, s1, s2, s3] = &self.sun;
        let mid = &self.sun_mid_rim;
        format!(
            concat!(
                r##"<clipPath id="sun-clip"><path d="{sun}"/></clipPath>"##,
                r##"<linearGradient id="sun-glass" x1="581" y1="447" x2="133" y2="894" gradientUnits="userSpaceOnUse">"##,
                r##"<stop offset="0%" stop-color="{s0}"/>"##,
                r##"<stop offset="35%" stop-color="{s1}"/>"##,
                r##"<stop offset="70%" stop-color="{s2}"/>"##,
                r##"<stop offset="100%" stop-color="{s3}"/>"##,
                r##"</linearGradient>"##,
                r##"<linearGradient id="sun-rim" x1="581" y1="447" x2="133" y2="894" gradientUnits="userSpaceOnUse">"##,
                r##"<stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.96"/>"##,
                r##"<stop offset="28%" stop-color="{s0}" stop-opacity="0.65"/>"##,
                r##"<stop offset="58%" stop-color="{mid}" stop-opacity="0.34"/>"##,
                r##"<stop offset="86%" stop-color="{s1}" stop-opacity="0.58"/>"##,
                r##"<stop offset="100%" stop-color="{s0}" stop-opacity="0.85"/>"##,
                r##"</linearGradient>"##,
            ),
            sun = SUN_PATH,
            s0 = s0,
            s1 = s1,
            s2 = s2,
            s3 = s3,
            mid = mid,
        )
    }

    fn sun_elements(&self) -> String {
        format!(
            concat!(
                r##"<g filter="url(#sun-shadow)"><path d="{sun}" fill="url(#sun-glass)"/></g>"##,
                r##"<g clip-path="url(#sun-clip)">"##,
                r##"<path d="{sun}" stroke="url(#sun-rim)" stroke-width="9"/>"##,
                r##"<path d="{sun}" stroke="#FFFFFF" stroke-opacity="0.45" stroke-width="2.2"/>"##,
                r##"</g>"##,
            ),
            sun = SUN_PATH,
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{ProfileColor, ProfileTheme};

    #[test]
    fn chromatic_and_neutral_themes_produce_distinct_palettes_and_valid_svg() {
        let green = WinterIconPalette::from_theme(ProfileColor::Green.spec().swatch, false);
        let plum = WinterIconPalette::from_theme(ProfileColor::Plum.spec().swatch, false);
        let neutral = WinterIconPalette::from_theme(ProfileColor::Neutral.spec().swatch, false);
        let dark = WinterIconPalette::from_theme(ProfileColor::Green.spec().swatch, true);

        assert!(!green.neutral);
        assert!(!plum.neutral);
        assert!(neutral.neutral);
        assert_ne!(green.plate, plum.plate);
        assert_ne!(green.front, plum.front);
        assert_eq!(green.sun[0], "#FFB248");
        assert_eq!(neutral.sun[0], "#FFFFFF");

        let light_plate = RgbaColor::parse(&green.plate[1]).unwrap().luminance();
        let dark_plate = RgbaColor::parse(&dark.plate[1]).unwrap().luminance();
        assert!(dark_plate < light_plate);

        let svg = green.render_svg();
        assert!(svg.starts_with("<svg "));
        assert!(svg.ends_with("</svg>"));
        assert!(svg.contains(SQUIRCLE_PATH));
        assert!(svg.contains(BACK_PATH));
        assert!(svg.contains(FRONT_PATH));
        assert!(svg.contains(SUN_PATH));
        assert!(svg.contains("back-glass"));
        assert!(svg.contains("front-glass"));
        assert!(svg.contains("sun-glass"));
        assert!(!svg.contains("ridge-caustic"));
        assert!(!svg.contains("sun-plate-caustic"));
    }

    #[test]
    fn mark_layer_svgs_align_to_ntp_bounds_for_all_three_layers() {
        let palette = WinterIconPalette::from_theme(ProfileColor::Blue.spec().swatch, false);
        let sun = palette.render_mark_layer_svg(WinterMarkLayer::Sun);
        let back = palette.render_mark_layer_svg(WinterMarkLayer::Back);
        let front = palette.render_mark_layer_svg(WinterMarkLayer::Front);

        for svg in [&sun, &back, &front] {
            assert!(svg.starts_with("<svg "));
            assert!(svg.ends_with("</svg>"));
            assert!(svg.contains(MARK_VIEWBOX));
            assert!(!svg.contains("tile-clip"));
        }
        assert!(sun.contains(SUN_PATH) && !sun.contains(FRONT_PATH));
        assert!(back.contains(BACK_PATH) && !back.contains(SUN_PATH));
        assert!(front.contains(FRONT_PATH) && !front.contains(SUN_PATH));
    }

    #[test]
    fn profile_look_seed_respects_neutral_preset_and_custom_themes() {
        let neutral_look = ProfileLook {
            color: ProfileColor::Neutral,
            theme: None,
        };
        assert_eq!(theme_seed(&neutral_look, false), None);

        let green_look = ProfileLook {
            color: ProfileColor::Green,
            theme: None,
        };
        assert_eq!(
            theme_seed(&green_look, false),
            Some((ProfileColor::Green.spec().swatch, false))
        );

        let custom = ProfileTheme::starting(ProfileColor::Orange.spec().swatch);
        let custom_look = ProfileLook {
            color: ProfileColor::Neutral,
            theme: Some(&custom),
        };
        assert_eq!(
            theme_seed(&custom_look, true),
            Some((custom.resolved(true).accent(), true))
        );
    }
}
