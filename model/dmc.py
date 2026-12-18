import random, itertools

def enc(d):

    s = [(d >> (4 * i)) & 15 for i in range(8)]

    h = (s[0] + s[2]) | ((s[1] + s[3]) << 5) | ((s[4] + s[6]) << 10) | ((s[5] + s[7]) << 15)

    v = (d & 0xFFFF) ^ (d >> 16)
    return h, v

def dec(d, h, v, mode, fix=False):
    hr, vr = enc(d)
    dH = [(((hr >> (5 * p)) & 31) - ((h >> (5 * p)) & 31)) & 31 for p in range(4)]
    S = vr ^ v
    err = [x != 0 for x in dH]
    mask = 0; unc = False
    for p in range(4):
        A = p if p < 2 else p + 2; B = A + 2; CA = A % 4; CB = B % 4; Q = p ^ 2
        sA = (S >> (4 * CA)) & 15; sB = (S >> (4 * CB)) & 15
        mA = sA << (4 * A); mB = sB << (4 * B); mAB = mA | mB
        if mode == 0:
            if err[p]: mask |= mAB
            continue
        hs = (h >> (5 * p)) & 31; dA = (d >> (4 * A)) & 15; dB = (d >> (4 * B)) & 15
        ok_ab = ((dA ^ sA) + (dB ^ sB)) == hs; ok_a = ((dA ^ sA) + dB) == hs; ok_b = (dA + (dB ^ sB)) == hs
        ok_any = ok_ab or ok_a or ok_b
        amb = (ok_ab and ok_a and sB != 0) or (ok_ab and ok_b and sA != 0) or (ok_a and ok_b and (sA != 0 or sB != 0))
        h_only = (sA == 0 and sB == 0 and not err[Q])
        sel = mAB if ok_ab else mA if ok_a else mB if ok_b else 0
        if err[p] and not amb: mask |= sel
        if err[p] and (amb or (not ok_any and not h_only)): unc = True
        if fix and p < 2 and not err[p] and not err[Q] and sA != 0 and sB != 0: unc = True
    error = any(err) or S != 0
    return d ^ mask, error, unc

def classify(d0, e68, mode, fix=False):
    h, v = enc(d0)
    w = d0 | (h << 32) | (v << 52)
    w ^= e68
    d = w & 0xFFFFFFFF; h = (w >> 32) & 0xFFFFF; v = (w >> 52) & 0xFFFF
    out, error, unc = dec(d, h, v, mode, fix)
    if unc: return 'DET'
    return 'FIX' if out == d0 else 'SDC'
