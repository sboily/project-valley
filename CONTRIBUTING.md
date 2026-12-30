# Contributing

Thank you for your interest. Corrections, ideas, translations and new stretches of road are all welcome, in English or in French.

## Asking or reporting

Open an [issue](https://github.com/sboily/project-valley/issues). For a problem in the game, say:

- the system, the graphics card, and the version shown at the bottom right of the home screen or in Settings > About ("Version 0.1.2, scenery 2");
- the place: the kilometre shown at the bottom left, the car, the season and the time;
- what you expected and what happened, with a screenshot if you can (the console messages help too).

Security problems go through the [private form](SECURITY.md) instead. Everyone here follows the [code of conduct](CODE_OF_CONDUCT.md).

## Setting up

1. Install [Godot 4.8](https://godotengine.org/download) (standard version). For the scenery tools: [uv](https://docs.astral.sh/uv/) and Blender 5.
2. Clone the repository and start `./play.sh`.
3. The code alone does not drive anywhere: let the game download the scenery, or build it with `tools/build.sh` (long, about 25 GB). See
   [docs/technical.md](docs/technical.md), which also explains how everything fits together.

## Changing the code

- One subject per pull request, with a short description of what changes for the player. For something large, open an issue first.
- Names, comments and texts in the code are in **English**. Every text shown to the player goes through `tr()`, with its French translation in
  `godot/locale/fr.po`; if you do not speak French, say so and leave the English.
- Fields read from IGN and OpenStreetMap keep their original names, often French.
- Follow the [code style](docs/code_style.md). `uv run ruff check` and `uv run ruff format --check` must pass.
- The game must stay smooth: read "To keep the game smooth" in the technical notes before touching the loading of the scenery.
- Run `tools/test.sh` (about two minutes), and those of the [checks with a window](docs/tests.md) that concern your change. Say in the pull request
  which ones you ran, and on what system.

## Changing the scenery

- Place names, outlines and heights must come from open data; add its licence to [CREDITS.md](CREDITS.md). No copied brands or logos, and no
  street photos in the project, even modified.
- Models, textures and sounds: CC0, CC BY or CC BY-SA, with a link to the source. No "non-commercial" licences.
- Never commit downloaded data or built files: `.gitignore` keeps them out. The maintainer rebuilds and publishes the packs.
- The public servers are free and shared: keep the request rates of `tools/workshop/download/client.py`.

## Licence

By contributing, you agree that your code and documentation are published under the [MIT licence](LICENSE).
