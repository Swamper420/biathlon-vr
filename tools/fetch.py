"""Download the CC0 and open-data sources that the bakes in this folder start from.

    python3 -I tools/fetch.py CACHE_DIR

Sources are cached and never committed. Licences are in assets/CREDITS.md.
"""
import concurrent.futures as cf, json, math, pathlib, sys, urllib.request

UA = {"User-Agent": "asset-fetch/1.0"}
API = "https://api.polyhaven.com/files/"
SKIES = {"autumn_field_puresky": "4k", "wasteland_clouds_puresky": "4k", "mud_road_puresky": "4k", "qwantani_moon_noon_puresky": "4k"}
MATERIALS = ["snow_02", "snow_01", "rock_face_03", "cliff_side", "rock_wall_08", "pine_bark", "bark_brown_02",
             "weathered_brown_planks", "brown_planks_05", "beige_wall_001", "concrete_wall_006", "blue_metal_plate",
             "aerial_rocks_02", "marble_cliff_03", "dark_wood", "box_profile_metal_sheet", "rough_pine_door",
             "cotton_jersey", "leather_red_02"]
MODELS = {"fir_sapling_medium": "1k", "fir_tree_01": None}
# Terrarium tiles around the Suedtirol Arena, Antholz.
LAT, LON, ZOOM, REACH = 46.8862, 12.1586, 13, 4
# The same place in UTM 32N, for the LiDAR models of the Province of Bolzano.
EAST, NORTH = 740636, 5197362
LIDAR = "https://geoservices9.civis.bz.it/geoserver/ows?service=WCS&version=2.0.1&request=GetCoverage&format=image/tiff&coverageId=p_bz-Elevation__Digital"


def read(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=100).read()


def save(job):
    url, path = job
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(read(url))
    return path.stat().st_size


def main(cache):
    jobs = []
    for name, size in SKIES.items():
        files = json.loads(read(API + name))
        jobs.append((files["hdri"][size]["hdr"]["url"], cache / "sky" / f"{name}.hdr"))
    for name in MATERIALS:
        try:
            files = json.loads(read(API + name))
        except Exception as error:
            print("skip", name, error)
            continue
        for part in ("Diffuse", "nor_gl", "Rough", "Displacement", "AO"):
            if part in files:
                jobs.append((files[part]["1k"]["jpg"]["url"], cache / "material" / name / f"{part}.jpg"))
    twig = json.loads(read(API + "fir_tree_01"))
    for part in ("twig_diff", "twig_alpha", "twig_nor_gl", "bark_diff", "bark_nor_gl"):
        kind = twig[part]["2k"]
        jobs.append(((kind.get("png") or kind["jpg"])["url"], cache / "fir" / f"{part}{'.png' if 'png' in kind else '.jpg'}"))
    n = 2 ** ZOOM
    x = int((LON + 180) / 360 * n)
    y = int((1 - math.asinh(math.tan(math.radians(LAT))) / math.pi) / 2 * n)
    for i in range(x - REACH, x + REACH + 1):
        for j in range(y - REACH, y + REACH + 1):
            jobs.append((f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{ZOOM}/{i}/{j}.png", cache / "dem" / f"{ZOOM}_{i}_{j}.png"))
    for part, model in (("ground", "TerrainModel-2.5m"), ("surface", "ElevationModel-2.5m")):
        for size, reach, step in (("near", 2000, 2000), ("wide", 8000, 4000)):
            for i in range(-reach, reach, step):
                for j in range(-reach, reach, step):
                    box = f"&subset=E({EAST + i},{EAST + i + step})&subset=N({NORTH + j},{NORTH + j + step})"
                    if size == "wide":
                        box += "&scaleFactor=0.5"
                    jobs.append((LIDAR + model + box, cache / "lidar" / f"{part}_{size}_{i}_{j}.tif"))
    with cf.ThreadPoolExecutor(8) as pool:
        print(len(jobs), "files,", sum(pool.map(save, jobs)) >> 20, "MB")


main(pathlib.Path(sys.argv[1]))
