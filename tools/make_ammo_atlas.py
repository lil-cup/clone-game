"""Generate the shared masks for the ammo labels (requires Pillow)."""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
CELL_WIDTH = 128
CELL_HEIGHT = 112
COLUMNS = 11
ROWS = 10

font = ImageFont.truetype(str(ROOT / "fonts/Nunito.ttf"), 72)
font.set_variation_by_axes([900])
ascent, descent = font.getmetrics()
fill = Image.new("L", (CELL_WIDTH * COLUMNS, CELL_HEIGHT * ROWS))
outline = Image.new("L", fill.size)
fill_draw = ImageDraw.Draw(fill)
outline_draw = ImageDraw.Draw(outline)

for index, text in enumerate([str(number) for number in range(100)] + ["?"]):
    x = (index % COLUMNS + 0.5) * CELL_WIDTH
    baseline = (index // COLUMNS + 0.5) * CELL_HEIGHT + (ascent - descent) / 2
    fill_draw.text((x, baseline), text, font=font, anchor="ms", fill=255)
    outline_draw.text((x, baseline), text, font=font, anchor="ms", fill=255, stroke_width=11)

Image.merge("RGB", (fill, outline, Image.new("L", fill.size))).save(
    ROOT / "assets/panda_ammo_atlas.png", optimize=True
)
