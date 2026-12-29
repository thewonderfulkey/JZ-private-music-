# -*- coding: utf-8 -*-
"""把设备系统音频 RTP 解码成 wav，并（可选）与参考 FLAC 做内容对齐。

用法：
    python rtp_audio_probe.py <in.rtp> <out.wav>
    python rtp_audio_probe.py <in.rtp> <out.wav> --match <ref.flac> --target 35
"""
from __future__ import annotations

import subprocess
import sys
import wave
from pathlib import Path

import numpy as np


def decode_rtp(rtp_path: Path, wav_path: Path) -> int:
    from pymobiledevice3.remote.core_device.aac_eld import AACELDDecoder, AAC_ELD_ASC_48K_STEREO_480
    from pymobiledevice3.remote.core_device.rtp import rtp_payload

    data = rtp_path.read_bytes()
    off = 0
    decoder = AACELDDecoder(AAC_ELD_ASC_48K_STEREO_480)
    pcm = []
    while off + 4 <= len(data):
        length = int.from_bytes(data[off:off + 4], "big")
        off += 4
        packet = data[off:off + length]
        off += length
        payload = rtp_payload(packet)
        if not payload:
            continue
        try:
            out = decoder.decode(payload)
        except Exception:  # noqa: BLE001
            continue
        if out:
            pcm.append(out)
    raw = b"".join(pcm)
    w = wave.open(str(wav_path), "wb")
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(48000)
    w.writeframes(raw)
    w.close()
    return len(pcm)


def load_wav(path: Path, sr: int):
    import soundfile as sf
    from scipy import signal
    x, file_sr = sf.read(str(path), dtype="float32")
    if x.ndim > 1:
        x = x.mean(axis=1)
    if file_sr != sr:
        g = np.gcd(int(sr), int(file_sr))
        x = signal.resample_poly(x, sr // g, file_sr // g)
    return x.astype(np.float32)


def mel_features(x: np.ndarray, sr: int = 16000, n_fft: int = 1024, hop: int = 256,
                 n_mels: int = 40, fmin: float = 60, fmax: float = 7500):
    from scipy import signal
    def hz2mel(f):
        return 2595 * np.log10(1 + f / 700)
    def mel2hz(m):
        return 700 * (10 ** (m / 2595) - 1)
    mels = np.linspace(hz2mel(fmin), hz2mel(fmax), n_mels + 2)
    hz = mel2hz(mels)
    bins = np.floor((n_fft + 1) * hz / sr).astype(int)
    fb = np.zeros((n_mels, n_fft // 2 + 1))
    for i in range(1, n_mels + 1):
        l, c, r = bins[i - 1], bins[i], bins[i + 1]
        if c > l:
            fb[i - 1, l:c] = (np.arange(l, c) - l) / (c - l)
        if r > c:
            fb[i - 1, c:r] = (r - np.arange(c, r)) / (r - c)
    f, t, S = signal.stft(x, fs=sr, nperseg=n_fft, noverlap=n_fft - hop, window="hann")
    mag = np.abs(S)
    mel = fb @ mag
    lm = np.log1p(mel * 10)
    d = np.diff(lm, axis=1, prepend=lm[:, :1])
    return lm, d, t[0], t[1] - t[0]


def find_offset(capture: np.ndarray, reference: np.ndarray, target: float,
                ref_sr: int = 16000, cap_sr: int = 16000, search_half: float = 20.0,
                onset_threshold: float = 0.005):
    from scipy.signal import fftconvolve, resample_poly
    # 重采样到 16k
    if cap_sr != 16000:
        capture = resample_poly(capture, 16000, cap_sr).astype(np.float32)
    if ref_sr != 16000:
        reference = resample_poly(reference, 16000, ref_sr).astype(np.float32)
    # 找音频起点（连续 50ms RMS 超阈值）
    win = 800
    onset = None
    for i in range(0, max(0, len(capture) - win), 400):
        rms = float(np.sqrt(np.mean(capture[i:i + win] ** 2)))
        if rms > onset_threshold:
            onset = i / 16000
            break
    if onset is None:
        return None
    start = onset + 0.15
    seg_len = 2.5
    a = int(start * 16000)
    b = min(len(capture), a + int(seg_len * 16000))
    if b - a < int(1.5 * 16000):
        seg_len = max(0.8, (b - a) / 16000)
    lm_c, d_c, _, hop_c = mel_features(capture[a:b])
    lm_r, d_r, t0_r, hop_r = mel_features(reference)
    q = np.concatenate([lm_c, d_c], axis=0)
    f = np.concatenate([lm_r, d_r], axis=0)
    f = (f - f.mean(axis=1, keepdims=True)) / (f.std(axis=1, keepdims=True) + 1e-6)
    # 归一化 query 每频带
    q = (q - q.mean(axis=1, keepdims=True)) / (q.std(axis=1, keepdims=True) + 1e-6)
    score = np.zeros(f.shape[1] - q.shape[1] + 1)
    for band in range(f.shape[0]):
        score += fftconvolve(f[band], q[band][::-1], mode="valid")
    score /= (f.shape[0] * q.shape[1])
    lo = max(0, int((target - search_half) / hop_r))
    hi = min(len(score), int((target + search_half) / hop_r) + 1)
    k = lo + int(np.argmax(score[lo:hi]))
    return {
        "onset_sec_in_capture": onset,
        "capture_audio_start_sec": start,
        "best_content_sec": k * hop_r + t0_r,
        "score": float(score[k]),
        "target_sec": target,
        "delta_sec": k * hop_r + t0_r - target,
        "seg_duration": b / 16000 - start,
    }


def main():
    args = sys.argv[1:]
    rtp = Path(args[0])
    wav = Path(args[1])
    n = decode_rtp(rtp, wav)
    import soundfile as sf
    x, sr = sf.read(str(wav), dtype="float32")
    rms = float(np.sqrt(np.mean(x ** 2))) if len(x) else 0.0
    print(f"decoded_packets={n} samples={len(x)} sr={sr} rms={rms:.5f} dur={len(x)/sr if sr else 0:.2f}s")
    if "--match" in args:
        ref = Path(args[args.index("--match") + 1])
        target = float(args[args.index("--target") + 1])
        ref_mono = load_wav_from_file(ref)
        capture = x.mean(axis=1) if x.ndim > 1 else x
        print(find_offset(capture.astype(np.float32), ref_mono, target))


def load_wav_from_file(path: Path):
    import imageio_ffmpeg
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    proc = subprocess.run([ff, "-v", "error", "-i", str(path), "-ac", "1", "-ar", "16000",
                           "-f", "f32le", "-"], capture_output=True)
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.decode(errors="ignore")[:300])
    return np.frombuffer(proc.stdout, dtype=np.float32).copy()


if __name__ == "__main__":
    main()
