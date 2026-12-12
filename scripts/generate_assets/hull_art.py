"""Pixel co-ordinates measured from a ship's pivot. Local forward points up."""

from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

SPRITES = Path(__file__).resolve().parents[2] / "assets/sprites"


class Hull:
    """Paint one side on the native pixel grid, then reflect across the keel."""

    def __init__(self, width: int, height: int):
        self.side = Image.new("RGBA", (width // 2, height))
        self.pen = ImageDraw.Draw(self.side)

    def _points(self, coords):
        return [(x, y + self.side.height // 2) for x, y in coords]

    def plate(self, color, *points):
        self.pen.polygon(self._points(points), fill=color)

    def seam(self, color, *points):
        self.pen.line(self._points(points), fill=color)

    def box(self, color, x, y, w, h):
        self.pen.rectangle(self._points(((x, y), (x + w - 1, y + h - 1))), fill=color)

    def finish(self):
        width, height = self.side.size
        image = Image.new("RGBA", (width * 2, height))
        image.paste(ImageOps.mirror(self.side))
        image.paste(self.side, (width, 0))
        return image


def write(image: Image.Image, relative: str) -> None:
    path = SPRITES / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, optimize=True)
