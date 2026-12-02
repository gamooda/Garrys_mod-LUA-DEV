from pathlib import Path
from struct import pack, unpack_from
from uuid import uuid4

OUT = Path(__file__).resolve().parents[1] / "addons" / "ash_pistol" / "particles"
HEADER = b"<!-- dmx encoding binary 2 format pcf 1 -->\n\0"
TYPES = {"element": 1, "int": 2, "float": 3, "bool": 4, "string": 5, "color": 8, "vector3": 10}
ARRAY = 14


class E:
    def __init__(self, name, kind):
        self.name, self.kind, self.uuid, self.a = name, kind, uuid4().bytes_le, []
    def add(self, name, kind, value):
        self.a.append((name, kind, value, False))
    def group(self, name):
        self.a.append((name, "element", [], True))
        return self.a[-1][2]


def op(name, fields=()):
    e = E(name, "DmeParticleOperator")
    e.add("functionName", "string", name)
    for field in ("operator start fadein", "operator end fadein", "operator start fadeout", "operator end fadeout", "operator fade oscillate"):
        e.add(field, "float", 0.0)
    for item in fields:
        e.add(*item)
    return e


def sys(name, material, maximum, bounds, colour):
    e = E(name, "DmeParticleSystemDefinition")
    for item in (
        ("material", "string", material + ".vmt"), ("max_particles", "int", maximum),
        ("initial_particles", "int", 0), ("bounding_box_min", "vector3", bounds[0]),
        ("bounding_box_max", "vector3", bounds[1]), ("radius", "float", 6.0),
        ("color", "color", colour), ("maximum time step", "float", 0.1),
        ("maximum draw distance", "float", 1800.0), ("time to sleep when not drawn", "float", 8.0),
        ("Sort particles", "bool", True), ("batch particle systems", "bool", False),
        ("view model effect", "bool", False), ("control point to disable rendering if it is the camera", "int", -1)
    ):
        e.add(*item)
    for group in ("renderers", "operators", "initializers", "emitters", "forces", "constraints", "children"):
        e.group(group)
    return e


def add_child(parent, effect):
    child = E(effect.name, "DmeParticleChild")
    child.add("child", "element", effect)
    child.add("delay", "float", 0.0)
    next(a[2] for a in parent.a if a[0] == "children").append(child)


def root(name, children, bounds, color):
    e = sys(name, "particle/particle_smokegrenade", 1, bounds, color)
    next(a[2] for a in e.a if a[0] == "initializers").append(op("Lifetime Random", [("lifetime_min", "float", 1800.0), ("lifetime_max", "float", 1800.0)]))
    next(a[2] for a in e.a if a[0] == "emitters").append(op("emit_instantaneously", [("num_to_emit", "int", 1), ("num_to_emit_minimum", "int", -1), ("maximum emission per frame", "int", -1), ("emission_start_time", "float", 0.0)]))
    for effect in children:
        add_child(e, effect)
    return e


def life(a, b):
    return op("Lifetime Random", [("lifetime_min", "float", a), ("lifetime_max", "float", b)])


def rad(a, b):
    return op("Radius Random", [("radius_min", "float", a), ("radius_max", "float", b)])


def alpha(a, b):
    return op("Alpha Random", [("alpha_min", "int", a), ("alpha_max", "int", b)])


def colour(a, b):
    return op("Color Random", [("color1", "color", a), ("color2", "color", b)])


def motion(gravity, drag):
    return op("Movement Basic", [("gravity", "vector3", gravity), ("drag", "float", drag), ("max constraint passes", "int", 3)])


def fade(in_end, out_start, out_end, start=1.0):
    return op("Alpha Fade and Decay", [("start_alpha", "float", start), ("end_alpha", "float", 0.0), ("start_fade_in_time", "float", 0.0), ("end_fade_in_time", "float", in_end), ("start_fade_out_time", "float", out_start), ("end_fade_out_time", "float", out_end)])


def scale(a, b):
    return op("Radius Scale", [("radius_start_scale", "float", a), ("radius_end_scale", "float", b), ("start_time", "float", 0.0), ("end_time", "float", 1.0), ("ease_in_and_out", "bool", True)])


def emitter(rate):
    return op("emit_continuously", [("emission_start_time", "float", 0.0), ("emission_rate", "float", rate), ("emission_duration", "float", 0.0), ("scale emission to used control points", "float", 0.0), ("use parent particles for emission scaling", "bool", False)])


def renderer(trail=False, maximum=40.0, minimum=3.0):
    if trail:
        return op("render_sprite_trail", [("animation rate", "float", 0.1), ("constrain radius to length", "bool", True), ("length fade in time", "float", 0.04), ("max length", "float", maximum), ("min length", "float", minimum)])
    return op("render_animated_sprites", [("animation rate", "float", 0.1), ("animation_fit_lifetime", "bool", False), ("orientation_type", "int", 0), ("orientation control point", "int", -1)])


def force(cp, amount):
    return op("Pull towards control point", [("amount of force", "float", amount), ("control point number", "int", cp), ("falloff power", "float", 1.4)])


def twist(amount, axis):
    return op("twist around axis", [("amount of force", "float", amount), ("twist axis", "vector3", axis), ("object local space axis 0/1", "bool", True)])


def spin(cp, rate, axis):
    return op("Movement Rotate Particle Around Axis", [("control point", "int", cp), ("rotation rate", "float", rate), ("rotation axis", "vector3", axis), ("use local space", "bool", True)])


def along(bulge=5.0):
    return op("Position Along Path Random", [("start control point number", "int", 0), ("end control point number", "int", 1), ("maximum distance", "float", 4.0), ("mid point position", "float", 0.5), ("bulge", "float", bulge), ("bulge control 0=random 1=orientation of start pnt 2=orientation of end point", "int", 0)])


def offset(a, b, cp=0):
    return op("Position Modify Offset Random", [("offset in local space 0/1", "bool", True), ("offset min", "vector3", a), ("offset max", "vector3", b), ("control_point_number", "int", cp)])


def initial_sphere(cp, a, b, vmin, vmax):
    return op("Position Within Sphere Random", [("control_point_number", "int", cp), ("distance_min", "float", a), ("distance_max", "float", b), ("distance_bias", "vector3", [1.0, 1.0, 1.0]), ("speed_in_local_coordinate_system_min", "vector3", vmin), ("speed_in_local_coordinate_system_max", "vector3", vmax)])


def wind_ribbon(name, rate, radius_min, radius_max, life_min, life_max, trail_max, lateral, speed_min, speed_max, pull_amount, twist_amount, spin_rate, c1, c2):
    e = sys(name, "particle/particle_smokegrenade", 200, ([-145, -58, -58], [145, 58, 58]), c2)
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, trail_max, 3.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([along(lateral), offset([-3, -lateral, -lateral], [3, lateral, lateral]), initial_sphere(0, 0.0, 2.0, speed_min, speed_max), life(life_min, life_max), rad(radius_min, radius_max), alpha(78, 166), colour(c1, c2)])
    next(a[2] for a in e.a if a[0] == "operators").extend([motion([0.0, 0.0, 0.0], 0.45), fade(0.06, 0.67, 1.0), scale(0.9, 0.08), spin(0, spin_rate, [1.0, 0.0, 0.0])])
    next(a[2] for a in e.a if a[0] == "forces").extend([force(0, pull_amount), twist(twist_amount, [1.0, 0.0, 0.0])])
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(rate))
    return e


def wind_cloud():
    e = sys("ash_pistol_wind_cloud", "particle/particle_smokegrenade", 72, ([-145, -60, -60], [145, 60, 60]), [218, 236, 248, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer())
    next(a[2] for a in e.a if a[0] == "initializers").extend([along(8.0), offset([-9, -24, -24], [9, 24, 24]), life(0.5, 0.9), rad(5, 10), alpha(24, 64), colour([164, 200, 222, 160], [225, 241, 251, 205])])
    next(a[2] for a in e.a if a[0] == "operators").extend([motion([0.0, 0.0, 0.0], 1.2), fade(0.14, 0.7, 1.0, 0.8), scale(0.55, 1.7)])
    next(a[2] for a in e.a if a[0] == "forces").extend([force(0, 150.0), twist(1.45, [1.0, 0.0, 0.0])])
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(21.0))
    return e


def wind_motes():
    e = sys("ash_pistol_wind_motes", "effects/spark", 70, ([-145, -45, -45], [145, 45, 45]), [230, 243, 255, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, 18.0, 2.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([along(2.0), offset([-4, -15, -15], [4, 15, 15]), initial_sphere(0, 0.0, 2.0, [-145, -16, -16], [-95, 16, 16]), life(0.16, 0.34), rad(0.55, 1.15), alpha(145, 230), colour([165, 217, 248, 255], [247, 253, 255, 255])])
    next(a[2] for a in e.a if a[0] == "operators").extend([motion([0, 0, 0], 0.24), fade(0.035, 0.62, 1.0), scale(0.9, 0.02), spin(0, 160.0, [1, 0, 0])])
    next(a[2] for a in e.a if a[0] == "forces").extend([force(0, 280.0), twist(2.1, [1, 0, 0])])
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(30.0))
    return e


def surface_flow():
    e = sys("ash_pistol_surface_flow", "particle/particle_smokegrenade", 90, ([-32, -32, -22], [32, 32, 22]), [224, 240, 251, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, 27.0, 3.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([initial_sphere(1, 1.5, 9.0, [24, -8, -1], [48, 8, 1]), offset([-2, -17, -2], [2, 17, 2], 1), life(0.28, 0.54), rad(1.05, 2.4), alpha(54, 128), colour([171, 214, 242, 205], [247, 252, 255, 255])])
    next(a[2] for a in e.a if a[0] == "operators").extend([motion([0, 0, 0], 0.74), fade(0.07, 0.68, 1.0), scale(0.86, 0.06), spin(1, 240.0, [0, 0, 1])])
    next(a[2] for a in e.a if a[0] == "forces").append(twist(2.2, [0, 0, 1]))
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(34.0))
    return e


def surface_dust():
    e = sys("ash_pistol_surface_dust", "particle/particle_smokegrenade", 60, ([-32, -32, -22], [32, 32, 22]), [224, 240, 251, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer())
    next(a[2] for a in e.a if a[0] == "initializers").extend([initial_sphere(1, 2.0, 12.0, [5, -8, -1], [26, 8, 1]), offset([-4, -17, -2], [4, 17, 2], 1), life(0.42, 0.72), rad(3.2, 6.8), alpha(20, 46), colour([173, 209, 231, 125], [232, 245, 254, 175])])
    next(a[2] for a in e.a if a[0] == "operators").extend([motion([0, 0, 0], 1.35), fade(0.12, 0.72, 1.0, 0.7), scale(0.52, 1.9)])
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(17.0))
    return e


def heat_layer(name, material, maximum, rate, trail_mode, life_min, life_max, rmin, rmax, amin, amax, c1, c2, vmin, vmax, gravity, drag, scale_end):
    e = sys(name, material, maximum, ([-40, -40, -28], [40, 40, 68]), c2)
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(trail_mode, 20.0, 1.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([initial_sphere(0, 0.2, 2.8, vmin, vmax), offset([-2, -2, -1], [2, 2, 3]), life(life_min, life_max), rad(rmin, rmax), alpha(amin, amax), colour(c1, c2)])
    next(a[2] for a in e.a if a[0] == "operators").extend([motion(gravity, drag), fade(0.14, 0.76, 1.0, 0.8), scale(0.55, scale_end)])
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(rate))
    return e


def heat_systems():
    warm_smoke = heat_layer("ash_heat_warm_smoke", "particle/particle_smokegrenade", 34, 9, False, 0.7, 1.08, 4.0, 6.4, 28, 58, [103, 83, 70, 115], [184, 141, 108, 178], [0, -3, 15], [0, 3, 29], [0, 0, 13], 1.3, 1.85)
    warm_glow = heat_layer("ash_heat_warm_glow", "sprites/light_glow02_add", 28, 13, False, 0.15, 0.29, 2.4, 4.6, 80, 150, [255, 82, 21, 220], [255, 186, 100, 255], [0, -1, 2], [0, 1, 9], [0, 0, 0], 1.0, 0.28)
    hot_smoke = heat_layer("ash_heat_hot_smoke", "particle/particle_smokegrenade", 62, 19, False, 0.84, 1.28, 5.4, 9.2, 38, 78, [91, 72, 61, 155], [190, 140, 104, 220], [0, -5, 22], [0, 5, 42], [0, 0, 20], 1.0, 2.2)
    hot_haze = heat_layer("ash_heat_hot_haze", "sprites/heatwave", 44, 14, False, 0.3, 0.58, 5.8, 10.6, 36, 82, [255, 146, 78, 100], [255, 224, 184, 158], [0, -2, 13], [0, 2, 27], [0, 0, 6], 0.38, 2.25)
    hot_glow = heat_layer("ash_heat_hot_glow", "sprites/light_glow02_add", 36, 24, False, 0.16, 0.32, 3.3, 6.2, 110, 190, [255, 67, 10, 220], [255, 185, 92, 255], [0, -2, 3], [0, 2, 13], [0, 0, 0], 0.7, 0.25)
    hot_sparks = heat_layer("ash_heat_hot_sparks", "effects/spark", 54, 10, True, 0.2, 0.44, 0.5, 1.15, 160, 240, [255, 85, 12, 235], [255, 214, 122, 255], [0, -16, 42], [0, 16, 100], [0, 0, -74], 0.15, 0.05)
    over_smoke = heat_layer("ash_heat_overload_smoke", "particle/particle_smokegrenade", 88, 29, False, 1.02, 1.52, 6.8, 11.8, 60, 115, [75, 60, 53, 185], [180, 116, 82, 235], [0, -8, 32], [0, 8, 55], [0, 0, 28], 0.8, 2.8)
    over_haze = heat_layer("ash_heat_overload_haze", "sprites/heatwave", 62, 21, False, 0.35, 0.75, 8.0, 14.6, 58, 120, [255, 130, 59, 132], [255, 216, 160, 192], [0, -4, 20], [0, 4, 36], [0, 0, 9], 0.32, 3.0)
    over_glow = heat_layer("ash_heat_overload_glow", "sprites/light_glow02_add", 50, 34, False, 0.17, 0.35, 4.5, 8.6, 145, 230, [255, 49, 5, 245], [255, 183, 67, 255], [0, -3, 4], [0, 3, 17], [0, 0, 0], 0.5, 0.2)
    over_sparks = heat_layer("ash_heat_overload_sparks", "effects/spark", 84, 22, True, 0.26, 0.62, 0.65, 1.5, 185, 255, [255, 67, 5, 255], [255, 212, 105, 255], [0, -24, 52], [0, 24, 138], [0, 0, -116], 0.08, 0.03)
    warm = root("ash_pistol_nozzle_heat_warm", [warm_smoke, warm_glow], [[-42, -42, -32], [42, 42, 76]], [255, 167, 94, 255])
    hot = root("ash_pistol_nozzle_heat_hot", [hot_smoke, hot_haze, hot_glow, hot_sparks], [[-48, -48, -36], [48, 48, 84]], [255, 139, 70, 255])
    over = root("ash_pistol_nozzle_heat_overload", [over_smoke, over_haze, over_glow, over_sparks], [[-56, -56, -42], [56, 56, 94]], [255, 112, 48, 255])
    return [warm, hot, over, warm_smoke, warm_glow, hot_smoke, hot_haze, hot_glow, hot_sparks, over_smoke, over_haze, over_glow, over_sparks]


def wind_systems():
    a = wind_ribbon("ash_pistol_wind_ribbon_a", 52, 1.8, 3.25, 74, 144, 0.42, 0.68, 8, 48, 5, [-155, -18, -18], [-95, 18, 18], 295, 1.8, 125, [169, 207, 236, 205], [243, 250, 255, 255])
    b = wind_ribbon("ash_pistol_wind_ribbon_b", 34, 1.05, 2.1, 100, 182, 0.3, 0.51, 5, 34, 8, [-205, -28, -28], [-130, 28, 28], 385, 2.5, -155, [179, 222, 247, 205], [250, 253, 255, 255])
    cloud, motes, surface, dust = wind_cloud(), wind_motes(), surface_flow(), surface_dust()
    wind = root("ash_pistol_suction_wind", [a, b, cloud, motes], [[-150, -75, -75], [150, 75, 75]], [220, 238, 251, 255])
    contact = root("ash_pistol_suction_surface", [surface, dust], [[-36, -36, -28], [36, 36, 28]], [220, 238, 251, 255])
    return [wind, contact, a, b, cloud, motes, surface, dust]


def serialize(definitions):
    root_node = E("untitled", "DmElement")
    root_node.a.append(("particleSystemDefinitions", "element", definitions, True))
    elements, indices = [], {}
    def visit(node):
        if node in indices:
            return
        indices[node] = len(elements)
        elements.append(node)
        for _, kind, value, is_array in node.a:
            if kind == "element":
                for item in value if is_array else [value]:
                    visit(item)
    visit(root_node)
    strings = sorted({"name", *(node.kind for node in elements), *(key for node in elements for key, _, _, _ in node.a)})
    string_ids = {value: i for i, value in enumerate(strings)}
    data = bytearray(HEADER)
    data.extend(pack("<H", len(strings)))
    for value in strings:
        data.extend(value.encode("ascii") + b"\0")
    data.extend(pack("<i", len(elements)))
    for node in elements:
        data.extend(pack("<H", string_ids[node.kind]))
        data.extend(node.name.encode("ascii") + b"\0")
        data.extend(node.uuid)
    for node in elements:
        data.extend(pack("<i", len(node.a)))
        for key, kind, value, is_array in node.a:
            data.extend(pack("<HB", string_ids[key], TYPES[kind] + (ARRAY if is_array else 0)))
            values = value if is_array else [value]
            if is_array:
                data.extend(pack("<i", len(values)))
            for item in values:
                if kind == "element":
                    data.extend(pack("<i", indices[item]))
                elif kind == "string":
                    data.extend(item.encode("ascii") + b"\0")
                elif kind == "int":
                    data.extend(pack("<i", item))
                elif kind == "float":
                    data.extend(pack("<f", item))
                elif kind == "bool":
                    data.extend(pack("<?", item))
                elif kind == "color":
                    data.extend(pack("<4B", *item))
                elif kind == "vector3":
                    data.extend(pack("<3f", *item))
    return bytes(data)


def validate(data, expected):
    if not data.startswith(HEADER):
        raise ValueError("Invalid binary PCF header")
    pos = len(HEADER)
    def read(count):
        nonlocal pos
        value = data[pos:pos + count]
        if len(value) != count:
            raise ValueError("Unexpected EOF")
        pos += count
        return value
    def read_string():
        nonlocal pos
        end = data.find(b"\0", pos)
        if end < 0:
            raise ValueError("Unterminated string")
        value = data[pos:end].decode("ascii")
        pos = end + 1
        return value
    strings = [read_string() for _ in range(unpack_from("<H", read(2))[0])]
    count = unpack_from("<i", read(4))[0]
    elements = []
    for _ in range(count):
        kind = strings[unpack_from("<H", read(2))[0]]
        name = read_string()
        read(16)
        elements.append([kind, name, []])
    sizes = {2: 4, 3: 4, 4: 1, 8: 4, 10: 12}
    for element in elements:
        attrs = element[2]
        for _ in range(unpack_from("<i", read(4))[0]):
            key = strings[unpack_from("<H", read(2))[0]]
            code = read(1)[0]
            is_array = code >= 15
            base = code - ARRAY if is_array else code
            n = unpack_from("<i", read(4))[0] if is_array else 1
            attrs.append(key)
            for _ in range(n):
                if base == 1:
                    ref = unpack_from("<i", read(4))[0]
                    if not 0 <= ref < count:
                        raise ValueError("Invalid element reference")
                elif base == 5:
                    read_string()
                elif base in sizes:
                    read(sizes[base])
                else:
                    raise ValueError("Unknown DMX field type")
    if pos != len(data):
        raise ValueError("Trailing bytes in PCF")
    systems = [x for x in elements if x[0] == "DmeParticleSystemDefinition"]
    names = {x[1] for x in systems}
    if not set(expected).issubset(names):
        raise ValueError("Missing particle definition")
    for node in systems:
        for group in ("renderers", "operators", "initializers", "emitters", "forces", "constraints", "children", "material", "max_particles", "initial_particles", "bounding_box_min", "bounding_box_max"):
            if group not in node[2]:
                raise ValueError("Missing " + group + " in " + node[1])
    return len(data), count, len(systems)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for filename, definitions in (("ash_pistol_wind.pcf", wind_systems()), ("ash_pistol_heat.pcf", heat_systems())):
        data = serialize(definitions)
        size, elements, systems = validate(data, [x.name for x in definitions])
        (OUT / filename).write_bytes(data)
        print(f"{filename}: {size} bytes, {systems} systems, {elements} DMX elements")


if __name__ == "__main__":
    main()

