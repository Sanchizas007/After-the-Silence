"""Bake original, orthographic 2D walking sprites with Blender 4.3.

Run inside Blender with --background --python tools/render_walk.py -- OUTPUT.
The output contains RGBA frames. Run pack_walk.py in regular Python with Pillow.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

TAU = math.tau
POSE_COUNTS = (32, 16, 16)
INTENSITIES = (1.0, .64, .31)
TURNS = {
    "north": (0, -1), "northeast": (1, -0.9), "southeast": (1, 0.9),
    "south": (0, 1), "southwest": (-1, 0.9), "northwest": (-1, -0.9),
}
PITCH = math.radians(39)
SCALE = 2.28
CENTER_Z = 0.86
STRIDE = 1.43
# Reserve time on both sides of contact where both boots touch the floor.
STANCE = 0.62


def smooth(t):
    return t * t * (3 - 2 * t)


def sample(t, keys):
    for index, (end, value) in enumerate(keys[1:], 1):
        if t <= end:
            begin, previous = keys[index - 1]
            return previous + (value - previous) * smooth((t - begin) / (end - begin))
    return keys[-1][1]


def color(hex_code):
    def linear(value):
        return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4
    return tuple(linear(int(hex_code[i:i + 2], 16) / 255) for i in (0, 2, 4)) + (1,)


def material(name, dark, light=None, detail=8, roughness=0.9):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color(dark)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color(dark)
    shader.inputs["Roughness"].default_value = roughness
    if not light:
        return mat
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = detail
    noise.inputs["Detail"].default_value = 3.0
    palette = nodes.new("ShaderNodeValToRGB")
    palette.color_ramp.elements[0].position = 0.16
    palette.color_ramp.elements[0].color = color(dark)
    palette.color_ramp.elements[1].position = 0.86
    palette.color_ramp.elements[1].color = color(light)
    links.new(noise.outputs["Fac"], palette.inputs[0])
    links.new(palette.outputs[0], shader.inputs["Base Color"])
    weave = nodes.new("ShaderNodeTexNoise")
    weave.inputs["Scale"].default_value = 94.0
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.26
    bump.inputs["Distance"].default_value = 0.022
    links.new(weave.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs[0], shader.inputs["Normal"])
    return mat


def mesh(name, vertices, faces, mat, parent=None):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj.parent = parent
    for face in data.polygons:
        face.use_smooth = True
    return obj


def empty(name, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    return obj


def ball(name, position, scale, mat, parent=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12)
    obj = bpy.context.object
    obj.name = name
    obj.parent = parent
    obj.location = position
    obj.scale = scale
    obj.data.materials.append(mat)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def lines(name, points, width, mat, parent):
    data = bpy.data.curves.new(name, "CURVE")
    data.dimensions = "3D"
    data.resolution_u = 3
    data.bevel_depth = width
    data.bevel_resolution = 2
    spline = data.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for point, coordinates in zip(spline.points, points):
        point.co = (*coordinates, 1)
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    data.materials.append(mat)
    return obj


def rings_mesh(name, rings, mat, parent, count=24, inward=False):
    faces = []
    for row in range(len(rings) - 1):
        for i in range(count):
            a = row * count + i
            b = row * count + (i + 1) % count
            faces.append((a, b, b + count, a + count))
    faces.extend([tuple(reversed(range(count))), tuple(range(count * (len(rings) - 1), count * len(rings)))])
    if inward:
        faces = [tuple(reversed(face)) for face in faces]
    return mesh(name, [point for ring in rings for point in ring], faces, mat, parent)


def coat_rings(profile):
    output = []
    for index, (z, width, depth, y) in enumerate(profile):
        ring = []
        for j in range(24):
            a = TAU * j / 24
            fold = 1.0 + 0.022 * math.cos(a * 7 + index * 0.82) + 0.014 * math.sin(a * 11 - index)
            ring.append((width * math.cos(a) * fold, y + depth * math.sin(a) * fold, z))
        output.append(ring)
    return output


def limb_rings(hip, knee, tip, profile):
    """Wrap one cloth mesh around each bending chain, including the joint."""
    incoming = (knee - hip).normalized()
    outgoing = (tip - knee).normalized()
    side = Vector((1.0, 0.0, 0.0))
    rings = []
    for index, (along, width, depth) in enumerate(profile):
        if along < 0:
            center = knee.lerp(hip, -along)
            tangent = incoming.lerp(outgoing, 0.5 * smooth(max(0.0, 1.0 + along * 4.0)))
        else:
            center = knee.lerp(tip, along)
            tangent = outgoing.lerp(incoming, 0.5 * smooth(max(0.0, 1.0 - along * 4.0)))
        forward = side.cross(tangent).normalized()
        lateral = tangent.cross(forward).normalized()
        points = []
        for j in range(16):
            a = TAU * j / 16
            wrinkle = 1.0 + (0.025 if index in (0, len(profile) - 1) else 0.052) * math.cos(a * 5 - index * 1.3)
            points.append(center + wrinkle * (width * math.cos(a) * lateral + depth * math.sin(a) * forward))
        rings.append(points)
    return rings


def remake(obj, rings):
    for index, point in enumerate(point for ring in rings for point in ring):
        obj.data.vertices[index].co = point
    obj.data.update()


def foot(phase, side, stride):
    """Return a boot center on the floor, heel/toe roll and ankle position."""
    ankle = Vector((0.0, -0.046, 0.105))
    if phase is None:
        return Vector((side * 0.115, 0.025 * side, 0.0)), 0.0, ankle
    half_stance = stride * STANCE / 2
    if phase < STANCE:
        pitch = math.radians(sample(phase, ((0, 14), (0.10, 0), (0.43, 0), (STANCE, -40))))
        pivot = -0.124 if pitch > 0 else 0.154
        # Keep the sole in contact, rotating around the heel first and the toe last.
        floor = Vector((side * 0.105, half_stance - phase * stride, 0.0))
        floor.y += pivot * (1.0 - math.cos(pitch))
        floor.z = -pivot * math.sin(pitch)
        return floor, pitch, ankle
    recovery = (phase - STANCE) / (1 - STANCE)
    y = sample(recovery, ((0, -half_stance + 0.036), (0.27, -half_stance * 0.75),
                          (0.70, half_stance * 0.57), (1, half_stance - 0.004)))
    z = sample(recovery, ((0, 0.099), (0.31, 0.196), (0.71, 0.126), (1, 0.030)))
    pitch = math.radians(sample(recovery, ((0, -40), (0.29, -23), (0.72, 5), (1, 14))))
    return Vector((side * (0.105 + 0.023 * math.sin(math.pi * recovery)), y, z)), pitch, ankle


def knee_between(hip, ankle, upper, lower):
    axis = ankle - hip
    distance = min(axis.length, upper + lower - 0.001)
    along = axis.normalized()
    bend = Vector((0, 1, 0)) - along * along.y
    projection = (distance * distance + upper * upper - lower * lower) / (2 * distance)
    flexion = math.sqrt(max(0, upper * upper - projection * projection))
    return hip + along * projection + bend.normalized() * flexion


class Walker:
    def __init__(self, iryna):
        self.root = empty("Iryna" if iryna else "Maxim")
        if iryna:
            self.root.scale = (0.91, 0.92, 0.94)
        self.upper = empty("Coat and gear", self.root)
        self.head = empty("Head", self.upper)
        coat = material("Waxed winter fabric", "263044" if iryna else "383c28", "565c66" if iryna else "666450", 9)
        seam = material("Jacket seams", "282f39" if iryna else "37392c", "52545a" if iryna else "5e5746", 6)
        trousers = material("Faded canvas", "39383b" if iryna else "343737", "666461" if iryna else "686763", 11)
        backpack = material("Rucksack", "363a3b" if iryna else "49332a", "625c56" if iryna else "825b48", 11)
        webbing = material("Rucksack webbing", "2c3030" if iryna else "4c4030", "554f47" if iryna else "786e54")
        leather = material("Winter boot leather", "3f2d22", "76604d", 8)
        rubber = material("Rubber soles", "282525", "4a4340", 6)
        glove = material("Knit gloves", "393333", "6c5b50", 12)
        skin = material("Complexion", "9a6450", "c89979", 6)
        hair = material("Hair", "73502b" if iryna else "282421", "b48349" if iryna else "59483b", 18)

        torso = [(-0.08, .184, .12, .01), (-.055, .205, .129, .006),
                 (.035, .207, .14, .008), (.15, .205, .143, .006),
                 (.28, .224, .147, .003), (.38, .229, .135, .0),
                 (.441, .181, .113, .0), (.47, .096, .089, -.006)]
        if iryna:
            torso = [(z, w * .92, d * .94, y) for z, w, d, y in torso]
        rings_mesh("Continuous winter coat", coat_rings(torso), coat, self.upper)
        rings_mesh("Stitched jacket hem", coat_rings([(-.054,.207,.132,.006),(-.035,.208,.134,.005)]), seam, self.upper)
        lines("Front zip", [(.0,.135,-.039),(.0,.150,.11),(.0,.153,.24),(.0,.145,.34),(.0,.138,.42)], .005, seam, self.upper)
        for side in (-1, 1):
            ball("Cargo coat pocket", (side * .113, .127, .101), (.074,.032,.065), coat, self.upper)
            lines("Pocket flap", [(side*.048,.148,.137),(side*.12,.157,.15),(side*.169,.135,.142)], .006, seam, self.upper)
            lines("Shoulder straps", [(side*.144,-.17,.295),(side*.145,-.092,.414),(side*.137,.027,.447),
                 (side*.133,.128,.382),(side*.126,.142,.257),(side*.151,.107,.059)], .015, webbing, self.upper)
        ball("Folded hood", (0,-.074,.437), (.157,.123,.075), coat, self.upper)
        ball("Raised collar", (0,.0,.458), (.112,.103,.064), seam, self.upper)

        ball("Backpack body", (0,-.178,.23), (.168,.117,.214), backpack, self.upper)
        ball("Backpack lower pocket", (0,-.269,.151), (.124,.048,.083), backpack, self.upper)
        lines("Backpack pocket zip", [(-.114,-.284,.164),(-.07,-.31,.176),(0,-.32,.181),(.07,-.31,.176),(.114,-.284,.164)], .0055, webbing, self.upper)
        lines("Backpack flap", [(-.15,-.225,.283),(-.105,-.274,.304),(0,-.289,.319),(.105,-.274,.304),(.15,-.225,.283)], .008, webbing, self.upper)
        for side in (-1, 1):
            lines("Packed shoulder strap", [(side*.104,-.258,.327),(side*.102,-.29,.25),(side*.101,-.293,.181),(side*.11,-.258,.098)], .01, webbing, self.upper)
            ball("Strap buckle", (side*.095,-.308,.176), (.019,.008,.012), seam, self.upper)
        self.head.location = (0, .012, .562)
        ball("Neck scarf", (0,.003,-.094), (.082,.075,.072), seam, self.head)
        ball("Head", (0,.006,.032), (.091,.087,.114), skin, self.head)
        ball("Jaw", (0,.032,-.031), (.073,.075,.066), skin, self.head)
        ball("Nose", (0,.089,.006), (.023,.034,.027), skin, self.head)
        for side in (-1, 1):
            ball("Ear", (side*.084,.006,.013), (.011,.018,.027), skin, self.head)
            lines("Brow", [(side*.018,.084,.036),(side*.039,.085,.039),(side*.061,.076,.036)], .0055, hair, self.head)
        if iryna:
            cap = material("Ochre watch cap", "9a632c", "c3994b", 16)
            ball("Knit cap", (0,-.007,.093), (.106,.103,.079), cap, self.head)
            rings_mesh("Ribbed cuff", coat_rings([(.060,.105,.103,-.004),(.085,.106,.105,-.006)]), cap, self.head)
            for index in range(9):
                z = -.028 - index * .036
                t = index / 8
                ball("Braided hair", (.092 + .046 * math.sin(t * math.pi * .9), -.02 + .172 * t,
                    z), (.024 - .012 * t,.019 - .008 * t,.028), hair, self.head)
            ball("Braid tie", (.113,.153,-.32), (.015,.013,.02), seam, self.head)
        else:
            ball("Short dark hair", (0,-.016,.097), (.097,.095,.072), hair, self.head)
            ball("Close-cropped sides", (0,-.033,.054), (.091,.067,.08), hair, self.head)
            beard = material("Stubble", "48342a", "745542", 20)
            ball("Beard and chin", (0,.059,-.049), (.06,.047,.046), beard, self.head)
        self.footwear = []
        self.pants = []
        self.sleeves = []
        self.hands = []
        self.leg_profile = [(-1,.106,.118),(-.78,.103,.109),(-.51,.092,.102),(-.28,.08,.08),
                            (-.13,.078,.073),(0,.073,.076),(.17,.071,.068),(.39,.068,.077),
                            (.63,.058,.06),(.87,.054,.052),(1,.051,.052)]
        self.arm_profile = [(-1,.077,.086),(-.82,.080,.085),(-.56,.073,.076),(-.3,.065,.068),
                            (-.12,.056,.063),(0,.056,.059),(.2,.062,.063),(.47,.058,.055),
                            (.73,.049,.049),(.86,.043,.043),(1,.044,.044)]
        for side in (-1, 1):
            boot = empty("Boot pivot", self.root)
            # Flatten the sole and toe profile by lofting around the long axis.
            sole_profile = [(.012,.051,.139,.016),(.023,.061,.153,.012),(.038,.062,.152,.013),(.047,.056,.144,.016)]
            rings_mesh("Layered rubber sole", coat_rings(sole_profile), rubber, boot)
            leather_profile = [(.041,.056,.145,.012),(.065,.057,.141,.014),(.090,.053,.124,.006),
                               (.115,.051,.083,-.031),(.151,.051,.070,-.047),(.17,.047,.060,-.049)]
            rings_mesh("Shaped winter boots", coat_rings(leather_profile), leather, boot)
            for index in range(3):
                y = .016 + index * .026
                z = .122 - .011 * index
                lines("Laces", [(-.028,y,z-.009),(0,y+.006,z),(.028,y,z-.009)], .0028, webbing, boot)
            self.footwear.append(boot)
            initial = (Vector((0,0,1)), Vector((0,0,.55)), Vector((0,0,.12)))
            self.pants.append(rings_mesh("Continuous trouser leg", limb_rings(*initial, self.leg_profile),
                                        trousers, self.root, 16, inward=True))
            self.sleeves.append(rings_mesh("Continuous sleeve", limb_rings(*initial, self.arm_profile),
                                          coat, self.upper, 16, inward=True))
            self.hands.append(ball("Gloved hand", (0,0,0), (.042,.035,.063), glove, self.upper))
        self.stride = STRIDE if not iryna else STRIDE * .91

    def pose(self, phase, strength=1.0):
        traveling = phase is not None
        twice = phase * TAU * 2 if traveling else 0
        # Drop into the loaded leg just after heel strike, rise over it at mid-stance.
        height = .947 - strength * (.036 + .036 * math.cos(twice - .68)) if traveling else .947
        sway = -.026 * strength * math.sin(phase * TAU + .27) if traveling else 0
        yaw = .058 * strength * math.cos(phase * TAU) if traveling else 0
        self.upper.location = (sway, .0, height)
        self.upper.rotation_euler = (-.013 - .037 * strength if traveling else -.013,
                                     .021 * strength * math.sin(phase * TAU) if traveling else 0, -yaw)
        self.head.rotation_euler = (.048, 0, yaw * .72)

        for index, side in enumerate((-1, 1)):
            offset = (phase + index * .5) % 1 if traveling else None
            floor, pitch, ankle = foot(offset, side, self.stride)
            if traveling:
                rest, _, _ = foot(None, side, self.stride)
                floor = rest.lerp(floor, strength)
                pitch *= strength
            boot = self.footwear[index]
            boot.location = floor
            boot.rotation_euler = (pitch, 0, -side * .045)
            ankle.rotate(boot.rotation_euler)
            ankle += floor
            hip = Vector((sway + side * .103, side * yaw * .8, height - .015))
            knee = knee_between(hip, ankle, .427, .414)
            remake(self.pants[index], limb_rings(hip, knee, ankle, self.leg_profile))
            arm = strength * math.cos(TAU * offset - .16) if traveling else 0
            shoulder = Vector((side * .199, -.002, .382))
            swing = .32 * arm
            elbow_bend = .13 + .12 * strength + .12 * arm if traveling else .13
            elbow = shoulder + Vector((side * .075, -.31 * math.sin(swing), -.31 * math.cos(swing)))
            wrist = elbow + Vector((-side * .017, .263 * math.sin(elbow_bend - swing),
                                    -.263 * math.cos(elbow_bend - swing)))
            remake(self.sleeves[index], limb_rings(shoulder, elbow, wrist, self.arm_profile))
            self.hands[index].location = wrist.lerp(elbow, -.14)
            self.hands[index].rotation_euler.x = elbow_bend - swing


def configure(resolution):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.max_bounces = 3
    scene.cycles.seed = 17
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 3
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 12
    scene.render.resolution_x = scene.render.resolution_y = resolution
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.world.color = (.30, .30, .30)
    for name, position, energy, size in (("Soft key", (-3,-2,5), 610, 5),
                                          ("Soft fill", (2,4,5), 405, 6)):
        bpy.ops.object.light_add(type="AREA", location=position)
        lamp = bpy.context.object
        lamp.name = name
        lamp.data.energy = energy
        lamp.data.size = size
        lamp.rotation_euler = (Vector((0,0,.9)) - lamp.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add()
    camera = bpy.context.object
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = SCALE
    scene.camera = camera
    return scene, camera


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    destination = args[0]
    quick = "--sample" in args
    subset = os.environ.get("WALK_DIRECTION")
    scene, camera = configure(144 if not quick else 180)
    for iryna in (False, True):
        walker = Walker(iryna)
        name = "iryna" if iryna else "maxim"
        for label, (x, y) in TURNS.items():
            if (subset and subset != label) or (quick and label != "southwest"):
                continue
            direction = Vector((x, y, 0)).normalized()
            target = Vector((0, 0, CENTER_Z))
            camera.location = target + 5 * Vector((direction.x * math.cos(PITCH),
                                                   direction.y * math.cos(PITCH), math.sin(PITCH)))
            camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
            path = os.path.join(destination, label)
            os.makedirs(path, exist_ok=True)
            poses = [(f"{level}-{frame:02}", frame / count, strength)
                     for level, (count, strength) in enumerate(zip(POSE_COUNTS, INTENSITIES))
                     for frame in range(0, count, 4 if quick else 1) if not quick or level == 0]
            poses.append(("idle", None, 0.0))
            for suffix, phase, strength in poses:
                file = os.path.join(path, f"{name}-{suffix}.png")
                if os.path.exists(file):
                    continue
                walker.pose(phase, strength)
                scene.render.filepath = file
                bpy.ops.render.render(write_still=True)
        for child in walker.root.children_recursive:
            bpy.data.objects.remove(child, do_unlink=True)
        bpy.data.objects.remove(walker.root, do_unlink=True)


if __name__ == "__main__":
    main()
