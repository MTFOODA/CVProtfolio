"""Generates lib/core/import/arabic_presentation_table.dart.

Maps every Arabic Presentation Forms-A (U+FB50-U+FDFF) and Presentation Forms-B
(U+FE70-U+FEFF) code point that has a compatibility decomposition to its NFKC
form (base letters, Lam-Alef ligatures, and multi-letter ligatures).

Run from the project root:
    python tools/generate_arabic_presentation_table.py
"""

import pathlib
import unicodedata

RANGES = [(0xFB50, 0xFDFF), (0xFE70, 0xFEFF)]
OUTPUT = pathlib.Path(__file__).resolve().parent.parent / "lib" / "core" / "import" / "arabic_presentation_table.dart"


def dart_string(text: str) -> str:
    return "".join("\\u{%X}" % ord(ch) for ch in text)


def main() -> None:
    entries = []
    for low, high in RANGES:
        for code in range(low, high + 1):
            ch = chr(code)
            if not unicodedata.name(ch, "").startswith("ARABIC"):
                continue
            normalized = unicodedata.normalize("NFKC", ch)
            if normalized != ch:
                entries.append((code, normalized))

    lines = [
        "// GENERATED FILE. Do not edit by hand.",
        "// Source: tools/generate_arabic_presentation_table.py (Unicode NFKC data).",
        "",
        "/// NFKC replacements for Arabic presentation glyphs, keyed by code point.",
        "const Map<int, String> arabicPresentationTable = {",
    ]
    for code, normalized in entries:
        lines.append("  0x%04X: '%s'," % (code, dart_string(normalized)))
    lines.append("};")
    OUTPUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"wrote {len(entries)} entries to {OUTPUT}")


if __name__ == "__main__":
    main()
