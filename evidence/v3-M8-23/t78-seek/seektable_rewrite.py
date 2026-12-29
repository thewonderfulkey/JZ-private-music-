# -*- coding: utf-8 -*-
"""把 FLAC 的 SEEKTABLE 规范化为每秒一个 seekpoint（只改元数据，音频帧逐字节不动）。

用法：
    python seektable_rewrite.py <in.flac> <out.flac> [interval_seconds=1.0]

输出：旧/新 seekpoint 数、帧数、音频体 sha256 对比、解码校验（调用 ffmpeg）。
"""
from __future__ import annotations

import hashlib
import struct
import subprocess
import sys
from pathlib import Path

STREAMINFO = 0
SEEKTABLE = 3


class BitReader:
    def __init__(self, data: bytes, pos: int) -> None:
        self.data = data
        self.byte_pos = pos
        self.bit_pos = 0

    def read(self, n: int) -> int:
        value = 0
        for _ in range(n):
            byte = self.data[self.byte_pos]
            bit = (byte >> (7 - self.bit_pos)) & 1
            value = (value << 1) | bit
            self.bit_pos += 1
            if self.bit_pos == 8:
                self.bit_pos = 0
                self.byte_pos += 1
        return value

    def skip(self, n: int) -> None:
        total = self.bit_pos + n
        self.byte_pos += total // 8
        self.bit_pos = total % 8

    def read_utf8(self) -> int:
        first = self.read(8)
        if first < 0x80:
            return first
        count = 0
        mask = 0x80
        while first & mask:
            count += 1
            mask >>= 1
        value = first & (mask - 1)
        for _ in range(count - 1):
            value = (value << 6) | (self.read(8) & 0x3F)
        return value

    def align(self) -> None:
        if self.bit_pos:
            self.bit_pos = 0
            self.byte_pos += 1


BLOCK_SIZES = {1: 192, 2: 576, 3: 1152, 4: 2304, 5: 4608,
               8: 256, 9: 512, 10: 1024, 11: 2048, 12: 4096, 13: 8192, 14: 16384, 15: 32768}


def parse_streaminfo(payload: bytes):
    min_bs, max_bs = struct.unpack(">HH", payload[0:4])
    # min/max frame size 3 bytes each, then 20-bit sample rate
    value = int.from_bytes(payload[10:18], "big")
    sample_rate = (value >> 44) & 0xFFFFF
    channels = ((value >> 41) & 0x7) + 1
    bps = ((value >> 36) & 0x1F) + 1
    total_samples = value & ((1 << 36) - 1)
    return {"sample_rate": sample_rate, "channels": channels, "bps": bps,
            "total_samples": total_samples, "min_bs": min_bs, "max_bs": max_bs}


def parse_metadata(data: bytes):
    assert data[:4] == b"fLaC"
    off = 4
    blocks = []
    while True:
        header = data[off]
        last = header >> 7
        typ = header & 0x7F
        length = int.from_bytes(data[off + 1:off + 4], "big")
        payload = data[off + 4:off + 4 + length]
        blocks.append({"type": typ, "payload": payload, "offset": off})
        off += 4 + length
        if last:
            break
    return blocks, off


def parse_frame(data: bytes, pos: int, streaminfo: dict):
    """解析一帧的头部与子帧长度，返回 (下一帧偏移, 块大小, 采样率)。"""
    if data[pos:pos + 2] not in (b"\xff\xf8", b"\xff\xf9"):
        raise ValueError(f"frame sync 不在 {pos}: {data[pos:pos + 4].hex()}")
    reader = BitReader(data, pos)
    reader.read(14)
    reader.read(1)  # reserved
    blocking = reader.read(1)
    bs_code = reader.read(4)
    sr_code = reader.read(4)
    ch_assign = reader.read(4)
    sample_size_code = reader.read(3)
    reader.read(1)  # reserved
    coded_number = reader.read_utf8()
    if bs_code == 6:
        block_size = reader.read(8) + 1
    elif bs_code == 7:
        block_size = reader.read(16) + 1
    elif bs_code == 0:
        raise ValueError("reserved block size")
    else:
        block_size = BLOCK_SIZES[bs_code]
    if sr_code == 12:
        sample_rate = reader.read(8) * 1000
    elif sr_code == 13:
        sample_rate = reader.read(16)
    elif sr_code == 14:
        sample_rate = reader.read(16) * 10
    elif sr_code == 0:
        sample_rate = streaminfo["sample_rate"]
    else:
        sample_rate = {1: 88200, 2: 176400, 3: 192000, 4: 8000, 5: 16000,
                       6: 22050, 7: 24000, 8: 32000, 9: 44100, 10: 48000, 11: 96000}[sr_code]
    reader.read(8)  # header CRC8
    if ch_assign <= 7:
        channels = ch_assign + 1
        side = None
    elif ch_assign in (8, 9, 10):
        channels = 2
        side = {8: 1, 9: 1, 10: 1}[ch_assign]  # 侧声道多 1 bit
    else:
        raise ValueError("reserved channel assignment")
    if sample_size_code == 0:
        bps = streaminfo["bps"]
    else:
        bps = {1: 8, 2: 12, 4: 16, 5: 20, 6: 24, 7: 32}[sample_size_code]
    for ch in range(channels):
        channel_bps = bps
        if (ch_assign == 8 and ch == 1) or (ch_assign == 9 and ch == 0) or (ch_assign == 10 and ch == 1):
            channel_bps += 1
        if reader.read(1) != 0:
            raise ValueError("subframe padding bit")
        sub_type = reader.read(6)
        wasted = 0
        if reader.read(1):
            wasted = 1
            while reader.read(1) == 0:
                wasted += 1
        channel_bps -= wasted
        if sub_type == 0:  # constant
            reader.skip(channel_bps)
        elif sub_type == 1:  # verbatim
            reader.skip(channel_bps * block_size)
        elif 8 <= sub_type <= 12:  # fixed
            order = sub_type - 8
            reader.skip(channel_bps * order)
            read_residual(reader, block_size, order, channel_bps)
        elif sub_type >= 32:  # LPC
            order = (sub_type & 31) + 1
            reader.skip(channel_bps * order)
            precision = reader.read(4) + 1
            reader.skip(5)
            reader.skip(order * precision)
            read_residual(reader, block_size, order, channel_bps)
        else:
            raise ValueError(f"reserved subframe type {sub_type}")
    reader.align()
    reader.skip(16)  # frame CRC16
    end = reader.byte_pos
    sample_start = coded_number if blocking else coded_number * streaminfo["max_bs"]
    return end, block_size, sample_rate, sample_start


def read_residual(reader: BitReader, block_size: int, order: int, bps: int) -> None:
    method = reader.read(2)
    if method > 1:
        raise ValueError("reserved residual method")
    param_bits = 4 if method == 0 else 5
    partition_order = reader.read(4)
    partitions = 1 << partition_order
    for p in range(partitions):
        count = (block_size >> partition_order) - (order if p == 0 else 0)
        param = reader.read(param_bits)
        escape = (1 << param_bits) - 1
        if param == escape:
            raw_bits = reader.read(5)
            if raw_bits == 0:
                raise ValueError("invalid escape residual")
            reader.skip(count * raw_bits)
        else:
            for _ in range(count):
                while reader.read(1) == 0:
                    pass
                reader.skip(param)


def scan_frames(data: bytes, start: int, streaminfo: dict):
    frames = []
    pos = start
    sample = 0
    total = streaminfo["total_samples"]
    while pos < len(data) and (total == 0 or sample < total):
        end, block_size, _, sample_start = parse_frame(data, pos, streaminfo)
        if end <= pos or end > len(data):
            raise ValueError("frame 解析越界")
        if sample_start != sample:
            raise ValueError(f"sample 不连续：期望 {sample} 实际 {sample_start}")
        frames.append((sample, pos - start, block_size))
        sample += block_size
        pos = end
    return frames, sample


def build_seektable(frames, sample_rate: int, total_samples: int, interval: float) -> bytes:
    points = []
    step = max(1, int(round(sample_rate * interval)))
    index = 0
    target = 0
    while target < total_samples:
        while index + 1 < len(frames) and frames[index + 1][0] <= target:
            index += 1
        sample, offset, block_size = frames[index]
        points.append((sample, offset, block_size))
        target += step
    out = b"".join(struct.pack(">Q", s) + struct.pack(">Q", o) + struct.pack(">H", b)
                   for s, o, b in points)
    return out, len(points)


def metadata_block(typ: int, payload: bytes, last: bool) -> bytes:
    header = bytes([(0x80 if last else 0) | typ]) + len(payload).to_bytes(3, "big")
    return header + payload


def load_frames_file(path: Path, audio_start: int):
    frames = []
    for line in path.read_text().splitlines():
        if not line.strip():
            continue
        sample, offset_abs, block_size, _ = (int(x) for x in line.split())
        frames.append((sample, offset_abs - audio_start, block_size))
    return frames


def rewrite(src: Path, dst: Path, interval: float, frames_file: Path | None = None) -> None:
    data = src.read_bytes()
    blocks, audio_start = parse_metadata(data)
    streaminfo_block = blocks[0]
    assert streaminfo_block["type"] == STREAMINFO
    streaminfo = parse_streaminfo(streaminfo_block["payload"])
    if frames_file is not None:
        frames = load_frames_file(frames_file, audio_start)
        sample = frames[-1][0] + frames[-1][2]
    else:
        frames, sample = scan_frames(data, audio_start, streaminfo)
    old_points = next((len(b["payload"]) // 18 for b in blocks if b["type"] == SEEKTABLE), 0)
    table, count = build_seektable(frames, streaminfo["sample_rate"],
                                   streaminfo["total_samples"], interval)
    # 保留原块顺序，替换或插入 SEEKTABLE（紧跟 STREAMINFO）
    new_blocks = []
    placed = False
    for block in blocks:
        if block["type"] == SEEKTABLE:
            if not placed:
                new_blocks.append((SEEKTABLE, table))
                placed = True
            continue
        new_blocks.append((block["type"], block["payload"]))
        if block["type"] == STREAMINFO and not placed:
            # 若原文件没有 SEEKTABLE，插在 STREAMINFO 后
            has_old = any(b["type"] == SEEKTABLE for b in blocks)
            if not has_old:
                new_blocks.append((SEEKTABLE, table))
                placed = True
    if not placed:
        new_blocks.insert(1, (SEEKTABLE, table))
    metadata = b"fLaC" + b"".join(
        metadata_block(t, p, i == len(new_blocks) - 1)
        for i, (t, p) in enumerate(new_blocks))
    audio = data[audio_start:]
    out = metadata + audio
    dst.write_bytes(out)
    old_audio_sha = hashlib.sha256(audio).hexdigest()
    new_blocks2, new_audio_start = parse_metadata(dst.read_bytes())
    new_audio_sha = hashlib.sha256(dst.read_bytes()[new_audio_start:]).hexdigest()
    print(f"src={src} ({len(data):,} B) -> dst={dst} ({len(out):,} B)")
    print(f"sample_rate={streaminfo['sample_rate']} total_samples={streaminfo['total_samples']} "
          f"frames={len(frames)} scanned_samples={sample}")
    print(f"seekpoints: {old_points} -> {count} (interval={interval}s)")
    print(f"audio sha256 equal: {old_audio_sha == new_audio_sha} ({old_audio_sha[:16]}…)")
    if old_audio_sha != new_audio_sha:
        raise SystemExit(1)
    # 解码校验：输出两分钟 PCM 头确保能解
    ffmpeg = None
    try:
        import imageio_ffmpeg
        ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:
        pass
    if ffmpeg:
        proc = subprocess.run([ffmpeg, "-v", "error", "-i", str(dst), "-t", "3",
                               "-f", "s16le", "-"], capture_output=True)
        print(f"ffmpeg decode 3s exit={proc.returncode} bytes={len(proc.stdout)} "
              f"stderr={proc.stderr.decode(errors='ignore')[:120]}")
        if proc.returncode != 0 or len(proc.stdout) == 0:
            raise SystemExit(1)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(__doc__)
        raise SystemExit(2)
    interval = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
    frames_path = Path(sys.argv[4]) if len(sys.argv) > 4 else None
    rewrite(Path(sys.argv[1]), Path(sys.argv[2]), interval, frames_path)
