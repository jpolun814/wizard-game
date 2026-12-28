"""Generates art/ui/spell_card.png (96x48): a rounded parchment card cut directly from the
game's own spellbook paper texture (art/ui/book.png, frame 3), masked to the exact slightly-
stepped rounded corner silhouette of art/ui/skins/gothic/bar_body.png so it matches the StaminaBar."""

from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
BOOK_PATH = ROOT / "art" / "ui" / "book.png"
BAR_PATH = ROOT / "art" / "ui" / "skins" / "gothic" / "bar_body.png"
OUT_PATH = ROOT / "art" / "ui" / "spell_card.png"

W, H = 96, 48
CORNER = 14
FRAME_W = 475
OPEN_X = 3 * FRAME_W

OUTER_INK = (46, 28, 22, 255)      # crisp dark leather/ink outer edge
MID_UMBER = (112, 78, 54, 255)     # warm umber bevel matching book.png's binding
INNER_HILIGHT = (168, 134, 98, 255)  # delicate inner paper bevel


def _nine_patch_alpha(bar: Image.Image, w: int, h: int) -> Image.Image:
    """Stretches bar_body.png's alpha channel using 14px corners so the exact stepped curve matches."""
    a = bar.split()[3]
    out = Image.new("L", (w, h), 255)
    bw, bh = a.size
    # Corners
    out.paste(a.crop((0, 0, CORNER, CORNER)), (0, 0))
    out.paste(a.crop((bw - CORNER, 0, bw, CORNER)), (w - CORNER, 0))
    out.paste(a.crop((0, bh - CORNER, CORNER, bh)), (0, h - CORNER))
    out.paste(a.crop((bw - CORNER, bh - CORNER, bw, bh)), (w - CORNER, h - CORNER))
    # Edges
    out.paste(a.crop((CORNER, 0, bw - CORNER, CORNER)).resize((w - CORNER * 2, CORNER), Image.NEAREST), (CORNER, 0))
    out.paste(a.crop((CORNER, bh - CORNER, bw - CORNER, bh)).resize((w - CORNER * 2, CORNER), Image.NEAREST), (CORNER, h - CORNER))
    out.paste(a.crop((0, CORNER, CORNER, bh - CORNER)).resize((CORNER, h - CORNER * 2), Image.NEAREST), (0, CORNER))
    out.paste(a.crop((bw - CORNER, CORNER, bw, bh - CORNER)).resize((CORNER, h - CORNER * 2), Image.NEAREST), (w - CORNER, CORNER))
    return out


def _edge_dist(alpha: Image.Image, x: int, y: int, w: int, h: int) -> int:
    """Manhattan/Chebyshev pixel distance to the nearest transparent pixel (0 = outer rim)."""
    px = alpha.load()
    for r in range(1, 5):
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if abs(dx) != r and abs(dy) != r:
                    continue
                nx, ny = x + dx, y + dy
                if nx < 0 or ny < 0 or nx >= w or ny >= h or px[nx, ny] < 128:
                    return r - 1
    return 4


def main() -> None:
    book = Image.open(BOOK_PATH).convert("RGBA")
    bar = Image.open(BAR_PATH).convert("RGBA")
    paper = book.crop((OPEN_X + 95, 130, OPEN_X + 95 + W, 130 + H))
    alpha = _nine_patch_alpha(bar, W, H)

    card = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    apx = alpha.load()
    ppx = paper.load()
    cpx = card.load()

    for y in range(H):
        for x in range(W):
            if apx[x, y] < 128:
                continue
            d = _edge_dist(alpha, x, y, W, H)
            if d == 0:
                cpx[x, y] = OUTER_INK
            elif d == 1:
                cpx[x, y] = MID_UMBER
            elif d == 2:
                # Subtle inner bevel: brighter on top/left, slightly shaded bottom/right.
                r, g, b, _ = ppx[x, y]
                if x < W // 2 and y < H // 2:
                    cpx[x, y] = (min(255, r + 14), min(255, g + 12), min(255, b + 8), 255)
                else:
                    cpx[x, y] = INNER_HILIGHT
            else:
                r, g, b, _ = ppx[x, y]
                shade = 1.0 - max(0, 6 - d) * 0.018
                cpx[x, y] = (
                    max(0, min(255, int(r * shade))),
                    max(0, min(255, int(g * shade))),
                    max(0, min(255, int(b * shade))),
                    255,
                )

    card.save(OUT_PATH)
    print(f"Saved {OUT_PATH} ({W}x{H}) matching bar_body.png silhouette")


if __name__ == "__main__":
    main()
