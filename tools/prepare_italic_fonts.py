"""Prepare offline italic faces; Latin URLs match printing 5.15.1's font loaders.

Requires fonttools. Noto's OFL permits this explicitly documented oblique
derivative; its original copyright and licence remain beside the font.
"""
from io import BytesIO
from pathlib import Path
from urllib.request import urlopen

from fontTools.ttLib import TTFont
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen

ROOT = Path(__file__).resolve().parents[1] / 'assets/google_fonts'
URLS = {
    'Inter-Italic.ttf': 'https://fonts.gstatic.com/s/inter/v18/UcCM3FwrK3iLTcvneQg7Ca725JhhKnNqk4j1ebLhAm8SrXTc2dthjZ-Ek-7MeA.ttf',
    'Inter-BoldItalic.ttf': 'https://fonts.gstatic.com/s/inter/v18/UcCM3FwrK3iLTcvneQg7Ca725JhhKnNqk4j1ebLhAm8SrXTcPtxhjZ-Ek-7MeA.ttf',
    'Lora-Italic.ttf': 'https://fonts.gstatic.com/s/lora/v35/0QI8MX1D_JOuMw_hLdO6T2wV9KnW-MoFkqh8ndeZzZ0.ttf',
    'Lora-BoldItalic.ttf': 'https://fonts.gstatic.com/s/lora/v35/0QI8MX1D_JOuMw_hLdO6T2wV9KnW-C0Ckqh8ndeZzZ0.ttf',
    'Roboto-Italic.ttf': 'https://fonts.gstatic.com/s/roboto/v32/KFOkCnqEu92Fr1Mu52xPKTM1K9nz.ttf',
    'Roboto-BoldItalic.ttf': 'https://fonts.gstatic.com/s/roboto/v32/KFOjCnqEu92Fr1Mu51TzBhc9AMX6lJBP.ttf',
}


def main():
    for name, url in URLS.items():
        target = ROOT / name
        if not target.exists():
            data = urlopen(url, timeout=60).read()
            font = TTFont(BytesIO(data))
            assert font['post'].italicAngle != 0, name
            target.write_bytes(data)
        print(name, target.stat().st_size)

    font = TTFont(ROOT / 'NotoNaskhArabic-Regular.ttf')
    glyphs = font.getGlyphSet()
    oblique = {}
    for name in font.getGlyphOrder():
        pen = TTGlyphPen(glyphs)
        glyphs[name].draw(TransformPen(pen, (1, 0, .21255656, 1, 0, 0)))
        oblique[name] = pen.glyph()
    font['glyf'].glyphs = oblique
    font['post'].italicAngle = -12
    font['head'].macStyle |= 2
    font['OS/2'].fsSelection = (font['OS/2'].fsSelection | 1) & ~(1 << 6)
    font['hhea'].caretSlopeRise = 1000
    font['hhea'].caretSlopeRun = 213
    for name_id, value in {
        2: 'Italic', 3: 'CV-Naskh-Oblique-1',
        4: 'Noto Naskh Arabic Italic', 6: 'NotoNaskhArabic-Italic',
        17: 'Italic',
    }.items():
        font['name'].setName(value, name_id, 3, 1, 0x409)
        font['name'].setName(value, name_id, 1, 0, 0)
    font.save(ROOT / 'NotoNaskhArabic-Italic.ttf')
    print('NotoNaskhArabic-Italic.ttf: documented 12-degree oblique derivative')


if __name__ == '__main__':
    main()
