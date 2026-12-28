#!/usr/bin/env python3
import argparse
import colorsys
import io
import math
import pathlib
import random
import re

from PIL import Image, ImageChops, ImageCms, ImageDraw, ImageFilter

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[1]
RESOURCES = REPO / 'crates/ardia-app/resources'
ASSETS = REPO / 'crates/ardia-ui/assets'
THEME = (REPO / 'crates/ardia-theme/src/winter_icon.rs').read_text()
TOKENS = (REPO / 'crates/ardia-theme/src/tokens.rs').read_text()
LINUX_SIZES = (16, 24, 32, 48, 64, 128, 256, 512)
SUPERSAMPLE = 8
WHITE = (255, 255, 255)
BLACK = (0, 0, 0)


def rust_text(name):
    return re.search(rf'const {name}: &str\s*=\s*"([^"]+)"', THEME).group(1)


def rgb(text):
    return tuple(int(text[at:at + 2], 16) for at in (1, 3, 5))


def stops(*colours):
    spots = {2: (0, 1), 3: (0, .45, 1), 4: (0, .36, .72, 1)}[len(colours)]
    return [(spot, rgb(colour) if isinstance(colour, str) else colour) for spot, colour in zip(spots, colours)]


class Shape:
    def __init__(self, path):
        self.path = path
        self.points = flatten(path)
        xs, ys = zip(*self.points)
        self.box = (min(xs), min(ys), max(xs), max(ys))


def flatten(path, steps=48):
    points, at, start, command, numbers = [], (0, 0), (0, 0), '', []
    tokens = re.findall(r'[MLCQHVZ]|-?\d+(?:\.\d+)?', path)
    takes = {'M': 2, 'L': 2, 'C': 6, 'Q': 4, 'H': 1, 'V': 1}
    for token in tokens:
        if token == 'Z':
            points.append(start)
            continue
        if token in takes:
            command, numbers = token, []
            continue
        numbers.append(float(token))
        if len(numbers) < takes[command]:
            continue
        if command == 'H':
            curve = [(numbers[0], at[1])]
        elif command == 'V':
            curve = [(at[0], numbers[0])]
        else:
            curve = list(zip(numbers[::2], numbers[1::2]))
        if len(curve) == 1:
            points.append(curve[0])
        else:
            controls = [at, *curve]
            degree = len(curve)
            for step in range(1, steps + 1):
                t = step / steps
                weights = [math.comb(degree, i) * (1 - t) ** (degree - i) * t ** i for i in range(degree + 1)]
                points.append(tuple(sum(w * p[axis] for w, p in zip(weights, controls)) for axis in (0, 1)))
        at = curve[-1]
        if command == 'M':
            start = at
        numbers = []
    return points


def shape_mask(shape, side, view):
    left, top, width = view
    scale = side * SUPERSAMPLE / width
    canvas = Image.new('L', (side * SUPERSAMPLE,) * 2)
    ImageDraw.Draw(canvas).polygon([((x - left) * scale, (y - top) * scale) for x, y in shape.points], fill=255)
    return canvas.resize((side, side), Image.Resampling.BOX)


def gradient(side, view, box, colours, direction=(1, 1)):
    left, top, width = view
    x0, y0, x1, y1 = box
    unit = width / side
    parts = sum(abs(d) for d in direction)
    a, b = (d / (parts * span) for d, span in zip(direction, (x1 - x0, y1 - y0)))
    offset = (left - (x0 if direction[0] >= 0 else x1)) * a + (top - (y0 if direction[1] >= 0 else y1)) * b
    ramp = Image.linear_gradient('L').transform((side, side), Image.Transform.AFFINE,
                                                (0, 0, 128, a * unit * 255, b * unit * 255, offset * 255 + .5), Image.Resampling.BILINEAR)
    return Image.merge('RGB', [ramp.point([channel_at(colours, i / 255, c) for i in range(256)]) for c in range(3)])


def channel_at(colours, t, channel):
    for (low, first), (high, second) in zip(colours, colours[1:]):
        if t <= high:
            return round(first[channel] + (second[channel] - first[channel]) * (t - low) / (high - low))
    return colours[-1][1][channel]


def scaled(mask, amount):
    return mask.point([round(i * amount) for i in range(256)])


def tinted(colour, alpha):
    image = Image.new('RGBA', alpha.size, (*colour, 0))
    image.putalpha(alpha)
    return image


def shadow(mask, colour, opacity, drop, blur):
    fallen = Image.new('L', mask.size)
    fallen.paste(mask, (0, round(drop)))
    return tinted(colour, scaled(fallen.filter(ImageFilter.GaussianBlur(blur)), opacity))


def edge(mask, width):
    inner = mask
    for _ in range(max(1, round(width))):
        inner = inner.filter(ImageFilter.MinFilter(3))
    return ImageChops.subtract(mask, inner)


def filled(shape, side, view, colours, direction, box=None, rim=.0):
    mask = shape_mask(shape, side, view)
    image = gradient(side, view, box or shape.box, colours, direction).convert('RGBA')
    image.putalpha(mask)
    if rim:
        image.alpha_composite(tinted(WHITE, scaled(edge(mask, side / 200), rim)))
    return image


def painted(image, strength, seed):
    side = image.width
    strokes = Image.new('L', (side * 2,) * 2, 128)
    draw = ImageDraw.Draw(strokes)
    dice = random.Random(seed)
    for _ in range(2600):
        x, y = dice.uniform(-20, side * 2), dice.uniform(-20, side * 2)
        turn = dice.gauss(-.72, .22)
        length = dice.uniform(18, 60)
        draw.line([(x, y), (x + length * math.cos(turn), y + length * math.sin(turn))], fill=round(dice.gauss(128, 34)), width=dice.randint(3, 7))
    strokes = strokes.resize((side, side), Image.Resampling.LANCZOS).filter(ImageFilter.EMBOSS)
    texture = strokes.point([max(0, min(255, round(128 + (i - 128) * strength))) for i in range(256)])
    lit = ImageChops.overlay(image.convert('RGB'), Image.merge('RGB', [texture] * 3)).convert('RGBA')
    lit.putalpha(image.getchannel('A'))
    return lit


BODY = Shape(rust_text('BODY_PATH'))
FACETS = {'back': Shape(rust_text('BACK_PATH')), 'front': Shape(rust_text('FRONT_PATH'))}
FLAME = Shape(rust_text('SUN_PATH'))
TILE = Shape(rust_text('SQUIRCLE_PATH'))
MARK_VIEW = tuple(float(part) for part in rust_text('MARK_VIEWBOX').split()[:3])
MARK_BOX = (min(BODY.box[0], FLAME.box[0]), min(BODY.box[1], FLAME.box[1]), max(BODY.box[2], FLAME.box[2]), max(BODY.box[3], FLAME.box[3]))


def owner_stops(name):
    svg = (RESOURCES / f'Nitrous.icon/Assets/{name}.svg').read_text()
    return [(float(spot) / 100, rgb(colour)) for spot, colour in re.findall(r'offset="([\d.]+)%" stop-color="(#\w{6})"', svg)]


def tight_view(margin=0):
    x0, y0, x1, y1 = MARK_BOX
    side = max(x1 - x0, y1 - y0) + 2 * margin
    return (x0 + x1 - side) / 2, (y0 + y1 - side) / 2, side


def owner_tile(side, fill=1.0):
    source = Image.open(HERE / 'Nitrous-Light.png')
    profile = ImageCms.ImageCmsProfile(io.BytesIO(source.info['icc_profile']))
    alpha = source.getchannel('A')
    colour = ImageCms.profileToProfile(source.convert('RGB'), profile, ImageCms.createProfile('sRGB'), outputMode='RGB')
    colour.putalpha(alpha)
    face = round(side * fill)
    small = colour.convert('RGBa').resize((face, face), Image.Resampling.LANCZOS).convert('RGBA')
    image = Image.new('RGBA', (side, side))
    image.paste(small, ((side - face) // 2,) * 2)
    return image


def app_icon(side=256):
    return Image.open(RESOURCES / 'Nitrous.icns').convert('RGBa').resize((side, side), Image.Resampling.LANCZOS).convert('RGBA')


def new_tab_mark(side=32):
    view = tight_view()
    mask = ImageChops.lighter(shape_mask(BODY, side, view), shape_mask(FLAME, side, view))
    return tinted(BLACK, mask)


def swatches():
    found = re.findall(r': ProfileColorSpec = .*?ProfileColor::(\w+),.*?0x([0-9A-F]{6})', TOKENS, re.S)
    return {name.lower(): rgb('#' + colour) for name, colour in found}


def body_stops(swatch):
    hue, _, saturation = colorsys.rgb_to_hls(*(channel / 255 for channel in swatch))
    neutral = saturation < .06
    strength = 0 if neutral else min(max(.22, min(saturation, .55)) * 1.04, .50)
    shades = [(hue - .025, strength, .33), (hue - .025, strength * .96, .24), (hue, strength * .94, .16), (hue, strength * .88, .10)]
    return [(spot, tuple(round(channel * 255) for channel in colorsys.hls_to_rgb(h % 1, light, s)))
            for spot, (h, s, light) in zip((0, .36, .73, 1), shades)], neutral


def new_tab_layers(side=200):
    silver = stops('#FFFFFF', '#C3CCD6', '#98A3B0', '#76818F')
    for name, swatch in swatches().items():
        body, neutral = body_stops(swatch)
        layers = {facet: filled(shape, side, MARK_VIEW, body, (1, 1), BODY.box) for facet, shape in FACETS.items()}
        layers['sun'] = filled(FLAME, side, MARK_VIEW, silver if neutral else owner_stops('track'), (-1, 1), rim=.35)
        for layer, image in layers.items():
            cast = shadow(image.getchannel('A'), body[2][1], .22, side * .014, side * .016)
            cast.alpha_composite(image)
            yield f'{name}-{layer}.png', cast


OWNER_PLATE = stops('#FFFAF0', '#DAD8D3')
CHOICES = {
    'midnight': (stops('#24344F', '#0B101C'), stops('#F6F9FF', '#D5E1F6', '#9DB4DA'), stops('#FFE59A', '#F3A63A', '#D96B2B')),
    'daylight': (stops('#F3DFD0', '#E0B99E'), stops('#7F4D66', '#5C3450', '#3B2036'), stops('#FFC46B', '#F0774A', '#D8406A')),
    'plum': (stops('#EBC8DB', '#9A5585'), stops('#5F3563', '#43234A', '#2A1431'), stops('#FFD98A', '#F48B4F', '#DD3F6C')),
    'ocean': (stops('#A6DAEF', '#2F64AB'), stops('#1C4A8A', '#12346A', '#0A1F45'), stops('#FFEB9A', '#FFB440', '#EE7434')),
    'mono': (stops('#DDE0E6', '#A9AFBA'), stops('#45484E', '#2B2D31', '#17181B'), stops('#9BA1A9', '#7C828A', '#5F646B')),
    'noir': (stops('#2B2B31', '#09090C'), stops('#FFFFFF', '#DCDCE1', '#9A9AA2'), stops('#A6A6AE', '#74747C', '#4B4B52')),
}


def choice(plate, body, flame, paint=None, side=512):
    margin = 1024 * (512 / 412 - 1) / 2
    view = (-margin, -margin, 1024 * 512 / 412)
    mask = shape_mask(TILE, side, view)
    face = gradient(side, view, TILE.box, plate, (0, 1)).convert('RGBA')
    glass = 0 if paint else .28
    marks = [filled(FLAME, side, view, flame, (-1, 1), rim=glass), filled(BODY, side, view, body, (1, 1), rim=glass)]
    for at, image in enumerate(marks):
        if paint:
            image = painted(image, 1.5, f'{paint}{at}')
        face.alpha_composite(shadow(image.getchannel('A'), body[-1][1], .26, side * .008, side * .010))
        face.alpha_composite(image)
    light = gradient(side, view, TILE.box, [(0, WHITE), (.35, BLACK), (1, BLACK)], (0, 1)).getchannel(0)
    face.alpha_composite(tinted(WHITE, ImageChops.multiply(edge(mask, 2), scaled(light, .7))))
    face.putalpha(mask)
    image = shadow(mask, BLACK, .30, side * 3 / 512, side * 7 / 512)
    image.alpha_composite(face)
    return image


def mark_svg(body, flame):
    x, y, side = tight_view()
    def paint(name, colours, ends):
        spots = ''.join(f'<stop offset="{spot:.0%}" stop-color="#{"".join(f"{c:02X}" for c in colour)}"/>' for spot, colour in colours)
        return f'<linearGradient id="{name}" {ends}>{spots}</linearGradient>'
    defs = paint('body', body, 'x1="0" y1="0" x2="1" y2="1"') + paint('flame', flame, 'x1="1" y1="0" x2="0" y2="1"')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x:.2f} {y:.2f} {side:.2f} {side:.2f}" width="820" height="820" fill="none">'
            f'<defs>{defs}</defs><path d="{FLAME.path}" fill="url(#flame)"/><path d="{BODY.path}" fill="url(#body)"/></svg>\n')


def outputs():
    tile = owner_tile(512)
    for path in (ASSETS / 'app-icon.png', ASSETS / 'onboarding/app-icon.png', REPO / 'apps/browser/assets/app-icon.png'):
        yield path, tile
    for size in LINUX_SIZES:
        yield REPO / f'nitrous/linux/icons/nitrous-{size}.png', owner_tile(size, 1 if size < 48 else .92)
    yield ASSETS / 'new-tab-mark.png', new_tab_mark()
    for name, image in new_tab_layers():
        yield ASSETS / 'ntp-mark' / name, image
    yield RESOURCES / 'app-icons/nitrous.png', app_icon()
    for name, colours in CHOICES.items():
        yield RESOURCES / f'app-icons/{name}.png', choice(*colours)
        yield RESOURCES / f'app-icons/{name}-flat.png', choice(*colours, paint=name)
    yield RESOURCES / 'app-icons/default-flat.png', choice(OWNER_PLATE, owner_stops('crown'), owner_stops('track'), paint='default')
    yield ASSETS / 'ardia-mark.svg', mark_svg(owner_stops('crown'), owner_stops('track'))
    yield ASSETS / 'ardia-mark-dark.svg', mark_svg(owner_stops('crown-dark'), owner_stops('track-dark'))


def main():
    parser = argparse.ArgumentParser(description="Draw every copy of Nitrous's mark inside the app and the Linux icons from the icon pack. Needs Pillow.")
    parser.add_argument('--into', type=pathlib.Path, default=REPO, help='write below this folder instead of the repository')
    args = parser.parse_args()
    for path, art in outputs():
        path = args.into / path.relative_to(REPO)
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(art, str):
            path.write_text(art)
        else:
            art.save(path, optimize=True)


if __name__ == '__main__':
    main()
