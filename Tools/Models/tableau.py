import json
import math
import pathlib
import statistics
import sys
from collections import defaultdict

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


root = pathlib.Path.cwd()
slate = json.loads((root / '.work/stage.json').read_text())
up = Matrix.Rotation(math.pi * 0.5, 4, 'X')
stock = {}
pigments = {}


def transform(prop):
    return up @ Matrix(prop['model']).transposed()


def prototype(prop):
    name = prop['mesh']
    size = transform(prop).to_scale()
    radius = min(min(size) * 0.497, prop['surface'][1]) if name == 'pillow' else 0
    bevel = tuple(round(radius / length, 7) for length in size) if radius else ()
    key = name, bevel
    if key in stock:
        return stock[key]
    geometry = slate['library'][name]
    points = []
    normals = geometry['normals']
    for point, normal in zip(geometry['positions'], normals):
        local = Vector(point[:3])
        if point[3] > 0:
            local += (Vector(normal[:3]) - 2 * local) * Vector(bevel)
        points.append(local)
    faces = []
    tints = []
    indices = geometry['triangles']
    for offset in range(0, len(indices), 3):
        face = indices[offset:offset + 3]
        first, second, third = (points[index] for index in face)
        cross = (second - first).cross(third - first)
        if cross.length_squared < 1e-21:
            continue
        if cross.dot(Vector(normals[face[0]][:3])) < 0:
            face.reverse()
        faces.append(face)
        tints.append(int(sum(normals[index][3] for index in face) >= 1.5))
    stock[key] = points, faces, tints
    return stock[key]


def world(prop):
    matrix = transform(prop)
    points, _, _ = prototype(prop)
    return [matrix @ point for point in points]


def clearance(probe, surface):
    _, faces, _ = prototype(surface)
    tree = BVHTree.FromPolygons(world(surface), faces, all_triangles=True)
    minimum = math.inf
    for vertex in world(probe):
        point, normal, _, distance = tree.find_nearest(vertex)
        if (vertex - point).dot(normal) < 0:
            distance = -distance
        minimum = min(minimum, distance)
    return minimum * 1000


def proximity():
    head = next(prop for prop in slate['rooms']['03 Drums'] if prop['mesh'] == 'bearHead')
    points, faces, _ = prototype(head)
    tree = BVHTree.FromPolygons(points, faces, all_triangles=True)
    depths = []
    pads = []
    path_log = ['frame,hand,face_mm,headphones_mm,impact\n']
    for path in slate['paths']:
        grip = Vector(path['grip'])
        direction = (Vector(path['tip']) - grip).normalized()
        closest = math.inf
        pad = math.inf
        for index in range(33):
            position = grip + direction * (-0.151 + 0.629 * index / 32)
            point, normal, _, distance = tree.find_nearest(position)
            closest = min(closest, ((-distance if (position - point).dot(normal) < 0 else distance) - 0.016) * 1000)
            side = 1 if position.x > 0 else -1
            for center, radius in [((0.532 * side, 0.02, -0.012), (0.0855, 0.2055, 0.172)),
                                   ((0.587 * side, 0.018, 0.01), (0.071, 0.155, 0.1355))]:
                scaled = Vector((position[axis] - center[axis]) / (radius[axis] + 0.016) for axis in range(3))
                pad = min(pad, (scaled.length - 1) * min(radius) * 1000)
        depths.append(closest)
        pads.append(pad)
        path_log.append(f"{path['sample']},{path['hand']},{closest:.3f},{pad:.3f},{path.get('impact', '')}\n")
    (root / '.work/sticks.csv').write_text(''.join(path_log))
    return dict(hand_samples=len(depths), positions_per_stick=33, fps=60,
                face_intersections=sum(value < 0 for value in depths), min_face_mm=round(min(depths), 3),
                headphone_ellipsoid_overlaps=sum(value < 0 for value in pads))


def audit():
    readings = defaultdict(list)
    for impact in slate['impacts']:
        readings[impact['voice']].append(clearance(impact['tip'], impact['target']))
    groups = {}
    for voice, distances in sorted(readings.items()):
        groups[voice] = dict(samples=len(distances), min_mm=round(min(distances), 4),
                             median_mm=round(statistics.median(distances), 4), max_mm=round(max(distances), 4),
                             outside_6mm=sum(abs(distance) > 6 for distance in distances))
    steps = slate['footfalls']
    wedge = [clearance(step['sole'], step['wedge']) for step in steps]
    floor = [min(point.z for point in world(step['sole'])) * 1000 for step in steps]
    metrics = dict(blender=bpy.app.version_string, sample_seconds=slate['time'],
                   method='Minimum signed vertex clearance to nearest triangle at scheduled contact, not a timing test',
                   voices=groups, sticks=proximity(), right_boot=dict(test_poses=len(steps), min_wedge_mm=round(min(wedge), 4),
                       worst_lift=round(steps[wedge.index(min(wedge))]['lift'], 5), final_wedge_mm=round(wedge[-1], 4),
                       start_floor_mm=round(floor[0], 4), min_floor_mm=round(min(floor), 4)))
    print(json.dumps(metrics, indent=2))
    (root / 'Evidence/geometry.json').write_text(json.dumps(metrics, indent=2) + '\n')
    (root / '.work/step.csv').write_text('lift,wedge_mm,rug_mm\n' + ''.join(
        f"{step['lift']:.5f},{gap:.4f},{height:.4f}\n" for step, gap, height in zip(steps, wedge, floor)))
    return metrics


def paint(color, finish, light):
    key = tuple(color), finish, light
    if key in pigments:
        return pigments[key]
    linear = tuple(value ** 2.2 for value in color) + (1,)
    label = ''.join(f'{round(value*255):02x}' for value in color)
    pigment = bpy.data.materials.new(f'{label} / {int(finish):02}')
    pigment.use_nodes = True
    pigment.diffuse_color = linear
    pigment.metallic = 0.68 if finish == 2 else 0
    pigment.roughness = 0.3 if finish in (2, 8, 10) else 0.61
    shader = pigment.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = linear
    shader.inputs['Metallic'].default_value = pigment.metallic
    shader.inputs['Roughness'].default_value = pigment.roughness
    if finish in (1, 14, 6):
        shader.inputs['Sheen Weight'].default_value = 0.19
    if light > 0:
        shader.inputs['Emission Color'].default_value = linear
        shader.inputs['Emission Strength'].default_value = 3 * light
    pigments[key] = pigment
    return pigment


def diorama(scene):
    templates = {}
    for title, props in sorted(slate['rooms'].items()):
        collection = bpy.data.collections.new(title)
        scene.collection.children.link(collection)
        for prop in props:
            name = prop['mesh']
            points, faces, tints = prototype(prop)
            if id(points) not in templates:
                shape = bpy.data.meshes.new(name)
                shape.from_pydata(points, [], faces)
                shape.materials.append(None)
                if max(tints):
                    shape.materials.append(None)
                    shape.polygons.foreach_set('material_index', tints)
                shape.polygons.foreach_set('use_smooth', [True] * len(faces))
                shape.normals_split_custom_set_from_vertices([normal[:3] for normal in slate['library'][name]['normals']])
                shape.update()
                templates[id(points)] = shape
            piece = bpy.data.objects.new(name, templates[id(points)])
            collection.objects.link(piece)
            piece.matrix_world = transform(prop)
            color = prop['color']
            finish, _, accent, _ = prop['surface']
            for number, slot in enumerate(piece.material_slots):
                slot.link = 'OBJECT'
                shade = color[:3]
                if number and accent:
                    shade = [((int(accent) >> bits) & 255) / 255 for bits in (16, 8, 0)]
                slot.material = paint(shade, finish, color[3])


def studio(scene):
    lighting = bpy.data.collections.new('07 Portrait studio')
    scene.collection.children.link(lighting)

    def locate(data, origin, target):
        piece = bpy.data.objects.new(data.name, data)
        lighting.objects.link(piece)
        piece.location = origin
        piece.rotation_euler = (Vector(target) - piece.location).to_track_quat('-Z', 'Y').to_euler()
        return piece

    for label, position, color, watts, size in [
        ('Softbox', (-3.5, -3.1, 4.7), (1, 0.72, 0.51), 510, 4.3),
        ('Skylight', (3.7, -2.1, 3.4), (0.46, 0.69, 1), 225, 3.5),
        ('Rim', (0, 2.51, 3.52), (1, 0.48, 0.23), 390, 2.2),
    ]:
        lamp = bpy.data.lights.new(label, 'AREA')
        lamp.energy = watts
        lamp.size = size
        lamp.color = color
        locate(lamp, position, (0, 0, 1.1))
    lens = bpy.data.cameras.new('On the workbench')
    lens.lens = 35
    scene.camera = locate(lens, (0.34, -9.9, 4.3), (0, 0.2, 1.52))
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 12
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.resolution_percentage = 100
    scene.render.filepath = '//Tableau.png'
    scene.world = bpy.data.worlds.new('Midnight')
    scene.world.color = (0.025, 0.031, 0.062)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                space = area.spaces.active
                space.overlay.show_overlays = False
                space.shading.color_type = 'MATERIAL'
                space.shading.show_cavity = True
                space.region_3d.view_perspective = 'CAMERA'


results = audit()
if results['sticks']['face_intersections'] or results['sticks']['headphone_ellipsoid_overlaps']:
    raise ValueError('Stick overlaps the head or ear pad proxy; inspect .work/sticks.csv')
if any(group['outside_6mm'] for group in results['voices'].values()):
    raise ValueError('Drum tip outside 6 mm contact envelope')
foot = results['right_boot']
if min(foot['min_wedge_mm'], foot['min_floor_mm']) < -1 or max(abs(foot['start_floor_mm']), abs(foot['final_wedge_mm'])) > 1:
    raise ValueError('Boot outside 1 mm plant tolerance or crossing the monitor')
if '--audit-only' not in sys.argv:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    stage = bpy.context.scene
    stage.name = f"Last Light · {slate['time']:.3f} seconds"
    diorama(stage)
    studio(stage)
    bpy.ops.wm.save_as_mainfile(filepath=str(root / '.work/ENCORE.blend'), compress=True)
    if '--render' in sys.argv:
        bpy.ops.render.render(write_still=True)
