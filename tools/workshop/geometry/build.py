"""The "geometry" step: builds the route and everything around it, for Blender (meshes) and for the game (plants,
roads).

The subjects follow each other in `main`, because each one rests on the previous ones: the roads reshape the ground, the
water digs it, the terrain gives way to both, the buildings and the plants stand on the result.

- `route` (road/model.py) holds what is known along the route, and `paving` the footprints of the streets;
- `tiles` gathers the facets, tile by tile and group by group (facets.py), until they are written.

This file is the only one that calls the modules that furnish the road: car parks, signs, tunnels, dam, villages,
traffic.
"""

import shapely

from workshop.buildings.along_route import add_buildings, footprints, outside_villages
from workshop.buildings.backdrop import Backdrop
from workshop.download import corridor
from workshop.frame import ORIGIN_EAST, ORIGIN_NORTH, TILE, tile_of
from workshop.geometry import briancon, open_street_map, overlay
from workshop.geometry.game_files import Tiles, write_road_network, write_route
from workshop.geometry.guardrails import add_guardrails
from workshop.geometry.journal import Journal
from workshop.geometry.open_street_map import lambert93, places_along
from workshop.geometry.pavings import lay_footways, lay_pavings
from workshop.geometry.roadway import lay_roadway, light_towns
from workshop.geometry.route import build_route
from workshop.geometry.structures import add_bridges
from workshop.geometry.terrain import build_terrain
from workshop.geometry.tile_files import write_tiles
from workshop.geometry.water import flood, lay_water
from workshop.geometry.waterfalls import write_waterfalls
from workshop.paths import ASSETS, BRANCH, DATA, SIGN_FONT, SIGN_PLACES, TEXTURES
from workshop.relief.distant import build_distant
from workshop.relief.mountains import Mountains
from workshop.relief.survey import Relief
from workshop.road import topography
from workshop.road.car_parks.car_parks import CarParks
from workshop.road.dam_masonry import build_dam
from workshop.road.street_surfaces import paved_surfaces
from workshop.road.traffic import write_traffic
from workshop.road.tunnels.build import build_tunnels
from workshop.shapes.facets import empty_tiles
from workshop.signs.atlas import SignAtlas
from workshop.signs.build import lay_signs
from workshop.signs.site import SignScene, read_mapped_signs
from workshop.signs.standard_signs import draw_standard_signs
from workshop.vegetation.planting import Gardens, Scenery, plant_all
from workshop.vegetation.surroundings import Surroundings
from workshop.village.villages import Villages

AROUND_BRIDGES = 2.0  # no tree of the ditches comes closer to a bridge of the ramparts (m)


def main():
    say = Journal()
    relief = Relief(say)
    osm = open_street_map.read()
    villages = Villages(DATA)
    if BRANCH:
        villages = overlay.villages_around_branch(villages)
    say(f"{len(relief.tiles)} tiles, {len(osm.ways)} ways, {len(osm.buildings)} OSM buildings")

    route = build_route(relief, osm.ways, villages, say)
    backdrop = Backdrop()
    mountains = Mountains(relief.distance_to_route, route.axis, backdrop)
    if BRANCH:
        relief.keep_only(overlay.around_branch(relief.tiles))
    buildings = outside_villages(osm.buildings, villages)
    paving = pave(route, osm.buildings, villages, say)
    waters = flood(relief, route, paving, say)
    terrain = build_terrain(relief, route, paving, waters.surface, waters.streams, mountains, say)
    route.soil = terrain.altitude

    tiles = empty_tiles(relief.tiles)
    lay_roadway(route, tiles)
    light_towns(route, paving, tiles)
    add_guardrails(route, paving, villages.without_guardrails(route), tiles, say)
    streets, flower_beds = lay_pavings(route, paving, villages.old_town, tiles)
    paving.laid = streets
    add_bridges(relief, route, paving, tiles)
    lay_water(relief, waters, tiles)
    say("roads, structures and water")

    # Reserve the shop signs and place the parallel parking before the .objects files are written.
    town = None if BRANCH else briancon.describe(route, villages, paving)
    furnish_road(route, paving, streets, places_along(route, osm.places), tiles, say)
    lay_footways(route, paving, tiles)
    gardens = lay_villages(route, paving, villages, tiles, say)
    # laying the villages has moved some of their buildings: their outlines are read afterwards
    # Hand-built landmarks must not reappear as simplified BD TOPO blocks.
    reserved = [
        outline for area in villages.areas if area.name in ("briancon", "sainte_catherine") for outline in area.left_out
    ]
    outlines = add_buildings(relief, route, paving, buildings, villages.footprints + reserved, backdrop, tiles, say)
    surroundings = Surroundings(route, paving, waters, villages.clearings)
    plant_all(Scenery(relief, route, mountains, surroundings, gardens, outlines, flower_beds), say)

    write_tiles(relief, terrain, tiles)
    mountains.build_outside(say)
    build_distant(relief, mountains, route, say)
    tiles_of_game = Tiles(relief.tiles, mountains.tiles, mountains.outside)
    if BRANCH:
        tiles_of_game = tiles_of_game.among(overlay.drop_what_is_the_same(say))
    else:
        write_waterfalls(route.soil, say)
    described = route.alone(route.stretches()[-1])  # the branch, or the route
    places = places_along(described, osm.places)
    stations, boards = (find(route, ORIGIN_EAST, ORIGIN_NORTH) for find in (villages.stations, villages.message_boards))
    write_route(described, places, tiles_of_game, stations, boards, town)
    write_road_network(described)
    itinerary = described.axis if BRANCH else corridor.axis()  # a branch leaves aside the junction where it starts
    write_traffic(described, itinerary, ASSETS / "traffic.bin", (ORIGIN_EAST, ORIGIN_NORTH), say)
    say("places:", ", ".join(f"{p['name']} ({p['km']:.0f})" for p in places if p["type"] != "hamlet"))


def pave(route, mapped, villages, say):
    """Car parks, streets, islands and pavements: their footprints, and the altitude of the streets in the route.

    mapped: all the buildings of OpenStreetMap. In the valley, where BD TOPO joins the houses of a street into large
    blocks, they still tell which streets are lined with houses, and so have pavements.
    """
    outlines = villages.footprints + footprints(outside_villages(mapped, villages))
    others = villages.outside_valley
    houses = others.footprints + footprints(outside_villages(mapped, others))
    parks = route.car_parks = CarParks(TEXTURES, route, lambert93, TILE)
    parks.surveyed = villages.forecourts
    cobbled, old_town, squares = villages.paved_grounds(route), villages.old_town, villages.town_squares
    paving = paved_surfaces(route, outlines, houses, parks, cobbled, old_town, squares)
    paving.buildings = outlines
    route.street_height.add_car_parks(parks)
    paving.kerbs = parks.kerbs(shapely.union_all([paving.main_road, paving.streets, paving.pavements]))
    bays = parks.arrange()
    say(
        f"car parks: {len(parks.car_parks)} ({parks.outline.area / 1e4:.1f} ha), {bays} bays, "
        f"{sum(len(park.cars) for park in parks.car_parks)} parked cars, "
        f"{sum(park.marked for park in parks.car_parks)} marked, "
        f"{sum(park.wild for park in parks.car_parks)} roadside lay-bys"
    )
    say(
        f"junctions: {paving.streets.area / 1e4:.0f} ha of streets, {len(paving.islands)} islands, "
        f"{paving.pavements.area / 1e4:.1f} ha of pavement"
    )
    return paving


def furnish_road(route, paving, streets, places, tiles, say):
    """Signs, tunnels, dam, and what stands on the lay-bys. streets: altitude probe of the streets."""
    towns = [attributes for attributes, _ in topography.read_features("commune")]
    route.municipalities = {town["code_insee"]: town["nom_officiel"] for town in towns}
    atlas = SignAtlas(SIGN_FONT, SIGN_PLACES)
    draw_standard_signs(atlas)
    lay_signs(SignScene(route, paving, tiles, TILE, streets), atlas, read_mapped_signs(lambert93), places, say)
    build_tunnels(route, tiles, TILE, atlas, say)
    if tile_of(route.dam.line.axis[0]) in tiles:
        build_dam(route.dam, tiles, TILE, route.ground, say)
    (TEXTURES / "materials").mkdir(parents=True, exist_ok=True)
    atlas.save(TEXTURES / "materials" / "signs.png")

    parks = route.car_parks
    tables = parks.furnish(route.street_height, route.ground)
    say(f"lay-bys: {tables} picnic tables, {len(parks.blocks)} stone blocks")
    folder = ASSETS / "objects"
    folder.mkdir(parents=True, exist_ok=True)
    for file in folder.glob("*.objects"):
        file.unlink()
    parks.objects.write(folder)


def lay_villages(route, paving, villages, tiles, say):
    """The areas surveyed up close; returns their vegetation."""
    shop_signs = None if BRANCH else TEXTURES / "materials" / "shop_signs_c.png"
    villages.lay(route, paving, tiles, TILE, SIGN_FONT, shop_signs, say)
    fronts = villages.paved_grounds(route, with_squares=False)
    bridges = [
        shapely.LineString(street.points[:, :2]).buffer(street.half_width + AROUND_BRIDGES)
        for street in route.streets
        if street.level > 0 and villages.walled_town.intersects(shapely.Point(street.points[0, :2]))
    ]
    trees, hedges = villages.plants(route.plan(), shapely.union_all(bridges), fronts=fronts)
    say(f"village vegetation: {len(trees)} trees and {len(hedges)} hedge plants from the laser survey")
    return Gardens(villages.zone, trees, hedges)
