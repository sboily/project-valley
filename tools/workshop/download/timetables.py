"""Timetables of the buses of the valley of Serre Chevalier: open data (Licence Ouverte 2.0), in the GTFS format.

The networks publish a new file every season, under the same address.
"""

from workshop.download import client
from workshop.download.files import whole_file
from workshop.paths import DATA

FOLDER = DATA / "buses"
SOURCE = "https://www.data.gouv.fr/api/1/datasets/r/"
FILES = {
    "altigo.zip": "3ee23301-f454-4175-ba53-4734c30d5245",  # AltiGo, Communauté de communes du Briançonnais
    "zou_express.zip": "1164d75b-4a9f-4c5a-b765-31d861b34fda",  # ZOU !, Région Provence-Alpes-Côte d'Azur
}


def download_timetables():
    for name, resource in FILES.items():
        if not (FOLDER / name).exists():
            with whole_file(FOLDER / name) as out:
                out.write(client.get(SOURCE + resource).content)
