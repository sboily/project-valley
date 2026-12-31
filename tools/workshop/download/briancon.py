"""The last town can be explored beyond the band surveyed along the itinerary."""

import json

import shapely

from workshop.download import client, ign
from workshop.download.files import whole_file
from workshop.paths import DATA

TOWN = "05023"
SURVEY = (984064, 6425088, 989696, 6431232)
# Include the approaches to the town and the industrial estate, stop before the mountain tracks.
STREETS = shapely.box(984400, 6425370, 989250, 6431180)
SHOPS = DATA / "briancon" / "shops.json"
BOX = "(44.876,6.604,44.924,6.659)"


def download(properties):
    """Separate files so a cached survey of the approach remains valid."""
    for layer in ("troncon_de_route", "surface_hydrographique", "troncon_hydrographique", "construction_lineaire"):
        path = DATA / f"topo_{layer}_briancon_city.json"
        if path.exists():
            continue
        found = []
        for feature in ign.objects("BDTOPO_V3:" + layer, SURVEY):
            fields = {k: v for k, v in feature["properties"].items() if k in properties and v not in (None, "")}
            found.append(dict(id=feature["id"], a=fields, g=feature["geometry"]))
        with whole_file(path) as out:
            out.write(json.dumps(found, ensure_ascii=False).encode())
    if not SHOPS.exists():
        query = f"""[out:json][timeout:35];(nwr["shop"]{BOX};
nwr["amenity"~"restaurant|pharmacy|bar|cafe|fast_food|bank|cinema|post_office"]{BOX};
nwr["tourism"="hotel"]{BOX};node["highway"="crossing"]{BOX};);out center;"""
        answer = client.Overpass((client.PRIVATE_COFFEE, client.MAIN, client.KUMI), 5, 50, 3).ask(query)
        if answer is None:
            raise client.DownloadError("Overpass: Briançon town centre")
        with whole_file(SHOPS) as out:
            out.write(answer.content)


def town_tiles():
    """The urban area, including a margin beyond the last roads for terrain and neighbouring buildings."""
    # Tile ranges from north to south. Keep them independent of cached files and of the order of the downloads.
    rows = {
        12561: (1923, 1927),
        12560: (1922, 1928),
        12559: (1922, 1932),
        12558: (1923, 1932),
        12557: (1924, 1932),
        12556: (1925, 1932),
        12555: (1925, 1932),
        12554: (1924, 1932),
        12553: (1923, 1932),
        12552: (1922, 1932),
        12551: (1921, 1928),
        12550: (1921, 1926),
        12549: (1921, 1924),
    }
    return [(i, j) for j, (first, last) in rows.items() for i in range(first, last + 1)]
