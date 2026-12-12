"""Head fittings for the two compact Lean rigs. Shapes authored in mm in bind space."""
import numpy as np
from math import pi

def unit(x):
    return x / np.maximum(np.linalg.norm(x,axis=-1,keepdims=True),1e-9)

def smooth(rows,n=3):
    p=np.asarray(rows,float)
    q=np.vstack((2*p[0]-p[1],p,2*p[-1]-p[-2]))
    a,b,c,d=[q[j:j+len(p)-1] for j in range(4)]
    t=(np.arange(n)/n)[:,None,None]
    z=b + (.5*t)*((c-a)+t*((2*a-5*b+4*c-d)+t*(-a+3*b-3*c+d)))
    return np.vstack([z.transpose(1,0,2).reshape((-1,p.shape[1])),p[-1]])


class Pieces:
    def __init__(self):
        self.groups={}

    def finish(self):
        out=[]
        for color,chunks in self.groups.items():
            verts,faces=[],[]
            start=0
            for v,f in chunks:
                verts.append(v*.001)
                faces.append(f+start)
                start+=len(v)
            out.append((color,np.vstack(verts).astype(np.float32),np.vstack(faces).astype(np.int32)))
        return out

    def loft(self,color,rings,wrap=False):
        rings=np.asarray(rings)
        rows,n=rings.shape[:2]
        v=rings.reshape(-1,3)
        f=[]
        for j in range(rows if wrap else rows-1):
            for i in range(n):
                a=j*n+i
                b=j*n+(i+1)%n
                c=(a+n)%len(v)
                d=(b+n)%len(v)
                f.extend([(a,b,c),(b,d,c)])
        if not wrap:
            for i in range(1,n-1):
                f.extend([(0,i+1,i), (len(v)-n,len(v)-n+i,len(v)-n+i+1)])
        f=np.asarray(f,np.int32)
        x,y,z=v[f].transpose(1,0,2)
        if (np.cross(x,y)*z).sum()<0:
            f=f[:,[0,2,1]]
        self.groups.setdefault(color,[]).append((v,f))

    def strand(self,rows,color='hair',axis=(0,0,1),depth=.62,n=9,steps=3):
        a=smooth(rows,steps)
        p=a[:,:3]
        tangent=unit(np.gradient(p,axis=0))
        # Rotation-minimizing frame keeps a lock from twisting at the crown.
        u=unit(np.cross(tangent[0],axis))
        if np.linalg.norm(u)<.1:
            u=unit(np.cross(tangent[0],(0,1,0)))
        us=[]
        for w in tangent:
            u=unit(u-w*np.dot(w,u))
            us.append(u)
        u=np.asarray(us)
        v=np.cross(tangent,u)
        radius=np.maximum(.45,a[:,3,None,None])
        theta=np.arange(n)[None,:,None]*2*pi/n
        self.loft(color,p[:,None,:]+radius*(u[:,None,:]*np.cos(theta)+depth*v[:,None,:]*np.sin(theta)))

    def oval(self,color,center,radii,steps=8,n=14):
        a=np.arange(n)*2*pi/n
        rings=[]
        for lat in np.linspace(-1.52,1.52,steps):
            rings.append(np.stack([np.cos(lat)*np.sin(a),np.sin(lat)*np.ones(n),np.cos(lat)*np.cos(a)],1)*radii+center)
        self.loft(color,rings)


def frontier():
    g=Pieces()
    t=np.arange(52)*2*pi/52
    x,z=np.sin(t),np.cos(t)
    def ring(w,y,d,turn=0,dent=0):
        return np.stack([w*x-dent*x*np.exp(-((z-.68)/.27)**2),
            y+turn*(x*x-.20*z+.13*x)+10*z+3*x,
            d*z-17],axis=1)
    # Turned felt brim and binding tape.
    felt='#503e30'
    g.loft(felt,[ring(*r) for r in [(95,1734,98),(129,1734,143,3),(163,1733,177,10),(192,1731,213,28),(193,1736,214,28),(165,1740,179,10),(129,1741,140,3),(95,1741,98)]],True)
    g.loft('#372a26',[ring(189,1730,210,27),ring(194,1730,215,28),ring(195,1735,216,28),ring(192,1738,213,28),ring(189,1737,209,27)],True)
    g.loft(felt,[ring(*r) for r in [(112,1734,127),(116,1746,131),(112,1789,126,0,2),(108,1827,119,0,6),(105,1853,112,0,9),(99,1865,105,0,10),(88,1870,96,0,8),(66,1869,82,0,4),(40,1858,68),(17,1853,43)]])
    g.loft('#8b4d2b',[ring(*r) for r in [(115,1740,130),(119,1742,134),(119,1750,134),(116,1773,131),(111,1774,126)]],True)
    for y,w in [(1746,120),(1768,118)]:
        g.loft('#c89457',[ring(w-3,y-1,w+12),ring(w,y-1,w+15),ring(w,y+1,w+15),ring(w-3,y+1,w+12)],True)
    # Antique brass rosette.
    g.oval('#dbaa58',(-64,1765,96),(14,14,8))
    g.oval('#38675f',(-67,1765,100),(9,9,7))
    return g.finish()


def windswept():
    g=Pieces()
    # Thick shapes curl back from the part and break over the forehead.
    for i in range(4):
        g.strand([(50-i*17,1785,47,16),(37-i*21,1828,62-i*13,25),(-6-i*19,1834-i*4,75-i*18,29),(-51-i*13,1813-i*7,73-i*19,20),(-88-i*6,1797-i*9,52-i*15,1)],'hair_light' if i==0 else 'hair',axis=(0,0,1))
    g.strand([(45,1797,69,10),(10,1815,94,24),(-26,1795,100,24),(-54,1786,97,16),(-87,1792,69,1)])
    g.strand([(23,1800,83,8),(-16,1786,98,16),(-48,1770,100,14),(-62,1744,87,1)],'hair_light')
    g.strand([(-15,1795,91,6),(-32,1770,100,9),(-26,1737,92,1)])
    for side in (-1,1):
        v=side
        for i in range(3):
            g.strand([(v*(52-4*i),1781+8*i,46-i*27,14),(v*(76+7*i),1800+6*i,58-i*25,21),(v*(96+5*i),1768-i*5,43-i*31,20),(v*(101+5*i),1748-i*9,24-i*35,14),(v*(110+4*i),1747-i*11,17-i*36,1)],'hair',axis=(v,0,0))
        for i in range(3):
            g.strand([(v*(63-20*i),1770,-66-i*14,19),(v*(89-24*i),1728,-86-i*19,22),(v*(87-23*i),1669,-89-i*20,26),(v*(94-27*i),1633-i*11+7*side,-84-i*21,1)],'hair_dark' if i==2 else 'hair',axis=(v,0,-1))
        g.strand([(v*58,1788,45,13),(v*81,1766,59,17),(v*84,1730,50,13),(v*78,1691,41,1)],'hair')
        for i in range(3):
            g.strand([(v*(13+i*9),1817,-8,9),(v*(33+i*22),1811-i*11,-48,22),(v*(35+i*25),1774-i*19,-117+i*20,23),(v*(49+i*21),1720-i*17,-130+i*22,20),(v*(52+i*24),1680-i*7,-130+i*25,1)],'hair',axis=(v*.6,0,-1),depth=.72)
        g.strand([(v*64,1808,16,7),(v*92,1772,8,15),(v*102,1731,-29,19),(v*114,1710,-58,3)],'hair_light',axis=(v,0,0))
        g.strand([(v*48,1730,-112,16),(v*77,1699,-109,19),(v*83,1664,-99,20),(v*66,1615+9*side,-68,1)],'hair',axis=(v,0,-1))
    g.strand([(0,1819,16,14),(0,1807,-64,28),(0,1756,-115,34),(0,1706,-126,28),(0,1648,-107,16),(3,1615,-105,1)],'hair',axis=(1,0,0),depth=.92)
    return g.finish()


def beard():
    g=Pieces()
    for side in [-1,1]:
        k=side
        g.strand([(k*77,1689,26,8),(k*73,1657,37,12),(k*61,1620,65,24),(k*44,1595,82,24),(k*18,1579,93,28),(k*5,1578,92,17)],axis=(k,0,1),depth=.84)
        for i in range(3):
            g.strand([(k*(63-10*i),1645-6*i,62+9*i,6),(k*(57-11*i),1611,77+8*i,13),(k*(45-12*i),1582,85+10*i,17),(k*(25-9*i),1557-5*i,87+9*i,1)],'hair_dark' if i==0 else 'hair',axis=(k*.5,0,1),depth=.91)
        g.strand([(k*1,1643,99,5),(k*12,1641,102,10),(k*31,1634,95,10),(k*44,1614,94,9),(k*52,1602,92,1)],'hair_light',depth=.92)
    g.strand([(0,1617,95,8),(-1,1603,99,21),(0,1574,99,26),(3,1540,91,2)],depth=.77)
    return g.finish()


def waves():
    g=Pieces()
    for k in (-1,1):
        for i in range(4):
            dx=9*np.sin(i*1.7+k)
            g.strand([(k*(65-10*i),1781,14-i*27,15),(k*(85-i*9),1754,23-i*40,34),(k*(82-i*9),1693,4-i*44,34),(k*(105-i*14+dx),1643,0-i*42,31),(k*(86-i*14+dx),1578,20-i*40,32),(k*(112-i*22),1556+12*i+10*k,54-i*44,1)],'hair' if i!=2 else 'hair_dark',axis=(k,0,-i*.42),depth=.92,n=12)
        g.strand([(k*26,1812,32,18),(k*63,1796,66,28),(k*95,1753,62,26),(k*89,1704,55,22),(k*106,1665,40,22),(k*94,1612,63,19),(k*67,1587,74,2)],'hair',axis=(k*.6,0,1))
        g.strand([(k*19,1800,52,12),(k*56,1787,73,20),(k*74,1750,79,18),(k*68,1725,71,9),(k*77,1691,64,2)],'hair_light')
        g.strand([(k*100,1741,39,13),(k*107,1696,39,21),(k*129,1649,31,18),(k*124,1612,49,16),(k*135,1580,47,2)],'hair_light',axis=(k,0,1))
        # Locks sweep over the temple and meet the curls along the nape.
        for i in range(3):
            g.strand([(k*(11+i*12),1808,41-i*26,11),(k*(52+9*i),1818-i*10,26-i*30,21),(k*(93-13*i),1781,-24-i*31,27),(k*(104-20*i),1717,-61-i*36,23),(k*(78-12*i),1673,-87-i*32,2)],'hair',axis=(k,0,-i*.3),depth=.74)
        g.strand([(k*18,1815,56,9),(k*76,1780,61,20),(k*86,1725,61,17),(k*78,1686,71,13),(k*85,1650,70,3)],'hair_light',axis=(k,0,1),depth=.44)
        g.strand([(k*97,1757,22,10),(k*117,1728,33,16),(k*120,1680,18,16),(k*108,1638,23,15),(k*118,1580,34,3)],'hair',axis=(k,0,1))
        for j in [0,1]:
            g.strand([(k*(4+11*j),1816,28-11*j,9),(k*(28+24*j),1825-7*j,-22,22),(k*(32+33*j),1804-9*j,-89+10*j,19),(k*(43+31*j),1769-8*j,-128+10*j,18),(k*(27+32*j),1700+15*j,-168+j*26,12),(k*(24+33*j),1653,-165+13*j,2)],'hair',axis=(k,0,-1),depth=.8)
        g.strand([(k*38,1792,-75,13),(k*73,1768,-99,22),(k*88,1707,-118,24),(k*67,1638,-146,19),(k*87,1595,-153,3)],'hair_light',axis=(k,0,-1))
    g.strand([(0,1815,11,11),(5,1817,-36,26),(1,1785,-107,34),(3,1726,-135,44),(1,1672,-162,27),(5,1612,-159,3)],'hair',axis=(1,0,0),depth=.92)
    g.strand([(0,1798,-72,26),(0,1741,-123,54),(0,1664,-147,58),(0,1594,-127,56),(0,1556,-116,10)],'hair_dark',axis=(0,0,-1),depth=.73,n=16)
    return g.finish()


def kerchief():
    g=Pieces()
    t=np.arange(52)*2*pi/52
    x,z=np.sin(t),np.cos(t)
    def ring(w,y,d,slant,shift):
        crease=1+.012*np.sin(8*t+y*.012)
        return np.stack([w*x*crease, y+slant*z+5*x+2*np.sin(2*t),d*z*crease+shift],axis=1)
    red='#a24732'
    g.loft(red,[ring(*r) for r in [
        (68,1673,117,68,-49),(90,1679,136,76,-48),
        (105,1694,147,72,-43),(112,1707,151,67,-41),
        (115,1719,148,62,-39),(117,1730,146,58,-37),
        (114,1746,143,50,-37),(107,1776,131,31,-26),
        (91,1815,113,15,-26),(67,1840,83,7,-25),
        (40,1850,50,0,-22),(13,1854,20,0,-22)]])
    # The folds below the forehead are one continuous roll.
    g.loft('#c5623e',[ring(*r) for r in [
        (107,1701,144,66,-41),(116,1704,156,65,-40),
        (121,1712,157,64,-39),(122,1726,155,60,-36),
        (121,1732,151,57,-33),(112,1737,137,55,-33)]], True)
    gold='#ffd080'
    for y,w,d,s,a in [(1710,121,158,65,-39),(1727,123,156,60,-36)]:
        g.loft(gold,[ring(w-4,y-1,d-4,s,a),ring(w+1,y-1,d+1,s,a),ring(w+1,y+1.6,d+1,s,a),ring(w-4,y+1.6,d-4,s,a)],True)
    for idx in range(0,52,2):
        center=ring(122,1719,156,62,-37)[idx]
        g.oval('#fac573',center,(2.4,3.6,2.4),4,6)
    g.oval('#833323',(-86,1655,-124),(34,27,32))
    for k in (-1,1):
        g.strand([(-81,1650,-124,11),(-111,1629,-107+k*7,21),(-123+k*8,1595,-97+k*22,21),(-122+k*21,1576+14*k,-84+k*25,14),(-112+k*23,1555+14*k,-77+k*26,2)],red if k<0 else '#c5623e',axis=(-1,0,-1),depth=.26)
    return g.finish()


def build(sex):
    if sex=='M':
        return {'Windswept':windswept(),'Frontier':frontier(),'Beard':beard()}
    if sex=='F':
        styles={'Waves':waves(),'Kerchief':kerchief()}
        for key,parts in styles.items():
            # Keep the ends above the moving shoulders at all gait extremes.
            for _,v,_ in parts:
                t=np.clip((1.700-v[:,1])/.155,0,1)
                v[:,1]+=(.039 if key=='Waves' else .021)*t*t
        return styles
    raise ValueError(sex)


def fit(sex, slot, shifted_head, reference_head):
    """Refit accessories in the common eye-aligned frame, leaving heads untouched.

    Slot order is Lean, Muscular, Large. Inputs are rest vertex clouds in
    metres. The fitted crowns use the actual change in hair height. Beard
    and temple clearances are calibrated to the six specific sculpts.
    """
    if slot not in (0, 1, 2):
        raise ValueError(slot)
    styles = build(sex)
    if slot == 0:
        return styles

    crown = float(shifted_head[:, 1].max() - reference_head[:, 1].max())
    if sex == 'M':
        for _, v, _ in styles['Frontier']:
            # Allow for the swept forelock, then take up excess crown height.
            v[:, 2] += .003 if slot == 1 else -.002
            v[:, 1] += crown * (.16 + .40 * np.clip((v[:, 1] - 1.747) / .10, 0, 1))
        for _, v, _ in styles['Windswept']:
            v[:, 1] += crown * .79 * np.clip((v[:, 1] - 1.7) / .105, 0, 1)
            if slot == 1:
                v[:, 2] *= .94
                v[:, 2] += .005
            else:
                v[:, 0] *= .97
                v[:, 2] -= .004
        for tag, v, _ in styles['Beard']:
            jaw = np.clip((1.674 - v[:, 1]) / .058, 0, 1)
            v[:, 2] += (.003 if slot == 1 else .004) * jaw
            v[:, 0] *= .98 + .038 * jaw
            if tag == 'hair_light':
                # Keep the moustache centred immediately above the upper lip.
                v[:, 1] += .0003 if slot == 1 else .0046
                v[:, 2] += .001
    else:
        for _, v, _ in styles['Kerchief']:
            if slot == 1:
                v[:, 0] *= 1.017
            else:
                # A wider occiput needs room under the back of the scarf.
                back = np.clip((.024 - v[:, 2]) / .109, 0, 1)
                crown_band = np.clip((v[:, 1] - 1.641) / .10, 0, 1)
                v[:, 0] *= 1 + (.053 + .055 * back) * crown_band
                v[:, 2] -= .012 * back * crown_band
                v[:, 1] += .003 * crown_band
        for _, v, _ in styles['Waves']:
            height = np.clip((v[:, 1] - 1.646) / .131, 0, 1)
            v[:, 0] *= 1 + (.028 if slot == 1 else .065) * height
            v[:, 1] += crown * .65 * height
            if slot == 2:
                v[:, 2] -= .009 * np.clip(-v[:, 2] / .092, 0, 1) * height
    return styles
