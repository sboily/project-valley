"""The timetables shown on the posts of the bus stops: for each line, the minutes of every hour of the day."""

from PIL import Image, ImageDraw, ImageFont

from workshop import godot_import
from workshop.buses.stops import OUTWARD
from workshop.paths import SIGN_FONT, TEXTURES

FOLDER = TEXTURES / "timetables"
WIDTH, HEIGHT = 512, 768  # pixels
SCALE = 2  # drawn twice as large, then reduced
MARGIN = 26
PAPER, INK, FAINT = (247, 246, 241), (24, 26, 32), (120, 124, 132)
NIGHT_BLUE = (28, 42, 84)
SHADE = (232, 233, 236)  # behind every other hour
# number of a line: colour, name
LINES = {
    "1": ("9c011d", "Espace Sud – Champ de Mars"),
    "2": ("00a5b5", "Chantoiseau – Chantoiseau"),
    "3": ("1f9a3a", "Pont la Lame – Saint-Blaise – Champ de Mars"),
    "4": ("d9559a", "Chantoiseau – Chantoiseau"),
    "5": ("e2007e", "Briançon – Montgenèvre"),
    "6": ("27348b", "Le Monêtier-les-Bains – Briançon"),
    "7": ("f08236", "Briançon – Névache"),
    "8": ("008000", "Espace Sud – Parc des sports"),
    "D": ("8000ff", "Espace Sud – Chantoiseau"),
    "55": ("1f8fb5", "Grenoble – Serre Chevalier – Briançon"),
    "76": ("1f8fb5", "Oulx – Briançon – Serre Chevalier"),
}
HEADINGS = {"winter": "HIVER", "low": "HORS SAISON", "both": "EN SEMAINE"}
FEWEST_IN_GRID = 15  # calls a day of the main line, laid out hour by hour; the others come one after the other
FOOT = 48  # height of the last lines
ROOM_FOR_MINUTES = 6  # calls an hour in the grid
PER_ROW = 7  # calls in a row of the lists
HEADER = 96  # height of the name of the stop


class Poster:
    def __init__(self):
        self.image = Image.new("RGB", (WIDTH * SCALE, HEIGHT * SCALE), PAPER)
        self.draw = ImageDraw.Draw(self.image)
        self.y = 0.0

    def text(self, place, text, size, colour=INK, weight=500, anchor="lm", widest=None):
        font = self._font(size, weight)
        while widest and self.draw.textlength(text, font=font) > widest * SCALE:
            size -= 0.5
            font = self._font(size, weight)
        self.draw.text((place[0] * SCALE, place[1] * SCALE), text, font=font, fill=colour, anchor=anchor)

    @staticmethod
    def _font(size, weight):
        font = ImageFont.truetype(str(SIGN_FONT), round(size * SCALE))
        font.set_variation_by_axes([weight])
        return font

    def box(self, corners, colour, radius=0):
        self.draw.rounded_rectangle([v * SCALE for v in corners], radius * SCALE, fill=colour)

    def head(self, stop):
        self.box((0, 0, WIDTH, HEADER), NIGHT_BLUE)
        self.text((MARGIN, 36), stop.name, 34, PAPER, 800, widest=WIDTH - 2 * MARGIN)
        towards = "Direction Briançon" if stop.lane == OUTWARD else "Direction Le Monêtier – Grenoble"
        self.text((MARGIN, 73), towards, 20, (205, 212, 232), 500)
        self.y = HEADER + 16

    def line(self, number, calls):
        """calls: {season: [minutes]}. Leaves out the lines for which no room is left."""
        columns = [(season, minutes) for season, minutes in calls.items() if minutes]
        if len(columns) > 1 and columns[0][1] == columns[1][1]:
            columns = [("both", columns[0][1])]
        rows = sum(-(-len(minutes) // PER_ROW) for _, minutes in columns)
        grid = self.y < HEADER + 20 and max(len(minutes) for _, minutes in columns) >= FEWEST_IN_GRID
        if not grid and self.y + 50 + 23 * rows > HEIGHT - FOOT:
            return
        colour, name = LINES.get(number, ("555555", ""))
        self.box((MARGIN, self.y, MARGIN + 46, self.y + 34), tuple(bytes.fromhex(colour)), 6)
        self.text((MARGIN + 23, self.y + 18), number, 24, PAPER, 800, "mm")
        self.text((MARGIN + 60, self.y + 18), name, 20, weight=700, widest=WIDTH - 2 * MARGIN - 60)
        self.y += 44
        if grid:
            self._grid(columns)
        else:
            self._list(columns)
        self.y += 12

    def _grid(self, columns):
        first = min(minutes[0] for _, minutes in columns) // 60
        last = max(minutes[-1] for _, minutes in columns) // 60
        start = MARGIN + 42
        width = (WIDTH - MARGIN - start) / len(columns)
        for k, (season, _) in enumerate(columns):
            self.text((start + k * width + 8, self.y + 8), HEADINGS[season], 14, FAINT, 700)
        self.y += 20
        for hour in range(first, last + 1):
            if (hour - first) % 2 == 0:
                self.box((MARGIN, self.y, WIDTH - MARGIN, self.y + 21), SHADE)
            self.text((MARGIN + 34, self.y + 11), f"{hour % 24} h", 16, weight=800, anchor="rm")
            for k, (_, minutes) in enumerate(columns):
                for rank, minute in enumerate(m % 60 for m in minutes if m // 60 == hour):
                    if rank < ROOM_FOR_MINUTES:
                        self.text((start + k * width + 8 + rank * 32, self.y + 11), f"{minute:02}", 16)
            self.y += 21

    def _list(self, columns):
        for season, minutes in columns:
            self.text((MARGIN, self.y + 10), HEADINGS[season], 14, FAINT, 700)
            for rank, minute in enumerate(minutes):
                x, y = MARGIN + 108 + rank % PER_ROW * 50, self.y + 10 + rank // PER_ROW * 23
                self.text((x, y), f"{minute // 60 % 24}:{minute % 60:02}", 16)
            self.y += -(-len(minutes) // PER_ROW) * 23

    def foot(self):
        self.text((MARGIN, HEIGHT - 32), "Horaires de l'hiver 2026-2027, du lundi au vendredi", 13, FAINT)
        self.text((MARGIN, HEIGHT - 15), "Données : AltiGo et ZOU !, Licence Ouverte 2.0", 13, FAINT)


def draw_posters(stops, calls):
    """calls: {season: {(rank of the stop, line): [minutes]}}. Returns the ranks of the stops that have a timetable."""
    FOLDER.mkdir(parents=True, exist_ok=True)
    for old in FOLDER.glob("*.png"):
        old.unlink()
    drawn = set()
    for rank, stop in enumerate(stops):
        lines = {line for found in calls.values() for place, line in found if place == rank}
        if stop.post is None or not lines:
            continue
        poster = Poster()
        poster.head(stop)
        # the line with most buses first
        for line in sorted(lines, key=lambda line: -sum(len(found.get((rank, line), ())) for found in calls.values())):
            poster.line(line, {season: found.get((rank, line), []) for season, found in calls.items()})
        poster.foot()
        file = FOLDER / f"{rank}.png"
        poster.image.resize((WIDTH, HEIGHT), Image.LANCZOS).quantize(32).save(file, optimize=True)
        godot_import.compressed_texture(file)
        drawn.add(rank)
    return drawn
