"""Facades of the blocks of flats and hotels, cut into columns from one end to the other.

Letters of the columns: W window, N small windows, B balcony, L balcony set into the wall, S staircase, "." nothing.
"""

from workshop.village.drawing.sign_sheet import shop_sign
from workshop.village.houses import openings, projections
from workshop.village.houses.alpine import timber
from workshop.village.houses.alpine.front import LINTEL, Front
from workshop.village.houses.alpine.scheme import NEVER, Kind

LOGGIA_DEPTH = 1.35  # m
HIGH = 1.3  # above the ground: a floor from which one would fall (m)
STAIRS_EVERY = 5  # columns
WIDE = 7  # columns: the facade of a stepped building rather than a gable
PAINT_BELOW = 0.25  # the first floor (m)
FRAME = 0.3  # of a loggia, on each side (m)
ALMOST_BLIND = (Kind.DECKS, Kind.LOGGIAS, Kind.PAINTED)  # their gables
SET_IN = (Kind.DECKS, Kind.LOGGIAS)  # their balconies go from one end to the other
SHOP_SIGN = 0.55  # height (m)


def _mirrored(motif, count):
    half = (motif * count)[: (count + 1) // 2]
    return half + half[: count // 2][::-1]


class FlatsFront(Front):
    def draw(self):
        wall, scheme, count = self.wall, self.scheme, max(1, round(self.wall.length / self.scheme.bay))
        self.width = wall.length / count
        self.columns = self._columns(count)
        self.cover()
        if scheme.kind == Kind.STRIPED:
            self._stripes()
        elif scheme.kind == Kind.PAINTED:
            self._paint()
        entrance = self._entrance_column() if self.place.entrance else -1
        for level in self.levels():
            above_shop = self.floor(level) >= self.place.shop_top
            if level == 0 and scheme.shops and self.place.front:
                self._shops(entrance)
                continue
            for column, letter in enumerate(self.columns):
                if level == 0 and column == entrance and self._way_in(column):
                    continue
                self._cell(column, "W" if letter in "BL" and not above_shop else letter, level)
            if above_shop:
                self._balconies(level)
        if scheme.kind == Kind.DECKS and "B" in self.columns:
            self._fins()

    # ------------------------------------------------ columns
    def _columns(self, count):
        """Balconies on the sunny side and on the side of the road; the others have the kitchens and the stairs."""
        kind, motif, rng = self.scheme.kind, self.scheme.motif, self.rng
        draws = rng.random(count)
        if self.place.spans is not None and kind not in SET_IN:
            return self._surveyed_columns(count, draws)
        if self.is_gable and count < WIDE:
            return self._gable_columns(count, draws)
        if self.place.sunny or (self.place.front and draws[0] < 0.6):
            return _mirrored(motif, count)
        if kind == Kind.DARK:
            return "W" * count
        if kind == Kind.PAINTED and count > 3:
            return "".join("S" if k % STAIRS_EVERY == 2 else "W" for k in range(count))
        return "".join(
            "S" if count > 3 and k % STAIRS_EVERY == 2 else "N" if draws[k] < 0.3 else "W" for k in range(count)
        )

    def _surveyed_columns(self, count, draws):
        """Balconies where BD TOPO has them."""
        letters = []
        for column in range(count):
            u0, u1 = self._ends(column)
            shared = [min(u1, span.end) - max(u0, span.start) for span in self.place.spans]
            plain = "S" if count > 3 and column % STAIRS_EVERY == 2 and not self.place.sunny else "W"
            balcony = max(shared, default=0) > 0.45 * self.width
            letters.append("B" if balcony else "N" if draws[column] < 0.25 else plain)
        return "".join(letters)

    def _gable_columns(self, count, draws):
        if self.scheme.kind in ALMOST_BLIND and not self.place.sunny:
            return "".join("N" if k == count // 2 else "." for k in range(count))
        bare = self.scheme.kind in (Kind.DARK, Kind.PLAIN)
        if not bare and not set("BL") & set(self.scheme.motif):
            return "W" * count
        if bare or count < 3:
            return "W" * count if count < 3 and draws[0] < 0.5 or count > 2 else "B" * count
        middle = {(count - 1) // 2, count // 2}
        return "".join("B" if k in middle else "W" for k in range(count))

    def _entrance_column(self):
        """That of a staircase, else one without a balcony, else the middle one."""
        middle = len(self.columns) // 2
        for letters in ("S", "NW", "BL."):
            found = [k for k, letter in enumerate(self.columns) if letter in letters]
            if found:
                return min(found, key=lambda k: abs(k - middle))
        return middle

    def _ends(self, column):
        return column * self.width, (column + 1) * self.width

    # ------------------------------------------------ cells
    def _cell(self, column, letter, level):
        u0, u1 = self._ends(column)
        middle = (u0 + u1) / 2
        if letter == ".":
            return
        if level < 0 and self.scheme.kind != Kind.DARK and self.width > 2.9 and self.garage(middle, level):
            return
        if letter == "L" and self._loggia(u0, u1, level):
            return
        if letter in "BL" and self._wide_window(u0, u1, level):
            return
        if letter == "S":
            self.window(middle, level, 0.8, 1.5, sill=1.35)
        elif letter == "N":
            self.window(middle, level, 0.62, 0.95)
        elif self.scheme.kind == Kind.DARK:
            self.window(middle, level, 1.15, 1.45)
        elif self.width > 3.8:
            for u in (middle - self.width * 0.23, middle + self.width * 0.23):
                self.window(u, level, 0.95, 1.2)
        else:
            self.window(middle, level, 1.2, 1.2)

    def _wide_window(self, u0, u1, level):
        """French window onto the balcony, with a small window beside it when there is room."""
        width, middle = u1 - u0, (u0 + u1) / 2
        if self.scheme.kind == Kind.DECKS:
            return self.french_window(middle, level, width - 0.7)
        if width < 3.1:
            return self.french_window(middle, level, 1.6)
        side = -1 if round(u0 / width) % 2 else 1
        if not self.french_window(middle + side * width * 0.16, level, 1.8):
            return False
        self.window(middle - side * width * 0.32, level, 0.65, 1.1)
        return True

    def _loggia(self, u0, u1, level):
        """Balcony set into the wall, its window at the back."""
        wall, scheme, v = self.wall, self.scheme, self.floor(level)
        a, b, height = u0 + FRAME, u1 - FRAME, self.storey - 0.32
        if not self.fits(a, b, v, v + height, step=0.4):
            return False
        openings.recess(wall, (a, v, b - a, height), LOGGIA_DEPTH, scheme.inner, (b - a) * 0.62)
        if v - self.place.ground_at((a + b) / 2, 0.5) > 0.6 or level > 0:
            timber.front_railing(wall, (a, b), v, 0.07, scheme.railing, scheme.wood)
        return True

    # ------------------------------------------------ balconies
    def _balconies(self, level):
        """Those of one floor: neighbouring columns share the same one."""
        v, run = self.floor(level), []
        for column in range(len(self.columns) + 1):
            if column < len(self.columns) and self.columns[column] == "B" and self._has_balcony(column, v):
                run.append(column)
            elif run:
                self._balcony(run, level, v)
                run = []

    def _has_balcony(self, column, v):
        u0, u1 = self._ends(column)
        middle = (u0 + u1) / 2
        return self.fits(max(u0, 0.06), min(u1, self.wall.length - 0.06), v, v + LINTEL) and (
            v - self.place.ground_at(middle, 0.6) > HIGH
        )

    def _balcony(self, run, level, v):
        wall, scheme = self.wall, self.scheme
        gap = 0.02 if scheme.kind == Kind.DECKS else 0.2
        u0, u1 = self._ends(run[0])[0] + gap, self._ends(run[-1])[1] - gap
        depth = self.reach(u0, u1, v, self._depth(u0, u1))
        if depth < 0.5:
            timber.parapet(wall, (u0 + 0.3, u1 - 0.3), v, 0.12, "bars", scheme.wood)
            return
        timber.balcony(wall, (u0, u1), v, depth, scheme, wooden=scheme.kind in (Kind.TIMBERED, Kind.PLAIN))
        if scheme.kind != Kind.DECKS and wall.detailed:
            for column in run[1:]:  # partitions between two flats
                u = self._ends(column)[0]
                wall.box(
                    "v_wood", (u - 0.03, u + 0.03), (v, v + 1.85), (0, depth - 0.1), scheme.wood * 0.8, True, "flrt"
                )
        if scheme.posts:
            self._posts(run, level, v, (u0, u1), depth)

    def _depth(self, u0, u1):
        depths = [span.depth for span in self.place.spans or () if span.start < u1 and span.end > u0]
        return max(depths, default=self.scheme.depth)

    def _posts(self, run, level, v, ends, depth):
        """From the floor below, or the ground, to this one; the last ones carry the roof."""
        inner = [self._ends(column)[0] for column in run[1:]]
        places = [ends[0] + 0.1, *inner, ends[1] - 0.1]
        ground = self.place.ground_at((ends[0] + ends[1]) / 2, 1.0) - 0.8
        low = max(v - self.storey, ground)
        timber.posts(self.wall, places, (low if level > 1 else ground, v - 0.1), depth, self.scheme.wood)
        last = self.under_roof(*ends) < v + self.storey + LINTEL
        if last:
            timber.posts_to_roof(self.wall, places, v, depth, self.scheme.wood, self.place.roof_at)

    def _fins(self):
        """Walls between the balconies, up to the roof."""
        wall, scheme = self.wall, self.scheme
        low = next((self.floor(k) for k in self.levels() if self._has_balcony(0, self.floor(k))), None)
        if low is None:
            return
        depth = self.reach(0, wall.length, low, scheme.depth)
        if depth < 0.8:
            return
        for column in range(0, len(self.columns) + 1, 2):
            u = min(max(column * self.width, 0.09), wall.length - 0.09)
            top = self.under_roof(u, u) - 0.05
            wall.box("v_plaster", (u - 0.08, u + 0.08), (low - 0.2, top), (0, depth + 0.05), scheme.inner, sides="flr")

    def _stripes(self):
        """Boards behind the balconies, from the first floor up."""
        wall, scheme = self.wall, self.scheme
        if scheme.clad != NEVER:
            return
        low = self.floor(0 if wall.seed % 2 > 1 else 1) - 0.16
        for column, letter in enumerate(self.columns):
            if letter == "B":
                u0, _ = self._ends(column)
                outline = self.profile.outline
                wall.clad(u0, low, self.width, 60, "v_wood", scheme.wood, outline, joined=True)

    def _paint(self):
        """Second colour: on the ground floor, and around the balconies and the stairs up to the roof."""
        wall, outline, colour = self.wall, self.profile.outline, self.scheme.accent
        first_floor = self.floor(1) - PAINT_BELOW
        if first_floor > self.top - self.storey:
            return
        base = self.scheme.stone + min(self.first, 0) if self.scheme.stone else -60
        wall.clad(0, base, wall.length, first_floor - base, "v_plaster", colour, outline, joined=True)
        if not self.is_gable or len(self.columns) >= WIDE:
            for column, letter in enumerate(self.columns):
                if letter in "BS":
                    u0, _ = self._ends(column)
                    wall.clad(u0, first_floor, self.width, 60, "v_plaster", colour, outline, joined=True)

    # ------------------------------------------------ ground floor
    def _way_in(self, column):
        """Glazed door of the building under its canopy."""
        u0, u1 = self._ends(column)
        middle = (u0 + u1) / 2
        v = max(self.place.ground_at(middle, 0.9), self.first)
        if not self.fits(middle - 0.8, middle + 0.8, v, v + 2.2, step=0.3):
            return False
        openings.french_window(self.wall, middle - 0.75, v, 1.5, 2.15)
        projections.canopy(self.wall, middle - 1.4, v + 2.4, 2.8, 1.3, 0.4)
        return True

    def _shops(self, entrance):
        """Shop windows under a long canopy, and the sign of the building."""
        wall, scheme, v = self.wall, self.scheme, self.floor(0)
        drawn = []
        for column in range(len(self.columns)):
            u0, u1 = self._ends(column)
            middle = (u0 + u1) / 2
            if column == entrance and self.door(middle, 1.4):
                continue
            foot = max(v, self.place.ground_at(middle, self.width / 2))
            if foot > v + 0.7 or not self.fits(u0 + 0.25, u1 - 0.25, foot + 0.1, v + 2.45, step=0.2):
                continue
            openings.shop_window(wall, u0 + 0.25, foot + 0.32, self.width - 0.5, v + 2.42 - foot - 0.32)
            drawn.append(column)
        if not drawn:
            return
        u0, u1 = self._ends(drawn[0])[0], self._ends(drawn[-1])[1]
        if scheme.sign in wall.mesh.signs.texts:
            width = min(4.5, u1 - u0 - 0.4)
            shop_sign(wall, (u0 + u1 - width) / 2, v + self.storey + 0.05, width, SHOP_SIGN, scheme.sign)
        if u1 - u0 > 3:
            projections.canopy(wall, u0 + 0.1, v + 2.55, u1 - u0 - 0.2, 1.25, 0.35)
