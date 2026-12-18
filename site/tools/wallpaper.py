"""Renders the wallpaper of the site's little desktops in Blender: an
abstract of soft, folded ribbons in Yaap's blues, so each demo looks like a
Mac as it comes, not like an ad. Day and night, 1600 x 1000.

    /Applications/Blender.app/Contents/MacOS/Blender -b -P site/tools/wallpaper.py -- <out folder> [samples] [width]

It writes wallpaper-day.png and wallpaper-night.png; site/README.md says how
they become the site's JPEGs. Everything is built here from numbers: nothing
is copied from any other wallpaper.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[0] if args else "/tmp"
SAMPLES = int(args[1]) if len(args) > 1 else 128
WIDTH = int(args[2]) if len(args) > 2 else 1600


def hex_color(h, alpha=1.0):
    """sRGB hex to Blender's linear RGBA."""
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    h = h.lstrip("#")
    return (lin(int(h[0:2], 16)), lin(int(h[2:4], 16)), lin(int(h[4:6], 16)), alpha)


def ribbon(name, *, angle, y0, z0, amp, wave, phase, width, twist, twist_wave, color, sheen):
    """A long band that sweeps across the frame: its centre line waves in the
    plane, and the band turns about that line as it goes, so light rolls
    along it in soft folds."""
    bm = bmesh.new()
    nu, nv = 420, 36
    length = 34.0
    rows = []
    for i in range(nu + 1):
        u = -length / 2 + length * i / nu
        # the centre line and its direction, in the plane
        cy = y0 + amp * math.sin(u * wave + phase)
        dy = amp * wave * math.cos(u * wave + phase)
        t = Vector((1, dy, 0)).normalized()
        n = Vector((-t.y, t.x, 0))
        turn = twist * math.sin(u * twist_wave + phase * 0.7)
        across = n * math.cos(turn) + Vector((0, 0, 1)) * math.sin(turn)
        centre = Vector((u, cy, z0 + 1.1 * math.sin(u * wave * 0.6 + phase)))
        row = []
        for j in range(nv + 1):
            s = -width / 2 + width * j / nv
            row.append(bm.verts.new(centre + across * s))
        rows.append(row)
    for i in range(nu):
        for j in range(nv):
            bm.faces.new((rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1]))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.rotation_euler = (0, 0, math.radians(angle))
    solid = obj.modifiers.new("thickness", "SOLIDIFY")
    solid.thickness = 0.12
    solid.offset = 0
    bevel = obj.modifiers.new("edge", "BEVEL")
    bevel.width = 0.05
    bevel.segments = 3

    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = 0.5
    bsdf.inputs["Coat Weight"].default_value = 0.2
    bsdf.inputs["Coat Roughness"].default_value = 0.3
    bsdf.inputs["Sheen Weight"].default_value = sheen
    bsdf.inputs["Subsurface Weight"].default_value = 0.35
    bsdf.inputs["Subsurface Radius"].default_value = (0.6, 0.8, 1.0)
    obj.data.materials.append(m)
    return obj


def backdrop(top, bottom):
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, -6))
    plane = bpy.context.object
    plane.scale = (40, 26, 1)
    m = bpy.data.materials.new("backdrop")
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    emit = nodes.new("ShaderNodeEmission")
    coord = nodes.new("ShaderNodeTexCoord")
    sep = nodes.new("ShaderNodeSeparateXYZ")
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.3, bottom
    ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.7, top
    links.new(coord.outputs["Generated"], sep.inputs[0])
    links.new(sep.outputs["Y"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], emit.inputs["Color"])
    links.new(emit.outputs["Emission"], out.inputs["Surface"])
    plane.data.materials.append(m)


def area(name, location, size, energy, color):
    light = bpy.data.lights.new(name, "AREA")
    light.size, light.energy, light.color = size, energy, color
    obj = bpy.data.objects.new(name, light)
    obj.location = location
    obj.rotation_euler = (Vector((0, 0, 0)) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(obj)


# The ribbons, back to front: (y0, z0, amp, wave, phase, width, twist, twist_wave)
RIBBONS = [
    (6.2, -6.9, 1.4, 0.15, 2.6, 9.0, 0.6, 0.2),
    (3.6, -5.2, 1.6, 0.16, 0.4, 8.0, 0.8, 0.21),
    (1.4, -3.5, 1.9, 0.15, 1.9, 7.2, 0.9, 0.19),
    (-0.6, -1.8, 1.5, 0.17, 3.1, 6.4, 0.85, 0.23),
    (-2.6, -0.1, 1.8, 0.14, 4.6, 6.0, 0.9, 0.18),
    (-4.6, 1.6, 1.4, 0.16, 5.7, 5.6, 0.8, 0.22),
]
DAY = ["#8FB4FF", "#A9C8FF", "#82AEFF", "#5E92FF", "#4079FF", "#2A5FE8"]
NIGHT = ["#070E24", "#0A1430", "#10224F", "#173584", "#2149B8", "#3573FF"]


def render(variant):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for device in prefs.devices:
            device.use = True
        scene.cycles.device = "GPU"
    except Exception:
        pass
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, WIDTH * 5 // 8
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    world = bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True

    day = variant == "day"
    colors = DAY if day else NIGHT
    for i, (y0, z0, amp, wave, phase, width, twist, twist_wave) in enumerate(RIBBONS):
        ribbon(f"ribbon{i}", angle=-24, y0=y0, z0=z0, amp=amp, wave=wave, phase=phase, width=width,
               twist=twist, twist_wave=twist_wave, color=hex_color(colors[i]), sheen=0.4 if day else 0.8)

    if day:
        backdrop(top=hex_color("#8FB4FF"), bottom=hex_color("#7FA8FF"))
        world.node_tree.nodes["Background"].inputs["Color"].default_value = hex_color("#EAF1FF")
        world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
        area("key", (-10, 9, 9), 18, 3000, (1, 1, 1))
        area("rim", (11, -8, 3), 16, 1200, (0.75, 0.88, 1))
    else:
        backdrop(top=hex_color("#05070F"), bottom=hex_color("#0B1430"))
        world.node_tree.nodes["Background"].inputs["Color"].default_value = hex_color("#05070F")
        world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.3
        area("key", (-10, 9, 9), 22, 1300, (0.7, 0.8, 1))
        area("rim", (11, -8, 3), 16, 2200, (0.35, 0.55, 1))

    cam_data = bpy.data.cameras.new("camera")
    cam_data.lens = 40
    cam_data.dof.use_dof = True
    cam_data.dof.focus_distance = 17
    cam_data.dof.aperture_fstop = 4
    cam = bpy.data.objects.new("camera", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = (1.1, -2, 17)
    cam.rotation_euler = (math.radians(8), 0, 0)
    scene.camera = cam

    scene.render.filepath = os.path.join(OUT, f"wallpaper-{variant}.png")
    bpy.ops.render.render(write_still=True)
    print("rendered", scene.render.filepath)


for variant in ("day", "night"):
    render(variant)
