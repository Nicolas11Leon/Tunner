"""Rebuild fixtures from the pinned VCSL WAV files (requires NumPy and SciPy).

Usage: OPENBLAS_NUM_THREADS=1 python3 prepare.py /path/to/original/wavs
"""
import hashlib
import json
from pathlib import Path
import sys
import wave

import numpy as np
from scipy.io import wavfile

REVISION = 'c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e'
SOURCES = [
    ('recorder_c4', 'TenRecorder_Stac_C4_rr1_Main.wav', 72, 12.0),
    ('recorder_e4', 'TenRecorder_Stac_E4_rr1_Main.wav', 76, 12.0),
    ('sax_a4', 'BrettTenor_Staccato_Main_A4_vl1_rr5.wav', 81, 20.0),
    ('sax_e4', 'BrettTenor_Staccato_Main_E4_vl1_rr1.wav', 76, 20.0),
    ('piano_a4', 'GrandPno_Main_Sus_A4_v1_rr1.wav', 81, 8.0),
    ('piano_g3', 'GrandPno_Main_Sus_G3_v1_rr1.wav', 67, 8.0),
]


def main():
    originals = Path(sys.argv[1])
    out = Path(__file__).resolve().parent
    sources = json.loads((out / 'manifest.json').read_text())['samples']
    by_name = {Path(s['sourcePath']).name: {
        'path': s['sourcePath'], 'sha256': s['sourceSha256'],
    } for s in sources}
    manifest = []
    for name, filename, midi, tolerance in SOURCES:
        source = by_name[filename]
        raw = (originals / filename).read_bytes()
        assert hashlib.sha256(raw).hexdigest() == source['sha256']
        rate, samples = wavfile.read(originals / filename)
        if np.issubdtype(samples.dtype, np.integer):
            samples = samples.astype(float) / 2 ** (np.iinfo(samples.dtype).bits - 1)
        if samples.ndim > 1:
            samples = samples.mean(axis=1)
        start = round(0.10 * rate)
        segment = samples[start:start + 8192]
        assert len(segment) == 8192
        pcm = np.rint(np.clip(segment, -1, 1) * 32767).astype('<i2')
        target = out / (name + '.wav')
        with wave.open(str(target), 'wb') as wav:
            wav.setnchannels(1)
            wav.setsampwidth(2)
            wav.setframerate(rate)
            wav.writeframes(pcm.tobytes())

        # Zero-padded Hann spectrum, then log-parabolic peak interpolation.
        # VCSL filenames use an octave convention one below MIDI scientific pitch.
        weighted = (pcm.astype(float) / 32768) * np.hanning(len(pcm))
        nfft = 1 << 19
        magnitude = np.abs(np.fft.rfft(weighted, n=nfft))
        nominal = 440 * 2 ** ((midi - 69) / 12)
        lo = round(nominal * 2 ** (-80 / 1200) * nfft / rate)
        hi = round(nominal * 2 ** (80 / 1200) * nfft / rate)
        peak = lo + int(np.argmax(magnitude[lo:hi + 1]))
        assert lo < peak < hi
        a, b, c = np.log(magnitude[peak - 1:peak + 2])
        delta = 0.5 * (a - c) / (a - 2 * b + c)
        reference_hz = (peak + delta) * rate / nfft
        manifest.append({
            'file': target.name,
            'midi': midi,
            'sampleRate': rate,
            'referenceHz': round(float(reference_hz), 4),
            'toleranceCents': tolerance,
            'sourcePath': source['path'],
            'sourceSha256': source['sha256'],
            'sha256': hashlib.sha256(target.read_bytes()).hexdigest(),
        })
    (out / 'manifest.json').write_text(json.dumps({
        'repository': 'https://github.com/sgossner/VCSL',
        'revision': REVISION,
        'license': 'CC0-1.0',
        'samples': manifest,
    }, indent=2) + '\n')


if __name__ == '__main__':
    main()
