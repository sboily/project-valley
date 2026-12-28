"""Images of the plants, as drawn by workshop/blender/renders.py and shown by the game."""

import numpy as np

# Trees: 0 to 2 firs and larches, 3 and 4 pines, 5 to 7 broadleaves. Width of the image / its height.
TREE_PROPORTIONS = np.array([0.515, 0.615, 0.5511, 0.515, 0.515, 1.2701, 1.0188, 1.8064])
FIRST_BROADLEAF = 5
# Bushes: 0 and 1 leafy, 2 and 3 dark.
BUSH_PROPORTIONS = np.array([0.9467, 0.7557, 1.2368, 1.2713])

BRIGHTEST = 1.3  # tint written as 1 in the files of the plants
IMAGES = 8  # the alpha channel holds (image + 0.5) / IMAGES
