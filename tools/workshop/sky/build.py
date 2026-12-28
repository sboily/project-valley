"""Step "sky": what the sky and the light of day and night need, written into godot/assets/sky/."""

from workshop.paths import ASSETS
from workshop.sky.atmosphere import save_atmosphere
from workshop.sky.clouds import save_clouds
from workshop.sky.night import save_moon, save_stars
from workshop.sky.relief import save_relief

SKY = ASSETS / "sky"


def main():
    SKY.mkdir(parents=True, exist_ok=True)
    save_atmosphere(SKY)
    save_clouds(SKY)
    stars = save_stars(SKY)
    save_moon(SKY)
    width, height = save_relief(SKY)
    size = sum(file.stat().st_size for file in SKY.iterdir()) // 2**20
    print(f"{stars} stars, relief {width} x {height}, sky: {size} MB")
