"""Wooden snap pieces and movable furnishings. X spans a wall. +Z faces out."""
import math
from meshkit import Model

BARK = ["bark","chestnut","bark","darkwood","umber","chestnut","bark","umber"]
BOARDS = ["plank","cedar","honey","chestnut","ochre","plank","cedar","edge"]

def floor(m):
    for x in [-.85,.85]:
        for z in [-.84,.84]:
            m.beam((x,-.18,z),(x,-.064,z),.22,.24,"darkwood")
        m.beam((x,-.090,-.97),(x,-.090,.97),.19,.061,"bark")
    for i in range(8):
        x=(i-3.5)*.25
        m.beam((x,-.039,-.998),(x,-.039,.998),.247,.078,BOARDS[i],taper=.992)
        for z in [-.84,.84]:
            m.slab((x+.041,.0003,z),(.019,.001,.022),"iron")

def logwall(m,kind):
    dz=.068 if kind=="wall" else .08
    for i in range(7):
        y=(i+.5)*2.4/7
        if kind=="doorway" and i<6:
            spans=[(-1,-.64),(.64,1)]
        elif kind=="window" and i in [2,3,4,5]:
            spans=[(-1,-.59),(.59,1)]
        else:
            spans=[(-1,1)]
        for left,right in spans:
            if right-left<.5:
                m.slab(((left+right)/2,y,0),(right-left,.336,2*dz),"bark")
            else:
                m.beam((left,y,0),(right,y,0),2*dz,.375,BARK,cap="old_end",sides=8,twist=math.pi/8)
        for sign in [-1,1]:
            x=sign*(.855+(i%2)*.008)
            m.beam((x,y,-dz-.006),(x,y,dz+.006),.282,.319,"bark",sides=9,twist=.11*i)
    if kind=="doorway":
        for x in [-.658,.658]:
            m.slab((x,1.04,0),(.055,2.08,.171),"honey")
        m.slab((0,2.105,0),(1.35,.10,.17),"edge")
    if kind=="window":
        for y in [.768,1.959]:
            m.slab((0,y,0),(1.2,.195,.138),"bark")
        for z in [-.078,.078]:
            for y in [.862,1.865]:
                m.slab((0,y,z),(1.36,.11,.04),"honey")
            for x in [-.56,.56]:
                m.slab((x,1.357,z),(.077,.96,.044),"edge")
            m.slab((0,1.38,z),(1.12,.054,.045),"darkwood")
            m.slab((0,1.36,z),(.053,.96,.045),"darkwood")
            for sign in [-1,1]:
                for j in range(2):
                    m.slab((sign*(.61+j*.10),1.365,z*1.17),(.099,.85,.045),["honey","cedar"][j])
                for y in [1.06,1.67]:
                    m.slab((sign*.66,y,z*1.36),(.217,.065,.024),"iron")
        pane=[(-.535,.88,0),(.535,.88,0),(.535,1.84,0),(-.535,1.84,0)]
        m.face(pane,"glass"); m.face(pane[::-1],"glass")

def door(m,opened):
    for i in range(6):
        x=(i-2.5)*.20
        m.beam((x,.012,0),(x,2.011-.014*(i%2),0),.197,.078,BOARDS[i],taper=.99)
    for s in [-1,1]:
        for y in [.36,1.60]:
            m.slab((-.09,y,s*.044),(.97,.095,.013),"iron")
            for x in [-.52,-.14,.32]:
                m.slab((x,y,s*.053),(.031,.035,.012),"steel")
        m.slab((.45,1.00,s*.045),(.102,.16,.016),"iron")
        m.beam((.45,.94,s*.055),(.45,1.036,s*.055),.043,.045,"brass",sides=6)
    if opened: m.hinge(0,-.6)

def roof(m):
    pitch=-math.atan(.5)
    for x in [-.933,.933]:
        m.beam((x,-.008,-.984),(x,.978,.985),.117,.105,"darkwood")
    m.slab((0,.485,0),(1.982,.047,2.21),"umber",pitch)
    shades=["shingle","cedar","shake","weathered","shingle","plank","darkwood"]
    for row in range(4):
        cuts=[-1]+([-.85,-.54,-.21,.08,.39,.70] if row%2 else [-.70,-.38,-.06,.26,.58,.84])+[1]
        for i,(a,b) in enumerate(zip(cuts,cuts[1:])):
            low=-1+row*.50 + (.014*((i*7+row)%4) if row else .009*(i%3))
            high=min(.997,-.44+row*.50)
            a+=.004; b-=.004
            notch=.025+.012*((i*3+row)%4)
            outline=[(a,low+notch),(a+.031,low),(b-.028,low+.009*(i%3)),(b,low+.031),(b,high),(a,high)]
            top=[(x,.5+z*.5+.079+.009*row-.051*(z-low),z) for x,z in outline]
            bottom=[(x,y-.069,z) for x,y,z in top]
            uv=[((z-low)/(high-low),(x-a)/(b-a)) for x,z in outline]
            tone=shades[(i*3+row*2)%len(shades)]
            m.face(top[::-1],tone,uv[::-1]); m.face(bottom,"umber",uv)
            for k in range(6):
                j=(k+1)%6
                m.face([bottom[k],bottom[j],top[j],top[k]][::-1],"old_end" if k in (0,1,2) else "bark")
            if (i+row*3)%5==2:
                z=low+.084
                y=.5+z*.5+.082+.009*row-.051*(z-low)
                m.slab((a+.064,y,z),(.085,.009,.123),"moss",pitch)
    for side in [-1,1]:
        x=side*.978
        m.beam((x,.02,-.987),(x,1.005,.985),.041,.115,"honey")
        # Three inset gable boards close the end beneath the rake.
        for k in range(3):
            y0=k*.32; y1=y0+.316
            pts=[(x,y0,-1+2*y0),(x,y0,.99),(x,y1,.99),(x,y1,-1+2*y1)]
            m.face(pts if side==1 else pts[::-1],"darkwood")
            m.face(pts[::-1] if side==1 else pts,"umber")

def ridge(m):
    for i in range(5):
        x=(i-2)*.40
        for s in [-1,1]:
            m.slab((x,.066,s*.052),(.392,.08,.14),["honey","shake","ochre","cedar","shake"][i],s*.55)

def stairs(m):
    for x in [-.88,.88]:
        m.beam((x,-.041,-1.94),(x,2.19,1.94),.144,.22,"bark")
    for i in range(12):
        z=(i+.5)/3-2
        m.beam((-.96,i*.2+.067,z),(.96,i*.2+.067,z),.333,.126,BOARDS[i%8],taper=.997)
    for x in [-.87,.87]:
        m.beam((x,0,1.88),(x,2.22,1.88),.16,.16,"bark")

def pillar(m):
    m.beam((0,0,0),(0,2.4,0),.238,.238,"honey",taper=.94)
    m.slab((0,.12,0),(.24,.13,.24),"weathered")
    m.slab((0,2.30,0),(.24,.066,.24),"ochre")

def fence_gate(m,gate=False,opened=False):
    h=1 if gate else .96
    for x in ([-.86,.86] if gate else [-.91,.91]):
        m.beam((x,0,0),(x,h,0),.16,.14,"honey",taper=.92)
        m.beam((x-.025,h* .84,.06),(x-.025,h*.84,.073),.045,.045,"iron",sides=6,cap="steel")
    if gate:
        start=len(m.faces)
        for i in range(6):
            x=(i-2.5)*.245
            m.beam((x,.09,0),(x,.863-(i%3)*.013,0),.235,.072,BOARDS[i],taper=.98)
        for y in [.20,.73]:
            m.slab((0,y,.037),(1.47,.09,.022),"darkwood")
            m.slab((-.57,y,.051),(.28,.08,.018),"iron")
        m.beam((-.61,.24,.05),(.61,.70,.05),.042,.09,"honey")
        if opened: m.hinge(start,-.74)
    else:
        for i,y in enumerate([.28,.69]):
            m.beam((-.99,y,0),(.99,y+.018,0),.104,.158,["bark","honey","chestnut","edge"],sides=6,bow=-.045+.069*i)

def bench(m):
    for x in [-.6,.6]:
        m.beam((x,.192,-.206),(x,.192,.206),.21,.39,"bark",sides=8,twist=math.pi/8)
    for z in [-.119,.119]:
        m.beam((-.818,.45,z),(.818,.45,z),.233,.147,"honey" if z<0 else "plank",cap="end",taper=.983)

def crate(m,w,h,d,open_top):
    for i in range(4):
        y=(i+.5)*(h-.06)/4+.03
        for s in [-1,1]:
            m.slab((0,y,s*(d/2-.041)),(w-.045,(h-.06)/4-.013,.075),BOARDS[(i+3)%8])
            m.slab((s*(w/2-.045),y,0),(.074,(h-.06)/4-.016,d-.11),BOARDS[(i+1)%8])
    for x in [-w/2+.051,w/2-.051]:
        for z in [-d/2+.05,d/2-.05]:
            m.beam((x,0,z),(x,h,z),.101,.101,"honey")
            for y in [.11,h-.14]:
                m.slab((x,y,z+math.copysign(.05,z)),(.025,.032,.008),"iron")
    if open_top:
        m.slab((0,h*.72,0),(w-.15,.036,d-.12),"shadow")
    else:
        for i in range(5):
            m.slab((0,h-.03,(i-2)*(d/5)),(w-.06,.06,d/5-.008),BOARDS[i])
