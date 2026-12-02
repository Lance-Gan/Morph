#!/usr/bin/env python3
"""Render Morph's 36-second film, its cover, editorial stills and two looping details.

Run on macOS with Python, Pillow, NumPy and FFmpeg. All footage and type remain
local. See docs/showcase/film/PRODUCTION.md for the sources of the still plates.
"""

import argparse
from functools import lru_cache
from pathlib import Path
import shutil
import subprocess
import tempfile

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

SHOWCASE = Path(__file__).resolve().parents[1] / "docs/showcase"
PLATES = SHOWCASE / "film/stills"
ICON = SHOWCASE / "film/morph-icon.png"
SCALE = 1.5
SIZE = (1920, 1080)
FPS = 24
INK = "#101f35"
SOFT = "#40546a"
BLUE = "#344fa8"
WHITE = "#f3f7fb"
MINT = "#a4dfdd"


def px(n):
    return round(n * SCALE)


def xy(x, y):
    return px(x), px(y)


def ease(value):
    value = max(0.0, min(1.0, value))
    return value * value * (3 - 2 * value)


@lru_cache(maxsize=64)
def font(size, weight):
    return ImageFont.truetype("/System/Library/Fonts/HelveticaNeue.ttc", px(size), index=weight)


def line(image, x, y, string, size, color=INK, weight=0, anchor="lt"):
    ImageDraw.Draw(image).text(xy(x, y), string, font=font(size, weight), fill=color, anchor=anchor)


def rule(image, x1, y, x2, color):
    ImageDraw.Draw(image).line([xy(x1, y), xy(x2, y)], fill=color, width=px(1))


@lru_cache(maxsize=32)
def still(path):
    with Image.open(path) as original:
        return original.convert("RGBA" if path == ICON else "RGB")


@lru_cache(maxsize=6)
def backdrop(name):
    palettes = {
        "pearl": ((245, 247, 250), ((0.88, 0.29, (189, 210, 250)), (0.58, 1.03, (195, 232, 228)))),
        "white": ((250, 249, 247), ((0.9, 0.15, (216, 229, 248)), (0.1, 1.07, (220, 231, 233)))),
        "blue": ((229, 237, 249), ((0.05, 0.15, (197, 218, 247)), (0.95, 0.92, (201, 228, 225)))),
        "paper": ((245, 244, 237), ((0.83, 0.37, (212, 226, 214)), (0.23, 0.89, (240, 230, 213)))),
        "night": ((10, 19, 34), ((0.94, 0.07, (40, 55, 92)), (0.09, 1.04, (17, 50, 54)))),
        "black": ((3, 7, 13), ((0.82, 0.24, (13, 25, 39)), (0.17, 0.9, (10, 20, 26)))),
    }
    base, lights = palettes[name]
    y, x = np.mgrid[0:1:270j, 0:1:480j]
    rgb = np.zeros((*x.shape, 3)) + base
    for cx, cy, color in lights:
        opacity = (0.87 * np.exp(-((x - cx) ** 2 / 0.22 + (y - cy) ** 2 / 0.48)))[..., None]
        rgb = rgb * (1 - opacity) + np.array(color) * opacity
    return Image.fromarray(np.uint8(rgb)).resize(SIZE, Image.Resampling.BICUBIC)


@lru_cache(maxsize=32)
def mask(width, height, radius):
    result = Image.new("L", (width, height))
    ImageDraw.Draw(result).rounded_rectangle((0, 0, width - 1, height - 1), radius, fill=255)
    return result


@lru_cache(maxsize=32)
def shadow(width, height, radius):
    padding = px(24)
    result = Image.new("RGBA", (width + 2 * padding, height + 2 * padding))
    ImageDraw.Draw(result).rounded_rectangle(
        (padding, padding + px(5), padding + width, padding + height + px(5)),
        radius,
        fill=(23, 40, 62, 48),
    )
    return result.filter(ImageFilter.GaussianBlur(px(9)))


def panel(canvas, image, x, y, w, h, crop=None, radius=12, shaded=True):
    """Frame a real image. Crop and uniform scale preserve its aspect ratio."""
    width, height = xy(w, h)
    left, top = xy(x, y)
    if shaded:
        tile = shadow(width, height, px(radius))
        canvas.paste(tile, (left - px(24), top - px(24)), tile)
    if crop is not None:
        image = image.crop(crop)
    fitted = ImageOps.fit(image, (width, height), method=Image.Resampling.LANCZOS)
    canvas.paste(fitted, (left, top), mask(width, height, px(radius)))


def icon(image, x, y, side):
    mark = still(ICON).resize(xy(side, side), Image.Resampling.LANCZOS)
    image.paste(mark, xy(x, y), mark)


def wordmark(image, x=68, y=55):
    icon(image, x - 4, y - 7, 53)
    line(image, x + 57, y + 5, "Morph", 32, INK, 1)


def section(image, label, dark=False):
    line(image, 72, 54, label, 20, MINT if dark else BLUE, 10)


def top_copy(image, label, title):
    section(image, label)
    line(image, 71, 93, title, 50, INK, 1)


def make_cover(hover, time, poster=False):
    image = backdrop("pearl").copy()
    wordmark(image)
    dy = 6 * (1 - ease(time / 0.75))
    line(image, 67, 205 + dy, "Change formats.", 65, INK, 1)
    line(image, 67, 277 + dy, "Stay in Finder.", 65, BLUE, 1)
    line(image, 72, 391, "A local file converter for macOS.", 27, SOFT)
    x, y = 639, 135 + 6 * (1 - ease(time / 1.1))
    # Two flat edges borrow the stacked-paper silhouette from the actual app icon.
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle(
        (*xy(x + 18, y + 20), *xy(x + 562, y + 422)), radius=px(21), fill="#c2d9e1"
    )
    draw.rounded_rectangle(
        (*xy(x + 9, y + 10), *xy(x + 556, y + 415)), radius=px(20), fill="#d5e4ec"
    )
    panel(image, hover, x, y, 549, 405, (159, 0, 628, 346), 18)
    if poster:
        draw.ellipse((*xy(72, 566), *xy(122, 616)), fill=INK)
        draw.polygon([xy(93, 580), xy(93, 602), xy(110, 591)], fill=WHITE)
        line(image, 137, 576, "Watch the film", 24, INK, 10)
        line(image, 306, 581, "0:36", 18, SOFT)
    else:
        rule(image, 72, 575, 126, "#6e9bc2")
        line(image, 141, 564, "HEIC photo  →  PNG copy", 21, SOFT, 10)
    return image


def finder_shot(frame, t):
    image = backdrop("white").copy()
    ready = t >= 3.16
    top_copy(
        image,
        "Finder   /   HEIC  →  PNG",
        "A new copy beside the original." if ready else "Hold Shift. Drop on PNG.",
    )
    # The full width stays in view as the new file appears on the far left.
    panel(image, frame, 103, 177, 1074, 519, radius=16)
    return image


def receipt_shot(frame):
    image = backdrop("black").copy()
    section(image, "Save feedback   /   0.5× playback", True)
    line(image, 70, 117, "First the check. Then the filename.", 52, WHITE, 1)
    panel(image, frame, 189, 281, 902, 282, (72, 226, 648, 406), 12, False)
    line(image, 72, 630, "The check follows a verified save.", 24, "#c0cedb")
    return image


def preview_shot(frame, t):
    image = backdrop("blue").copy()
    section(image, "Images   /   JPEG")
    dy = 6 * (1 - ease(t / 0.7))
    line(image, 69, 188 + dy, "See the JPEG", 54, INK, 1)
    line(image, 69, 253 + dy, "before you save.", 54, INK, 1)
    line(image, 74, 362, "Compare the source with the", 25, SOFT)
    line(image, 74, 396, "actual encoded output.", 25, SOFT)
    if t >= 2.15:
        rule(image, 74, 513, 366, "#98aebe")
        line(image, 74, 542, "640 × 382 px", 31, INK, 10)
        line(image, 74, 596, "23,841 bytes", 24, SOFT)
    panel(image, frame, 553, 87, 653, 541, radius=13)
    return image


def paper_shot(t):
    image = backdrop("paper").copy()
    section(image, "PDF   /   Combine images")
    line(image, 69, 197, "Two images.", 60, INK, 1)
    line(image, 69, 267, "One PDF.", 60, INK, 1)
    line(image, 73, 388, "Arrange the pages, then export.", 24, SOFT)
    line(image, 74, 591, "Image portfolio.pdf", 22, INK, 10)
    line(image, 74, 627, "2 pages", 19, SOFT)
    for i, name in enumerate(("portfolio-first", "portfolio-second")):
        page = still(PLATES / (name + ".webp"))
        w = 266
        h = w * page.height / page.width
        shift = (1 - ease((t - i * 0.12) / 0.9)) * 19
        left = 565 + i * 302
        y = 129 + i * 37 + shift
        panel(image, page, left, y, w, h, radius=3)
        line(image, left, y + h + 17, f"Page {i+1}", 18, SOFT, 10)
    return image


def slides_shot(frame, t):
    image = backdrop("night").copy()
    section(image, "Documents   /   DOCX  →  PPTX", True)
    if t < 2.5:
        line(image, 69, 193, "Give the deck", 53, WHITE, 1)
        line(image, 69, 257, "your own title.", 53, WHITE, 1)
        line(image, 73, 370, "Select source passages locally.", 24, "#c1d0df")
    else:
        line(image, 69, 193, "Preview it.", 53, WHITE, 1)
        line(image, 69, 257, "Export the deck.", 53, WHITE, 1)
        line(image, 73, 370, "Coastal field briefing", 24, "#c1d0df")
        line(image, 73, 405, "Five editable slides", 24, "#c1d0df")
    dy = 6 * (1 - ease(t / 0.8))
    panel(image, frame, 555, 90 + dy, 650, 538, radius=14)
    return image


def objects_shot(t):
    image = backdrop("white").copy()
    top_copy(image, "PowerPoint   /   Exported slides", "A table and a chart you can edit.")
    for i, (name, label) in enumerate(
        (
            ("editable-table", "Slide 2   /   Native table"),
            ("editable-chart", "Slide 4   /   Native chart"),
        )
    ):
        left = 66 + i * 592
        y = 227 + (1 - ease((t - i * 0.13) / 0.8)) * 14
        page = still(PLATES / (name + ".webp"))
        panel(image, page, left, y, 565, 318, radius=5)
        line(image, left + 2, y + 345, label, 21, SOFT, 10)
    return image


def close_shot(t):
    image = backdrop("night").copy()
    dy = 9 * (1 - ease(t / 0.8))
    icon(image, 568, 132 + dy, 144)
    line(image, 640, 301 + dy, "Morph", 83, WHITE, 1, "mt")
    line(image, 640, 434, "Local conversion. Originals preserved.", 34, "#cadddf", 0, "mt")
    line(image, 640, 586, "Native for macOS", 21, MINT, 10, "mt")
    return image


def glass_still():
    image = backdrop("pearl").copy()
    top_copy(image, "Liquid Glass   /   Finder", "The ring follows your Mac’s appearance.")
    for i, name in enumerate(("light", "dark")):
        x = 68 + i * 585
        panel(image, still(SHOWCASE / f"ring-{name}.png"), x, 204, 557, 380, (143, 0, 651, 347), 14)
        line(image, x + 2, 611, name.capitalize() + " appearance", 23, SOFT, 10)
    return image


def pdf_still():
    image = backdrop("paper").copy()
    top_copy(image, "PDF   /   Extract pages", "Keep the pages you need, in order.")
    for i, (name, label) in enumerate(
        (("field-page-three", "Source page 3"), ("field-page-one", "Source page 1"))
    ):
        left = 67 + i * 592
        page = still(PLATES / (name + ".webp"))
        h = 554 * page.height / page.width
        panel(image, page, left, 219, 554, h, radius=4)
        line(image, left + 2, 242 + h, label, 22, SOFT, 10)
    return image


class Footage:
    """Decode to fixed-time sample points in a temporary directory; never interpolate UI."""

    def __init__(self, source, rate, scratch):
        self.rate = rate
        folder = scratch / source.stem
        folder.mkdir()
        run_ffmpeg(
            "-i",
            source,
            "-vf",
            f"fps={rate}",
            "-threads",
            "2",
            "-compression_level",
            "2",
            folder / "%04d.png",
        )
        self.frames = sorted(folder.glob("*.png"))
        if not self.frames:
            raise ValueError(f"No frames in {source}")

    def at(self, time):
        return still(self.frames[min(round(time * self.rate), len(self.frames) - 1)])


def run_ffmpeg(*args):
    subprocess.run(
        ["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *map(str, args)],
        check=True,
    )


def write_movie(frames, length, out, size, fps):
    command = [
        "ffmpeg",
        "-nostdin",
        "-hide_banner",
        "-loglevel",
        "error",
        "-y",
        "-f",
        "rawvideo",
        "-pixel_format",
        "rgb24",
        "-video_size",
        f"{size[0]}x{size[1]}",
        "-framerate",
        str(fps),
        "-i",
        "pipe:0",
        "-map_metadata",
        "-1",
        "-an",
        "-c:v",
        "libx264",
        "-preset",
        "fast",
        "-threads",
        "4",
        "-crf",
        "18",
        "-pix_fmt",
        "yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-vf",
        "scale=out_color_matrix=bt709",
        "-movflags",
        "+faststart",
        str(out),
    ]
    with subprocess.Popen(command, stdin=subprocess.PIPE) as process:
        count = 0
        for frame in frames:
            process.stdin.write(frame.tobytes())
            count += 1
        process.stdin.close()
        if process.wait() or count != length:
            raise RuntimeError(f"Incomplete encode of {out.name}: {count}/{length} frames")


def film_frames(scenes):
    last = None
    for length, render in scenes:
        previous = last
        for i in range(length):
            frame = render(i / FPS)
            if previous is not None and i < 5:
                frame = Image.blend(previous, frame, ease((i + 1) / 5))
            yield frame
            last = frame


def make_gif(source, out, fps, width):
    filters = (
        f"fps={fps},scale={width}:-1:flags=lanczos,split[img][map];"
        "[map]palettegen=stats_mode=diff[p];[img][p]paletteuse="
        "dither=bayer:bayer_scale=3:diff_mode=rectangle"
    )
    run_ffmpeg("-i", source, "-filter_complex", filters, "-map_metadata", "-1", "-loop", "0", out)


def make_web_preview(source, out):
    """One complete silent play-through for GitHub's native image renderer."""
    size = (800, 450)
    command = [
        "ffmpeg",
        "-nostdin",
        "-loglevel",
        "error",
        "-i",
        str(source),
        "-vf",
        "fps=10,scale=800:450:flags=lanczos",
        "-f",
        "rawvideo",
        "-c:v",
        "rawvideo",
        "-threads",
        "2",
        "-pix_fmt",
        "rgb24",
        "pipe:1",
    ]
    with subprocess.Popen(command, stdout=subprocess.PIPE) as process:

        def images():
            length = size[0] * size[1] * 3
            for _ in range(360):
                block = process.stdout.read(length)
                if len(block) != length:
                    raise RuntimeError("Incomplete film preview")
                yield Image.frombytes("RGB", size, block)

        frames = images()
        first = next(frames)
        first.save(
            out,
            format="WEBP",
            save_all=True,
            append_images=frames,
            duration=100,
            loop=1,
            quality=82,
            method=4,
        )
        if process.wait():
            raise RuntimeError("Unable to decode film for GitHub")


def detail_frames(receipt):
    for i in range(72):
        ui = receipt.at(1.91 + i / 48).crop((65, 224, 655, 408))
        image = Image.new("RGB", (744, 266), "#000000")
        image.paste(ui.resize((685, 214), Image.Resampling.LANCZOS), (30, 5))
        draw = ImageDraw.Draw(image)
        draw.text((25, 234), "Saved-file receipt", font=font(12, 10), fill="#c8d5db")
        draw.text((719, 234), "0.5× playback", font=font(12, 10), fill="#a4dfdd", anchor="rt")
        yield image


def make_assets(out):
    out.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(prefix="morph-film-") as tmp:
        scratch = Path(tmp)
        finder = Footage(SHOWCASE / "finder-shift-drag.mp4", FPS, scratch)
        receipt = Footage(SHOWCASE / "saved-receipt.mp4", 48, scratch)
        preview = Footage(SHOWCASE / "encoded-preview.mp4", FPS, scratch)
        deck = Footage(SHOWCASE / "editable-slides.mp4", FPS, scratch)
        hover = finder.at(2.43)
        for name, frame in (
            ("product-film-poster", make_cover(hover, 2, True)),
            ("glass-in-finder", glass_still()),
            ("pdf-pages", pdf_still()),
            ("powerpoint-objects", objects_shot(2)),
        ):
            frame.resize((1440, 810), Image.Resampling.LANCZOS).save(
                out / (name + ".jpg"), quality=91, optimize=True, subsampling=0
            )
        scenes = [
            (66, lambda t: make_cover(hover, t)),
            (150, lambda t: finder_shot(finder.at(t), t)),
            (96, lambda t: receipt_shot(receipt.at(1.91 + t * 0.5))),
            (132, lambda t: preview_shot(preview.at(1.45 + t), t)),
            (96, paper_shot),
            # Straight cut between the title edit and the real preview/export.
            # The last exposure shows the installed application's saved-file result.
            (138, lambda t: slides_shot(deck.at(0.25 + t if t < 2.5 else 7.51 + t - 2.5), t)),
            (120, objects_shot),
            (66, close_shot),
        ]
        length = sum(count for count, _ in scenes)
        write_movie(film_frames(scenes), length, out / "product-film.mp4", SIZE, FPS)
        make_web_preview(out / "product-film.mp4", out / "product-film-preview.webp")
        make_gif(SHOWCASE / "finder-shift-drag.mp4", out / "finder-conversion.gif", 15, 720)
        # This 3-second cut uses the recorded ink and filename. Its on-frame label
        # and the film both preserve the half-speed disclosure when shared alone.
        detail = scratch / "receipt-detail.mp4"
        write_movie(detail_frames(receipt), 72, detail, (744, 266), FPS)
        make_gif(detail, out / "success-feedback.gif", 24, 744)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=SHOWCASE / "film")
    args = parser.parse_args()
    if not shutil.which("ffmpeg"):
        parser.error("FFmpeg with libx264 is required.")
    make_assets(args.output)
