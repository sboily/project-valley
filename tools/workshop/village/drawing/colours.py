"""Colours of the village: linear red, green and blue between 0 and 1, from the notation "rrggbb" of the photos."""

import numpy as np


def linear(code):
    c = np.array([int(code[i : i + 2], 16) for i in (0, 2, 4)]) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _linear_all(codes):
    return [linear(code) for code in codes.split()]


# ---------------------------------------------------------------- houses
PLASTERS = _linear_all(
    "b5a68c c9b286 d8c6a0 e6d9bd ece4d2 cdb58c c4b48f e9dcc0 b0a284 d3be96 c8b494 dfd0ae e6c79a e2b893"
)
TOWN_PLASTERS = _linear_all(
    "cba774 d8bb89 cea28f d9b6a2 bd8e74 e0cda3 e9ddc0 ccc6b3 b8bdaa cdb393 e0d2ba c4a27b d3c6aa bca991 e4dbc5 d4bf9d"
)
SHUTTERS = _linear_all("6b4326 7a5a3e 4f6b5a 7d8a86 5c7383 8c3b2e 9a6b3c e0d8c4 4a5a48")
WOODS = _linear_all("6b4326 8a5230 a9743c 5a3a28 3c2c22 b98a4e 4a3428 7a5a3e")
METAL_SHEETS = _linear_all("d9d6cc c9c4b4 b4b7b6 e3e1da 9fa6a4 c2b69c")
DARK_WOOD = WOODS[4]
LIGHT_STONE = linear("e4dcc8")
STONE = linear("b7a98e")
CURTAIN = linear("d9d6cc")
WROUGHT_IRON = linear("2a2624")
ZINC = linear("8d9296")

# ---------------------------------------------------------------- street furniture
OLD_WOOD = linear("8f8778")
GERANIUM = linear("b01c1e")
LEAF = linear("35582a")

# ---------------------------------------------------------------- petrol stations and shops
WHITE = linear("ecebe7")
BLACK = linear("17181a")
GREY = linear("7d8082")
RED = linear("c8201c")
YELLOW = linear("f0c419")
BLUE = linear("1d56b0")
TAUPE = linear("5f534c")
CONCRETE = linear("a9a69e")
STAINLESS = linear("9fa4a8")

# ---------------------------------------------------------------- window panes
# The "colour" of the material "v_glass" is not one: it tells window_panes.gdshader how to light the pane at night. The
# last number is the kind of window; MeshBuilder draws the first two from the place of each window.
GLASS = np.array([0.0, 0.0, 0.0])
SHOP_GLASS = np.array([0.0, 0.0, 1.0])
CHURCH_GLASS = np.array([0.0, 0.0, 0.5])
