from dmc import enc

def dec(d, h, v, mode):

    hr, vr = enc(d)

    dH = [(((hr >> (5 * p)) & 31) - ((h >> (5 * p)) & 31)) & 31 for p in range(4)]

    S = vr ^ v
    err = [x != 0 for x in dH]
    mask = 0; unc = False

    for p in range(4):

        A = p if p < 2 else p + 2
        B = A + 2

        CA = A % 4; CB = B % 4

        Q = p ^ 2
        sA = (S >> (4 * CA)) & 15
        sB = (S >> (4 * CB)) & 15
        mA = sA << (4 * A)
        mB = sB << (4 * B)
        mAB = mA | mB

        if mode == 0:

            if err[p]:
                mask |= mAB
            continue

        hs = (h >> (5 * p)) & 31
        dA = (d >> (4 * A)) & 15
        dB = (d >> (4 * B)) & 15
        ok_ab = ((dA ^ sA) + (dB ^ sB)) == hs
        ok_a = ((dA ^ sA) + dB) == hs
        ok_b = (dA + (dB ^ sB)) == hs
        ok_any = ok_ab or ok_a or ok_b

        amb = (ok_ab and ok_a and sB != 0) or (ok_ab and ok_b and sA != 0) or (ok_a and ok_b and (sA != 0 or sB != 0))

        h_only = (sA == 0 and sB == 0 and not err[Q])

        sel = mAB if ok_ab else mA if ok_a else mB if ok_b else 0
        if err[p] and not amb:
            mask |= sel

        if err[p] and (amb or (not ok_any and not h_only)):
            unc = True

        if (not err[p]) and ok_ab and sA and sB and not err[Q]:
            unc = True

    return d ^ mask, (any(err) or S != 0), unc

def classify(d0, e, mode):
    h, v = enc(d0)
    w = (d0 | (h << 32) | (v << 52)) ^ e
    d = w & 0xFFFFFFFF; h = (w >> 32) & 0xFFFFF; v = (w >> 52) & 0xFFFF
    out, er, unc = dec(d, h, v, mode)
    if unc: return 'DET'
    return 'FIX' if out == d0 else 'SDC'
