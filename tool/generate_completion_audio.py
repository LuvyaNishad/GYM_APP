"""Generate AEON's original, brief completion cues as uncompressed PCM WAVs."""
from pathlib import Path
import math
import struct
import wave

ROOT = Path(__file__).resolve().parents[1]
RATE = 44100


def render(name, duration, notes):
    samples = []
    for index in range(round(duration * RATE)):
        time = index / RATE
        value = 0.0
        for frequency, start, decay, amplitude in notes:
            elapsed = time - start
            if elapsed < 0:
                continue
            # Rounded attacks, a warm fundamental and restrained upper partials.
            attack = math.sin(min(1, elapsed / .012) * math.pi / 2) ** 2
            envelope = attack * math.exp(-elapsed / decay)
            tone = (
                math.sin(2 * math.pi * frequency * elapsed)
                + .19 * math.sin(2 * math.pi * frequency * 2 * elapsed)
                + .055 * math.sin(2 * math.pi * frequency * 3 * elapsed)
            )
            value += amplitude * tone * envelope
        # End at silence even when the resonance would otherwise continue.
        tail = min(1, max(0, (duration - time) / .065))
        samples.append(value * math.sin(tail * math.pi / 2) ** 2)
    peak = max(abs(sample) for sample in samples)
    scale = .62 / peak
    pcm = b''.join(struct.pack('<h', round(sample * scale * 32767))
                   for sample in samples)
    target = ROOT / 'assets' / 'audio' / (name + '.wav')
    target.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(target), 'wb') as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(pcm)
    return target


if __name__ == '__main__':
    # A soft rising fifth for an ordinary workout; an airy major triad for a PR.
    render('workout_complete', .64, [
        (523.251, 0, .12, .85),
        (783.991, .12, .17, .75),
        (1046.502, .24, .16, .50),
    ])
    render('personal_best', .88, [
        (523.251, 0, .16, .78),
        (659.255, .12, .17, .75),
        (783.991, .24, .19, .70),
        (1046.502, .36, .20, .46),
        (1318.510, .39, .17, .19),
    ])
