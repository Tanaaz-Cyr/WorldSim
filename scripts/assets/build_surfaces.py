"""Packs Poly Haven scans (CC0) into two JPEGs per surface: colour × AO, and normal.xy + roughness.
   python build_surfaces.py <scan dir> <out dir>"""
import sys, json, os
import numpy as np
from PIL import Image
from concurrent.futures import ProcessPoolExecutor
SRC, OUT = sys.argv[1:3]; N = 1024
# name, metres per tile, roughness bias, normal strength, metalness  (order = layer index)
L = [("brick_wall_001",2.6,0,1,0),("red_brick_03",2.2,0,1,0),("medieval_red_brick",2.4,0,1.1,0),("castle_brick_07",3.6,0,1.2,0),("white_sandstone_bricks_03",3.2,0,1,0),
("plastered_wall_04",3,0.05,0.8,0),("worn_plaster_wall",3.2,0.05,0.9,0),("clay_plaster",2.6,0.1,1.1,0),("white_stucco",2.2,0.05,0.8,0),("concrete_wall_008",3.6,0,0.8,0),
("concrete_panels",5,0,0.8,0),("asphalt_02",3.6,0.1,1,0),("cobblestone_floor_08",3,0,1.2,0),("concrete_pavers_02",2.4,0,1,0),("rectangular_paving",2.6,0,1,0),
("clay_roof_tiles_02",3,0,1.4,0),("grey_roof_tiles_02",3,0,1.4,0),("roof_slates_02",3.2,0,1.2,0),("thatch_roof_angled",3,0.1,1.4,0),("corrugated_iron_02",2.6,0,1,0.5),
("weathered_planks",2,0,1.1,0),("brown_planks_03",2,0,1,0),("medieval_wood",2,0,1,0),("bark_brown_02",1.4,0.1,1.2,0),("palm_tree_bark",1.4,0.1,1.2,0),
("leafy_grass",1.8,0.1,1.1,0),("sparse_grass",1.8,0.1,1.1,0),("forrest_ground_01",1.8,0.1,1.1,0),("brown_mud_02",3,0.05,1.1,0),("dry_ground_01",3.4,0.05,1.1,0),
("aerial_sand",14,0.1,1,0),("snow_02",3,0,0.9,0),("rock_face",7,0,1.4,0),("gravel_floor_02",2.2,0,1.2,0),("marble_01",2.4,-0.1,0.5,0),
("metal_plate",2,0,0.8,0.8),("rough_linen",0.5,0.1,1,0),("farm_soil",3.4,0.1,1.2,0),("concrete_floor_worn_001",4,0,0.7,0),("beige_wall_001",3,0,0.8,0),
("denim_fabric",0.4,0.1,1,0),("cobblestone_03",3,0,1.1,0)]
def one(a):
    i, (n, tile, rb, ns, me) = a
    o = lambda k: Image.open(f"{SRC}/{n}_{k}.jpg").convert('RGB').resize((N, N), Image.LANCZOS)
    d, nr, arm = np.asarray(o('diff'), float) / 255, np.asarray(o('nor'), float), np.asarray(o('arm'), float) / 255
    lin = np.where(d > .04045, ((d + .055) / 1.055) ** 2.4, d / 12.92) * (0.35 + 0.65 * arm[..., :1])
    s = np.where(lin > .0031308, 1.055 * lin ** (1 / 2.4) - .055, lin * 12.92)
    Image.fromarray((s * 255).clip(0, 255).astype('u1')).save(f"{OUT}/{i:02d}_c.jpg", quality=88)
    Image.fromarray(np.dstack([nr[..., 0], nr[..., 1], arm[..., 1] * 255]).astype('u1')).save(f"{OUT}/{i:02d}_n.jpg", quality=90, subsampling=0)
    return dict(name=n, tile=tile, rough=rb, normal=ns, metal=me, avg=[float(x) for x in lin.reshape(-1, 3).mean(0)])
if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(6) as ex: json.dump(list(ex.map(one, enumerate(L))), open(f"{OUT}/layers.json", 'w'), indent=1)
