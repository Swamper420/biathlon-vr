# Asset sources

Everything in this folder is baked by the scripts in `tools/` from the sources below.
`python3 -I tools/fetch.py CACHE_DIR` downloads them all.

## Poly Haven, CC0 1.0

<https://polyhaven.com/license>. Asset pages are `https://polyhaven.com/a/<name>`.

| Used for | Assets |
| --- | --- |
| Skies (`sky/`) | autumn_field_puresky, wasteland_clouds_puresky, mud_road_puresky, qwantani_moon_noon_puresky |
| Trees (`trees/`) | fir_tree_01 (twigs and bark) |
| Snow, rock, wood, plaster, metal and cloth (`snow/`, `surfaces/`, `valley/rock.jpg`, `cloth/`) | snow_01, snow_02, rock_face_03, cliff_side, rock_wall_08, pine_bark, bark_brown_02, weathered_brown_planks, brown_planks_05, beige_wall_001, concrete_wall_006, blue_metal_plate, aerial_rocks_02, marble_cliff_03, dark_wood, box_profile_metal_sheet, rough_pine_door, cotton_jersey, leather_red_02 |

The list is what `tools/fetch.py` downloads. Not every material ends up in a bake.

## Elevation (`valley/`)

* Terrain and surface models at 2.5 m (DTM and DSM), Autonomous Province of Bolzano – South Tyrol,
  [CC0 1.0](https://data.civis.bz.it).
* Terrain Tiles by Mapzen/Tilezen for the surroundings,
  [required attribution](https://github.com/tilezen/joerd/blob/master/docs/attribution.md):
  * Europe terrain data produced using Copernicus data and information funded by the European Union – EU-DEM layers.
  * Austria terrain data © offene Daten Österreichs – Digitales Geländemodell (DGM) Österreich.
  * Global GMTED2010 and SRTM terrain data courtesy of the U.S. Geological Survey.

## Course layout

Drawn by hand with the Antholz trails on [OpenStreetMap](https://www.openstreetmap.org/copyright)
as a reference, © OpenStreetMap contributors.
