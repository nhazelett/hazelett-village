"""Pair unscaled in-engine captures, one contact sheet per display size."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import os

root = Path("proof")
size = os.environ["SIZE"]
w, h = map(int, size.split("x"))
views = "title settings controls creator album playback combat forge_bench combo_studio feel_lab report pause palette build".split()
sheet = Image.new("RGB", (w*4+100, (h+62)*7+84), "#152723")
pen = ImageDraw.Draw(sheet)
font = ImageFont.truetype("game/ui/fonts/AlegreyaSans-Bold.ttf", 32)
pen.text((20, 14), f"Hazelett Village   /   {size}    •    Before and after", "#ebcb89", font)
for i,view in enumerate(views):
    for col,phase in enumerate(("before","after")):
        image = Image.open(root/phase/(view+".png"))
        assert image.size == (w,h), image.size
        x = 20+(i%2*2+col)*(w+20)
        y = 66+i//2*(h+62)
        pen.text((x,y), view.replace("_"," ").title()+"    /    "+phase, "#f9efd8" if not col else "#ebcb89", font)
        sheet.paste(image,(x,y+44))
sheet.save(root/(size+".jpg"), quality=90, subsampling=0)
