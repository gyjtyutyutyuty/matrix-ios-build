import bpy

source = r"C:\Users\hesju\Downloads\Jvztxn\apple-store\assets\bunny\bunny-bright.glb"
target = r"C:\Users\hesju\Downloads\Jvztxn\apple-store\assets\bunny\bunny.usdz"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)

for obj in bpy.context.scene.objects:
    obj.select_set(True)

print("objects:", [o.name for o in bpy.context.scene.objects])
print("wm.usd_export:", hasattr(bpy.ops.wm, "usd_export"))
print("addons:", [a for a in bpy.context.preferences.addons.keys() if "usd" in a.lower()])

bpy.ops.wm.usd_export(
    filepath=target,
    export_format="USDZ",
    export_textures=True,
    export_materials=True,
    use_selection=True,
)
print("wrote", target)
