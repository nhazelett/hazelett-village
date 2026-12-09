"""Original blacksmith details, village fixtures and stockpile contents."""
import math
from cabin import BOARDS, bench

def lantern(m,hanging):
    if hanging:
        m.beam((0,-.02,0),(0,-.02,.29),.038,.04,"iron")
        m.slab((0,-.064,.015),(.075,.125,.03),"iron")
        m.beam((0,-.03,.29),(0,-.17,.29),.032,.032,"iron",sides=6)
        top,zc=-.17,.29
    else:
        m.beam((0,0,0),(0,1.12,0),.153,.15,"chestnut",taper=.91)
        m.beam((0,.015,0),(0,.225,0),.167,.167,"weathered")
        m.slab((0,1.097,0),(.17,.04,.17),"iron")
        top,zc=1.635,0
    def tier(h,r):
        return [(r*math.cos(math.pi/4+i*math.pi/2),h,zc-r*math.sin(math.pi/4+i*math.pi/2)) for i in range(4)]
    uv=[(0,0),(1,0),(1,1),(0,1)]
    lower=top-.551
    m.rings([tier(lower,.18),tier(lower+.04,.23),tier(lower+.075,.19)],["iron"],"steel",uv)
    m.rings([tier(lower+.071,.163),tier(top-.164,.21)],["glass","glass","light","glass"],"glass",uv)
    for i in range(4):
        m.beam(tier(lower+.058,.191)[i],tier(top-.143,.223)[i],.024,.023,"iron",cap="steel",sides=4)
    m.rings([tier(top-.15,.25),tier(top-.121,.25),tier(top-.037,.09),tier(top-.018,.045)],["iron","steel","iron","iron"],"brass",uv)
    m.beam((0,top-.04,zc),(0,top,zc),.045,.045,"brass",sides=6)

def notice_board(m):
    for x in [-.90,.90]:
        m.beam((x,0,0),(x,2.25,0),.19,.20,"chestnut",taper=.93)
        m.stone((x,.105,0),(.34,.22,.32),7+int(x*2))
    for j in range(7):
        m.beam(((j-3)*.231,.69,0),((j-3)*.231,1.99,0),.229,.088,BOARDS[j])
    for y in [.71,1.99]:
        m.slab((0,y,.03),(1.83,.137,.135),"honey")
    for x in [-.81,.81]:
        m.beam((x,1.86,.07),(x,2.12,.38),.095,.115,"bark")
    for sign in [-1,1]:
        for i in range(9):
            x=(i-4)*.246
            m.slab((x,2.262,sign*.226),(.242,.072,.57),BOARDS[(i+2)%8],sign*.49)
    m.beam((-1.16,2.384,0),(1.16,2.384,0),.16,.13,"cedar")
    for k,(x,y,w,h) in enumerate([(-.53,1.15,.32,.40),(-.13,1.54,.41,.61),(.34,1.67,.33,.36),(.37,1.11,.36,.46)]):
        z=.076+k*.002
        off=.024*(1 if k%2 else -1)
        m.face([(x-w/2+off,y-h/2,z+.014),(x+w/2+off,y-h/2+.018,z+.012),(x+w/2,y+h/2,z),(x-w/2,y+h/2,z)],"paper" if k%2 else "paper2")
        for j in range(3+k%2):
            half=w*(.245+.045*((k+j)%3))
            line=y+h*.17-j*.045
            m.face([(x-half,line,z+.013),(x+half,line,z+.013),(x+half,line+.009,z+.013),(x-half,line+.009,z+.013)],"ink")
        m.slab((x,y+h*.39,z+.005),(.028,.034,.022),"iron")
    m.beam((.96,1.91,0),(1.23,1.91,.02),.06,.072,"iron")
    m.beam((1.21,1.91,.02),(1.21,1.76,.02),.035,.035,"iron",sides=6)
    def ring(y,r):
        return [(1.21+r*math.cos(i*math.tau/8),y,.02-r*math.sin(i*math.tau/8)) for i in range(8)]
    m.rings([ring(1.48,.145),ring(1.51,.147),ring(1.56,.108),ring(1.69,.088),ring(1.75,.035)],["brass"],"brass",[(.5+.46*math.cos(i*math.tau/8),.5+.46*math.sin(i*math.tau/8)) for i in range(8)])
    m.beam((1.21,1.49,.02),(1.21,1.32,.02),.025,.025,"rope",sides=5)

def hearth(m):
    for i in range(12):
        angle=i*math.tau/12+.06
        m.stone((.90*math.cos(angle),.15,.90*math.sin(angle)),(.43,.34+(i%3)*.033,.43),i,["stone","slate","granite","stone"][i%4])
    for i in range(4):
        a=i*1.04
        m.beam((.72*math.cos(a),.12,.72*math.sin(a)),(-.24*math.cos(a),.49,-.24*math.sin(a)),.20,.21,["char","bark","char","soot"],cap="old_end",sides=7)
    for i in range(5):
        angle=i*2.399
        m.beam((.34*math.cos(angle),.14,.34*math.sin(angle)),(.12*math.cos(angle),.25,.12*math.sin(angle)),.14,.13,"coals",cap="coals",sides=5)
