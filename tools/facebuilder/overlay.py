import sys, json
from PIL import Image, ImageDraw
d = json.load(open(sys.argv[2])); im = Image.open(sys.argv[1]).convert('RGB'); dr = ImageDraw.Draw(im)
for x, y, z in d['lm']:
    X, Y = x * im.width, y * im.height; dr.ellipse([X-2, Y-2, X+2, Y+2], fill=(255, 40, 40))
im.save(sys.argv[3])
