#!/usr/bin/env python3
"""Render the LocalStore SVG master into every AppIcon asset size."""
from pathlib import Path
import io
import cairosvg
from PIL import Image

asset_dir = Path("AltStore/Resources/Icons.xcassets/AppIcon.appiconset")
svg_path = asset_dir / "LocalStoreIcon.svg"
png = cairosvg.svg2png(url=str(svg_path), output_width=1024, output_height=1024)
master = Image.open(io.BytesIO(png)).convert("RGBA")
sizes = {20, 29, 40, 50, 57, 58, 60, 72, 76, 80, 87, 100, 114, 120, 144, 152, 167, 180, 1024}
for size in sorted(sizes):
    image = master if size == 1024 else master.resize((size, size), Image.Resampling.LANCZOS)
    image.save(asset_dir / f"{size}.png", format="PNG", optimize=True)
print(f"Generated {len(sizes)} LocalStore app icon sizes from {svg_path}")
