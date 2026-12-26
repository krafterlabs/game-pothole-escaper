"""Synthesises the sounds, surface bump and icon. Run: python tools/make_media.py (needs numpy)."""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
GAME = Path(__file__).resolve().parent.parent / "game"
RATE = 22050
rng = np.random.default_rng(3)


def t(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def save(name, samples, peak):
    data = (samples / np.abs(samples).max() * peak * 32767).astype(np.int16)
    with wave.open(str(GAME / "audio" / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def tone(freq, seconds, decay):
    x = t(seconds)
    return np.sin(2 * np.pi * freq * x) * np.exp(-decay * x)


def noise(n, smooth):
    x = rng.normal(0, 1, n)
    return np.convolve(x, np.ones(smooth) / smooth, mode="same")


def pluck(freq, seconds):
    x = t(seconds)
    body = sum(np.sin(2 * np.pi * freq * k * x) * np.exp(-(5 + 4 * k) * x) / k for k in range(1, 6))
    return body * np.minimum(1, x * 300)


def mix(length, hits):
    out = np.zeros(int(RATE * length))
    for start, clip, gain in hits:
        i = int(RATE * start)
        n = min(len(clip), len(out) - i)
        out[i:i + n] += clip[:n] * gain
    return out


def engine():
    # a two-stroke putter: 22 firing pulses a second, whole cycles so it loops cleanly
    x = t(1.0)
    fire = np.exp(-((x * 22) % 1) * 7)
    body = sum(np.sin(2 * np.pi * f * x) / n for n, f in enumerate((66, 132, 198, 264, 330), 1))
    return fire * (body + noise(len(x), 6) * 1.6) + 0.15 * body


def whine():
    """The e-rickshaw's motor: a clean electric tone with a little gear noise."""
    x = t(1.0)
    tones = np.sin(2 * np.pi * 310 * x) + 0.5 * np.sin(2 * np.pi * 620 * x) + 0.25 * np.sin(2 * np.pi * 1240 * x)
    return tones * (0.85 + 0.15 * np.sin(2 * np.pi * 8 * x)) + noise(len(x), 3) * 0.3


def car_engine():
    x = t(1.0)
    body = sum(np.sin(2 * np.pi * f * x) / n for n, f in enumerate((90, 180, 270, 360), 1))
    return body * (0.75 + 0.25 * np.sin(2 * np.pi * 30 * x)) + noise(len(x), 12) * 1.2


def bike_engine():
    # one big cylinder: slow, sharp thumps
    x = t(1.0)
    fire = np.exp(-((x * 16) % 1) * 9)
    body = sum(np.sin(2 * np.pi * f * x) / n for n, f in enumerate((80, 160, 240, 320, 400), 1))
    return fire * (body * 1.4 + noise(len(x), 4) * 2.0) + 0.1 * body


def night():
    """Crickets and a far-off hum, for after dark."""
    x = t(4.0)
    chirp = np.sin(2 * np.pi * 4200 * x) * (np.sin(2 * np.pi * 28 * x) > 0) * (np.sin(2 * np.pi * 1.5 * x) > 0.55)
    return chirp * 0.35 + noise(len(x), 60) * 1.5


def music():
    beat = 0.25
    scale = [293.7, 311.1, 370.0, 392.0, 440.0, 466.2, 554.4, 587.3]  # raga Bhairav on D
    phrases = [0, 2, 3, 4, None, 4, 5, 4, 3, 2, 3, None, 2, 1, 0, None,
               4, 4, 5, 6, 7, None, 6, 5, 4, 3, 4, 2, 3, 2, 1, 0]
    dha = tone(95, 0.3, 14) + tone(190, 0.3, 30) * 0.4
    na = tone(420, 0.12, 45) + noise(int(RATE * 0.12), 2) * np.exp(-60 * t(0.12))
    shaker = noise(int(RATE * 0.06), 1) * np.exp(-70 * t(0.06))
    hits = []
    for i, note in enumerate(phrases * 2):
        at = i * beat
        if note is not None:
            hits.append((at, pluck(scale[note], 0.6), 0.55))
        hits.append((at, shaker, 0.08 if i % 2 else 0.04))
        if i % 8 in (0, 3, 6):
            hits.append((at, dha, 0.8))
        if i % 8 in (2, 4, 7):
            hits.append((at, na, 0.3))
        if i % 16 == 0:
            hits += [(at, tone(f, 4.0, 0.6), 0.12) for f in (146.8, 220.0)]
    return mix(len(phrases) * 2 * beat, hits)


def horn():
    x = t(0.18)
    blast = sum(np.sign(np.sin(2 * np.pi * f * x)) for f in (415, 523)) * np.minimum(1, (0.18 - x) * 60)
    return mix(0.46, [(0, blast, 1), (0.24, blast, 1)])


def sounds():
    save("engine", engine(), 0.55)
    save("engine_e_rickshaw", whine(), 0.3)
    save("engine_car", car_engine(), 0.5)
    save("engine_bike", bike_engine(), 0.6)
    save("night", night(), 0.3)
    save("music", music(), 0.7)
    # a bright two-note chime with a ringing upper partial
    save("coin", mix(0.45, [(0, tone(1318, 0.2, 16), 0.9), (0, tone(1318 * 2.76, 0.1, 40), 0.25), (0.05, tone(1976, 0.4, 9), 1), (0.05, tone(1976 * 2.76, 0.2, 28), 0.2)]), 0.55)
    x = t(0.25)
    save("jump", np.sin(2 * np.pi * (240 * x + 900 * x * x)) * np.exp(-7 * x), 0.5)
    x = t(0.2)
    save("land", tone(80, 0.2, 22) + noise(len(x), 8) * np.exp(-35 * x), 0.6)
    x = t(0.18)
    save("swerve", noise(len(x), 3) * np.sin(np.pi * x / 0.18), 0.25)
    x = t(1.1)
    glass = sum(tone(f, 1.1, 9) for f in (2093, 2637, 3322)) * 0.2
    crunch = noise(len(x), 3) * np.exp(-5 * x) * 2 + tone(48, 1.1, 4) * 2 + glass
    # bits clattering down afterwards
    bits = [(0.25 + rng.random() * 0.6, tone(600 + rng.random() * 2400, 0.08, 45), 0.35) for _ in range(14)]
    save("crash", crunch + mix(1.1, bits), 0.85)
    save("splash", noise(int(RATE * 0.7), 5) * np.exp(-6 * t(0.7)) * np.minimum(1, t(0.7) * 40) + tone(60, 0.7, 9), 0.8)
    save("horn", horn(), 0.4)
    save("click", tone(900, 0.06, 60), 0.4)
    save("record", mix(1.2, [(i * 0.12, pluck(f, 0.7), 1) for i, f in enumerate((587, 740, 880, 1175, 1175))]), 0.7)
    x = t(1.6)
    save("siren", np.sin(2 * np.pi * np.cumsum(760 + 260 * np.sin(2 * np.pi * 1.25 * x)) / RATE) * np.minimum(1, (1.6 - x) * 8), 0.35)
    x = t(0.5)
    save("power", mix(0.6, [(i * 0.07, tone(f, 0.3, 10), 1) for i, f in enumerate((523, 659, 784, 1047, 1319))]), 0.55)
    # a roar that climbs, then tails off
    x = t(1.4)
    swell = np.minimum(1, x * 12) * np.exp(-1.6 * x)
    roar = noise(len(x), 6) * 2.5 + np.sin(2 * np.pi * (70 * x + 90 * x * x)) + 0.4 * np.sin(2 * np.pi * (140 * x + 180 * x * x))
    save("nitro", roar * swell, 0.75)
    x = t(0.5)
    save("shield", noise(len(x), 2) * np.exp(-9 * x) + tone(620, 0.5, 8), 0.6)
    save("bell", mix(1.0, [(0, tone(880, 1.0, 4), 1), (0, tone(1760, 0.6, 7), 0.4), (0.25, tone(660, 0.7, 4), 1)]), 0.5)
    x = t(2.0)
    save("rain", noise(len(x), 3) * (0.9 + 0.1 * rng.random(len(x))), 0.35)
    x = t(3.0)
    city = noise(len(x), 40) * (0.8 + 0.2 * np.sin(2 * np.pi * x / 3))
    save("city", city, 0.35)


def normal_map(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def fbm(size, octaves=6):
    """Tileable noise in 0..1."""
    fx = np.fft.fftfreq(size)[None, :]
    fy = np.fft.fftfreq(size)[:, None]
    falloff = 1 / np.maximum(np.hypot(fx, fy), 1 / size) ** (octaves / 4)
    out = np.real(np.fft.ifft2(np.fft.fft2(rng.normal(0, 1, (size, size))) * falloff))
    return (out - out.min()) / (out.max() - out.min())


def surfaces():
    """The fine bump shared by plaster and bark. Road and ground are photos: tools/fetch_textures.py."""
    rng = np.random.default_rng(7)
    Image.fromarray(normal_map(fbm(256, 3) + rng.random((256, 256)) * 0.2, 2.5)).save(GAME / "art" / "rough_normal.png")


def noise_texture():
    """Read by the road and sky shaders. Red and blue: random texels. Green: 4 octaves of value noise, tileable."""
    rng = np.random.default_rng(11)
    cloud = np.zeros((256, 256))
    for octave in range(4):
        cells = 32 << octave
        grid = rng.random((cells, cells))
        at = np.arange(256) * cells / 256
        i = at.astype(int)
        f = (at - i) ** 2 * (3 - 2 * (at - i))
        j = (i + 1) % cells
        rows = grid[i] * (1 - f)[:, None] + grid[j] * f[:, None]
        cloud += (rows[:, i] * (1 - f) + rows[:, j] * f) * 0.5 ** (octave + 1)
    channels = [rng.random((256, 256)), cloud / 0.9375, rng.random((256, 256))]
    Image.fromarray((np.dstack(channels) * 255).astype(np.uint8)).save(GAME / "art" / "noise.png")


def png(name, svg):
    source = GAME / "art" / f"{name}.svg"
    source.write_text(svg)


def art():
    png("icon", '<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512">'
        '<rect width="512" height="512" fill="#ffc21c"/><path d="M180 0h152l120 512H60z" fill="#3b3e46"/>'
        '<path d="M250 20h12v90h-12zM248 170h16v120h-16z" fill="#fff"/>'
        '<ellipse cx="256" cy="400" rx="150" ry="62" fill="#55463a"/><ellipse cx="256" cy="405" rx="105" ry="40" fill="#14100d"/>'
        '<g transform="translate(166 130)"><rect x="10" y="60" width="160" height="110" rx="34" fill="#0f8a4b"/>'
        '<rect x="0" y="20" width="180" height="52" rx="24" fill="#ffc21c" stroke="#1b1d22" stroke-width="8"/>'
        '<rect x="40" y="80" width="100" height="42" rx="8" fill="#8fd3ff"/>'
        '<circle cx="35" cy="176" r="28" fill="#1b1d22"/><circle cx="145" cy="176" r="28" fill="#1b1d22"/></g></svg>')


def backdrop(big=1024):
    """A night chase: police red and blue glows, a sunburst and the road rushing away."""
    import math
    from PIL import ImageFilter
    image = Image.new("RGBA", (big, big), (24, 20, 60, 255))
    glows = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(glows)
    draw.ellipse((-260, 20, 560, 840), fill=(235, 40, 50, 235))
    draw.ellipse((470, 20, 1290, 840), fill=(30, 100, 255, 235))
    draw.ellipse((210, 190, 814, 794), fill=(255, 176, 30, 255))
    image.alpha_composite(glows.filter(ImageFilter.GaussianBlur(110)))
    rays = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(rays)
    for k in range(18):
        a = k * math.tau / 18
        draw.polygon([(512, 500)] + [(512 + 900 * math.cos(a + d), 500 + 900 * math.sin(a + d)) for d in (-0.07, 0.07)], fill=(255, 236, 190, 34))
    image.alpha_composite(rays)
    draw = ImageDraw.Draw(image)
    draw.polygon([(430, 690), (594, 690), (1080, 1024), (-56, 1024)], fill=(34, 34, 46, 255))
    for y, h, w in ((720, 34, 8), (790, 60, 14), (900, 100, 24)):
        draw.polygon([(512 - w / 2, y), (512 + w / 2, y), (512 + w, y + h), (512 - w, y + h)], fill=(255, 240, 200, 255))
    return image


def hero(size):
    """The rendered auto (tools/make_logo.py), trimmed, leaning into the turn, with a white keyline."""
    from PIL import ImageFilter
    art = Image.open(ROOT / "tools" / "art_src" / "hero.png").convert("RGBA")
    art = art.crop(art.getbbox()).rotate(8, Image.BICUBIC, expand=True)
    art.thumbnail((size, size), Image.LANCZOS)
    edge = max(3, size // 90)
    canvas = Image.new("RGBA", (art.width + edge * 4, art.height + edge * 4), (0, 0, 0, 0))
    canvas.paste(art, (edge * 2, edge * 2), art)
    line = canvas.getchannel("A").filter(ImageFilter.MaxFilter(edge * 2 + 1))
    outline = Image.new("RGBA", canvas.size, (255, 248, 236, 255))
    outline.putalpha(line)
    outline.alpha_composite(canvas)
    return outline


def emblem(size, background=True, car=True):
    big = 1024
    image = backdrop() if background else Image.new("RGBA", (big, big), (0, 0, 0, 0))
    if car:
        art = hero(840)
        image.alpha_composite(art, ((big - art.width) // 2, (big - art.height) // 2 + 30))
    return image.resize((size, size), Image.LANCZOS)


def wordmark(width):
    """GULLY / GETAWAY in heavy leaning letters with a dark edge and a drop shadow."""
    font = ImageFont.truetype(str(GAME / "fonts" / "baloo-latin-800.woff2"), 170)
    image = Image.new("RGBA", (900, 380), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    for text, y, colour in (("GULLY", 105, (255, 248, 236)), ("GETAWAY", 260, (255, 194, 28))):
        for dy, fill, stroke in ((14, (12, 10, 34), 16), (0, colour, 12)):
            draw.text((450, y + dy), text, font=font, fill=fill, anchor="mm", stroke_width=stroke, stroke_fill=(12, 10, 34))
    image = image.transform(image.size, Image.AFFINE, (1, 0.14, -26, 0, 1, 0), Image.BICUBIC)
    image.thumbnail((width, width), Image.LANCZOS)
    return image


def splash():
    """The screen shown while the engine loads: hero, name and maker."""
    image = Image.new("RGBA", (720, 720), (24, 20, 60, 255))
    glow = backdrop().resize((720, 720), Image.LANCZOS)
    fade = Image.new("L", (720, 720), 0)
    from PIL import ImageFilter
    ImageDraw.Draw(fade).ellipse((90, 40, 630, 580), fill=200)
    image.paste(glow, (0, 0), fade.filter(ImageFilter.GaussianBlur(80)))
    art = hero(370)
    image.alpha_composite(art, ((720 - art.width) // 2, 40))
    words = wordmark(600)
    image.alpha_composite(words, ((720 - words.width) // 2, 400))
    ImageDraw.Draw(image).text((360, 680), "KRAFTER LABS", font=ImageFont.truetype(str(GAME / "fonts" / "baloo-latin-800.woff2"), 30), fill=(190, 188, 214), anchor="mm")
    image.convert("RGB").save(GAME / "art" / "splash.png")
    mask = Image.new("L", (512, 512), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 511, 511), radius=112, fill=255)
    badge = emblem(512)
    badge.putalpha(mask)
    badge.resize((192, 192), Image.LANCZOS).save(GAME / "art" / "icon.png")
    # Android crops an adaptive icon to its middle two thirds, so the auto is drawn smaller
    front = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    car = emblem(340, background=False)
    front.paste(car, (46, 46), car)
    front.save(GAME / "art" / "icon_fg.png")
    emblem(432, car=False).save(GAME / "art" / "icon_bg.png")


# One icon family: 64 units, white, 7-unit round strokes. The game tints them.
ICONS = {
    "gear": '<circle cx="32" cy="32" r="10"/><path d="M32 6v9M32 49v9M6 32h9M49 32h9M13.6 13.6l6.4 6.4M44 44l6.4 6.4M50.4 13.6L44 20M20 44l-6.4 6.4"/><circle cx="32" cy="32" r="18"/>',
    "trophy": '<path d="M20 10h24v14a12 12 0 0 1-24 0zM20 14H9v4a11 11 0 0 0 12 11M44 14h11v4a11 11 0 0 1-12 11M32 37v12M22 55h20"/>',
    "flag": '<path d="M15 57V8M15 11h35l-9 11 9 11H15"/>',
    "pause": '<path d="M23 14v36M41 14v36"/>',
    "play": '<path d="M19 11l34 21-34 21z" fill="#fff"/>',
    "left": '<path d="M40 12L19 32l21 20"/>',
    "right": '<path d="M24 12l21 20-21 20"/>',
    "up": '<path d="M12 40l20-21 20 21"/>',
    "down": '<path d="M12 24l20 21 20-21"/>',
    "sides": '<path d="M22 18L8 32l14 14M42 18l14 14-14 14M8 32h48"/>',
    "close": '<path d="M16 16l32 32M48 16L16 48"/>',
    "lock": '<rect x="14" y="28" width="36" height="28" rx="6"/><path d="M21 28v-8a11 11 0 0 1 22 0v8"/>',
    "music": '<path d="M24 46V14l28-6v32"/><circle cx="17" cy="46" r="7" fill="#fff"/><circle cx="45" cy="40" r="7" fill="#fff"/>',
    "sound": '<path d="M10 25h10l13-11v36L20 39H10z"/><path d="M42 23a13 13 0 0 1 0 18M49 15a24 24 0 0 1 0 34"/>',
    "globe": '<circle cx="32" cy="32" r="24"/><path d="M8 32h48M32 8c-16 14-16 34 0 48M32 8c16 14 16 34 0 48"/>',
    "page": '<path d="M16 7h22l12 12v38H16zM37 8v12h12M24 32h18M24 43h18"/>',
    "home": '<path d="M9 31L32 11l23 20M16 27v28h32V27"/>',
    "retry": '<path d="M50 24a20 20 0 1 0 2 14M52 9v16H36"/>',
}


def icons():
    (GAME / "art" / "icons").mkdir(exist_ok=True)
    for name, body in ICONS.items():
        (GAME / "art" / "icons" / f"{name}.svg").write_text(
            '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 64 64" fill="none" '
            f'stroke="#fff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round">{body}</svg>\n')
    # the coin keeps its own colours
    (GAME / "art" / "icons" / "coin.svg").write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 64 64">'
        '<circle cx="32" cy="32" r="28" fill="#ffc21c" stroke="#b97800" stroke-width="6"/>'
        '<path d="M32 18v28" stroke="#fff3c4" stroke-width="9" stroke-linecap="round"/></svg>\n')


if __name__ == "__main__":
    sounds()
    art()
    splash()
    icons()
    surfaces()
    noise_texture()
