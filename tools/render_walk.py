"""Bake original, orthographic 2D walking sprites with Blender 4.3.

Run inside Blender with --background --python tools/render_walk.py -- OUTPUT.
The output contains RGBA frames. Run pack_walk.py in regular Python with Pillow.
"""
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector

TAU = math.tau
RENDER_SIZE = 192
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
PELVIS_HEIGHT = .865
THIGH_LENGTH = .405
SHIN_LENGTH = .384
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


def texture_sample(nodes, links, image, uv, size, origin):
    shift = nodes.new("ShaderNodeVectorMath")
    shift.operation = "MULTIPLY_ADD"
    shift.inputs[1].default_value = (*size, 1)
    shift.inputs[2].default_value = (*origin, 0)
    links.new(uv, shift.inputs[0])
    painted = nodes.new("ShaderNodeTexImage")
    painted.image = bpy.data.images[image]
    links.new(shift.outputs[0], painted.inputs["Vector"])
    return painted.outputs["Color"]


def mix_paint(nodes, links, substrate, paint, amount):
    mix = nodes.new("ShaderNodeMixRGB")
    mix.inputs[0].default_value = amount
    links.new(substrate, mix.inputs[1])
    links.new(paint, mix.inputs[2])
    return mix.outputs[0]


def material(name, dark, light=None, detail=8, swatch=None, cloth=False, fold=None):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color(dark)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color(dark)
    shader.inputs["Roughness"].default_value = 0.92
    shader.inputs["Specular IOR Level"].default_value = 0.21
    if not light:
        return mat
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    coordinates = nodes.new("ShaderNodeTexCoord")
    uv = coordinates.outputs["UV" if cloth or swatch is not None else "Generated"]
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = detail
    noise.inputs["Detail"].default_value = 3.0
    links.new(uv, noise.inputs["Vector"])
    palette = nodes.new("ShaderNodeValToRGB")
    palette.color_ramp.elements[0].position = 0.16
    palette.color_ramp.elements[0].color = color(dark)
    palette.color_ramp.elements[1].position = 0.86
    palette.color_ramp.elements[1].color = color(light)
    links.new(noise.outputs["Fac"], palette.inputs[0])
    pigment = palette.outputs[0]
    folds = None
    if swatch is not None:
        # UVs are stored on the cloth, so the paint travels with bending sleeves.
        canvas = texture_sample(nodes, links, "Painted winter cloth", uv, (.42, .42), swatch)
        pigment = mix_paint(nodes, links, pigment, canvas, .62)
    if fold is not None:
        column, row, opacity = fold
        fold_uv = uv
        if row == 0:
            panel = nodes.new("ShaderNodeUVMap")
            panel.uv_map = "Rucksack panel"
            fold_uv = panel.outputs["UV"]
        folds = texture_sample(nodes, links, "Painted folds from outfit reference", fold_uv,
                               (.308, .47), (column / 3 + .012, row / 2 + .015))
        pigment = mix_paint(nodes, links, pigment, folds, opacity)
    links.new(pigment, shader.inputs["Base Color"])
    weave = nodes.new("ShaderNodeTexNoise")
    weave.inputs["Scale"].default_value = 54 if cloth else 94
    links.new(uv, weave.inputs["Vector"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.36 if cloth else 0.22
    bump.inputs["Distance"].default_value = 0.013
    links.new(weave.outputs["Fac"], bump.inputs["Height"])
    if folds is not None:
        relief = nodes.new("ShaderNodeBump")
        relief.inputs["Strength"].default_value = .31
        relief.inputs["Distance"].default_value = .024
        links.new(folds, relief.inputs["Height"])
        links.new(relief.outputs["Normal"], bump.inputs["Normal"])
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


def rings_mesh(name, rings, mat, parent, count=24, inward=False, pack_panel=False):
    faces = []
    for row in range(len(rings) - 1):
        for i in range(count):
            a = row * count + i
            b = row * count + (i + 1) % count
            faces.append((a, b, b + count, a + count))
    faces.extend([tuple(reversed(range(count))), tuple(range(count * (len(rings) - 1), count * len(rings)))])
    if inward:
        faces = [tuple(reversed(face)) for face in faces]
    obj = mesh(name, [point for ring in rings for point in ring], faces, mat, parent)
    uv_map = obj.data.uv_layers.new(name="Cloth surface")
    panel_map = obj.data.uv_layers.new(name="Rucksack panel") if pack_panel else None
    obj.data.uv_layers.active = uv_map
    for face in obj.data.polygons:
        columns = [index % count for index in face.vertices]
        wraps = len(columns) == 4 and 0 in columns and count - 1 in columns
        for loop in face.loop_indices:
            row, column = divmod(obj.data.loops[loop].vertex_index, count)
            u = 1.0 if wraps and column == 0 else column / count
            uv_map.data[loop].uv = (u, row / (len(rings) - 1))
            if panel_map:
                x, _, z = rings[row][column]
                panel_map.data[loop].uv = (max(0, min(1, .5 + x / .32)),
                                           max(0, min(1, (z + .013) / .396)))
    return obj


def coat_rings(profile, roundness=1.0):
    output = []
    for index, (z, width, depth, y) in enumerate(profile):
        ring = []
        for j in range(24):
            a = TAU * j / 24
            fold = 1.0 + 0.022 * math.cos(a * 7 + index * 0.82) + 0.014 * math.sin(a * 11 - index)
            x, front = math.cos(a), math.sin(a)
            ring.append((width * math.copysign(abs(x) ** roundness, x) * fold,
                         y + depth * math.copysign(abs(front) ** roundness, front) * fold, z))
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
            wrinkle = 1.0 + (0.025 if index in (0, len(profile) - 1) else 0.072) * math.cos(a * 5 - index * 1.3)
            wrinkle += 0.035 * math.sin(3 * a + index * 2.4)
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
        # This is the clothing silhouette in the approved top-down artwork.
        # Keep the boots in root space so this fit does not scale their stride.
        self.upper.scale = (1.27 if iryna else 1.23, 1.12, 1.24)
        self.head = empty("Head", self.upper)
        self.head.scale = (1.05, 1.12, 1.03)
        coat = material("Weathered winter canvas", "344054" if iryna else "414431",
                        "62728a" if iryna else "7a7758", 7,
                        swatch=(.54, .54) if iryna else (.04, .54), cloth=True,
                        fold=(int(iryna), 1, .55))
        seam = material("Weathered bindings", "283140" if iryna else "343729", "535867" if iryna else "625b42", 6)
        trousers = material("Faded canvas", "343538", "74706a", 7, cloth=True, fold=(2, 1, .73))
        backpack = material("Rucksack canvas", "414144" if iryna else "5b3625",
                            "79776f" if iryna else "a4694c", 8,
                            swatch=(.54, .04) if iryna else (.04, .04), cloth=True,
                            fold=(int(iryna), 0, .59))
        webbing = material("Rucksack webbing", "3e3c3a" if iryna else "52382c",
                           "7a7569" if iryna else "856755")
        fasteners = material("Oxidized fasteners", "4f4841", "92836c", 10)
        leather = material("Winter boot leather", "433228", "826752", 8)
        rubber = material("Rubber soles", "282525", "4a4340", 6)
        skin = material("Complexion", "91624f", "bd967a", 7)
        hair = material("Hair", "80603a" if iryna else "2e2722", "cb9e62" if iryna else "665344", 15)

        torso = [(-.136, .176, .121, .012), (-.104, .204, .131, .006),
                 (-.06, .213, .136, .009), (.02, .215, .147, .005),
                 (.104, .207, .141, .007), (.158, .212, .146, .006),
                 (.24, .221, .153, .006), (.31, .234, .151, .003),
                 (.382, .231, .142, .0), (.432, .193, .118, -.007),
                 (.47, .096, .089, -.006)]
        width = .92 if iryna else 1.0
        depth = .94 if iryna else 1.0
        torso = [(z, w * width, d * depth, y) for z, w, d, y in torso]
        rings_mesh("Continuous winter coat", coat_rings(torso), coat, self.upper)
        rings_mesh("Stitched jacket hem", coat_rings([(-.118, .192 * width, .129 * depth, .008),
                                                      (-.101, .207 * width, .135 * depth, .008)]), seam, self.upper)
        lines("Recessed zipper", [(0, .134 * depth, -.108), (0, .153 * depth, .012),
                                  (0, .154 * depth, .163), (0, .162 * depth, .259),
                                  (0, .158 * depth, .339), (0, .137 * depth, .421)], .008, seam, self.upper)
        lines("Metal zip pull", [(.004, .15 * depth, .360), (.006, .157 * depth, .332)], .005, fasteners, self.upper)
        rings_mesh("Waist webbing", coat_rings([(.069, .214 * width, .151 * depth, .005),
                                                (.093, .216 * width, .153 * depth, .005)]), webbing, self.upper)
        ball("Waist buckle", (.006, .158 * depth, .081), (.023, .008, .014), fasteners, self.upper)
        for side in (-1, 1):
            pocket = [(-.101, .053, .019, .128 * depth), (-.079, .067, .036, .130 * depth),
                      (-.036, .068, .034, .133 * depth), (.021, .061, .027, .131 * depth)]
            rings_mesh("Pleated lower coat pocket", coat_rings(pocket, roundness=.64), coat,
                       self.upper).location.x = side * .114 * width
            lines("Chest pocket flap", [(side * .044, .156 * depth, .293),
                                        (side * .102, .158 * depth, .267),
                                        (side * .172, .119 * depth, .256)], .008, seam, self.upper)
            lines("Lower pocket flap", [(side * .048, .156 * depth, .019),
                                        (side * .12, .164 * depth, .020),
                                        (side * .176, .137 * depth, .006)], .007, seam, self.upper)
            lines("Shoulder straps", [(side * .144, -.200, .284), (side * .153, -.103, .401),
                                      (side * .142, .003, .452), (side * .147, .104, .403),
                                      (side * .145, .134, .295), (side * .148, .130, .174)], .021, webbing, self.upper)
        hood = [(.333, .091, .087, -.079), (.369, .139, .110, -.083),
                (.410, .157, .118, -.073), (.450, .148, .112, -.055),
                (.478, .122, .104, -.026), (.493, .096, .094, -.015)]
        rings_mesh("Folded lined hood", coat_rings(hood), coat, self.upper)
        lines("Hood fold", [(-.137, -.126, .440), (-.089, -.175, .416),
                            (0, -.19, .405), (.089, -.175, .416), (.137, -.126, .440)], .008, seam, self.upper)
        ball("Dark inner collar", (0, .012, .465), (.105, .095, .056), seam, self.upper)

        pack = [(-.027, .110, .062, -.172), (-.003, .145, .091, -.188),
                (.055, .170, .113, -.196), (.149, .177, .119, -.204),
                (.247, .175, .119, -.199), (.332, .160, .106, -.187),
                (.377, .132, .086, -.172), (.391, .092, .057, -.159)]
        rings_mesh("Rucksack with flat panels", coat_rings(pack, roundness=.57), backpack,
                   self.upper, pack_panel=True)
        pouch = [(.027, .096, .022, -.305), (.048, .126, .040, -.311),
                 (.102, .132, .045, -.313), (.161, .130, .041, -.313),
                 (.193, .099, .027, -.309)]
        rings_mesh("Rucksack exterior pouch", coat_rings(pouch, roundness=.62), backpack,
                   self.upper, pack_panel=True)
        lines("Pouch zipper", [(-.112, -.339, .155), (-.07, -.353, .175),
                               (0, -.357, .18), (.07, -.353, .175), (.112, -.339, .155)], .006, webbing, self.upper)
        lines("Rucksack top flap seam", [(-.152, -.246, .301), (-.100, -.293, .326),
                                         (0, -.301, .341), (.106, -.294, .329), (.155, -.248, .302)], .008, webbing, self.upper)
        if iryna:
            lines("Medical pack side zip", [(.142, -.297, .073), (.157, -.298, .156),
                                            (.156, -.294, .242), (.134, -.278, .306)], .006, fasteners, self.upper)
            lines("Worn blank patch", [(-.040, -.327, .234), (.036, -.327, .234)], .011, seam, self.upper)
        else:
            lines("Top carrying loop", [(-.041, -.18, .364), (-.029, -.18, .402),
                                       (.030, -.18, .402), (.042, -.18, .366)], .010, webbing, self.upper)
        for side in (-1, 1):
            lines("Rucksack compression straps", [(side * .120, -.283, .335), (side * .124, -.310, .268),
                  (side * .117, -.328, .199), (side * .116, -.351, .134),
                  (side * .115, -.339, .063)], .012 if iryna else .014, webbing, self.upper)
            ball("Strap buckle", (side * .116, -.356, .145), (.014, .008, .015), fasteners, self.upper)
        self.head.location = (0, .022, .548)
        ball("Neck scarf", (0,.003,-.094), (.082,.075,.072), seam, self.head)
        ball("Head", (0,.006,.032), (.091,.087,.114), skin, self.head)
        ball("Jaw", (0,.032,-.031), (.073,.075,.066), skin, self.head)
        ball("Nose", (0, .090, .005), (.020, .028, .028), skin, self.head)
        for side in (-1, 1):
            ball("Ear", (side*.084,.006,.013), (.011,.018,.027), skin, self.head)
            lines("Brow", [(side*.018,.084,.036),(side*.039,.085,.039),(side*.061,.076,.036)], .0055, hair, self.head)
            lines("Eye crease", [(side * .020, .094, .020), (side * .038, .093, .023),
                                 (side * .054, .087, .019)], .0035, seam, self.head)
        if iryna:
            cap = material("Ochre wool", "865d29", "ba8d46", 13)
            knit = material("Raised wool knit", "987139", "c29a58", 19)
            ball("Wool watch cap", (0, -.008, .099), (.108, .105, .083), cap, self.head)
            rings_mesh("Folded wool brim", coat_rings([(.061, .105, .100, -.004), (.068, .110, .106, -.006),
                        (.101, .109, .105, -.007), (.112, .104, .103, -.008)]), cap, self.head)
            for row in range(20):
                angle = TAU * row / 20
                points = [(radius * math.cos(angle), -.007 + radius * math.sin(angle) * .96, height)
                          for radius, height in ((.105, .067), (.110, .084), (.109, .099), (.103, .110))]
                lines("Wool brim rib", points, .0028, knit, self.head)
            for strand in range(3):
                points = []
                for index in range(25):
                    t = index / 24
                    twist = TAU * (3.8 * t + strand / 3)
                    x = .079 + .055 * math.sin(t * math.pi * .87) + .011 * math.cos(twist)
                    y = -.036 + .206 * t + .011 * math.sin(twist)
                    points.append((x, y, -.016 - .306 * t))
                lines("Interlaced blond braid", points, .012, hair, self.head)
            ball("Braid tie", (.102, .170, -.324), (.018, .015, .009), seam, self.head)
            ball("Braid ends", (.103, .175, -.344), (.015, .014, .026), hair, self.head)
        else:
            ball("Short dark hair", (0, -.016, .097), (.099, .098, .071), hair, self.head)
            for row, factor in enumerate((1, .82, .57, .27)):
                for tuft in range(9):
                    angle = TAU * tuft / 9 + row * .35
                    x = .093 * factor * math.cos(angle)
                    y = -.017 + .092 * factor * math.sin(angle)
                    z = .099 + .071 * math.sqrt(1 - factor * factor) + .007
                    lock = ball("Short hair lock", (x, y, z), (.024, .018, .012), hair, self.head)
                    lock.rotation_euler.z = angle + .50
            ball("Close-cropped sides", (0, -.033, .054), (.091, .067, .080), hair, self.head)
            beard = material("Stubble", "48342a", "745542", 20)
            ball("Beard and chin", (0, .058, -.049), (.066, .048, .038), beard, self.head)
        self.footwear = []
        self.pants = []
        self.sleeves = []
        self.hands = []
        self.leg_profile = [(-1,.120,.128),(-.78,.123,.123),(-.51,.115,.115),(-.28,.100,.091),
                            (-.13,.092,.088),(0,.089,.087),(.17,.085,.080),(.39,.080,.084),
                            (.63,.071,.070),(.87,.063,.062),(1,.056,.056)]
        self.arm_profile = [(-1,.066,.079),(-.82,.086,.093),(-.56,.081,.086),(-.3,.074,.074),
                            (-.12,.063,.067),(0,.060,.063),(.2,.063,.068),(.47,.061,.061),
                            (.73,.055,.052),(.86,.048,.048),(1,.046,.047)]
        for side in (-1, 1):
            boot = empty("Boot pivot", self.root)
            boot.scale.x = 1.14
            # Flatten the sole and toe profile by lofting around the long axis.
            sole_profile = [(.012,.051,.139,.016),(.023,.061,.153,.012),(.038,.062,.152,.013),(.047,.056,.144,.016)]
            rings_mesh("Layered rubber sole", coat_rings(sole_profile), rubber, boot)
            leather_profile = [(.041,.056,.145,.012),(.065,.057,.141,.014),(.090,.053,.124,.006),
                               (.115,.051,.083,-.031),(.151,.051,.070,-.047),(.17,.047,.060,-.049)]
            rings_mesh("Shaped winter boots", coat_rings(leather_profile), leather, boot)
            for index in range(3):
                y = .016 + index * .026
                z = .122 - .011 * index
                lines("Laces", [(-.028,y,z-.009),(0,y+.006,z),(.028,y,z-.009)], .0035, fasteners, boot)
            lines("Boot toe seam", [(-.046, .097, .068), (-.027, .111, .084), (0, .116, .090),
                                    (.027, .111, .084), (.046, .097, .068)], .004, rubber, boot)
            self.footwear.append(boot)
            initial = (Vector((0,0,1)), Vector((0,0,.55)), Vector((0,0,.12)))
            self.pants.append(rings_mesh("Continuous trouser leg", limb_rings(*initial, self.leg_profile),
                                        trousers, self.root, 16, inward=True))
            self.sleeves.append(rings_mesh("Continuous sleeve", limb_rings(*initial, self.arm_profile),
                                          coat, self.upper, 16, inward=True))
            hand = empty("Hand", self.upper)
            ball("Palm and curled fingers", (0, 0, -.011), (.037, .028, .054), skin, hand)
            ball("Thumb", (-side * .025, .017, -.004), (.016, .021, .034), skin, hand)
            self.hands.append(hand)
        self.stride = STRIDE if not iryna else STRIDE * .91

    def pose(self, phase, strength=1.0):
        traveling = phase is not None
        twice = phase * TAU * 2 if traveling else 0
        # Drop into the loaded leg just after heel strike, rise over it at mid-stance.
        height = PELVIS_HEIGHT
        if traveling:
            height -= strength * (.036 + .036 * math.cos(twice - .68))
        sway = -.026 * strength * math.sin(phase * TAU + .27) if traveling else 0
        yaw = .058 * strength * math.cos(phase * TAU) if traveling else 0
        self.upper.location = (sway, .0, height)
        self.upper.rotation_euler = (-.013 - .037 * strength if traveling else -.013,
                                     .021 * strength * math.sin(phase * TAU) if traveling else 0, -yaw)
        self.head.rotation_euler = (-.115, 0, yaw * .72)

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
            knee = knee_between(hip, ankle, THIGH_LENGTH, SHIN_LENGTH)
            remake(self.pants[index], limb_rings(hip, knee, ankle, self.leg_profile))
            arm = strength * math.cos(TAU * offset - .16) if traveling else 0
            shoulder = Vector((side * .199, -.002, .382))
            swing = .32 * arm
            elbow_bend = .13 + .12 * strength + .12 * arm if traveling else .13
            elbow = shoulder + Vector((side * .063, -.259 * math.sin(swing), -.259 * math.cos(swing)))
            wrist = elbow + Vector((-side * .014, .220 * math.sin(elbow_bend - swing),
                                    -.220 * math.cos(elbow_bend - swing)))
            remake(self.sleeves[index], limb_rings(shoulder, elbow, wrist, self.arm_profile))
            self.hands[index].location = wrist.lerp(elbow, -.14)
            self.hands[index].rotation_euler.x = elbow_bend - swing


def configure(resolution):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = False
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.max_bounces = 3
    scene.cycles.seed = 17
    scene.cycles.filter_width = 1.10
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 3
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 12
    scene.render.resolution_x = scene.render.resolution_y = resolution
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes.get("Background")
    sky.inputs["Color"].default_value = (.14, .14, .14, 1)
    sky.inputs["Strength"].default_value = .66
    for name, position, energy, size in (("Soft key", (-3,-2,5), 680, 4.2),
                                          ("Soft fill", (2,4,5), 440, 6)):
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
    scene, camera = configure(RENDER_SIZE if not quick else 240)
    materials = Path(__file__).resolve().parent / "character_art"
    bpy.data.images.load(str(materials / "winter_canvas.webp")).name = "Painted winter cloth"
    bpy.data.images.load(str(materials / "painted_folds.webp")).name = "Painted folds from outfit reference"
    for iryna in (False, True):
        walker = Walker(iryna)
        name = "iryna" if iryna else "maxim"
        for label, (x, y) in TURNS.items():
            if subset and subset != label:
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
