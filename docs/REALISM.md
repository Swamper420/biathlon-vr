# Realism standard

This is the bar for everything that ships in Biathlon VR. If a change breaks a rule here,
it does not go in. The question to ask of any frame is **"could this be a photo from a
helmet camera at Antholz?"**

## 1. The rules

### World
1. **Real scale, real place.** One unit is one metre. The valley is the real Antholz valley, built from
   elevation data. Mountains are kilometres away, not 150 m tall props standing behind the trees.
2. **Nothing glows, floats or points at itself.** No light beams, halos, hovering pickups, rings or arrows
   painted on the snow. Things are found because they are in a sensible place.
3. **Nothing is spotless.** Snow is skied on, wood is weathered, metal is scuffed, paint is chipped.

### Surfaces
4. **Every surface comes from a photograph or a scan.** Flat vertex color is not a material. Vertex color
   may only tint a scanned texture. Built meshes pick a layer from `assets/surfaces`.
5. **Albedo is measured, not picked by eye** (linear values):

   | Material | Albedo |
   | --- | --- |
   | Fresh snow | 0.80 – 0.88, neutral, never tinted blue |
   | Groomed or old snow | 0.65 – 0.78 |
   | Spruce needles | 0.02 – 0.06 |
   | Bark, weathered wood | 0.08 – 0.25 |
   | Alpine gneiss | 0.10 – 0.30 |
   | Painted steel | 0.05 – 0.60, saturation under 75% |
   | Blued gun steel | 0.02 – 0.05, metallic 1 |

6. **Color comes from light.** Shadows on snow are blue because the sky is. Never paint light, shade, rim
   light or bounce into an albedo, and never add emission to something that has no lamp in it.

### Light and camera
7. **One sun, one sky.** The sky is a photograph. Its sun, the `DirectionalLight3D`, the haze and the baked
   valley shadows all use the same direction.
8. **Sun to skylight on snow is about 5:1** on a clear day, and close to 0:1 when overcast.
   Winter sun at 47° N stays under 32° of elevation.
9. **Haze is distance, not decoration.** Every shader uses `haze.gdshaderinc` with the same density.
   Lamps after dark work the same way: `lamplight.gdshaderinc` lights everything from the pools on the snow,
   without light nodes.
10. **The camera is an eye.** No lens flare, chromatic aberration, vignette (outside the comfort option),
    film grain, saturation boost or sparkle bloom. Glow is only for real light sources.

### Models
11. **Silhouette first.** No visible polygon corners on anything held or within 3 m. Beyond that, spend on
    texture before triangles.
12. **Real dimensions.** A biathlon rifle is about 1.1 m and at least 3.5 kg. The one deliberate exception is the
    targets: real ones (45 and 115 mm at 50 m) are smaller than a few headset pixels, so ours are larger.
13. **Distance is baked from the near model.** An impostor is rendered from the mesh it replaces, so nothing pops.

### Interface
14. **If an athlete cannot see it, neither can the player.** No hit counter: look at the targets. No ammo
    counter: count your shots. No wind number: look at the flags. No placing: look at the board by the range.
15. **What is left lives on real objects**: the wrist watch (race time, lap, pulse), the start clock and its
    beeps, the stadium clock and board, the red pennant at your own mat, signs and flags. The only floating text
    allowed is a fault the player must fix, such as lost controllers.
16. **Menus are allowed text; races are not.** `Race aids` is off by default and brings the prompts back.

### Feel
17. **Every event has a cause you could name.** Sound comes from a place and arrives late over distance. Haptics
    match contact. Music does not play during a race.
18. **Effort is felt in the body**: breath, pulse and sight wobble, not a bar.

## 2. Budgets

Realism that drops frames is not realistic. The target is **90 fps in stereo** on a Steam Frame at
*Performance* and on a mid-range PC at *High*.

| | Performance | High |
| --- | --- | --- |
| Triangles on screen | 360 k | 450 k |
| Draw calls | 70 | 90 |
| Texture memory | 90 MB | 140 MB |
| Shadow map | 1024, racers only | 2048, 34 m |
| Mesh trees | nearest 14 | nearest 40 |
| Alpha tested layers | trees only | trees only |

* Mobile renderer only. No screen-space effects, volumetric fog or SDFGI, because they are expensive or broken in stereo.
* Bake whatever does not move. Static light and distant geometry are textures.
* No shader reads more than 8 textures per pixel up close or 4 beyond 60 m.
* Measure with `tests/render_profile.gd --lap` before and after. A median more than 15% slower needs a reason.

## 3. Assets

* Only CC0 or attribution licences. Every source is listed in `assets/CREDITS.md`.
* Sources are fetched and baked by the scripts in `tools/`, so any asset can be rebuilt. Sources are not
  committed, bakes are.
* Textures are power of two and VRAM compressed, at 512 – 1024 px per tiling material.


## 4. Plan

### Done in the first pass

| Area | Before | Now |
| --- | --- | --- |
| Valley | Sculpted props 150 m away | The real valley to 12 km, from LiDAR, with baked mountain shadows |
| Forest | Cone trees | Scanned fir branches near, eight-sided impostors of the same trees beyond |
| Sky and light | Gradient sky, color grading, bloom | Photographed skies, matching sun, AgX without grading, one haze |
| Snow | Blue-tinted, sparkling | Neutral albedo, scanned relief, groomed corduroy, ski tracks |
| Night | Snow lit, people black | One lamp map lights snow, people, buildings and targets |
| Buildings, props | Flat colors | Scanned wood, stone, plaster and steel with settled snow |
| Athletes, hands, guns | Toy colors, rim light | Knit, leather, walnut and steel, sculpted faces, muted suits |
| Effects | Rings, sparks, beams, confetti | Snow dust, a faint trace, vapour |
| Interface | Panels, counters, banners, prompts | A watch, a start clock, flags and targets |
| Sound | Music in races | Race sound only, unless `Race aids` is on |

### Next, in this order

1. **Check it in a headset.** Everything so far was judged on a flat screen. Look at impostor flatness, watch
   legibility, shimmer on corduroy and twigs, and frame time on a Steam Frame.
2. **Fewer triangles at *Performance*.** 350 k now. Thin out the far valley mesh and the crowd first.
3. **People.** The weakest part of the picture. Smooth shoulders and elbows, cloth that folds with the joint, and
   a baked impostor crowd instead of simple figures.
4. **Snow that remembers.** Skis and poles leave marks that stay for the lap, snow sticks to skis and boots, ice on
   the shaded side of the hairpin.
5. **Sound of the place.** Recorded skis, bolt and shots instead of synthesized ones, echo off the real slopes,
   a muffled crowd behind the trees.
6. **Body.** Skis that chatter on ice, legs that shake at the mat, cold fingers on the bolt. Tune against real
   lap speeds and range times.
7. **Weather that changes** within a race: wind shifts, passing cloud, falling light.

Each step ships with before and after screenshots from `tests/look.gd` and a run of `tests/render_profile.gd`.
