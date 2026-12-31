"""Name of each object in the tables of furniture, and the function that draws it: (spot, values, rng) -> boxes."""

from workshop.village.furniture import forecourt, landmarks, old_town, shelters, shops, signs, street, yard

# beside the road, on the terrain
STREET_OBJECTS = {
    "flower_box": street.flower_box,
    "bench": street.bench,
    "fountain": street.fountain,
    "cross": street.cross,
    "street_lamp": street.street_lamp,
    "shrine": street.shrine,
    "bus_shelter": street.bus_shelter,
    "totem": street.totem,
    "a_frame_shelter": shelters.a_frame_shelter,
    "timber_shelter": shelters.timber_shelter,
    "hut_shelter": shelters.hut_shelter,
    "glass_shelter": shelters.glass_shelter,
    "geranium_tub": shelters.geranium_tub,
    "old_cabin": landmarks.old_cabin,
    "message_board": landmarks.message_board,
}
# {object: (half its width, ground behind it, ground in front of it)} that no plant may hide from the road (m)
SEEN_FROM_ROAD = {
    **dict.fromkeys(("a_frame_shelter", "timber_shelter", "hut_shelter", "glass_shelter"), (2.4, 2.4, 4.5)),
    "old_cabin": (2.2, 1.2, 8.0),
    "message_board": (2.4, 1.0, 14.0),
}
# around the petrol stations and the shops, and in the old towns, on the ground that is paved there
ROADSIDE_OBJECTS = {
    "price_totem": signs.price_totem,
    "garage_totem": signs.garage_totem,
    "charger_totem": signs.charger_totem,
    "poster": signs.poster,
    "town": signs.town_sign,
    "advert": signs.advert,
    "shop_sign": signs.wall_sign,
    "banner": signs.banner,
    "flag": signs.flag,
    "mast": signs.mast,
    "charger": forecourt.charger,
    "booth": forecourt.booth,
    "lamp_post": forecourt.lamp_post,
    "gas": forecourt.gas,
    "table": forecourt.table,
    "car_wash": forecourt.car_wash,
    "gabion": forecourt.gabion,
    "pillar": forecourt.pillar,
    "bollard": forecourt.bollard,
    "cone": forecourt.cone,
    "greenhouse": yard.greenhouse,
    "silo": yard.silo,
    "truck": yard.lorry,
    "stack": yard.stack,
    "rack": yard.rack,
    "gate": yard.gate,
    "brewery": shops.brewery,
    "kiosk": shops.kiosk,
    "shopfront": shops.shopfront,
    "well": old_town.well,
    "basin": street.fountain,
}
