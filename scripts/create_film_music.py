"""Original, deterministic music for Notre film. No samples or external recordings.
Gentle Cmaj7 / Am7 / Fmaj7 / G arpeggio, soft sine-string overtones, mono PCM.
Regenerate from the project root: python3 scripts/create_film_music.py
"""
import math
import wave
from array import array
from pathlib import Path

RATE, SECONDS = 22050, 30
notes = [60, 64, 67, 71, 57, 60, 64, 67, 53, 57, 60, 64, 55, 59, 62, 67]
samples = [0.0] * (RATE * SECONDS)
for n in range(40):
    start = n * .75
    freq = 440 * 2 ** ((notes[n % len(notes)] - 69) / 12)
    for i in range(min(int(3.2 * RATE), len(samples) - int(start * RATE))):
        t = i / RATE
        envelope = (1 - math.exp(-t * 35)) * math.exp(-t * 1.6)
        tone = math.sin(2 * math.pi * freq * t) + .18 * math.sin(2 * math.pi * freq * 2 * t) + .04 * math.sin(2 * math.pi * freq * 3 * t)
        samples[int(start * RATE) + i] += tone * envelope * .17
pcm = array('h', (int(max(-.95, min(.95, v)) * 32767) for v in samples))
import sys
if sys.byteorder != 'little': pcm.byteswap()
Path('assets/audio').mkdir(exist_ok=True)
with wave.open('assets/audio/notre-film.wav', 'wb') as out:
    out.setnchannels(1); out.setsampwidth(2); out.setframerate(RATE); out.writeframes(pcm.tobytes())
