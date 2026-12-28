# Code style

The aim: someone who has never seen the project opens a file and understands it without running it.

## Organisation

- **One subject per file**, named after it, with a few lines at the top that say what it does, what it reads and what it writes.
- **Small files**: about 500 lines at most. A file that grows past that hides two subjects.
- **Small functions**: they do one thing, fit on a screen (60 lines at most, usually far less) and take few parameters. Tables of data may be longer.
- Files that go together live in the same folder. The game (`godot/src/`) and the workshop (`tools/workshop/`) know nothing of each other: they
  only share the files listed in the [technical notes](technical.md).
- No work when a module is imported, no hidden global state: a function receives what it needs.
- What is written twice becomes a function; what is written once stays where it is used.
- Dead code is removed: Git remembers it.

## Names

- Words, not initials: `half_width`, not `hw`; `altitude_at()`, not `alt2()`. No abbreviations that are not in the dictionary.
- A function that does something starts with a verb; one that answers a question reads like the answer (`ground_ready()`, `covers()`).
- Inside a short function full of geometry, `x`, `y`, `z`, `p`, `q`, `i`, `t`, and capital letters for matrices and arrays of points are welcome. They never
  leave the function: attributes, parameters, dictionary keys and files have real names.
- Numbers that mean something are constants with a name and a unit: `REACH = 330.0  # m`.
- Everything is in English, except the fields of IGN and OpenStreetMap, which keep their original names, and the texts of `locale/`.

## Comments

- They say **why**, or give a unit or a frame; the code says what.
- Lengths are in metres, angles in radians, unless written otherwise.

## Python

- Formatted and checked by [ruff](https://docs.astral.sh/ruff/), with the settings of `pyproject.toml`: `uv run ruff format`, then `uv run ruff check`.
- One import per line, at the top, as `from workshop.road import graph`; no `import *`.
- Data that travels between modules is a dataclass, not a dictionary with short keys.
- `workshop/blender/` runs inside Blender, which only has NumPy: what it imports must do with that.
- A change that is not meant to alter the scenery must leave every file identical: `tools/fingerprints.py` proves it.

## GDScript

- The [official style](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html): tabs, `snake_case`, `PascalCase` for classes, typed
  variables and functions. Lines of code may go up to 160 characters; only the rows of a table and the
  sentences shown to the player may be longer.
- Order in a file: `class_name`, `extends`, description (`##`), signals, enums, constants, exported variables, public variables, private variables
  (starting with `_`), `@onready`, then the functions, the engine's own first within each group.
- A script never reaches into the private members (`_name`) of another one. Only the tests may.
- Every text shown to the player goes through `tr()`.
