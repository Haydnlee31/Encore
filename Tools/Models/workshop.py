"""Run in Blender 4.5 LTS: blender -b -t 4 --factory-startup -P Tools/Models/workshop.py."""

import math
from pathlib import Path
import struct

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / 'Resources' / 'Workshop.enc'
STUDIO = ROOT / '.work' / 'Workshop.blend'
PARTS = []
TAU = math.tau
SIN = math.sin
COS = math.cos


def signed(value, exponent):
    return math.copysign(abs(value)**exponent, value)


def smoothstep(low, high, value):
    amount = max(0, min(1, (value - low) / (high - low)))
    return amount * amount * (3 - 2 * amount)


def vec(point):
    return (point[0], -point[2], point[1])


def app(point):
    return (point[0], point[2], -point[1])


def palette(name, color):
    paint = bpy.data.materials.new(name)
    paint.diffuse_color = tuple(((color >> shift) & 255) / 255 for shift in (16, 8, 0)) + (1,)
    paint.roughness = .73
    return paint


def begin():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = 'METRIC'
    bpy.context.scene.render.engine = 'CYCLES'
    bpy.context.scene.cycles.samples = 16
    bpy.context.scene.world = bpy.data.worlds.new('Blue hour')
    bpy.context.scene.world.color = (.055, .045, .09)


def loft(name, rings, color=0xd17952, segments=28, subdivisions=2, modify=None, tint=None, squash=1.0):
    vertices, faces = [], []
    for layer, ring in enumerate(rings):
        height, radius, depth, *extra = ring
        shift_x, shift_z = (extra + [0, 0])[:2]
        for step in range(segments):
            angle = step / segments * TAU
            lateral = signed(SIN(angle), squash) * radius + shift_x
            forward = signed(COS(angle), squash) * depth + shift_z
            point = (lateral, height, forward)
            if modify:
                point = modify(point, angle, layer)
            vertices.append(vec(point))
            if layer:
                first = (layer - 1) * segments + step
                second = (layer - 1) * segments + (step + 1) % segments
                faces.append((first, second, second + segments, first + segments))
    faces.append(tuple(reversed(range(segments))))
    faces.append(tuple(range(len(vertices) - segments, len(vertices))))
    mesh = bpy.data.meshes.new(name + ' · control cage')
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    sculpt = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(sculpt)
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    sculpt.data.materials.append(palette(name + ' · dye', color))
    if subdivisions:
        modifier = sculpt.modifiers.new('Hand-rounded edges', 'SUBSURF')
        modifier.subdivision_type = 'CATMULL_CLARK'
        modifier.levels = subdivisions
        modifier.render_levels = subdivisions
    PARTS.append((name, sculpt, tint))


def face(point, angle, layer):
    lateral, height, forward = point
    front = smoothstep(.1, .38, forward)
    cheek = math.exp(-((abs(lateral)-.288)**2 + (height+.112)**2) / .016)
    orbit = math.exp(-((abs(lateral)-.202)**2 + (height-.035)**2) / .0085)
    return (lateral, height, forward + front * (.028 * cheek - .018 * orbit))


def bear():
    loft('bearHead', [(-.45,.115,.15),(-.418,.314,.272),(-.315,.445,.36),(-.17,.532,.427),
         (-.03,.551,.432),(.065,.541,.428),(.19,.501,.398),(.34,.407,.335),(.442,.265,.229),
         (.47,.075,.091)], 0xc66c34, 32, 2, face, squash=.955)

    def knit(point, angle, layer):
        lateral, height, forward = point
        ripple = (0.007 + .007 * COS(angle * 3)) * SIN(angle * 19 + height * 4)
        twist = smoothstep(.17,.48,height)
        return (lateral*(1+ripple)-twist*.047,height + .013 * SIN(angle*3) + .026 * lateral,
                forward*(1+ripple)-twist*.045)

    loft('woolCap', [(-.02,.48,.428),(.02,.523,.445),(.12,.519,.426),(.19,.486,.4),
         (.286,.394,.343),(.342,.28,.24),(.37,.152,.134),(.38,.04,.042)],
         0xf8b732,96,1,knit,squash=.95)

    def ribbing(point, angle, layer):
        lateral, height, forward = point
        ripple = .014 * COS(angle * 64)
        return (lateral*(1+ripple),height + .012*SIN(angle*3) + lateral*.027 - .026*COS(angle),
                forward*(1+ripple))

    loft('woolBand', [(-.015,.5,.423),(-.007,.532,.45),(.015,.555,.457),(.09,.56,.457),
         (.145,.546,.449),(.164,.522,.439),(.161,.51,.425)],0xf5a221,192,1,ribbing,squash=.94)


def fox():
    def mask(point):
        lateral, height, forward = point
        curve = -.134 + .215 * smoothstep(.03,.42,abs(lateral)) - .168 * smoothstep(.36,.58,abs(lateral))
        return smoothstep(.025,.27,forward) * smoothstep(curve+.114,curve-.114,height)

    loft('foxHead', [(-.448,.095,.104,0,.082),(-.413,.249,.237,0,.051),(-.34,.405,.335,0,.035),
         (-.22,.536,.416),(-.115,.61,.435),(-.049,.558,.425),(.04,.528,.422),(.175,.496,.403),
         (.30,.432,.33),(.405,.309,.25),(.455,.088,.099)],0xf57932,36,2,face,mask,.973)
    loft('foxEar', [(-.08,.213,.109),(.015,.228,.124),(.155,.18,.121,.008),(.32,.113,.091,.04),
         (.45,.065,.059,.063),(.49,.018,.016,.07)],0xe55c29,24,2,
         tint=lambda point:smoothstep(.32,.412,point[1]))
    loft('forelock', [(-.15,.037,.028,-.13,.019),(-.11,.101,.071,-.05,.016),(-.035,.164,.10),
         (.061,.135,.11,.011),(.139,.085,.079,.043),(.204,.008,.009,.095,-.024)],0xf18b3a,20)
    loft('foxTail', [(0,.05,.043),(.14,.089,.084),(.38,.179,.136,.01),(.62,.215,.153,.101),
         (.79,.163,.11,.198),(.94,.104,.08,.238), (1.10,.005,.006,.19)],
         0xf37e37,22,2,tint=lambda point:smoothstep(.71,.766,point[1] + .072*SIN(point[0]*54)))


def cat():
    def mask(point):
        lateral, height, forward = point
        curve = -.087 - .12 * smoothstep(.18,.38,abs(lateral)) + .19 * math.exp(-58*lateral*lateral)
        bib = smoothstep(.17,.34,forward)*smoothstep(curve+.111,curve-.111,height)
        position = abs(lateral) + (height-.25)*.3
        fleck = max(.043-abs(lateral), .033-abs(position-.15))
        beginning = .218 + .043*smoothstep(.042,.1,abs(lateral))
        stripe = smoothstep(-.049,.049,fleck)*smoothstep(beginning-.043,beginning+.052,height)
        return max(bib, stripe * smoothstep(-.245,.27,forward))

    loft('catHead', [(-.439,.12,.091),(-.412,.287,.223),(-.338,.421,.31),(-.201,.535,.408),
         (-.072,.562,.44),(.055,.553,.445),(.221,.511,.40),(.34,.425,.348),(.408,.307,.286),
         (.441,.117,.106)],0x39566c,32,2,face,mask,.89)
    loft('catEar', [(-.06,.188,.116),(.008,.205,.128),(.132,.162,.121,.024),(.235,.108,.08,.06),
         (.316,.039,.044,.081),(.331,.018,.02,.086)],0x37485f,22)
    loft('catTail', [(0,.065,.056),(.11,.065,.061),(.31,.078,.073,.21),(.483,.078,.073,.29),
         (.715,.085,.082,.31),(.89,.093,.089,.257),(.928,.09,.086,.171),(.893,.07,.063,.125),
         (.856,.028,.026,.114)],0x354f67,16,2,tint=lambda point:smoothstep(.76,.81,point[1]))


def rabbit():
    loft('rabbitHead', [(-.432,.098,.111),(-.408,.272,.255),(-.308,.417,.354),(-.196,.499,.418),
         (-.072,.545,.437),(.052,.528,.432),(.17,.48,.393),(.299,.421,.344),(.401,.31,.258),
         (.448,.13,.102)],0xffe9ce,32,2,face,squash=.934)
    loft('rabbitEar', [(-.143,.074,.071),(-.033,.108,.085),(.12,.139,.101),(.374,.154,.106,.018),
         (.548,.132,.085,.044),(.672,.079,.062,.072),(.695,.032,.029,.092)],0xfcead8,20,2,
         tint=lambda point:smoothstep(.000,.025,point[2]-.073) * smoothstep(.07,.21,point[1]))
    loft('beret', [(-.085,.33,.318),(-.037,.442,.382),(.044,.541,.448,.021),(.117,.544,.437,.054),
         (.187,.391,.291,.055),(.239,.167,.134,.089),(.242,.053,.051,.10)],0xc64279,32,2,squash=.91)
    loft('sash', [(-.47,.097,.027,.076,.106),(-.395,.112,.034,.062,.093),(-.254,.124,.032,-.042,.09),
         (-.15,.094,.037,-.038,.042),(-.045,.072,.033,.006,.005),(.02,.069,.027)],0xe7537e,16,2,squash=.53)


def outfit():
    def fabric(point, angle, layer):
        lateral, height, forward = point
        creases = COS(3*angle+.7)*SIN(7*angle + height*3)*smoothstep(.23,-.28,height)
        weight = math.exp(-((height+.188)**2)/.003)
        corrugation = 1 + .056*creases - .028*weight
        return (lateral*corrugation,height + .014*COS(4*angle)*weight,forward*corrugation)

    loft('jersey', [(-.366,.259,.195),(-.348,.358,.258),(-.31,.369,.274),(-.259,.343,.269),
         (-.216,.38,.308),(-.157,.38,.30),(-.104,.373,.298),(.055,.339,.277),(.149,.346,.256),
         (.244,.294,.221),(.3,.197,.18),(.318,.14,.14)],0x469690,30,2,fabric,squash=.9)
    loft('boot', [(-.102,.107,.168,0,.04),(-.091,.128,.191,0,.056),(-.039,.134,.193,0,.05),
         (.032,.122,.185,0,.046),(.077,.108,.127,0,-.009),(.099,.099,.098,0,-.015),
         (.159,.094,.095,0,-.016),(.178,.087,.09,0,-.019)],0x442f4c,26,2,squash=.71)
    loft('sole', [(-.108,.124,.189,0,.052),(-.108,.135,.197,0,.052),(-.096,.136,.198,0,.052),
         (-.058,.136,.198,0,.052),(-.049,.134,.197,0,.052),(-.05,.117,.177,0,.052)],
         0xffedce,28,1,squash=.71)
    loft('trouser', [(-.206,.091,.095),(-.174,.118,.119),(-.132,.105,.114),(-.087,.123,.124),
         (.006,.104,.117),(.079,.122,.128),(.15,.12,.127),(.213,.116,.115)],0x37324e,18,2,squash=.92)
    loft('mitten', [(-.098,.045,.038),(-.085,.08,.073),(-.051,.101,.091),(.018,.098,.087),
         (.065,.082,.077),(.097,.045,.036)],0xfcd5ba,18,2,squash=.84)
    loft('cup', [(0,.066,.066),(.007,.081,.081),(.046,.094,.094),(.166,.098,.098),(.191,.096,.096),
         (.197,.09,.09),(.193,.079,.079),(.177,.078,.078),(.045,.074,.074),(.03,.055,.055)],0xf2be71,28,2)


def marquee():
    light = bpy.data.curves.new('Six hand-bent tubes', 'CURVE')
    light.dimensions = '3D'
    light.bevel_depth = .032
    light.bevel_resolution = 3
    light.use_fill_caps = True
    light.twist_mode = 'MINIMUM'

    def line(column, path):
        tube = light.splines.new('POLY')
        tube.points.add(len(path)-1)
        for vertex, (across, height) in zip(tube.points, path):
            slant = (height-.5)*.14
            position = (column-2.5)*.545 + (across-.5)*.362 + slant*.50
            vertex.co = (*vec((position,(height-.5)*.495,0)),1)

    def arc(center, radius, start, end, count):
        return [(center[0]+COS(angle)*radius[0],center[1]+SIN(angle)*radius[1]) for angle in
                (TAU*(start+(end-start)*step/count) for step in range(count+1))]

    for column in (0,5):
        line(column, [(1,1),(.075,1),(.01,.964),(0,.055),(.043,0),(.95,0)])
        line(column, [(.08,.50),(.773,.50)])
    line(1,[(0,0),(0,.969),(.045,1),(.978,.018),(1,.036),(1,1)])
    line(2,arc((.53,.617),(.542,.39),.082,.5,16)+arc((.53,.379),(.542,.386),.5,.933,16))
    line(3,arc((.5,.633),(.526,.371),0,.5,18)+arc((.5,.367),(.526,.37),.5,1,18)+[(1.026,.643)])
    line(4,[(0,0),(0,.957),(.045,1)]+arc((.60,.752),(.395,.248),.25,-.25,16)+[(.083,.504)])
    line(4,[(.40,.484),(1,0)])
    tube = bpy.data.objects.new('marquee',light)
    tube.data.materials.append(palette('Apricot neon',0xffae56))
    bpy.context.collection.objects.link(tube)
    PARTS.append(('marquee',tube,None))


def export():
    graph = bpy.context.evaluated_depsgraph_get()
    blob = bytearray(struct.pack('<8sI',b'ENCORE01',len(PARTS)))
    for order, (name, sculpt, tint) in enumerate(PARTS):
        result = sculpt.evaluated_get(graph)
        mesh = result.to_mesh()
        mesh.calc_loop_triangles()
        assert 0 < len(mesh.vertices) < 65535
        encoded = name.encode('ascii')
        blob.extend(struct.pack('<I',len(encoded)))
        blob.extend(encoded)
        blob.extend(struct.pack('<II',len(mesh.vertices),len(mesh.loop_triangles)*3))
        for vertex in mesh.vertices:
            position = app(vertex.co)
            normal = app(vertex.normal)
            value = tint(position) if tint else 0
            blob.extend(struct.pack('<8f',*position,0,*normal,value))
        for triangle in mesh.loop_triangles:
            blob.extend(struct.pack('<3H',*triangle.vertices))
        print(f'{name:22s} {len(mesh.vertices):5} vertices / {len(mesh.loop_triangles):5} triangles')
        result.to_mesh_clear()
        sculpt.location = ((order % 5 - 2)*1.42,0,-(order//5)*1.56)
    OUTPUT.write_bytes(blob)
    print(f'{len(PARTS)} ENCORE parts: {len(blob)} bytes')


if __name__ == '__main__':
    begin()
    bear()
    fox()
    cat()
    rabbit()
    outfit()
    marquee()
    export()
    STUDIO.parent.mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(STUDIO),compress=True)
