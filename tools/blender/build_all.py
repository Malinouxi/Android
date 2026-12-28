"""Reconstruit et exporte TOUS les modèles low-poly : les personnages dans
assets/models/, le mobilier des salles dans assets/models/rooms/.

Dans Blender (onglet Scripting, ou par MCP) :
    import sys; sys.path.insert(0, r"<projet>/tools/blender")
    import build_all; build_all.run()
Ou en ligne de commande, sans ouvrir Blender :
    blender --background --python tools/blender/build_all.py
"""

import importlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import bpy  # noqa: E402,F401  (avant bmesh, avec le module Python « bpy »)
import beasts  # noqa: E402
import cast  # noqa: E402
import demon  # noqa: E402
import humanoid  # noqa: E402
import knight  # noqa: E402
import lord  # noqa: E402
import lowpoly  # noqa: E402
import rooms  # noqa: E402

MODELS = os.path.join(os.path.dirname(os.path.dirname(HERE)), "assets", "models")


def run_characters(names):
    """Seulement certains personnages (on peut lancer plusieurs Python en parallèle) :
        python tools/blender/build_all.py orc demon spider"""
    for name in names:
        out = os.path.join(MODELS, name + ".glb")
        if name in ("demon", "knight"):
            {"demon": demon, "knight": knight}[name].build(out)
        else:
            (beasts if name in beasts.BUILDERS else cast).build(name, out)


def run():
    for module in (lowpoly, humanoid, cast, beasts, demon, knight, lord, rooms):
        importlib.reload(module)
    os.makedirs(MODELS, exist_ok=True)
    path = lambda name: os.path.join(MODELS, name + ".glb")  # noqa: E731
    demon.build(path("demon"))
    knight.build(path("knight"))
    lord.build(path("lord"))  # Le visage du médaillon du HUD.
    for name in cast.CHARACTERS:
        cast.build(name, path(name))
    for name in beasts.BUILDERS:
        beasts.build(name, path(name))
    os.makedirs(os.path.join(MODELS, "rooms"), exist_ok=True)
    for name in rooms.BUILDERS:
        rooms.build(name, path(os.path.join("rooms", name)))
    print("Modèles exportés dans", MODELS)


if __name__ == "__main__":
    chosen = [arg for arg in sys.argv[1:] if arg in cast.CHARACTERS or arg in beasts.BUILDERS
              or arg in ("demon", "knight")]
    if chosen:
        run_characters(chosen)
    else:
        run()
