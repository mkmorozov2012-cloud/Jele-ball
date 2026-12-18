"""Download the CC0 Poly Haven assets NOVOGRAD uses (idempotent).
Textures/HDRIs go to public/assets/ph; source models go to tools/cache/models and are turned into
light game props by tools/blender/decimate_props.py (output: public/assets/props).

    python tools/fetch_assets.py
"""
import json, os, urllib.request

UA = {'User-Agent': 'novograd-asset-fetch/1.0'}  # the API refuses urllib's default agent
open_url = lambda url: urllib.request.urlopen(urllib.request.Request(url, headers=UA))

ROOT = os.path.join(os.path.dirname(__file__), '..', 'public', 'assets', 'ph')
CACHE = os.path.join(os.path.dirname(__file__), 'cache')
TEXTURES = {  # name -> maps to fetch (1k jpg)
    'asphalt_05': ['nor_gl', 'arm'],
    'coast_sand_01': ['diff', 'nor_gl'],
    'concrete_pavement': ['diff', 'nor_gl', 'arm'],
    'concrete_tile_facade': ['diff', 'nor_gl', 'arm'],
    'box_profile_metal_sheet': ['diff', 'nor_gl', 'arm'],
    'white_stucco': ['diff', 'nor_gl', 'arm'],
    'brick_wall_001': ['diff', 'nor_gl', 'arm'],
    'beige_wall_001': ['diff', 'nor_gl', 'arm'],
    'concrete_floor_02': ['diff', 'nor_gl', 'arm'],
    'leafy_grass': ['diff', 'nor_gl'],
    'forest_ground_04': ['diff'],
    'lichen_rock': ['diff'],
}
HDRIS = ['potsdamer_platz', 'venice_sunset', 'shanghai_bund']
MODELS = ['fire_hydrant', 'metal_trash_can', 'utility_box_01', 'planter_box_01', 'street_lamp_01',
          'painted_wooden_bench', 'outdoor_table_chair_set_01', 'potted_plant_02', 'trashbag', 'concrete_road_barrier',
          'fir_tree_01', 'tree_small_02']  # the two trees are rendered to impostors (tools/blender/tree_impostors.py)


def get(url, path):
    if os.path.exists(path):
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open_url(url) as r, open(path + '.part', 'wb') as f:
        f.write(r.read())
    os.replace(path + '.part', path)
    print('got', os.path.relpath(path, ROOT))


def files(asset):
    with open_url(f'https://api.polyhaven.com/files/{asset}') as r:
        return json.load(r)


for name, maps in TEXTURES.items():
    f = files(name)
    for m in maps:
        key = {'diff': 'Diffuse', 'nor_gl': 'nor_gl', 'arm': 'arm'}[m]
        get(f[key]['1k']['jpg']['url'], os.path.join(ROOT, 'tex', f'{name}_{m}.jpg'))
for name in HDRIS:
    get(files(name)['hdri']['1k']['hdr']['url'], os.path.join(ROOT, 'hdri', f'{name}.hdr'))
for name in MODELS:
    g = files(name)['gltf']['1k']['gltf']
    get(g['url'], os.path.join(CACHE, 'models', name, f'{name}.gltf'))
    for rel, inc in g['include'].items():
        get(inc['url'], os.path.join(CACHE, 'models', name, rel))
