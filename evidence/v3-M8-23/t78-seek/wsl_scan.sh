#!/bin/bash
set -e
export PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin
cd /mnt/d/Projects/Private_music
clang -O2 -o /tmp/flac_frames evidence/v3-M8-23/t78-seek/flac_frames.c
time /tmp/flac_frames .tmp_t78/bielikai_ref.flac > /tmp/bielikai_frames.txt
head -3 /tmp/bielikai_frames.txt
tail -2 /tmp/bielikai_frames.txt
wc -l /tmp/bielikai_frames.txt
cp /tmp/bielikai_frames.txt evidence/v3-M8-23/t78-seek/bielikai_frames.txt
python3 evidence/v3-M8-23/t78-seek/seektable_rewrite.py .tmp_t78/bielikai_ref.flac .tmp_t78/bielikai_dense.flac 1.0 evidence/v3-M8-23/t78-seek/bielikai_frames.txt
