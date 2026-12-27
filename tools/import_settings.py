"""Write the import settings of every baked texture: VRAM compressed at high quality with mipmaps.

    python3 -I tools/import_settings.py assets
"""
import pathlib, sys

LAYERS = {"surfaces": 8}
for path in sorted(pathlib.Path(sys.argv[1]).rglob("*")):
    if path.suffix not in (".png", ".webp", ".jpg"):
        continue
    side = path.with_name(path.name + ".import")
    if side.exists():
        continue
    normal = path.stem.endswith("_normal")
    if path.parent.name in LAYERS:
        body = f'[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\nsource_file="res://{path}"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/hdr_compression=1\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal=4\nslices/vertical=2\n'
    else:
        body = f'[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://{path}"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/hdr_compression=1\ncompress/normal_map=2\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nprocess/fix_alpha_border=true\nprocess/premult_alpha=false\nprocess/normal_map_invert_y=false\ndetect_3d/compress_to=0\n'
    side.write_text(body)
    print(side)
