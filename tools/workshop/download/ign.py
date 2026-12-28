"""The two services of IGN used here: pictures and altitudes (WMS), objects of its databases (WFS)."""

import io

import numpy as np
from PIL import Image

from workshop.download import client

WMS = "https://data.geopf.fr/wms-r/wms"
WFS = "https://data.geopf.fr/wfs/ows"
# laser survey (LiDAR HD): the platform of the road is sharp in it, even in a gorge
GROUND = "IGNF_LIDAR-HD_MNT_ELEVATION.ELEVATIONGRIDCOVERAGE.LAMB93"
TOPS = "IGNF_LIDAR-HD_MNS_ELEVATION.ELEVATIONGRIDCOVERAGE.LAMB93"  # with trees and buildings
HEIGHTS = "IGNF_LIDAR-HD_MNH_ELEVATION.ELEVATIONGRIDCOVERAGE.LAMB93"  # of trees and buildings above the ground
OLDER_GROUND = "ELEVATION.ELEVATIONGRIDCOVERAGE.HIGHRES"  # covers everything, less precise
AERIAL_PHOTO = "HR.ORTHOIMAGERY.ORTHOPHOTOS"
LOWEST = 50  # anything below this altitude is a hole in the survey (m)
PAGE = 1000  # objects per request


def _picture(layer, area, width, height, picture_format):
    options = dict(
        SERVICE="WMS",
        VERSION="1.3.0",
        REQUEST="GetMap",
        LAYERS=layer,
        STYLES="",
        CRS="EPSG:2154",
        BBOX=",".join(map(str, area)),
        WIDTH=width,
        HEIGHT=height,
        FORMAT=picture_format,
    )
    answer = client.get(WMS, options)
    if "xml" in answer.headers.get("content-type", ""):
        raise client.DownloadError(answer.text[:300])
    return answer.content


def grid(layer, area, width, height):
    """Altitudes or heights over an area (m), the first row in the north."""
    values = np.frombuffer(_picture(layer, area, width, height, "image/x-bil;bits=32"), "<f4")
    return values.reshape(height, width)


def ground(area, width, height):
    """Altitude of the ground; the holes of the laser survey are filled from the older one."""
    altitude = grid(GROUND, area, width, height)
    holes = altitude < LOWEST
    return np.where(holes, grid(OLDER_GROUND, area, width, height), altitude) if holes.any() else altitude


def photo(area, width, height):
    return Image.open(io.BytesIO(_picture(AERIAL_PHOTO, area, width, height, "image/jpeg")))


def objects(layer, area, frame="EPSG:2154"):
    """All the objects of a layer that touch the area. `frame`: of their coordinates."""
    found = []
    while True:
        options = dict(
            SERVICE="WFS",
            VERSION="2.0.0",
            REQUEST="GetFeature",
            TYPENAMES=layer,
            OUTPUTFORMAT="application/json",
            SRSNAME=frame,
            COUNT=PAGE,
            STARTINDEX=len(found),
            BBOX=",".join(map(str, area)) + ",EPSG:2154",
        )
        page = client.get(WFS, options).json()["features"]
        found += page
        if len(page) < PAGE:
            return found
