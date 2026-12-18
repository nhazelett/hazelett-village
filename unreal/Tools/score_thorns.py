"""Make short original foley cues for the private cook from noise and resonant tones."""
from pathlib import Path
import sys
import wave
import numpy as np

folder = Path(sys.argv[1])
rate = 44100
rng = np.random.default_rng(6778)


def start(seconds):
    return np.arange(round(rate * seconds)) / rate


def wind(t, center, width, hz, spread):
    noise = np.fft.rfft(rng.standard_normal(len(t)))
    freqs = np.fft.rfftfreq(len(t), 1/rate)
    sound = np.fft.irfft(noise*np.exp(-.5*((freqs-hz)/spread)**2), n=len(t))
    x = (t-center)/width
    return sound / sound.std() * np.exp(-.5*x*x)


def bell(t, freq, decay, pitch=0, at=0, rise=.003):
    age = np.maximum(t-at, 0.)
    phase = freq*age + pitch*.016*(1-np.exp(-age/.016))
    return np.sin(2*np.pi*phase)*(1-np.exp(-age/rise))*np.exp(-age/decay)


def render(name, t, signal):
    signal *= np.minimum(1, (t[-1]-t)*55)*np.minimum(1, t*350)
    with wave.open(str(folder/(name+'.wav')), 'wb') as w:
        w.setparams((1, 2, rate, 0, 'NONE','not compressed'))
        w.writeframes((signal*(27000/np.max(np.abs(signal)))).astype('<i2').tobytes())


t=start(.38)
render('BladeWind',t,wind(t,.105,.053,530,320)+.30*wind(t,.124,.036,2820,1200)
       +.47*bell(t,320,.054,450,.065)+.16*bell(t,1350,.14,270,.103))
render('BriarHit',t,wind(t,.016,.009,2100,1750)+.37*wind(t,.078,.038,3710,660)
       +1.25*bell(t,115,.069,205)+.69*bell(t,384,.05,264,.025))
render('BriarClaw',t,sum(wind(t,i,.012,3800,2100)+1.1*bell(t,147,.046,390,i) for i in [.032,.071,.097]))
render('OakGuard',t,wind(t,.017,.012,1300,1240)+1.31*bell(t,162,.12,86)+.81*bell(t,682,.065,24))
t=start(.93)
render('IronBell',t,.67*wind(t,.011,.006,3700,2400)+bell(t,1174,.32,14)
       +.47*bell(t,1913,.18)+.36*bell(t,3514,.28)+.6*bell(t,1760,.225,0,.059))
render('LeafScatter',t,sum(.15*wind(t,float(i),.009,2840+1920*i,1200) for i in rng.uniform(.02,.69,22))
       +sum(bell(t,f,.153,10,i*.069,.012) for i,f in enumerate([392,587,784,987])))
render('BriarWarn',t,wind(t,.13,.071,2200,920)*.27+bell(t,415,.28,-141,0,.038)+.3*bell(t,831,.31,-230,.044))
