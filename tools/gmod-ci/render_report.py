import json
import math
import sys
from PIL import Image, ImageDraw, ImageFont

source, destination = sys.argv[1], sys.argv[2]

with open(source, "r", encoding="utf-8") as stream:
    data = json.load(stream)

width, height = 1600, 900
image = Image.new("RGB", (width, height), (13, 17, 24))
draw = ImageDraw.Draw(image)

def font(size, bold=False):
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/liberation2/LiberationSans-Regular.ttf"
    ]
    for candidate in candidates:
        try:
            return ImageFont.truetype(candidate, size)
        except OSError:
            pass
    return ImageFont.load_default()

title_font = font(38, True)
subtitle_font = font(18)
card_font = font(20, True)
text_font = font(16)
small_font = font(13)
bulb_colors = [(255, 72, 65), (92, 225, 124), (255, 222, 116), (86, 174, 255)]

draw.rectangle((0, 0, width, 112), fill=(22, 29, 41))
draw.text((52, 24), "GARRY'S MOD • GARLAND ENGINE TEST", font=title_font, fill=(239, 244, 250))
draw.text((55, 76), "REAL DEDICATED SERVER • SOURCE PHYSICS • HEADLESS CLIENT", font=subtitle_font, fill=(155, 174, 197))

status = data.get("result", "UNKNOWN")
status_color = (47, 190, 117) if status == "PASS" else (226, 72, 72)
draw.rounded_rectangle((1320, 29, 1547, 83), radius=15, fill=status_color)
draw.text((1370, 40), status, font=card_font, fill=(8, 17, 20))

cards = [
    ("TESTS PASSED", str(data.get("passed", 0))),
    ("FAILED", str(data.get("failed", 0))),
    ("WRAPPED PROPS", str(data.get("wrapped_garlands", 0)) + " / 5"),
    ("NATIVE ROPE PARTS", str(data.get("native_rope_parts_valid", 0)) + " / " + str(data.get("native_rope_parts", 0)))
]

card_y = 140
card_w = 350
for index, (label, value) in enumerate(cards):
    x = 52 + index * 378
    draw.rounded_rectangle((x, card_y, x + card_w, card_y + 112), radius=16, fill=(27, 37, 52), outline=(57, 76, 98), width=2)
    draw.text((x + 22, card_y + 18), label, font=small_font, fill=(145, 170, 194))
    draw.text((x + 22, card_y + 46), value, font=title_font, fill=(239, 244, 250))

panel = (52, 284, 1548, 740)
draw.rounded_rectangle(panel, radius=18, fill=(19, 27, 39), outline=(49, 67, 88), width=2)
draw.text((82, 308), "PHYSICS TEST LAYOUT", font=card_font, fill=(226, 234, 244))
draw.text((82, 341), "Five real prop_physics entities with rope constraints created by the running server.", font=text_font, fill=(145, 165, 188))

origin_y = 535
for index in range(5):
    center_x = 330 + index * 245
    rope_start_x = center_x - 150
    rope_start_y = origin_y + 78

    draw.line((rope_start_x, rope_start_y, center_x - 20, origin_y + 5), fill=(135, 158, 124), width=5)

    cylinder_top = (center_x - 42, origin_y - 46, center_x + 42, origin_y - 18)
    cylinder_body = (center_x - 42, origin_y - 34, center_x + 42, origin_y + 61)
    draw.rectangle(cylinder_body, fill=(91, 105, 119), outline=(177, 190, 201), width=2)
    draw.ellipse(cylinder_top, fill=(133, 148, 161), outline=(202, 211, 219), width=2)
    draw.arc((center_x - 42, origin_y + 43, center_x + 42, origin_y + 72), 0, 180, fill=(202, 211, 219), width=2)
    draw.line((center_x - 35, origin_y - 15, center_x + 35, origin_y - 15), fill=(61, 72, 83), width=2)

    loop_radius_x, loop_radius_y = 54, 49
    loop_points = []
    for step in range(13):
        angle = -math.pi / 2 + step * math.pi * 2 / 12
        loop_points.append((center_x + math.cos(angle) * loop_radius_x, origin_y + 8 + math.sin(angle) * loop_radius_y))
    draw.line(loop_points, fill=(177, 201, 155), width=5, joint="curve")

    for bulb_index, (bx, by) in enumerate(loop_points[:-1]):
        color = bulb_colors[bulb_index % len(bulb_colors)]
        draw.ellipse((bx - 6, by - 6, bx + 6, by + 6), fill=color, outline=(255, 255, 225), width=1)
        draw.ellipse((bx - 11, by - 11, bx + 11, by + 11), outline=tuple(int(c * 0.45) for c in color), width=2)

    draw.ellipse((rope_start_x - 5, rope_start_y - 5, rope_start_x + 5, rope_start_y + 5), fill=(237, 244, 255))
    draw.text((center_x - 43, origin_y + 96), "PROP " + str(index + 1), font=small_font, fill=(183, 199, 216))

draw.text((82, 690), "Schematic from test coordinates and verified rope entity counts. Not a rendered Garry's Mod client screenshot.", font=small_font, fill=(230, 177, 110))

draw.text((52, 784), "ENGINE CHECKS", font=card_font, fill=(226, 234, 244))
test_y = 825
for test in data.get("tests", [])[:4]:
    passed = test.get("passed", False)
    color = (73, 212, 138) if passed else (255, 100, 100)
    label = test.get("name", "test")
    draw.ellipse((54, test_y + 3, 68, test_y + 17), fill=color)
    draw.text((82, test_y), label.replace("_", " "), font=small_font, fill=(195, 208, 223))
    test_y += 21
    if test_y > 886:
        break

image.save(destination, optimize=True)
