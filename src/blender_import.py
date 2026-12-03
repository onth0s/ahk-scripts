"""Import a .glb, .gltf, .obj, .usdz, or .fbx file into Blender.

Invoked via Blender's --python flag.
"""
import sys
import bpy


def main() -> int:
    try:
        idx = sys.argv.index("--")
        args = sys.argv[idx + 1:]
    except ValueError:
        args = sys.argv[1:]

    if not args:
        print("usage: blender_import.py <path>")
        return 1

    path = args[0]

    # Import file using native operators into the user's startup scene
    lower = path.lower()
    if lower.endswith((".glb", ".gltf")):
        bpy.ops.import_scene.gltf(filepath=path)
    elif lower.endswith(".obj"):
        bpy.ops.wm.obj_import(filepath=path)
    elif lower.endswith(".usdz"):
        bpy.ops.wm.usd_import(filepath=path)
    elif lower.endswith(".fbx"):
        if not hasattr(bpy.ops.import_scene, "fbx"):
            bpy.ops.preferences.addon_enable(module="io_scene_fbx")
        bpy.ops.import_scene.fbx(filepath=path)
    else:
        print(f"Unsupported format: {path}")
        return 1

    return 0


if __name__ == "__main__":
    main()


