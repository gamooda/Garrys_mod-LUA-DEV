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


def spin(cp, rate, axis):
    return op("Movement Rotate Particle Around Axis", [("control point", "int", cp), ("rotation rate", "float", rate), ("rotation axis", "vector3", axis), ("use local space", "bool", True)])


def offset(a, b, cp=0):
    return op("Position Modify Offset Random", [("offset in local space 0/1", "bool", True), ("offset min", "vector3", a), ("offset max", "vector3", b), ("control_point_number", "int", cp)])


def initial_sphere(cp, a, b, vmin, vmax):
    return op("Position Within Sphere Random", [("control_point_number", "int", cp), ("distance_min", "float", a), ("distance_max", "float", b), ("distance_bias", "vector3", [1.0, 1.0, 1.0]), ("speed_in_local_coordinate_system_min", "vector3", vmin), ("speed_in_local_coordinate_system_max", "vector3", vmax)])


def wind_ribbon(name, rate, radius_min, radius_max, life_min, life_max, trail_max, spread, speed_min, speed_max, alpha_min, alpha_max, colour_a, colour_b):
    e = sys(name, "particle/particle_smokegrenade", 180, ([-145, -58, -58], [145, 58, 58]), colour_b)
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, trail_max, 2.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 0.8, [speed_min, -3.0, -3.0], [speed_max, 3.0, 3.0]),
        offset([-0.5, -spread, -spread], [0.5, spread, spread], 1),
        life(life_min, life_max), rad(radius_min, radius_max), alpha(alpha_min, alpha_max), colour(colour_a, colour_b)
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0.0, 0.0, 0.0], 0.02), fade(0.035, 0.72, 0.97), scale(0.95, 0.04)
    ])
    next(a[2] for a in e.a if a[0] == "forces").append(force(0, 4.0))
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(rate))
    return e


def wind_cloud():
    e = sys("ash_pistol_wind_cloud", "particle/particle_smokegrenade", 48, ([-145, -60, -60], [145, 60, 60]), [195, 211, 222, 150])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer())
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 1.0, [130, -2.0, -2.0], [170, 2.0, 2.0]),
        offset([-1.0, -13.0, -13.0], [1.0, 13.0, 13.0], 1),
        life(0.34, 0.52), rad(2.2, 4.2), alpha(16, 36),
        colour([154, 174, 190, 85], [218, 231, 240, 150])
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0.0, 0.0, 0.0], 0.1), fade(0.06, 0.76, 0.98, 0.7), scale(0.62, 1.35)
    ])
    next(a[2] for a in e.a if a[0] == "forces").append(force(0, 2.8))
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(12.0))
    return e


def wind_motes():
    e = sys("ash_pistol_wind_motes", "effects/spark", 92, ([-145, -45, -45], [145, 45, 45]), [222, 239, 248, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, 9.0, 1.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 0.6, [245, -1.5, -1.5], [330, 1.5, 1.5]),
        offset([0.0, -17.0, -17.0], [0.0, 17.0, 17.0], 1),
        life(0.13, 0.23), rad(0.35, 0.72), alpha(118, 205),
        colour([176, 208, 226, 205], [246, 252, 255, 255])
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0.0, 0.0, 0.0], 0.005), fade(0.02, 0.77, 0.98), scale(0.9, 0.02)
    ])
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(26.0))
    return e


def surface_flow():
    e = sys("ash_pistol_surface_flow", "particle/particle_smokegrenade", 110, ([-32, -32, -22], [32, 32, 22]), [224, 240, 251, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, 21.0, 2.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 0.8, [62, -3.0, -1.2], [96, 3.0, 1.2]),
        offset([-0.5, -12.0, -1.2], [0.5, 12.0, 1.2], 1),
        life(0.2, 0.34), rad(0.8, 1.7), alpha(56, 122),
        colour([172, 202, 220, 160], [240, 248, 252, 230])
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0, 0, 0], 0.06), fade(0.03, 0.76, 0.97), scale(0.88, 0.04)
    ])
    next(a[2] for a in e.a if a[0] == "forces").append(force(0, 1.8))
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(34.0))
    return e


def surface_dust():
    e = sys("ash_pistol_surface_dust", "particle/particle_smokegrenade", 80, ([-32, -32, -22], [32, 32, 22]), [224, 240, 251, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer())
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 1.5, [38, -2.5, -1.0], [58, 2.5, 2.0]),
        offset([-2.0, -15.0, -2.0], [2.0, 15.0, 2.0], 1),
        life(0.28, 0.46), rad(2.0, 4.2), alpha(16, 42),
        colour([164, 186, 198, 80], [224, 236, 244, 145])
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0, 0, 0], 0.12), fade(0.06, 0.78, 0.98, 0.65), scale(0.58, 1.35)
    ])
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(14.0))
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




def vortex_ribbon(name, lane_offset, rate):
    e = sys(name, "particle/particle_smokegrenade", 220, ([-155, -112, -112], [155, 112, 112]), [232, 245, 253, 235])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, 100.0, 4.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 2.2, [180.0, -8.0, -8.0], [248.0, 8.0, 8.0]),
        offset([-0.8, lane_offset[0] - 7.0, lane_offset[1] - 7.0], [0.8, lane_offset[0] + 7.0, lane_offset[1] + 7.0], 1),
        life(0.62, 0.62), rad(12.5, 19.0), alpha(68, 145),
        colour([151, 190, 215, 145], [242, 250, 255, 245])
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0.0, 0.0, 0.0], 0.018), spin(0, 300.0, [1.0, 0.0, 0.0]),
        fade(0.035, 0.84, 0.99), scale(1.08, 0.16)
    ])
    next(a[2] for a in e.a if a[0] == "forces").append(force(0, 3.2))
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(rate))
    return e


def vortex_haze():
    e = sys("ash_vortex_haze", "particle/particle_smokegrenade", 150, ([-155, -118, -118], [155, 118, 118]), [199, 222, 239, 165])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer())
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 5.0, [92.0, -5.0, -5.0], [148.0, 5.0, 5.0]),
        offset([-2.0, -42.0, -42.0], [2.0, 42.0, 42.0], 1),
        life(0.86, 1.12), rad(16.0, 28.0), alpha(25, 66),
        colour([130, 159, 183, 75], [214, 233, 246, 165])
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0.0, 0.0, 8.0], 0.18), fade(0.1, 0.78, 0.99, 0.72), scale(0.72, 1.62)
    ])
    next(a[2] for a in e.a if a[0] == "forces").append(force(0, 1.8))
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(46.0))
    return e


def vortex_motes():
    e = sys("ash_vortex_motes", "effects/spark", 140, ([-155, -92, -92], [155, 92, 92]), [230, 246, 255, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, 25.0, 1.5))
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 2.0, [220.0, -22.0, -22.0], [335.0, 22.0, 22.0]),
        offset([0.0, -30.0, -30.0], [0.0, 30.0, 30.0], 1),
        life(0.25, 0.4), rad(1.1, 2.0), alpha(145, 240),
        colour([157, 211, 243, 220], [247, 253, 255, 255])
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0.0, 0.0, 0.0], 0.012), spin(0, 360.0, [1.0, 0.0, 0.0]),
        fade(0.025, 0.76, 0.99), scale(1.0, 0.08)
    ])
    next(a[2] for a in e.a if a[0] == "forces").append(force(0, 2.2))
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(54.0))
    return e


def vortex_core():
    e = sys("ash_vortex_core", "sprites/light_glow02_add", 140, ([-155, -72, -72], [155, 72, 72]), [238, 250, 255, 255])
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, 58.0, 3.0))
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(1, 0.0, 1.8, [220.0, -5.0, -5.0], [290.0, 5.0, 5.0]),
        offset([-0.5, -6.0, -6.0], [0.5, 6.0, 6.0], 1),
        life(0.5, 0.62), rad(6.5, 10.5), alpha(88, 178),
        colour([168, 218, 249, 175], [250, 255, 255, 255])
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion([0.0, 0.0, 0.0], 0.012), spin(0, 240.0, [1.0, 0.0, 0.0]),
        fade(0.025, 0.8, 0.99), scale(1.0, 0.08)
    ])
    next(a[2] for a in e.a if a[0] == "forces").append(force(0, 3.0))
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(48.0))
    return e


def vortex_systems():
    a = vortex_ribbon("ash_vortex_ribbon_a", [-10.0, -5.0], 30.0)
    b = vortex_ribbon("ash_vortex_ribbon_b", [10.0, -5.0], 30.0)
    c = vortex_ribbon("ash_vortex_ribbon_c", [0.0, 11.0], 30.0)
    core, motes, haze = vortex_core(), vortex_motes(), vortex_haze()
    flow = root("ash_pistol_suction_wind", [a, b, c, core, motes, haze], [[-160, -95, -95], [160, 95, 95]], [230, 246, 255, 255])
    surface, dust = surface_flow(), surface_dust()
    contact = root("ash_pistol_suction_surface", [surface, dust], [[-36, -36, -28], [36, 36, 28]], [220, 238, 251, 255])
    return [flow, contact, a, b, c, core, motes, haze, surface, dust]


def flame_layer(name, material, maximum, rate, trail_max, life_min, life_max, radius_min, radius_max, alpha_min, alpha_max, color_a, color_b, speed_min, speed_max, speed_spread, position_spread, gravity, drag, scale_end):
    e = sys(name, material, maximum, ([-36, -125, -125], [315, 125, 125]), color_b)
    next(a[2] for a in e.a if a[0] == "renderers").append(renderer(True, trail_max, 3.0) if trail_max > 0 else renderer())
    next(a[2] for a in e.a if a[0] == "initializers").extend([
        initial_sphere(0, 0.0, 3.2, [speed_min, -speed_spread, -speed_spread], [speed_max, speed_spread, speed_spread]),
        offset([-0.8, -position_spread, -position_spread], [0.8, position_spread, position_spread], 0),
        life(life_min, life_max), rad(radius_min, radius_max), alpha(alpha_min, alpha_max), colour(color_a, color_b)
    ])
    next(a[2] for a in e.a if a[0] == "operators").extend([
        motion(gravity, drag), fade(0.035, 0.78, 0.99, 0.98), scale(0.96, scale_end)
    ])
    next(a[2] for a in e.a if a[0] == "emitters").append(emitter(rate))
    return e


def flame_systems():
    outer_tongues = flame_layer("ash_flame_outer_tongues", "sprites/flamelet1", 230, 170.0, 92.0, 0.52, 0.66, 12.0, 20.0, 185, 255, [255, 48, 2, 245], [255, 190, 72, 255], 320.0, 415.0, 28.0, 5.0, [0.0, 0.0, 12.0], 0.055, 0.08)
    tongues_b = flame_layer("ash_flame_tongues_b", "sprites/flamelet2", 210, 145.0, 84.0, 0.58, 0.72, 10.0, 17.0, 148, 232, [255, 72, 4, 220], [255, 165, 52, 250], 285.0, 390.0, 52.0, 10.0, [0.0, 0.0, 10.0], 0.065, 0.12)
    core = flame_layer("ash_flame_core", "sprites/light_glow02_add", 200, 145.0, 72.0, 0.46, 0.58, 8.5, 14.0, 178, 252, [255, 73, 4, 238], [255, 225, 125, 255], 350.0, 450.0, 22.0, 3.0, [0.0, 0.0, 8.0], 0.045, 0.04)
    white_core = flame_layer("ash_flame_white_core", "sprites/light_glow02_add", 130, 82.0, 54.0, 0.4, 0.52, 4.8, 8.5, 178, 245, [255, 163, 42, 235], [255, 252, 221, 255], 380.0, 500.0, 12.0, 1.5, [0.0, 0.0, 2.0], 0.03, 0.03)
    sparks = flame_layer("ash_flame_embers", "effects/spark", 110, 42.0, 27.0, 0.32, 0.52, 0.9, 1.8, 165, 255, [255, 43, 2, 245], [255, 220, 118, 255], 280.0, 445.0, 105.0, 18.0, [0.0, 0.0, -95.0], 0.018, 0.015)
    smoke = flame_layer("ash_flame_smoke", "particle/particle_smokegrenade", 125, 32.0, 0.0, 0.86, 1.22, 15.0, 24.0, 18, 56, [78, 45, 28, 68], [159, 97, 55, 162], 115.0, 175.0, 42.0, 25.0, [0.0, 0.0, 16.0], 0.42, 2.0)
    main = root("ash_pistol_flame_stream", [outer_tongues, tongues_b, core, white_core, sparks, smoke], [[-36, -125, -125], [320, 125, 125]], [255, 145, 48, 255])
    return [main, outer_tongues, tongues_b, core, white_core, sparks, smoke]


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
    roots = [x for x in elements if x[0] == "DmElement"]
    if len(roots) != 1 or "particleSystemDefinitions" not in roots[0][2]:
        raise ValueError("Invalid DmElement root or particleSystemDefinitions array")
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
    for filename, definitions in (("ash_pistol_wind.pcf", vortex_systems()), ("ash_pistol_heat.pcf", heat_systems()), ("ash_pistol_flame.pcf", flame_systems())):
        data = serialize(definitions)
        size, elements, systems = validate(data, [x.name for x in definitions])
        (OUT / filename).write_bytes(data)
        print(f"{filename}: {size} bytes, {systems} systems, {elements} DMX elements")


if __name__ == "__main__":
    main()

