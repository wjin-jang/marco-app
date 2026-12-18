#!/usr/bin/env python3
"""Builds Packages/MarcoKit/Sources/Catalogue/Resources/boundaries.json from Natural Earth.

Natural Earth is public domain (https://www.naturalearthdata.com). Only the countries Marco has
added are kept, so the app ships a small file.

Usage:
  curl -LO https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_admin_0_countries.geojson
  scripts/import-boundaries.py ne_10m_admin_0_countries.geojson GB FR

Countries are matched on ISO_A2_EH, because Natural Earth's ISO_A2 is -99 for France and Norway.
"""

import json
import pathlib
import sys

OUTPUT = (
    pathlib.Path(__file__).resolve().parent.parent
    / "Packages/MarcoKit/Sources/Catalogue/Resources/boundaries.json"
)


def main() -> None:
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    source, codes = sys.argv[1], set(sys.argv[2:])
    data = json.loads(pathlib.Path(source).read_text())
    countries: dict[str, list] = {}
    for feature in data["features"]:
        code = feature["properties"].get("ISO_A2_EH")
        if code not in codes:
            continue
        geometry = feature["geometry"]
        polygons = geometry["coordinates"] if geometry["type"] == "MultiPolygon" else [geometry["coordinates"]]
        rings = countries.setdefault(code, [])
        for polygon in polygons:
            for ring in polygon:
                points = [[round(lon, 5), round(lat, 5)] for lon, lat in ring]
                if points[0] == points[-1]:
                    points = points[:-1]
                rings.append(points)
    missing = codes - countries.keys()
    if missing:
        sys.exit(f"Not found in {source}: {', '.join(sorted(missing))}")
    about = {
        "source": "Natural Earth 1:10m Admin 0 Countries (public domain), naturalearthdata.com",
        "format": "Per ISO country code: a list of rings of [longitude, latitude]. "
        "Even-odd rule across all rings, so holes and islands both work.",
    }
    output = {"about": about, "countries": {code: countries[code] for code in sorted(countries)}}
    OUTPUT.write_text(json.dumps(output, separators=(",", ":")))
    print(f"Wrote {OUTPUT} ({', '.join(sorted(countries))})")


if __name__ == "__main__":
    main()
