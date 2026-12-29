"""Plausible facades of an old fortified town: narrow, tall, plastered, with shops along the main streets."""

from workshop.village.drawing.colours import LIGHT_STONE, STONE
from workshop.village.houses import openings, projections
from workshop.village.houses.imagined import HouseFacade

SHOP_HEIGHT = 2.35  # m
CORNICE = 0.22  # height of the moulding under the roof (m)
TALLEST = 7  # storeys


class TownFacade(HouseFacade):
    """The same regular rows as in the country, closer together, over a ground floor of shops or of arched doors."""

    WINDOW_HEIGHT = 1.45
    MOST_STOREYS = TALLEST
    shops = False

    def draw_in_town(self, entrance, shops):
        self.shops = shops and self.eave > 4.5
        self.boarded = False
        self.shutter_draw = 0.3 + 0.7 * self.shutter_draw  # few closed shutters
        self._mouldings()
        self.draw(entrance or self.shops)

    def _mouldings(self):
        """Cornice under the roof when it is level, and string course above the shops."""
        wall = self.wall
        if not wall.detailed or wall.length < 2.5:
            return
        ends = (0.0, wall.length)
        if self.top - self.eave < 0.3 and self.eave > 5:
            wall.box("v_plaster", ends, (self.eave - CORNICE, self.eave), (0, 0.14), LIGHT_STONE * 0.85, sides="fb")
        if self.shops:
            level = self.storey - 0.12
            wall.box("v_plaster", ends, (level, level + 0.16), (0, 0.07), STONE, sides="ftb")

    def _balcony_under_gable(self):
        """Wrought iron rather than wood, and only one window wide."""
        level = max(1, int(self.eave // self.storey) - 1)
        u = self.middles[len(self.middles) // 2]
        v = self.storey * level
        if self.open_at(u) and self.profile.height(u) > v + 2.4 and self.wall.detailed:
            projections.iron_balcony(self.wall, u - 0.85, v, 1.7)

    def _ground_floor(self, j, u, door, entrance):
        if not self.shops:
            return super()._ground_floor(j, u, door, entrance and self.wall.length > 6)
        wall, width = self.wall, min(self.spacing - 0.5, 2.6)
        foot = max(self.ground_at(u, width / 2), self.LOWEST_DOOR)
        height = min(SHOP_HEIGHT, self.storey - 0.45)
        if j == door:
            openings.arched_door(wall, u - 0.6, foot, 1.2, height)
        elif width < 1.1:
            return False
        elif self.ground_floor_draws[j] < 0.3:
            openings.arched_door(wall, u - width / 2, foot, width, height, glazed=True)
        else:
            openings.shop_window(wall, u - width / 2, 0.35, width, height - 0.35)
            if self.ground_floor_draws[j] > 0.62 and wall.detailed:
                projections.blind(wall, u - width / 2 - 0.1, height + 0.02, width + 0.2)
        return True
