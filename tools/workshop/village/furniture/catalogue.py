"""Name of each object in the tables of furniture, and the function that draws it: (spot, values, rng) -> boxes."""

from workshop.village.furniture import forecourt, old_town, shops, signs, street, yard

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
