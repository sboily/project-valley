"""Paints the road and places all its signs, one family after the other.

Places: stops, give-ways, traffic lights, zebra crossings and town limits recorded in OpenStreetMap; where nothing is
recorded, the usual rules apply. The order matters: a sign gives way to those already planted.
"""

import shapely

from workshop.signs import crossings, junctions, markings, medians, roadside, roundabouts
from workshop.signs.plates import Plates, SignPosts
from workshop.signs.site import RouteTraits, find_street_ends
from workshop.signs.towns import TownSigns


def lay_signs(scenery, atlas, mapped, places, say):
    """mapped: {kind: [MappedSign]}, see read_mapped_signs; places: towns and villages along the route."""
    route, surfaces = scenery.route, scenery.surfaces
    decks = [bridge.whole for bridge in surfaces.shared_bridges]
    asphalt = shapely.union_all([surfaces.main_road, surfaces.streets_and_car_parks, *decks]).buffer(0.3, quad_segs=2)
    shapely.prepare(surfaces.streets)
    shapely.prepare(surfaces.streets_and_car_parks)
    posts = SignPosts(Plates(scenery.tile_facets, scenery.tile, atlas), asphalt, surfaces.buildings)
    paint = markings.RoadPaint(scenery.tile_facets, scenery.tile)
    traits = RouteTraits(scenery)
    street_ends = find_street_ends(route)
    beside = roadside.Roadside(traits, posts)

    markings.paint_route(paint, traits)
    medians.paint_medians(paint, traits, mapped["crossing"])
    markings.paint_streets(paint, street_ends, scenery.street_height)
    lights = junctions.TrafficLights(traits, mapped["traffic_signals"])
    lights.place_on_route(posts, paint)
    mouths = junctions.StreetMouths(scenery, posts, paint, lights, mapped)
    junctions.equip_street_mouths(mouths, street_ends)
    roundabouts.sign_roundabouts(beside, paint, street_ends)
    roundabouts.sign_splitter_islands(posts, route)
    medians.sign_islands(posts, route)
    zebras = 0
    if mapped["crossing"]:
        zebras += crossings.cross_route(beside, paint, mapped["crossing"])
        zebras += crossings.cross_streets(scenery, paint, mapped["crossing"], street_ends)
        zebras += crossings.cross_mouths(scenery, paint, mapped["crossing"], street_ends)
    markings.paint_parking_bays(paint, route.car_parks)
    roadside.announce_car_parks(beside, route.car_parks)
    towns = TownSigns(beside, places)
    towns.plant_mapped(mapped["town_limits"])
    towns.plant_missing()
    roadside.announce_speeds(beside, towns.entrances_by_heading())
    roadside.announce_bends(beside)
    roadside.stand_marker_posts(beside)
    roadside.stand_milestones(beside)
    roadside.announce_tunnels(beside)
    roadside.name_passes(beside, places)
    junctions.announce_crossroads(beside, street_ends)
    roadside.recall_priority(beside)

    count = dict(sorted(posts.plates.count.items(), key=lambda kind: -kind[1]))
    say("signs:", dict(mouths.count), f"{zebras} zebra crossings,", count)
    say(f"   signs and lights moved off the road: {posts.moved}, without room: {posts.without_room}")
