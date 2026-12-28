"""The dimensions follow the windows of the model of each car; the edge of the roof is often raised by two or three
centimetres, for a better view of the road."""

from workshop.cockpit.drawings.concept import CONCEPT
from workshop.cockpit.drawings.coupe import COUPE
from workshop.cockpit.drawings.hatchback import HATCHBACK
from workshop.cockpit.drawings.offroad import OFFROAD
from workshop.cockpit.drawings.truck import TRUCK
from workshop.cockpit.drawings.v12 import V12

SPECS = {spec.key: spec for spec in (CONCEPT, V12, COUPE, HATCHBACK, OFFROAD, TRUCK)}
