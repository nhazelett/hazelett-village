"""Create the original sword foley from filtered noise, chirps and resonances."""
from pathlib import Path
import sys
import wave

import numpy as np

out = Path(sys.argv[1])
out.mkdir(exist_ok=True, parents=True)
rng = np.random.default_rng(241118)
hz = 44100


def seconds(length):
    return np.arange(round(hz*length))/hz


def brush(t, at, width, center, spread):
    f = np.fft.rfftfreq(len(t), 1/hz)
    band = np.fft.rfft(rng.standard_normal(len(t)))*np.exp(-.5*((f-center)/spread)**2)
    noise = np.fft.irfft(band, n=len(t))
    return noise/noise.std()*np.exp(-.5*((t-at)/width)**2)


def note(t, start, tone, fall, decay, rise=.0025, bend=.03):
    dt = np.maximum(0., t-start)
    phase = tone*dt + bend*fall*(1-np.exp(-dt/bend))
    return np.sin(2*np.pi*phase)*(1-np.exp(-dt/rise))*np.exp(-dt/decay)


def save(name, t, sound):
    signal = np.tanh(1.9*sound/np.max(np.abs(sound)))
    signal *= np.minimum(1, t*510)*np.minimum(1, (t[-1]-t)*57)
    file = out/(name+'.wav')
    if file.exists():
        raise FileExistsError(file)
    with wave.open(str(file), 'wb') as stream:
        stream.setparams((1, 2, hz, 0, 'NONE', 'not compressed'))
        stream.writeframes((28300*signal).astype('<i2').tobytes())
    print(name, '%.3f s' % (len(t)/hz))


# A breath before each contact, leaving the transient itself clear.
for name, at, width, pitch in [('SilkCut', .086, .032, 665), ('CrossWind', .111, .048, 413),
                               ('FalconDive', .157, .073, 305)]:
    t = seconds(.47)
    wash = sum(brush(t, at+width*k, width*.73, pitch*(1.85-.52*k), pitch*.44)
               *v for k, v in [(-1, .37), (0, .85), (.85, .52)])
    save(name, t, wash+.30*brush(t, at+.014, width*.75, 3570, 1460)
         +.53*note(t, at*.57, pitch*.39, pitch*.95, .057, .011)
         +.27*note(t, at*.74, 1385, 340, .105, .007))

t = seconds(.34)
save('SolePlant', t, brush(t, .034, .025, 365, 279)+.44*brush(t, .068, .032, 2070, 960)
     +1.18*note(t, .003, 81, 111, .067)+.51*note(t, .037, 168, 47, .073))
t = seconds(.63)
save('BoughCrack', t, brush(t, .009, .006, 3050, 2300)+.83*brush(t, .034, .021, 458, 352)
     +1.26*note(t, .001, 65, 188, .114)+.63*note(t, .008, 146, 109, .058)
     +sum(.25*brush(t, .042+i*.031, .009, 2820-i*256, 983) for i in range(5)))
t = seconds(.87)
save('ShieldStars', t, brush(t, .013, .008, 3740, 2080)+.55*brush(t, .06, .026, 794, 327)
     +1.2*note(t, 0, 143, 417, .063)+sum(note(t, .009+i*.018, f, 7., .20+i*.021)/(1+i*.77)
                                         for i, f in enumerate([986, 1479, 2489, 3951, 4905])))
save('SilverSlip', t, brush(t, .09, .049, 720, 376)+.26*brush(t, .16, .061, 3960, 1160)
     +.97*note(t, 0, 205, 473, .079, .014)+.24*note(t, .06, 1318, -153, .24, .04, .093))
