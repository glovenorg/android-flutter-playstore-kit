"""Generate Google Play Store compliant visual assets using Pillow.

Outputs:
  - icon_512.png (512x512, 32-bit PNG, <= 1024 KB)
  - feature_graphic_1024x500.png (1024x500, PNG)
  - screenshots/phone_01.png .. phone_02.png (1080x1920, 9:16 PNG)
  - screenshots/tablet7_01.png (1200x1920, PNG)
  - screenshots/tablet10_01.png (1600x2560, PNG)
"""

from __future__ import annotations

import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont


def hex_to_rgb(hex_color: str) -> tuple[int, int, int]:
    cleaned = hex_color.strip().lstrip("#")
    if len(cleaned) != 6:
        raise ValueError(f"Expected 6-digit hex color, got: {hex_color}")
    return tuple(int(cleaned[i : i + 2], 16) for i in (0, 2, 4))  # type: ignore[return-value]


def load_font(size: int, bold: bool = False) -> ImageFont.ImageFont:
    candidates = (
        [
            "C:/Windows/Fonts/segoeuib.ttf",
            "C:/Windows/Fonts/arialbd.ttf",
        ]
        if bold
        else [
            "C:/Windows/Fonts/segoeui.ttf",
            "C:/Windows/Fonts/arial.ttf",
        ]
    )
    for candidate in candidates:
        path = Path(candidate)
        if path.exists():
            return ImageFont.truetype(str(path), size=size)
    return ImageFont.load_default()


def draw_gradient(width: int, height: int, top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    base = Image.new("RGBA", (width, height))
    draw = ImageDraw.Draw(base)
    for y in range(height):
        ratio = y / max(height - 1, 1)
        r = int(top[0] + (bottom[0] - top[0]) * ratio)
        g = int(top[1] + (bottom[1] - top[1]) * ratio)
        b = int(top[2] + (bottom[2] - top[2]) * ratio)
        draw.line([(0, y), (width, y)], fill=(r, g, b, 255))
    return base


def draw_centered_text(
    draw: ImageDraw.ImageDraw,
    text: str,
    center_x: int,
    center_y: int,
    font: ImageFont.ImageFont,
    fill: tuple[int, int, int, int],
) -> None:
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    draw.text((center_x - tw / 2 - bbox[0], center_y - th / 2 - bbox[1]), text, font=font, fill=fill)


def create_app_icon(
    output_path: Path,
    app_name: str,
    primary: tuple[int, int, int],
    accent: tuple[int, int, int],
    source_logo: Path | None = None,
) -> None:
    size = 512
    if source_logo and source_logo.exists():
        img = Image.open(source_logo).convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    else:
        img = draw_gradient(size, size, primary, accent)
        draw = ImageDraw.Draw(img)
        # Subtle inner rounded badge
        margin = 56
        draw.rounded_rectangle(
            [margin, margin, size - margin, size - margin],
            radius=96,
            fill=(255, 255, 255, 28),
            outline=(255, 255, 255, 80),
            width=4,
        )
        words = [w for w in app_name.strip().split() if w]
        monogram = "".join(w[0].upper() for w in words[:2]) or "AP"
        font = load_font(196, bold=True)
        draw_centered_text(draw, monogram, size // 2, size // 2, font, (255, 255, 255, 255))

    img.save(output_path, format="PNG", optimize=True)


def create_feature_graphic(
    output_path: Path,
    app_name: str,
    tagline: str,
    primary: tuple[int, int, int],
    accent: tuple[int, int, int],
    icon_path: Path,
) -> None:
    width, height = 1024, 500
    canvas = draw_gradient(width, height, primary, accent)
    draw = ImageDraw.Draw(canvas)

    # Decorative soft circles
    draw.ellipse([720, -120, 1140, 300], fill=(255, 255, 255, 24))
    draw.ellipse([-120, 260, 260, 640], fill=(255, 255, 255, 18))

    # Paste rounded app icon on the left
    icon = Image.open(icon_path).convert("RGBA").resize((220, 220), Image.Resampling.LANCZOS)
    mask = Image.new("L", (220, 220), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 220, 220], radius=48, fill=255)
    canvas.paste(icon, (88, 140), mask)

    title_font = load_font(68, bold=True)
    sub_font = load_font(30, bold=False)
    draw.text((352, 165), app_name[:28], font=title_font, fill=(255, 255, 255, 255))
    draw.text((354, 258), tagline[:54], font=sub_font, fill=(235, 242, 255, 235))

    canvas.convert("RGB").save(output_path, format="PNG", optimize=True)


def create_screenshot(
    output_path: Path,
    width: int,
    height: int,
    headline: str,
    subtitle: str,
    primary: tuple[int, int, int],
    accent: tuple[int, int, int],
    raw_capture: Path | None = None,
) -> None:
    canvas = draw_gradient(width, height, primary, accent)
    draw = ImageDraw.Draw(canvas)

    title_font = load_font(max(44, width // 16), bold=True)
    sub_font = load_font(max(26, width // 28), bold=False)

    draw_centered_text(draw, headline, width // 2, int(height * 0.09), title_font, (255, 255, 255, 255))
    draw_centered_text(draw, subtitle, width // 2, int(height * 0.145), sub_font, (235, 242, 255, 230))

    # Device frame
    frame_left = int(width * 0.11)
    frame_top = int(height * 0.21)
    frame_right = int(width * 0.89)
    frame_bottom = int(height * 0.94)
    draw.rounded_rectangle(
        [frame_left, frame_top, frame_right, frame_bottom],
        radius=max(36, width // 24),
        fill=(18, 22, 31, 255),
        outline=(255, 255, 255, 110),
        width=6,
    )

    inner_pad = max(18, width // 48)
    sl, st, sr, sb = frame_left + inner_pad, frame_top + inner_pad, frame_right - inner_pad, frame_bottom - inner_pad
    sw, sh = sr - sl, sb - st

    if raw_capture and raw_capture.exists():
        shot = Image.open(raw_capture).convert("RGBA").resize((sw, sh), Image.Resampling.LANCZOS)
        canvas.paste(shot, (sl, st))
    else:
        draw.rounded_rectangle([sl, st, sr, sb], radius=max(24, width // 36), fill=(248, 250, 252, 255))
        card_font = load_font(max(30, width // 26), bold=True)
        body_font = load_font(max(22, width // 38), bold=False)
        draw.rounded_rectangle([sl + 40, st + 80, sr - 40, st + 260], radius=24, fill=(*primary, 24))
        draw.text((sl + 72, st + 125), headline, font=card_font, fill=(15, 23, 42, 255))
        draw.text((sl + 72, st + 185), "Replace with real app capture before upload", font=body_font, fill=(71, 85, 105, 255))

    canvas.convert("RGB").save(output_path, format="PNG", optimize=True)


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate Google Play Store graphics assets.")
    parser.add_argument("--app-name", required=True, help="Display name of the app")
    parser.add_argument("--tagline", default="Fast, private, and built for Android", help="Short store tagline")
    parser.add_argument("--out-dir", required=True, help="Output directory for Play Store assets")
    parser.add_argument("--primary-color", default="#1D4ED8", help="Primary hex color")
    parser.add_argument("--accent-color", default="#0F172A", help="Accent hex color")
    parser.add_argument("--logo", default="", help="Optional source logo PNG/JPG for 512x512 icon")
    parser.add_argument("--capture-1", default="", help="Optional raw app screenshot 1")
    parser.add_argument("--capture-2", default="", help="Optional raw app screenshot 2")
    args = parser.parse_args()

    out_dir = Path(args.out_dir)
    screenshots_dir = out_dir / "screenshots"
    screenshots_dir.mkdir(parents=True, exist_ok=True)

    primary = hex_to_rgb(args.primary_color)
    accent = hex_to_rgb(args.accent_color)
    logo_path = Path(args.logo) if args.logo else None

    icon_path = out_dir / "icon_512.png"
    create_app_icon(icon_path, args.app_name, primary, accent, logo_path)
    create_feature_graphic(out_dir / "feature_graphic_1024x500.png", args.app_name, args.tagline, primary, accent, icon_path)

    cap1 = Path(args.capture_1) if args.capture_1 else None
    cap2 = Path(args.capture_2) if args.capture_2 else None

    create_screenshot(
        screenshots_dir / "phone_01.png",
        1080,
        1920,
        args.app_name,
        args.tagline,
        primary,
        accent,
        cap1,
    )
    create_screenshot(
        screenshots_dir / "phone_02.png",
        1080,
        1920,
        "Clean & Simple",
        "Designed for everyday Android use",
        primary,
        accent,
        cap2,
    )
    create_screenshot(
        screenshots_dir / "tablet7_01.png",
        1200,
        1920,
        args.app_name,
        "Optimized for 7-inch tablets",
        primary,
        accent,
        cap1,
    )
    create_screenshot(
        screenshots_dir / "tablet10_01.png",
        1600,
        2560,
        args.app_name,
        "Optimized for 10-inch tablets",
        primary,
        accent,
        cap1,
    )

    print(f"Generated Play Store assets in: {out_dir}")


if __name__ == "__main__":
    main()
