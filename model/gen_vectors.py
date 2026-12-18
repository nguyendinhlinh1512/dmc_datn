#!/usr/bin/env python3
import os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dmc import enc
from dmc2 import dec
import ham

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tb')
R = random.Random(20261116)
R2 = random.Random(20261123)

def dmc_case(d, e):
    h, v = enc(d)
    w = (d | (h << 32) | (v << 52)) ^ e
    dd, hh, vv = w & 0xFFFFFFFF, (w >> 32) & 0xFFFFF, (w >> 52) & 0xFFFF
    word = (e << 102) | (d << 70)
    for m in range(2):
        out, err, unc = dec(dd, hh, vv, m)
        word |= ((out << 2) | (int(err) << 1) | int(unc)) << (36 - 34 * m)
    return '%043X' % word

def ham_case(d, e):
    p = ham.enc(d)
    w = (d | (p << 32)) ^ e
    out, err, unc = ham.dec(w & 0xFFFFFFFF, w >> 32)
    return '%027X' % ((e << 68) | (d << 36) | (out << 4) | (err << 3) | (unc << 2))

def main():
    rows = []
    rows.append(dmc_case(0x1234ABCD, 0))
    rows.append(dmc_case(0x1234ABCD, (1 << 0) | (1 << 24)))
    rows.append(dmc_case(0x1234A9C6, 0x0F0F))
    for L in range(1, 9):
        for pos in range(0, 68 - L + 1):
            for _ in range(4):
                rows.append(dmc_case(R.getrandbits(32), ((1 << L) - 1) << pos))
    for k in (2, 3, 4, 6, 8):
        for _ in range(400):
            rows.append(dmc_case(R.getrandbits(32), sum(1 << i for i in R.sample(range(68), k))))
    for k in (2, 3, 4):
        for _ in range(300):
            rows.append(dmc_case(R.getrandbits(32), sum(1 << i for i in R.sample(range(32), k))))
    for k in (1, 2, 3):
        for _ in range(200):
            rows.append(dmc_case(R.getrandbits(32), sum(1 << (52 + i) for i in R.sample(range(16), k))))
            rows.append(dmc_case(R.getrandbits(32), sum(1 << (32 + i) for i in R.sample(range(20), k))))
    for _ in range(300):
        a = R.randrange(16)
        d = (R.getrandbits(32) & ~0xF0F) | a | ((15 - a) << 8)
        rows.append(dmc_case(d, 0x0F0F))
    for L in range(9, 17):
        for pos in range(0, 68 - L + 1):
            for _ in range(2):
                rows.append(dmc_case(R2.getrandbits(32), ((1 << L) - 1) << pos))
    with open(os.path.join(OUT, 'vec_dmc.hex'), 'w') as f:
        f.write('\n'.join(rows) + '\n')
    print('vec_dmc.hex:', len(rows), 'vector')

    rows = [ham_case(0x1234ABCD, 0)]
    for L in range(1, 9):
        for pos in range(0, 39 - L + 1):
            for _ in range(4):
                rows.append(ham_case(R.getrandbits(32), ((1 << L) - 1) << pos))
    for k in (2, 3, 4, 5):
        for _ in range(300):
            rows.append(ham_case(R.getrandbits(32), sum(1 << i for i in R.sample(range(39), k))))
    for L in range(9, 17):
        for pos in range(0, 39 - L + 1):
            for _ in range(2):
                rows.append(ham_case(R2.getrandbits(32), ((1 << L) - 1) << pos))
    with open(os.path.join(OUT, 'vec_ham.hex'), 'w') as f:
        f.write('\n'.join(rows) + '\n')
    print('vec_ham.hex:', len(rows), 'vector')

if __name__ == '__main__':
    main()
