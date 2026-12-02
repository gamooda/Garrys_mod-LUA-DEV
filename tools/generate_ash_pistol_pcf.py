from pathlib import Path
from struct import pack
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "addons" / "ash_pistol" / "particles"
HEADER = b"<!-- dmx encoding binary 2 format pcf 2 -->\n\0"
IDS = {"element": 1, "int": 2, "float": 3, "bool": 4, "string": 5, "color": 8, "vector3": 10}


class Element:
    def __init__(self, name, kind):
        self.name = name
        self.kind = kind
        self.uuid = uuid4()
        self.attrs = []

    def add(self, name, kind, value):
        self.attrs.append((name, kind, value, False))

    def array(self, name, values):
        self.attrs.append((name, "element", values, True))


def op(name, fields):
    node = Element(name, "DmeParticleOperator")
    node.add("functionName", "string", name)
    node.add("operator enabled", "bool", True)
    for key in ("operator start fadein", "operator end fadein", "operator start fadeout", "operator end fadeout", "operator fade oscillate"):
        node.add(key, "float", 0.0)
    for key, kind, value in fields:
        node.add(key, kind, value)
    return node


def system(name, material, maximum, low, high, radius, colour):
    node = Element(name, "DmeParticleSystemDefinition")
    for key, kind, value in [
        ("material", "string", material),
        ("max_particles", "int", maximum),
        ("initial_particles", "int", 0),
        ("bounding_box_min", "vector3", low),
        ("bounding_box_max", "vector3", high),
        ("radius", "float", radius),
        ("color", "color", colour),
        ("view model effect", "bool", True),
    ]:
        node.add(key, kind, value)
    for key in ("renderers", "operators", "initializers", "emitters", "forces", "constraints", "children"):
        node.array(key, [])
    return node


def append(node, group, child):
    for entry in node.attrs:
        if entry[0] == group:
            entry[2].append(child)
            return
    raise KeyError(group)


def wind():
    p = system("ash_pistol_suction_wind", "particle/particle_smokegrenade.vmt", 110, (-18.0, -30.0, -30.0), (124.0, 30.0, 30.0), 1.2, (216, 236, 250, 255))
    append(p, "renderers", op("render_sprite_trail", [("animation rate", "float", 0.1), ("length fade in time", "float", 0.035), ("max length", "float", 52.0), ("min length", "float", 5.0)]))
    append(p, "initializers", op("Position Within Sphere Random", [("control_point_number", "int", 1), ("distance_min", "float", 0.0), ("distance_max", "float", 4.0), ("distance_bias", "vector3", (1.0, 1.0, 1.0)), ("speed_min", "float", 0.0), ("speed_max", "float", 0.0), ("speed_in_local_coordinate_system_min", "vector3", (0.0, 0.0, 0.0)), ("speed_in_local_coordinate_system_max", "vector3", (0.0, 0.0, 0.0))]))
    append(p, "initializers", op("Velocity Random", [("control_point_number", "int", 1), ("random_speed_min", "float", 0.0), ("random_speed_max", "float", 0.0), ("speed_in_local_coordinate_system_min", "vector3", (230.0, -5.0, -5.0)), ("speed_in_local_coordinate_system_max", "vector3", (315.0, 5.0, 5.0))]))
    append(p, "initializers", op("Lifetime Random", [("lifetime_min", "float", 0.25), ("lifetime_max", "float", 0.38)]))
    append(p, "initializers", op("Radius Random", [("radius_min", "float", 0.22), ("radius_max", "float", 0.52)]))
    append(p, "initializers", op("Color Random", [("color1", "color", (170, 211, 239, 190)), ("color2", "color", (226, 242, 255, 215))]))
    append(p, "operators", op("Movement Basic", [("gravity", "vector3", (0.0, 0.0, 0.0)), ("drag", "float", 0.22), ("max constraint passes", "int", 1)]))
    append(p, "operators", op("Alpha Fade and Decay", [("start_alpha", "float", 0.62), ("end_alpha", "float", 0.0), ("start_fade_in_time", "float", 0.0), ("end_fade_in_time", "float", 0.08), ("start_fade_out_time", "float", 0.48), ("end_fade_out_time", "float", 1.0)]))
    append(p, "operators", op("Radius Scale", [("radius_start_scale", "float", 0.75), ("radius_end_scale", "float", 0.12), ("start_time", "float", 0.0), ("end_time", "float", 1.0), ("ease_in_and_out", "bool", True), ("scale_bias", "float", 0.0)]))
    append(p, "emitters", op("emit_continuously", [("emission_start_time", "float", 0.0), ("emission_rate", "float", 36.0), ("emission_duration", "float", 0.0), ("scale emission to used control points", "float", 0.0), ("use parent particles for emission scaling", "bool", False)]))
    return p


def heat():
    p = system("ash_pistol_nozzle_heat", "particle/particle_smokegrenade.vmt", 34, (-22.0, -22.0, -18.0), (22.0, 22.0, 48.0), 5.0, (255, 179, 119, 255))
    append(p, "renderers", op("render_animated_sprites", [("animation_fit_lifetime", "bool", False), ("use animation rate as FPS", "bool", False), ("animation rate", "float", 0.0), ("orientation_type", "int", 0)]))
    append(p, "initializers", op("Position Within Sphere Random", [("control_point_number", "int", 0), ("distance_min", "float", 0.0), ("distance_max", "float", 1.8), ("distance_bias", "vector3", (1.0, 1.0, 1.0)), ("speed_min", "float", 1.5), ("speed_max", "float", 5.0)]))
    append(p, "initializers", op("Lifetime Random", [("lifetime_min", "float", 0.72), ("lifetime_max", "float", 1.12)]))
    append(p, "initializers", op("Radius Random", [("radius_min", "float", 3.0), ("radius_max", "float", 5.4)]))
    append(p, "initializers", op("Color Random", [("color1", "color", (194, 139, 103, 255)), ("color2", "color", (238, 178, 126, 255))]))
    append(p, "operators", op("Movement Basic", [("gravity", "vector3", (0.0, 0.0, 16.0)), ("drag", "float", 1.35), ("max constraint passes", "int", 1)]))
    append(p, "operators", op("Alpha Fade and Decay", [("start_alpha", "float", 0.22), ("end_alpha", "float", 0.0), ("start_fade_in_time", "float", 0.0), ("end_fade_in_time", "float", 0.13), ("start_fade_out_time", "float", 0.36), ("end_fade_out_time", "float", 1.0)]))
    append(p, "operators", op("Radius Scale", [("radius_start_scale", "float", 0.52), ("radius_end_scale", "float", 2.35), ("start_time", "float", 0.0), ("end_time", "float", 1.0), ("ease_in_and_out", "bool", True), ("scale_bias", "float", 0.0)]))
    append(p, "emitters", op("emit_continuously", [("emission_start_time", "float", 0.0), ("emission_rate", "float", 5.0), ("emission_duration", "float", 0.0), ("scale emission to used control points", "float", 0.0), ("use parent particles for emission scaling", "bool", False)]))
    return p


def serialize(particles):
    root = Element("untitled", "DmElement")
    root.array("particleSystemDefinitions", particles)
    elements = [root, *particles]
    for particle in particles:
        for _, _, value, is_array in particle.attrs:
            if is_array:
                elements.extend(value)
    strings = sorted({"name", *(element.kind for element in elements), *(key for element in elements for key, _, _, _ in element.attrs)})
    string_ids = {value: index for index, value in enumerate(strings)}
    element_ids = {element.uuid: index for index, element in enumerate(elements)}
    out = bytearray(HEADER)
    out.extend(pack("<h", len(strings)))
    for value in strings:
        out.extend(value.encode("ascii") + b"\0")
    out.extend(pack("<i", len(elements)))
    for element in elements:
        out.extend(pack("<h", string_ids[element.kind]))
        out.extend(element.name.encode("ascii") + b"\0")
        out.extend(element.uuid.bytes_le)
    for element in elements:
        out.extend(pack("<i", len(element.attrs)))
        for key, kind, value, is_array in element.attrs:
            out.extend(pack("<h", string_ids[key]))
            out.extend(pack("<B", IDS[kind] + (14 if is_array else 0)))
            values = value if is_array else [value]
            if is_array:
                out.extend(pack("<i", len(values)))
            for item in values:
                if kind == "element":
                    out.extend(pack("<i", element_ids[item.uuid]))
                elif kind == "string":
                    out.extend(item.encode("ascii") + b"\0")
                elif kind == "int":
                    out.extend(pack("<i", item))
                elif kind == "float":
                    out.extend(pack("<f", item))
                elif kind == "bool":
                    out.extend(pack("<?", item))
                elif kind == "color":
                    out.extend(pack("<4B", *item))
                elif kind == "vector3":
                    out.extend(pack("<3f", *item))
    return bytes(out)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for filename, definition in (("ash_pistol_wind.pcf", wind()), ("ash_pistol_heat.pcf", heat())):
        blob = serialize([definition])
        if not blob.startswith(HEADER):
            raise ValueError("Invalid PCF header")
        (OUT / filename).write_bytes(blob)
        print(f"{filename}: {len(blob)} bytes")


if __name__ == "__main__":
    main()
