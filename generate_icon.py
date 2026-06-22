#!/usr/bin/env python3
"""Generate app icon: yellow background with a globe + browser window."""
from PIL import Image, ImageDraw
import math

SIZES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

BG_COLOR = (245, 166, 35)  # #F5A623 warm yellow
FG_COLOR = (255, 255, 255)  # white
LINE_COLOR = (255, 255, 255, 180)  # semi-transparent white for globe lines


def draw_icon(size):
    """Draw the app icon: globe with browser window overlay."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    s = size / 192  # scale factor

    # Rounded rectangle background
    radius = size // 5
    draw.rounded_rectangle(
        [(0, 0), (size - 1, size - 1)],
        radius=radius,
        fill=BG_COLOR,
    )

    # --- Globe (centered, with browser window overlay) ---
    cx, cy = size * 0.50, size * 0.50
    r = 62 * s

    # Globe outline
    draw.ellipse(
        [cx - r, cy - r, cx + r, cy + r],
        fill=None,
        outline=FG_COLOR,
        width=max(2, int(3.5 * s)),
    )

    # Horizontal latitude lines
    for frac in [-0.5, 0.0, 0.5]:
        y = cy + r * frac
        # Calculate x-extent at this latitude
        dx = math.sqrt(max(0, r * r - (r * frac) * (r * frac)))
        draw.arc(
            [cx - dx, y - 1.5 * s, cx + dx, y + 1.5 * s],
            0, 360,
            fill=FG_COLOR,
            width=max(1, int(2 * s)),
        )

    # Vertical longitude line (ellipse seen from front)
    draw.ellipse(
        [cx - r * 0.45, cy - r, cx + r * 0.45, cy + r],
        fill=None,
        outline=FG_COLOR,
        width=max(1, int(2 * s)),
    )

    # --- Browser window (overlapping bottom-right of globe) ---
    bx = cx + r * 0.15
    by = cy + r * 0.30
    bw = 72 * s
    bh = 54 * s

    # Window body (white rounded rect)
    win_r = 8 * s
    draw.rounded_rectangle(
        [bx, by, bx + bw, by + bh],
        radius=win_r,
        fill=FG_COLOR,
    )

    # Title bar (yellow strip at top)
    bar_h = 14 * s
    draw.rounded_rectangle(
        [bx, by, bx + bw, by + bar_h],
        radius=win_r,
        fill=BG_COLOR,
    )
    # Fill the bottom part of title bar (make it square)
    draw.rectangle(
        [bx, by + win_r, bx + bw, by + bar_h],
        fill=BG_COLOR,
    )

    # Traffic light dots in title bar
    dot_r = 3 * s
    dot_y = by + bar_h / 2
    for i, color in enumerate([(255, 95, 86), (255, 189, 46), (39, 201, 63)]):
        dx = bx + 10 * s + i * 9 * s
        draw.ellipse(
            [dx - dot_r, dot_y - dot_r, dx + dot_r, dot_y + dot_r],
            fill=color,
        )

    # Content lines inside the window
    line_left = bx + 8 * s
    line_right = bx + bw - 8 * s
    line_h = 4 * s
    ly_start = by + bar_h + 8 * s

    for i in range(3):
        ly = ly_start + i * 10 * s
        line_end = line_right - (i % 2 == 0) * 12 * s
        draw.rounded_rectangle(
            [(line_left, ly), (line_end, ly + line_h)],
            radius=line_h / 2,
            fill=(BG_COLOR[0], BG_COLOR[1], BG_COLOR[2], 160),
        )

    return img


def main():
    for density, px in SIZES.items():
        icon = draw_icon(px)
        path = f"android/app/src/main/res/mipmap-{density}/ic_launcher.png"
        icon.save(path, "PNG")
        print(f"  {density}: {px}x{px} -> {path}")

    # Also generate a high-res source for potential future use
    icon = draw_icon(512)
    icon.save("app_icon_source.png", "PNG")
    print("  source: 512x512 -> app_icon_source.png")
    print("Done!")


if __name__ == "__main__":
    main()
