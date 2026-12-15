`hsd.lua` and `colo2dsm.lua` are a Lua port (2026-12-15) of the parts of a GPL-3.0-or-later Blender add-on that a
Pokemon Colosseum model needs, and of the converter that used it. They are free software under the GNU General Public
License, version 3 or later (see LICENSE in this folder). The rest of the mod has its own licence.

Changed from the original: written in Lua instead of Python, only the model, texture and animation parts, no Blender.
`addon/` holds the trimmed Python copy the port was made from, with its own LICENSE and NOTICE.md.
