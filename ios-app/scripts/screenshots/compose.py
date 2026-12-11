#!/usr/bin/env python3
"""Puts the caption over each raw App Store screenshot: the background, a large line and a smaller one at the top, the screen of the app
below with rounded corners and a soft shadow, cut off at the bottom. No phone is drawn.
    python3 compose.py <raw folder> <out folder>
Both folders are laid out as <store>/<width>x<height>/<id>.png; shoot.sh makes the raw one. The words are those of captions.json; the size of
each picture is that of its folder, exactly, in RGB without alpha (Apple refuses alpha). Needs Pillow."""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, 'Manrope.ttf')  # Manrope, SIL Open Font License (OFL.txt): a variable font, weight 200 to 800
PALETTE = {
    'light': {'bg': '#F6F3EE', 'ink': '#17201A', 'ink2': '#566058', 'shadow': 46},
    'dark': {'bg': '#0F1411', 'ink': '#ECF1ED', 'ink2': '#A7B2AB', 'shadow': 150},
}
# The texts of a store: en-US takes "en", en-GB its own when there is one, else "en"; "lt" is for our own site, not for App Store Connect.
LANGUAGE = {'en-US': ['en'], 'en-GB': ['en-GB', 'en'], 'ru': ['ru'], 'lt': ['lt']}


def font(size, weight):
    f = ImageFont.truetype(FONT, size)
    f.set_variation_by_axes([weight])
    return f


def wrap(text, f, width):
    """Lines of at most `width` pixels; "\\n" in the text breaks the line there."""
    lines = []
    for part in text.split('\n'):
        line = ''
        for word in part.split(' '):
            test = f'{line} {word}'.strip()
            if not line or f.getlength(test) <= width:
                line = test
            else:
                lines.append(line)
                line = word
        lines.append(line)
    return lines


def fit(text, size, one_line, smallest, weight, width):
    """One line if it fits at `one_line` px or larger, else the largest size down to `smallest` at which it takes two lines."""
    f, lines, used = shrink(text, size, one_line, weight, width, 1)
    return (f, lines, used) if len(lines) == 1 else shrink(text, size, smallest, weight, width, 2)


def shrink(text, size, smallest, weight, width, most):
    """The largest size from `size` down to `smallest` at which the text takes at most `most` lines, none wider than `width`."""
    while True:
        f = font(size, weight)
        lines = wrap(text, f, width)
        if (len(lines) <= most and all(f.getlength(l) <= width for l in lines)) or size <= smallest:
            return f, lines, size
        size -= 2


def compose(raw, words, theme, width, height):
    p = PALETTE[theme]
    W, H = width, height
    canvas = Image.new('RGB', (W, H), p['bg'])
    draw = ImageDraw.Draw(canvas)

    # The caption: centred, in the top quarter. The title gets up to two lines, the line under it too.
    room = W - 2 * round(W * 0.075)
    title_font, title_lines, title_size = fit(words['title'], round(W * 0.066), round(W * 0.056), round(W * 0.05), 800, room)
    sub_font, sub_lines, sub_size = fit(words['sub'], round(W * 0.037), round(W * 0.033), round(W * 0.03), 600, room)
    y = round(H * 0.052)
    for line in title_lines:
        draw.text((W / 2, y), line, font=title_font, fill=p['ink'], anchor='ma')
        y += round(title_size * 1.14)
    y += round(title_size * 0.28)
    for line in sub_lines:
        draw.text((W / 2, y), line, font=sub_font, fill=p['ink2'], anchor='ma')
        y += round(sub_size * 1.32)
    caption_bottom = y

    # The screen: the same place on every frame, so they line up in the store; what does not fit is cut off at the bottom.
    sw = round(W * 0.84)
    sh = round(raw.height * sw / raw.width)
    top = round(H * 0.215)
    if caption_bottom > top - round(H * 0.012):
        raise ValueError(f'the caption ends at {caption_bottom}px, the screen starts at {top}px')
    left = (W - sw) // 2
    radius = round(sw * 0.12)
    mask = Image.new('L', (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius=radius, fill=255)

    blur = round(W * 0.03)
    shadow = Image.new('L', (W, H), 0)
    ImageDraw.Draw(shadow).rounded_rectangle((left, top + round(W * 0.014), left + sw, top + sh + round(W * 0.014)), radius=radius, fill=p['shadow'])
    shadow = shadow.filter(ImageFilter.GaussianBlur(blur))
    canvas.paste(Image.new('RGB', (W, H), '#000000'), (0, 0), shadow)

    screen = raw.convert('RGB').resize((sw, sh), Image.LANCZOS)
    canvas.paste(screen, (left, top), mask)
    return canvas, {'title': (title_size, len(title_lines)), 'sub': (sub_size, len(sub_lines))}


def main(raw_dir, out_dir):
    shots = json.load(open(os.path.join(HERE, 'captions.json'), encoding='utf-8'))
    made, problems = 0, []
    for store in sorted(os.listdir(raw_dir)):
        if store not in LANGUAGE:
            continue
        for size in sorted(os.listdir(os.path.join(raw_dir, store))):
            W, H = (int(n) for n in size.split('x'))
            for shot in shots:
                src = os.path.join(raw_dir, store, size, f"{shot['id']}.png")
                if not os.path.exists(src):
                    problems.append(f'{store}/{size}/{shot["id"]}: no raw screenshot')
                    continue
                words = next(shot['text'][l] for l in LANGUAGE[store] if l in shot['text'])
                try:
                    picture, used = compose(Image.open(src), words, shot.get('theme', 'light'), W, H)
                except ValueError as e:
                    problems.append(f'{store}/{size}/{shot["id"]}: {e}')
                    continue
                dst = os.path.join(out_dir, store, size, f"{shot['id']}.png")
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                picture.save(dst, optimize=True)
                check = Image.open(dst)
                if check.size != (W, H) or check.mode != 'RGB':
                    problems.append(f'{dst}: {check.size} {check.mode}')
                made += 1
                print(f"{store:6} {size:10} {shot['id']:12} title {used['title'][0]}px x{used['title'][1]}, line {used['sub'][0]}px x{used['sub'][1]}")
    print(f'{made} pictures')
    for p in problems:
        print('PROBLEM', p)
    return 1 if problems or not made else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1], sys.argv[2]))
