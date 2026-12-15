"""Bake original, orthographic 2D walking sprites with Blender 4.3.

Run inside Blender with --background --python tools/render_walk.py -- OUTPUT.
The output contains RGBA frames and joint positions. Pack with tools/pack_walk.gd in Godot.
"""
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Vector

TAU = math.tau
RENDER_SIZE = 448
POSE_COUNTS = (32, 16, 16)
INTENSITIES = (1.0, .64, .31)
TURNS = {
    "north": (0, -1), "northeast": (1, -0.9), "east": (1, 0), "southeast": (1, 0.9),
    "south": (0, 1), "southwest": (-1, 0.9), "west": (-1, 0), "northwest": (-1, -0.9),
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


def material(name, dark, light=None, detail=8, panel=None, coverage=.88):
    """Sample the painted textile grid in cloth coordinates, not camera space."""
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color(dark)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color(dark)
    shader.inputs["Roughness"].default_value = .93
    shader.inputs["Specular IOR Level"].default_value = .15
    if not light:
        return mat
    coordinates = nodes.new("ShaderNodeTexCoord")
    uv = coordinates.outputs["UV" if panel is not None else "Generated"]
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = detail
    noise.inputs["Detail"].default_value = 3.0
    links.new(uv, noise.inputs["Vector"])
    palette = nodes.new("ShaderNodeValToRGB")
    palette.color_ramp.elements[0].position = .22
    palette.color_ramp.elements[0].color = color(dark)
    palette.color_ramp.elements[1].position = .78
    palette.color_ramp.elements[1].color = color(light)
    links.new(noise.outputs["Fac"], palette.inputs[0])
    pigment = palette.outputs[0]
    if panel is not None:
        row, column = divmod(panel, 3)
        paint = texture_sample(nodes, links, "Shelter textiles", uv, (.318, .318),
                               (column / 3 + .008, (2 - row) / 3 + .008))
        pigment = mix_paint(nodes, links, pigment, paint, coverage)
    links.new(pigment, shader.inputs["Base Color"])
    # A diffuse fill keeps folds readable when the moving arms block the key.
    links.new(pigment, shader.inputs["Emission Color"])
    shader.inputs["Emission Strength"].default_value = .10
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .24
    bump.inputs["Distance"].default_value = .017
    links.new(pigment if panel is not None else noise.outputs["Fac"], bump.inputs["Height"])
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


def rings_mesh(name, rings, mat, parent, count=24, inward=False, panel_bounds=None):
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
    for face in obj.data.polygons:
        for loop in face.loop_indices:
            row, column = divmod(obj.data.loops[loop].vertex_index, count)
            x, _, z = rings[row][column]
            if panel_bounds:
                width, low, high = panel_bounds
                u, v = .5 + x / width, (z - low) / (high - low)
            else:
                # Two continuous sides of the garment meet at the underarm.
                u = abs(1 - 2 * column / count)
                v = row / (len(rings) - 1)
                if inward:
                    v = 1 - v
            uv_map.data[loop].uv = (max(0, min(1, u)), max(0, min(1, v)))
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
        # The gait is in metres. Only the cuts of the clothes change between
        # actors. The boot pivots stay on the original heel/toe trajectories.
        self.upper.scale = (.99 if iryna else 1.01, 1.02, 1.24)
        self.head = empty("Head", self.upper)
        self.head.scale = (1.0, 1.0, .83)
        self.head.location = (0, .048, .608)
        column = int(iryna)
        base = ("202b40", "56677f") if iryna else ("242a1d", "606247")
        coat = material("Parka front", *base, panel=column)
        sleeve = material("Waxed sleeve", *base, panel=3 + column)
        seam = material("Cord binding", "1b2029" if iryna else "23241f", "48453e")
        lining = material("Heavy lining", "1a1c22", "37373a")
        trousers = material("Canvas trousers", "292728", "67635c", panel=2)
        backpack = material("Day pack", "343541" if iryna else "632d21",
                            "777980" if iryna else "ad533b", panel=6 + column, coverage=.95)
        webbing = material("Woven binding", "252126" if iryna else "3b2319",
                           "595659" if iryna else "774e39", 12)
        fasteners = material("Burnished brass", "544435", "b79a6f", 7)
        leather = material("Scuffed leather", "34251f", "776049", panel=8, coverage=.75)
        rubber = material("Sole", "1a1b1c", "383332", 5)
        skin = material("Wind chapped skin", "916352" if iryna else "784939",
                        "dab29a" if iryna else "c69570", 6)
        hair = material("Wheat" if iryna else "Walnut", "684a32" if iryna else "191613",
                        "cd9c5f" if iryna else "48362d", 16)
        width = .93 if iryna else 1
        torso = [(-.157 if iryna else -.13, .209, .14, .0), (-.10, .22, .149, .005),
                 (-.041, .218, .150, .01), (.042, .207, .144, .005),
                 (.111, .19 if iryna else .205, .143, .006), (.137, .198, .138, .008),
                 (.19, .214, .145, .01), (.27, .23, .156, .014),
                 (.357, .229, .146, .004), (.394, .222, .127, .002),
                 (.442, .17, .106, -.01), (.471, .111, .081, .0)]
        torso = [(z, w * width, d, y) for z, w, d, y in torso]
        rings_mesh("Weathered shell", coat_rings(torso, .84), coat, self.upper,
                   panel_bounds=(.435 * width, -.13, .445))
        rings_mesh("Ribbed bottom", coat_rings([(torso[0][0] - .008, .209 * width, .141, .0),
                                                (torso[0][0] + .011, .216 * width, .144, .002)]),
                   seam, self.upper)
        for side in (-1, 1):
            def cord(name, points, size, mat):
                lines(name, [(side*x, y, z) for x, y, z in points], size, mat, self.upper)
            cord("Leather shoulder pad", [(.14, -.19, .28), (.146, -.116, .404), (.14, -.01, .459),
                                        (.14, .086, .427), (.153, .133, .35),
                                        (.151, .149, .284), (.15, .137, .219)], .022, webbing)
            cord("Adjuster", [(.151, .157, .274), (.15, .147, .209), (.162, .124, .168),
                              (.202, .071, .106), (.214, .006, .071), (.186, -.126, .052)], .012, seam)
            cord("Edge of collar", [(.146, .041, .461), (.101, .151, .418), (.012, .175, .327)], .019, sleeve)
            cord("Hip pocket", [(.059, .154, .027), (.125, .14, .011), (.186, .094, -.009)], .009, seam)
            cord("Buckle", [(.129, .169, .264), (.172, .169, .264)], .006, fasteners)
        ball("Scarf", (0, .022, .478), (.139, .138, .082), lining, self.upper)
        rings_mesh("Slouched hood", coat_rings([(.335, .073, .062, -.145),
                   (.366, .118, .1, -.14), (.407, .17, .138, -.103),
                   (.454, .184, .15, -.064), (.486, .166, .13, -.045),
                   (.508, .142, .104, -.035)]), sleeve, self.upper)
        for level in range(2):
            z = .416 + level * .045
            lines("Rolled hood lining", [(-.162, -.108, z+.027), (-.118, -.19, z),
                  (-.04, -.235, z-.035), (.026, -.233, z-.043), (.122, -.196, z), (.164, -.102, z+.032)],
                  .011, seam if level == 0 else sleeve, self.upper)

        gear = empty("Pack", self.upper)
        gear.scale = (.92, .93, .91) if iryna else (1, 1, 1)
        gear.location = (0, -.018, .028 if iryna else 0)
        panel = (.356, -.042, .348)
        pack = [(-.045, .128, .057, -.179), (-.028, .161, .089, -.186),
                (.031, .177, .106, -.199), (.125, .18, .112, -.208),
                (.196, .174, .111, -.206), (.264, .177, .111, -.202),
                (.313, .168, .098, -.193), (.35, .145, .082, -.185),
                (.367, .116, .062, -.17)]
        rings_mesh("Canvas pack", coat_rings(pack, .48), backpack, gear, panel_bounds=panel)
        pouch = [(-.027, .072, .019, -.298), (-.014, .099, .039, -.311),
                 (.057, .098, .047, -.315), (.106, .089, .042, -.314), (.141, .067, .023, -.308)]
        rings_mesh("External pouch", coat_rings(pouch, .55), backpack, gear, panel_bounds=panel)
        lines("Pocket piping", [(-.09, -.344, .069), (-.058, -.358, .077),
              (.028, -.361, .074), (.088, -.343, .068)], .005, seam, gear)
        lines("Flap", [(-.162, -.285, .26), (-.08, -.313, .244),
              (.021, -.321, .232), (.093, -.317, .24), (.159, -.28, .257)], .007, webbing, gear)
        for side in (-1, 1):
            lines("Compression strap", [(side*.118, -.288, .318), (side*.121, -.313, .24),
                  (side*.119, -.326, .181), (side*.121, -.328, .086),
                  (side*.123, -.309, .019)], .012, webbing, gear)
            ball("Buckle", (side*.119, -.341, .19), (.016, .006, .012), fasteners, gear)
            lines("Side webbing", [(side*.146, -.304, .089), (side*.18, -.264, .091),
                  (side*.185, -.186, .072), (side*.166, -.139, .061)], .012, seam, gear)
        if iryna:
            lines("Medical case label", [(-.045, -.33, .194), (.042, -.33, .194)], .016,
                  material("Faded label", "969184"), gear)

        # Jaw, cheekbones and brow are separate sections of the same head.
        ball("Neck", (0, -.025, -.105), (.065, .062, .082), skin, self.head)
        rings_mesh("High scarf", coat_rings([(-.151, .118, .112, -.042),
                   (-.119, .126, .107, -.034), (-.105, .118, .1, -.031),
                   (-.074, .115, .101, -.031), (-.064, .103, .095, -.03)]), lining, self.head)
        face = [(-.117, .032, .046, .055), (-.098, .060, .066, .038),
                (-.067, .073, .092, .017), (-.022, .086, .101, .009),
                (.01, .086, .097, .005), (.037, .089, .103, .004),
                (.081, .085, .091, -.006), (.115, .066, .065, -.009), (.124, .042, .04, -.014)]
        rings_mesh("Face", coat_rings(face, .84), skin, self.head)
        ball("Nose bridge", (0, .105, .001), (.014, .017, .038), skin, self.head)
        ball("Nose", (0, .117, -.021), (.018, .017, .016), skin, self.head)
        for side in (-1, 1):
            ball("Ear", (side*.086, -.005, -.006), (.013, .018, .028), skin, self.head)
            lines("Brow", [(side*.014,.109,.031), (side*.044,.103,.04), (side*.066,.083,.03)],
                  .006, hair, self.head)
            lines("Eyelid", [(side*.02,.104,.013), (side*.039,.102,.017), (side*.055,.094,.013)],
                  .004, lining, self.head)
            ball("Temple", (side*.082, -.025, .045), (.015,.062,.052), hair, self.head)
        lines("Lips", [(-.024,.108,-.056), (0,.113,-.053), (.025,.108,-.056)],
              .004, material("Lip shadow", "663b32"), self.head)
        if iryna:
            cap = material("Cable knit", "8f531c", "d1a04b", panel=5)
            rings_mesh("Knitted cap", coat_rings([(.055,.105,.112,-.006), (.105,.11,.122,-.009),
                       (.143,.097,.106,-.021), (.178,.057,.07,-.023), (.192,.018,.036,-.034)]),
                       cap, self.head)
            rings_mesh("Folded brim", coat_rings([(.049,.107,.119,-.006), (.057,.113,.127,-.006),
                       (.09,.114,.128,-.01), (.102,.11,.122,-.011)]), cap, self.head)
            ball("Hair under the cap", (0,-.067,.009), (.095,.061,.086), hair, self.head)
            for strand in range(3):
                points = []
                for index in range(37):
                    t = index / 36
                    twist = TAU * (4.5*t + strand/3)
                    x = .081 + .034*math.sin(1.16*math.pi*t) + .012*math.cos(twist)
                    y = -.039 + .195*math.sin(1.7*t) + .012*math.sin(twist)
                    points.append((x, y, -.02 - .392*t))
                lines("Braid", points, .015, hair, self.head)
            ball("Braid tie", (.064,.15,-.413), (.019,.018,.011), seam, self.head)
            ball("Braid end", (.064,.151,-.441), (.016,.015,.026), hair, self.head)
        else:
            ball("Hair", (0,-.018,.085), (.099,.118,.077), hair, self.head)
            ball("Nape", (0,-.063,.041), (.093,.072,.092), hair, self.head)
            for row, factor in enumerate((.96,.76,.53,.29,.13)):
                for lock in range(17):
                    a = TAU * lock / 17 + row * .37 + .13 * math.sin(lock * 12 + row)
                    z = .084 + .078 * math.sqrt(1 - factor**2) + .006 * math.cos(3.1*lock + row)
                    x = .099 * factor * math.cos(a)
                    y = -.019 + .119 * factor * math.sin(a)
                    lines("Swept hair", [(x-.015, y-.032, z-.019), (x,y,z+.002),
                           (x+.013, y+.021, z-.013)], .009, hair, self.head)
            beard = material("Stubble", "241d18", "563d2d", 22)
            rings_mesh("Beard", coat_rings([(-.129,.038,.048,.056), (-.11,.063,.077,.035),
                       (-.084,.076,.087,.024), (-.065,.077,.088,.018)]), beard, self.head)
            for side in (-1,1):
                lines("Stubble", [(side*.084,.029,.014), (side*.077,.056,-.042),
                      (side*.055,.083,-.083)], .012, beard, self.head)
                lines("Moustache", [(0,.116,-.042), (side*.031,.107,-.048),
                      (side*.042,.101,-.069)], .007, beard, self.head)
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
        # Creases at joint and cuff give both sleeves a heavier outline.
        self.arm_profile = [(t, w * 1.07, d * 1.07) for t, w, d in self.arm_profile]
        self.leg_profile = [(t, w * .94, d * .96) for t, w, d in self.leg_profile]
        for side in (-1, 1):
            boot = empty("Boot pivot", self.root)
            boot.scale.x = 1.06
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
                                          sleeve, self.upper, 16, inward=True))
            hand = empty("Hand", self.upper)
            ball("Palm", (0, 0, -.006), (.033, .036, .042), skin, hand)
            for finger in range(4):
                ball("Curled fingers", (-side * .012, .026 - .016 * finger, -.046),
                     (.021, .009, .029 - .003 * finger), skin, hand)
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
        self.head.rotation_euler = (-.055, 0, yaw * .72)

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
    scene.cycles.samples = 8
    scene.cycles.use_denoising = False
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.max_bounces = 0
    scene.cycles.seed = 17
    scene.cycles.filter_width = 1.34
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 2
    scene.render.use_persistent_data = True
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 12
    scene.render.resolution_x = scene.render.resolution_y = resolution
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes.get("Background")
    sky.inputs["Color"].default_value = (.18, .20, .25, 1)
    sky.inputs["Strength"].default_value = .66
    for name, position, energy, size in (("Blue rim", (-1, 3, 3.5), 560, 2.1),
                                          ("Window", (-3, -2, 5), 630, 4.0),
                                          ("Bounce", (3, -2, 2.8), 240, 5)):
        bpy.ops.object.light_add(type="AREA", location=position)
        lamp = bpy.context.object
        lamp.name = name
        lamp.data.energy = energy
        if name == "Blue rim":
            lamp.data.color = (.68, .81, 1)
        if name == "Window":
            lamp.data.color = (1, .84, .68)
        lamp.data.size = size
        lamp.rotation_euler = (Vector((0,0,.9)) - lamp.location).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add()
    camera = bpy.context.object
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = SCALE
    scene.camera = camera
    return scene, camera


def bake_contacts(destination):
    """Record both moving soles in actor-local metres for Godot's floor shadows."""
    rows = []
    for iryna in (False, True):
        poses = [(frame / count, strength)
                 for count, strength in zip(POSE_COUNTS, INTENSITIES)
                 for frame in range(count)]
        poses.append((None, 0))
        stride = STRIDE * (.91 if iryna else 1)
        for phase, strength in poses:
            feet = []
            for index, side in enumerate((-1, 1)):
                offset = (phase + index * .5) % 1 if phase is not None else None
                center, pitch, _ = foot(offset, side, stride)
                rest, _, _ = foot(None, side, stride)
                center = rest.lerp(center, strength)
                pitch *= strength
                if iryna:
                    center.x *= .91
                    center.y *= .92
                # Shift the contact patch towards the load-bearing heel or toe.
                center.y -= .14 * math.sin(pitch)
                lift = max(0, center.z - .15 * abs(math.sin(pitch)))
                feet.append(f"Vector3({center.x:.4f}, {center.y:.4f}, {lift:.4f})")
            rows.append("\t" + ", ".join(feet) + ",\n")
    with open(Path(destination) / "boot_contacts.gd", "w") as output:
        output.write("# Generated by tools/render_walk.py. Two boot positions per pose, then idle.\n")
        output.write("const SOLES := [\n" + "".join(rows) + "]\n")


def head_pivots(walker):
    """Sample the rig itself to anchor the painted face through every step."""
    poses = [(frame / count, strength)
             for count, strength in zip(POSE_COUNTS, INTENSITIES)
             for frame in range(count)] + [(None, 0)]
    rows = []
    for phase, strength in poses:
        walker.pose(phase, strength)
        bpy.context.view_layer.update()
        v = walker.head.matrix_world.translation
        rows.append(f"\tVector3({v.x:.5f}, {v.y:.5f}, {v.z:.5f}),\n")
    return rows


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    destination = args[0]
    Path(destination).mkdir(parents=True, exist_ok=True)
    bake_contacts(destination)
    pivots = []
    quick = "--sample" in args
    subset = os.environ.get("WALK_DIRECTION")
    scene, camera = configure(RENDER_SIZE)
    # Keep highlights in the same part of the room as the walker turns.
    lamps = [(lamp, lamp.location.copy()) for lamp in scene.objects if lamp.type == "LIGHT"]
    materials = Path(__file__).resolve().parent / "character_art"
    bpy.data.images.load(str(materials / "shelter.png")).name = "Shelter textiles"
    for iryna in (False, True):
        walker = Walker(iryna)
        # The outer silhouette and face are painted in a separate layer.
        # Keep the underlying head inside it. The scarf and braid still move
        # in 3D with the collar and pack.
        for part in walker.head.children:
            if part.name.split(".")[0] not in ("Neck", "High scarf", "Braid", "Braid tie", "Braid end"):
                part.scale *= .80
                part.location *= .80
        pivots.extend(head_pivots(walker))
        name = "iryna" if iryna else "maxim"
        for label, (x, y) in TURNS.items():
            if "--pivots-only" in args or (subset and subset != label):
                continue
            direction = Vector((x, y, 0)).normalized()
            target = Vector((0, 0, CENTER_Z))
            camera.location = target + 5 * Vector((direction.x * math.cos(PITCH),
                                                   direction.y * math.cos(PITCH), math.sin(PITCH)))
            camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
            for lamp, local in lamps:
                right = Vector((-direction.y, direction.x, 0))
                lamp.location = right * local.x - direction * local.y + Vector((0, 0, local.z))
                lamp.rotation_euler = (target - lamp.location).to_track_quat("-Z", "Y").to_euler()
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
    with open(Path(destination) / "head_pivots.gd", "w") as output:
        output.write("# Generated by tools/render_walk.py. The head joint in metres, in SOLES pose order.\n")
        output.write("const HEADS := [\n" + "".join(pivots) + "]\n")


if __name__ == "__main__":
    main()
