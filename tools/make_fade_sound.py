"""Cuts the sound of a wizard fading from sight (audio/wizard__fade.wav): rubberduck's `sfx100v2_misc_37` (OpenGameArt, CC0), the recording CLAP
(tools/sound_search.py) rated nearest to "a wizard fading from sight, a soft dark whoosh" among the CC0 packs (0.33). It takes the place of a recording whose
source had not been written down. It is trimmed to its start, faded at the ends and brought to the loudness of the file it replaces:
    python -I tools/make_fade_sound.py <path to sfx100v2_misc_37.ogg>
Needs numpy and soundfile.
"""
import os
import sys

import numpy as np
import soundfile as sf

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio", "wizard__fade.wav")
SECONDS = 1.2


def loud(x):
    v = x[np.abs(x) > 0.1 * max(np.abs(x).max(), 1e-9)]
    return float(np.sqrt(np.mean(v ** 2)))


old, _ = sf.read(OUT, always_2d=True)
x, rate = sf.read(sys.argv[1], always_2d=True)
x = x.mean(axis=1)
x = x[max(0, int(np.argmax(np.abs(x) > 0.1 * np.abs(x).max())) - int(0.01 * rate)):][: int(SECONDS * rate)].copy()
a, b = int(0.02 * rate), int(0.5 * rate)
x[:a] *= np.linspace(0.0, 1.0, a)
x[-b:] *= np.linspace(1.0, 0.0, b)
x *= loud(old.mean(axis=1)) / loud(x)
x *= min(1.0, 0.95 / np.abs(x).max())
sf.write(OUT, x, rate, subtype="PCM_16")
print("wrote %s, %.2fs" % (OUT, len(x) / rate))
