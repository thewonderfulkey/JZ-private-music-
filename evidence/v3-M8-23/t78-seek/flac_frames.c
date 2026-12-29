// FLAC frame scanner: prints "sample_offset_abs_bytes block_size sample_start" per frame.
// Build: clang -O2 -o /tmp/flac_frames flac_frames.c
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const unsigned char *D;
static size_t N;
static size_t BP; // byte pos
static int BITP;  // bit pos 0..7

static void br_init(size_t byte_pos) { BP = byte_pos; BITP = 0; }
static uint32_t read_bits(int n) {
    uint32_t v = 0;
    for (int i = 0; i < n; i++) {
        if (BP >= N) { fprintf(stderr, "EOF at %zu\n", BP); exit(2); }
        v = (v << 1) | ((D[BP] >> (7 - BITP)) & 1);
        if (++BITP == 8) { BITP = 0; BP++; }
    }
    return v;
}
static void skip_bits(uint64_t n) {
    uint64_t total = (uint64_t)BITP + n;
    BP += total / 8;
    BITP = (int)(total % 8);
}
static uint32_t read_utf8(void) {
    uint32_t first = read_bits(8);
    if (first < 0x80) return first;
    int count = 0;
    uint32_t mask = 0x80;
    while (first & mask) { count++; mask >>= 1; }
    uint32_t v = first & (mask - 1);
    for (int i = 0; i < count - 1; i++) v = (v << 6) | (read_bits(8) & 0x3F);
    return v;
}
static void align_byte(void) {
    if (BITP) { BITP = 0; BP++; }
}

static const int BLOCK_SIZES[16] = {0,192,576,1152,2304,4608,0,0,256,512,1024,2048,4096,8192,16384,32768};
static const int SR_CODES[16] = {0,88200,176400,192000,8000,16000,22050,24000,32000,44100,48000,96000,0,0,0,0};
static const int SAMPLE_SIZES[8] = {0,8,12,0,16,20,24,32};

static void read_residual(uint32_t block_size, uint32_t order) {
    uint32_t method = read_bits(2);
    if (method > 1) { fprintf(stderr, "bad residual method\n"); exit(3); }
    int pbits = method == 0 ? 4 : 5;
    uint32_t porder = read_bits(4);
    uint32_t partitions = 1u << porder;
    for (uint32_t p = 0; p < partitions; p++) {
        uint32_t count = (block_size >> porder) - (p == 0 ? order : 0);
        uint32_t param = read_bits(pbits);
        uint32_t escape = (1u << pbits) - 1;
        if (param == escape) {
            uint32_t raw = read_bits(5);
            if (raw == 0) { fprintf(stderr, "bad escape\n"); exit(3); }
            skip_bits((uint64_t)count * raw);
        } else {
            for (uint32_t i = 0; i < count; i++) {
                while (read_bits(1) == 0) {}
                skip_bits(param);
            }
        }
    }
}

static void parse_frame(size_t pos, uint32_t sr_default, int bps_default, uint32_t fixed_bs,
                        uint64_t *sample_start, uint32_t *block_size, size_t *end) {
    if (pos + 2 > N || D[pos] != 0xFF || (D[pos+1] & 0xFE) != 0xF8) {
        fprintf(stderr, "bad sync at %zu: %02x %02x\n", pos, pos < N ? D[pos] : 0, pos + 1 < N ? D[pos+1] : 0);
        exit(4);
    }
    br_init(pos);
    read_bits(14);
    read_bits(1);
    uint32_t blocking = read_bits(1);
    uint32_t bs_code = read_bits(4);
    uint32_t sr_code = read_bits(4);
    uint32_t ch_assign = read_bits(4);
    uint32_t ss_code = read_bits(3);
    read_bits(1);
    uint32_t number = read_utf8();
    uint32_t bs;
    if (bs_code == 6) bs = read_bits(8) + 1;
    else if (bs_code == 7) bs = read_bits(16) + 1;
    else if (bs_code == 0) { fprintf(stderr, "reserved bs\n"); exit(4); }
    else bs = BLOCK_SIZES[bs_code];
    if (sr_code == 12) read_bits(8);
    else if (sr_code == 13) read_bits(16);
    else if (sr_code == 14) read_bits(16);
    (void)sr_default;
    read_bits(8); // crc8
    int channels;
    if (ch_assign <= 7) channels = (int)ch_assign + 1;
    else if (ch_assign <= 10) channels = 2;
    else { fprintf(stderr, "bad channel assign\n"); exit(4); }
    int bps = ss_code == 0 ? bps_default : SAMPLE_SIZES[ss_code];
    if (bps <= 0) { fprintf(stderr, "bad bps\n"); exit(4); }
    for (int ch = 0; ch < channels; ch++) {
        int cbps = bps;
        if ((ch_assign == 8 && ch == 1) || (ch_assign == 9 && ch == 0) || (ch_assign == 10 && ch == 1)) cbps++;
        read_bits(1);
        uint32_t type = read_bits(6);
        if (read_bits(1)) {
            while (read_bits(1) == 0) { cbps--; }
            cbps--;
        }
        if (type == 0) {
            skip_bits(cbps);
        } else if (type == 1) {
            skip_bits((uint64_t)cbps * bs);
        } else if (type >= 8 && type <= 12) {
            uint32_t order = type - 8;
            skip_bits((uint64_t)cbps * order);
            read_residual(bs, order);
        } else if (type >= 32) {
            uint32_t order = (type & 31) + 1;
            skip_bits((uint64_t)cbps * order);
            uint32_t precision = read_bits(4) + 1;
            read_bits(5);
            skip_bits((uint64_t)order * precision);
            read_residual(bs, order);
        } else {
            fprintf(stderr, "reserved subframe type %u\n", type);
            exit(4);
        }
    }
    align_byte();
    skip_bits(16);
    *end = BP;
    *block_size = bs;
    *sample_start = blocking ? number : (uint64_t)number * fixed_bs;
}

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "usage: %s file.flac\n", argv[0]); return 1; }
    FILE *f = fopen(argv[1], "rb");
    if (!f) { perror("open"); return 1; }
    fseek(f, 0, SEEK_END);
    N = (size_t)ftell(f);
    fseek(f, 0, SEEK_SET);
    D = malloc(N);
    if (!D || fread((void *)D, 1, N, f) != N) { fprintf(stderr, "read fail\n"); return 1; }
    fclose(f);
    if (N < 8 || memcmp(D, "fLaC", 4) != 0) { fprintf(stderr, "not flac\n"); return 1; }
    size_t off = 4;
    uint32_t sr = 0, bps = 0, fixed_bs = 0;
    uint64_t total = 0;
    int last = 0;
    while (!last) {
        if (off + 4 > N) { fprintf(stderr, "metadata EOF\n"); return 1; }
        last = D[off] >> 7;
        int type = D[off] & 0x7F;
        size_t len = ((size_t)D[off+1] << 16) | ((size_t)D[off+2] << 8) | D[off+3];
        if (type == 0) {
            if (len < 34) { fprintf(stderr, "short streaminfo\n"); return 1; }
            const unsigned char *p = D + off + 4;
            fixed_bs = ((uint32_t)p[0] << 8) | p[1];
            sr = ((uint32_t)p[10] << 12) | ((uint32_t)p[11] << 4) | (p[12] >> 4);
            bps = (((uint32_t)p[12] & 1) << 4) | (p[13] >> 4);
            bps++;
            total = (((uint64_t)(p[13] & 0x0F)) << 32) | ((uint64_t)p[14] << 24) | ((uint64_t)p[15] << 16) | ((uint64_t)p[16] << 8) | p[17];
        }
        off += 4 + len;
    }
    if (!sr || !bps) { fprintf(stderr, "no streaminfo\n"); return 1; }
    uint64_t sample = 0;
    uint64_t frames = 0;
    size_t pos = off;
    while (pos < N && sample < total) {
        size_t end; uint32_t bs; uint64_t ss;
        parse_frame(pos, sr, (int)bps, fixed_bs, &ss, &bs, &end);
        if (end <= pos || end > N) { fprintf(stderr, "frame end bad %zu\n", end); return 1; }
        if (ss != sample) { fprintf(stderr, "sample gap: expected %llu got %llu at %zu\n", (unsigned long long)sample, (unsigned long long)ss, pos); return 1; }
        printf("%llu %zu %u %zu\n", (unsigned long long)ss, pos, bs, end - pos);
        sample += bs;
        frames++;
        pos = end;
    }
    fprintf(stderr, "frames=%llu samples=%llu total=%llu sr=%u bps=%u audioStart=%zu\n",
            (unsigned long long)frames, (unsigned long long)sample, (unsigned long long)total, sr, bps, off);
    free((void *)D);
    return 0;
}
