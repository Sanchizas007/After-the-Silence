"""Synthesize the gust loop and short foley used in chapter one (NumPy, SciPy)."""
from pathlib import Path
import wave

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 22050
DEST = Path(__file__).resolve().parent.parent / 'sound'
rng = np.random.default_rng(2030)


def save(name, signal):
    pcm = (signal * (29000 / np.max(np.abs(signal)))).astype('<i2')
    with wave.open(str(DEST / (name + '.wav')), 'wb') as out:
        out.setparams((1, 2, RATE, 0, 'NONE', 'NONE'))
        out.writeframes(pcm.tobytes())


def noise(t, low, high):
    band = butter(3, [low, high], fs=RATE, output='sos', btype='bandpass')
    result = sosfilt(band, rng.standard_normal(len(t)))
    return result / result.std()


def make_sounds():
    DEST.mkdir(exist_ok=True)
    t = np.arange(RATE * 13) / RATE
    gust = .58 + .22 * np.cos(1.57*t) + .15 * np.sin(3.14*t + .5)
    air = .32 * noise(t, 65, 185) + .23 * noise(t, 280, 1550) + .11 * noise(t, 450, 479)
    wind = (air * gust + .13 * noise(t, 160, 205)) * np.minimum(1, t*2)
    wind[:RATE] = wind[-RATE:] * (1-t[:RATE]) + wind[:RATE] * t[:RATE]
    save('wind', wind[:-RATE])
    t = np.arange(int(.39*RATE)) / RATE
    impact = (1 - np.exp(-400*t)) * np.exp(-26*t)
    snow = noise(t, 500, 5500) * np.maximum(0, .7 + noise(t, 35, 135) * .41)
    save('snow', .65 * noise(t, 90, 295)*impact + snow * (.24*np.exp(-18*t) + .17*np.exp(-290*(t-.088)**2)))
    save('step', (noise(t, 70, 155) + .45*noise(t, 600, 1200)) * impact + .18 * noise(t, 350, 4000) * np.exp(-900*(t-.095)**2))
    save('knock', (np.sin(2*np.pi*230*t) + .85*np.sin(2*np.pi*383*t) + .65*noise(t, 180, 920)) * impact)


if __name__ == '__main__':
    make_sounds()
