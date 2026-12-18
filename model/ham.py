DPOS = [p for p in range(1, 39) if p & (p - 1)]
assert len(DPOS) == 32

MASK = [sum(1 << j for j, p in enumerate(DPOS) if p >> i & 1) for i in range(6)]

def par(x):
    return bin(x).count('1') & 1

def enc(d):
    p = [par(d & MASK[i]) for i in range(6)]
    p0 = par(d) ^ (sum(p) & 1)
    return p0 | sum(b << (i + 1) for i, b in enumerate(p))

def dec(dp, pst):
    pr = enc(dp)
    s = ((pr ^ pst) >> 1) & 0x3F
    g = (pr ^ pst) & 1 ^ par(s)
    if s == 0 and g == 0:
        return dp, 0, 0
    if g == 1:
        if s == 0: return dp, 1, 0
        if s & (s - 1) == 0: return dp, 1, 0
        if s in DPOS: return dp ^ (1 << DPOS.index(s)), 1, 0
        return dp, 1, 1
    return dp, 1, 1

if __name__ == '__main__':
    for i in range(6): print(f"localparam [31:0] M{i+1} = 32'h{MASK[i]:08X};")
    print([(j, p) for j, p in enumerate(DPOS)])
    import random

    R = random.Random(1)
    for t in range(200):
        d = R.getrandbits(32); p = enc(d); cw = d | (p << 32)
        for a in range(39):
            e = cw ^ (1 << a); o, er, u = dec(e & 0xFFFFFFFF, e >> 32)
            assert o == d and er and not u
            for b in range(a + 1, 39):
                e2 = e ^ (1 << b); o, er, u = dec(e2 & 0xFFFFFFFF, e2 >> 32); assert er and u, (a, b)
    print("SEC-DED ok")
