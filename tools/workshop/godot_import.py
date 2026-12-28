"""Import settings of Godot, written next to a file before Godot sees it for the first time."""

from pathlib import Path

from workshop.paths import GAME

TEXTURE = 'importer="texture"\ntype="CompressedTexture2D"'
SOUND = 'importer="wav"\ntype="AudioStreamWAV"'


def note(file, importer, **settings):
    """Leaves alone the settings that are already there: Godot completes them, and a player may have changed them."""
    target = Path(f"{file}.import")
    if not target.exists():
        lines = "".join(f"{key.replace('__', '/')}={value}\n" for key, value in settings.items())
        target.write_text(f"[remap]\n\n{importer}\n\n[params]\n\n{lines}")


def redo(file):
    """Makes Godot import a file again, even if it has not changed."""
    for fingerprint in (GAME / ".godot" / "imported").glob(f"{file.name}-*.md5"):
        fingerprint.unlink()


def compressed_texture(file, **more):
    """An image sharp at any distance, compressed on the graphics card. `more`: settings to add or to replace."""
    settings = dict(compress__mode=2, compress__high_quality="true", mipmaps__generate="true") | more
    note(file, TEXTURE, **settings, detect_3d__compress_to=0)


def raw_texture(file, mipmaps=False):
    """An image that holds measures: not a single value may change."""
    note(
        file,
        TEXTURE,
        compress__mode=0,
        mipmaps__generate=str(mipmaps).lower(),
        process__fix_alpha_border="false",
        detect_3d__compress_to=0,
    )
