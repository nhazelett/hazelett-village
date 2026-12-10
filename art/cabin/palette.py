"""Paint the shared cabin colour atlas. Horizontal grain follows the first UV axis."""
import math
import struct
import zlib
from pathlib import Path

SWATCHES = {
    "bark": "#80543b", "umber": "#694331", "chestnut": "#996744", "honey": "#b78151",
    "plank": "#a3724e", "edge": "#c49361", "cedar": "#aa7450", "shingle": "#93674c",
    "end": "#c99360", "old_end": "#a97c52", "moss": "#707246", "shadow": "#513a30",
    "iron": "#45413e", "steel": "#77706a", "brass": "#b68a46", "rope": "#a58358",
    "stone": "#807b78", "granite": "#99918a", "slate": "#66676a", "char": "#413a39",
    "paper": "#d3b788", "paper2": "#e1c99a", "ink": "#876843", "glass": "#ed9f42",
    "light": "#ffe19a", "coals": "#c2562f", "grass": "#7c804c", "soot": "#362c29",
    "shake": "#ac805e", "weathered": "#917159", "darkwood": "#795239", "ochre": "#bb8a61",
}
CELL = 80
COLS = 8
WOOD = set(list(SWATCHES)[:8] + ["shadow", "shake", "weathered", "darkwood", "ochre"])

def atlas_uv(name, u, v):
    cell = list(SWATCHES).index(name)
    return ((cell % COLS + 0.06 + 0.88*u)/COLS, 1-(cell//COLS + 0.06 + 0.88*v)/4)

def write_palette(path):
    rows = []
    for y in range(CELL*4):
        row = bytearray([0])
        for x in range(CELL*COLS):
            idx = (y//CELL)*COLS+x//CELL
            name, hexcode = list(SWATCHES.items())[idx]
            u = (x % CELL)/CELL
            v = (y % CELL)/CELL
            color = bytes.fromhex(hexcode[1:])
            value = 0
            if name in WOOD:
                knot = math.exp(-((u-.33-.035*(idx%5))/.22)**2)
                bent = v+.022*math.sin(8*u+idx)+knot*.087*math.sin((v-.49)*9)
                wave = bent*9.3+.16*math.sin(14*u+idx)
                value = 3.5*math.sin(wave*math.tau)-12*max(0, math.cos(wave*math.tau))**12
                ring = math.hypot((u-.44)*2.7, (v-.54)*7.9)
                if .30 < ring < .46 or .64 < ring < .75:
                    value -= 17
                if abs(v-(.16+idx%4*.14+.019*math.sin(u*9))) < .009 and .21<u<.79:
                    value -= 25
            elif name in ("end","old_end"):
                dx, dy = u-.47, v-.53
                angle = math.atan2(dy, dx)
                rad = math.hypot(dx,dy)
                ring = rad*9 + .14*math.sin(3*angle+rad*11) + .055*math.sin(8*angle)
                value = -30*max(0,math.cos(ring*math.tau))**7+4*math.sin(ring*math.tau)
                if rad>.22 and abs(math.sin(angle*1.5+rad*.8))<.036:
                    value -= 34
            elif name in ("glass","light"):
                value = 12*math.sin(v*math.pi) + 12*(1-v) - 17*abs(u-.48)
            else:
                value = 2.6*math.sin(u*6+v*3+idx)
            row.extend(max(0,min(255,round(c+value))) for c in color)
        rows.append(row)
    def chunk(kind, data):
        return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data))
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">2I5B",CELL*COLS,CELL*4,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(b"".join(rows),9))+chunk(b"IEND",b""))
