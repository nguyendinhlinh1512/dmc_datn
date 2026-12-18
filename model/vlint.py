#!/usr/bin/env python3
import re, sys

KW = set("""module endmodule input output inout wire reg integer real time genvar parameter localparam
assign always initial begin end if else case casez casex endcase default for while repeat forever
function endfunction task endtask generate endgenerate posedge negedge or and not xor nand nor xnor buf
fork join wait disable signed unsigned automatic deassign force release defparam specify endspecify
event supply0 supply1 tri""".split())

PAIRS = [("begin", "end"), ("case|casez|casex", "endcase"), ("module", "endmodule"), ("task", "endtask"),
         ("function", "endfunction"), ("generate", "endgenerate"), ("fork", "join")]

def strip(src):
    src = re.sub(r'/\*.*?\*/', lambda m: re.sub(r'[^\n]', ' ', m.group(0)), src, flags=re.S)
    src = re.sub(r'//[^\n]*', '', src)
    src = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', src)
    src = re.sub(r'`(timescale|define|ifdef|ifndef|endif|else|include)[^\n]*', '', src)
    return src

def split_names(lst):
    out, depth, cur = [], 0, ''
    for ch in lst:
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
        if ch == ',' and depth == 0:
            out.append(cur); cur = ''
        else:
            cur += ch
    out.append(cur)
    names = []
    for s in out:
        m = re.match(r'\s*([A-Za-z_]\w*)', s)
        if m:
            names.append(m.group(1))
    return names

class Mod:
    def __init__(self, name, text, fname, line):
        self.name, self.text, self.fname, self.line = name, text, fname, line
        self.params, self.ports = [], []
        self.decl = {}
        self.insts = []

def parse(fname):
    src = strip(open(fname, encoding='utf8').read())
    mods = []
    for m in re.finditer(r'\bmodule\s+([A-Za-z_]\w*)(.*?)\bendmodule\b', src, re.S):
        mod = Mod(m.group(1), m.group(2), fname, src[:m.start()].count('\n') + 1)
        t = mod.text

        hdr_end = t.index(';')
        hdr = t[:hdr_end]
        for pm in re.finditer(r'\bparameter\s+(?:\[[^\]]*\]\s*)?([A-Za-z_]\w*)', hdr):
            mod.params.append(pm.group(1)); mod.decl[pm.group(1)] = 'param'
        for pm in re.finditer(r'\b(input|output|inout)\s+(wire|reg)?\s*(?:signed\s*)?(?:\[[^\]]*\]\s*)?([A-Za-z_]\w*)', hdr):
            mod.ports.append(pm.group(3))
            mod.decl[pm.group(3)] = 'reg' if pm.group(2) == 'reg' else 'wire'
        body = t[hdr_end + 1:]
        mod.body = body

        for dm in re.finditer(r'\b(wire|reg|integer|genvar|real|time|parameter|localparam|input|output|inout)\b'
                              r'\s*(?:(?:reg|wire|integer|signed)\b\s*)*(?:\[[^\]]*\]\s*)?([^;]*);', body):
            kind = dm.group(1)
            if kind in ('input', 'output', 'inout'):
                kind = 'reg'
            elif kind in ('integer', 'real', 'time'):
                kind = 'int'
            elif kind in ('parameter', 'localparam'):
                kind = 'param'
            for n in split_names(dm.group(2)):
                mod.decl.setdefault(n, kind)
                if kind == 'param' and dm.group(1) == 'parameter':
                    mod.params.append(n)

        for am in re.finditer(r'\b(?:input|output|inout)\s+(?:(?:reg|integer|signed)\b\s*)*(?:\[[^\]]*\]\s*)?([A-Za-z_]\w*)\s*[,)]', body):
            mod.decl.setdefault(am.group(1), 'reg')
        for fm in re.finditer(r'\bfunction\s+(?:integer\s+|\[[^\]]*\]\s*)?([A-Za-z_]\w*)', body):
            mod.decl[fm.group(1)] = 'func'
        for tm in re.finditer(r'\btask\s+([A-Za-z_]\w*)', body):
            mod.decl[tm.group(1)] = 'task'
        for bm in re.finditer(r'\b(?:begin|fork)\s*:\s*([A-Za-z_]\w*)', body):
            mod.decl[bm.group(1)] = 'block'

        for im in re.finditer(r'\b([A-Za-z_]\w*)\b(?:\s+|\s*(#\s*\((?:[^()]|\([^()]*\))*\))\s*)'
                              r'\b([A-Za-z_]\w*)\b\s*\(((?:[^()]|\((?:[^()]|\([^()]*\))*\))*)\)\s*;', body, re.S):
            typ, par, iname, conns = im.group(1), im.group(2) or '', im.group(3), im.group(4)
            if typ in KW or iname in KW:
                continue
            mod.decl[iname] = 'inst'
            mod.insts.append((typ, iname, re.findall(r'\.([A-Za-z_]\w*)\s*\(', par),
                              re.findall(r'\.([A-Za-z_]\w*)\s*\(', conns)))
        mods.append(mod)
    return src, mods

def check_file(fname, allmods, problems):
    src, mods = parse(fname)

    for a, b in PAIRS:
        na = len(re.findall(r'\b(?:%s)\b' % a, src)); nb = len(re.findall(r'\b%s\b' % b, src))
        if na != nb:
            problems.append(f"{fname}: lech {a}/{b}: {na} / {nb}")
    for o, c in ('()', '[]', '{}'):
        if src.count(o) != src.count(c):
            problems.append(f"{fname}: lech ngoac {o}{c}: {src.count(o)} / {src.count(c)}")

    for m in re.finditer(r"\b(\d+)'([bdhoBDHO])([0-9a-fA-F_]+)\b", src):
        w, base, val = int(m.group(1)), m.group(2).lower(), m.group(3).replace('_', '')
        try:
            v = int(val, {'b': 2, 'd': 10, 'h': 16, 'o': 8}[base])
        except ValueError:
            problems.append(f"{fname}: hang so sai: {m.group(0)}"); continue
        if v >> w:
            problems.append(f"{fname}: hang so vuot do rong: {m.group(0)}")
    return mods

def check_mod(mod, allmods, problems):
    body = mod.body
    tag = f"{mod.fname}:{mod.name}"

    code = re.sub(r"\d+'[bdhoBDHO][0-9a-fA-F_xzXZ?]+", ' ', body)
    code = re.sub(r"'[bdhoBDHO][0-9a-fA-F_xzXZ?]+", ' ', code)
    code = re.sub(r'\$\w+', ' ', code)
    code = re.sub(r'\.\s*[A-Za-z_]\w*', ' ', code)
    seen = set()
    for m in re.finditer(r'(?<![\w.$`])([A-Za-z_]\w*)', code):
        n = m.group(1)
        if n in KW or n in seen:
            continue
        seen.add(n)
        if n not in mod.decl and n not in allmods:
            problems.append(f"{tag}: dinh danh chua khai bao: {n}")

    for typ, iname, pars, conns in mod.insts:
        if typ not in allmods:
            problems.append(f"{tag}: goi module khong ton tai: {typ} ({iname})"); continue
        tgt = allmods[typ]
        for p in pars:
            if p not in tgt.params:
                problems.append(f"{tag}: {iname}: tham so khong co trong {typ}: {p}")
        for c in conns:
            if c not in tgt.ports:
                problems.append(f"{tag}: {iname}: cong khong co trong {typ}: {c}")
        if conns:
            for p in tgt.ports:
                if p not in conns:
                    problems.append(f"{tag}: {iname}: cong chua noi: {p}")
            dup = {c for c in conns if conns.count(c) > 1}
            for c in dup:
                problems.append(f"{tag}: {iname}: cong noi hai lan: {c}")

    for m in re.finditer(r'\bassign\s+(?:\{[^}]*\}|([A-Za-z_]\w*))', body):
        n = m.group(1)
        if n and mod.decl.get(n) in ('reg', 'int'):
            problems.append(f"{tag}: assign vao reg: {n}")

    proc = ''
    for m in re.finditer(r'\b(always|initial)\b', body):
        proc += body[m.start():]
        break
    for m in re.finditer(r'(?:^|;|\bbegin\b|\belse\b|\)|:)\s*([A-Za-z_]\w*)\s*(?:\[[^\]=;]*\]\s*)?(<=|=)(?!=)', body):
        n = m.group(1)
        if n in KW:
            continue
        pre = body[:m.start(1)]
        last_assign = max(pre.rfind('assign'), -1)
        last_semi = pre.rfind(';')
        if last_assign > last_semi:
            continue
        if re.search(r'\b(wire|reg|integer|parameter|localparam|genvar)\b[^;]*$', pre):
            continue
        if mod.decl.get(n) == 'wire':
            problems.append(f"{tag}: gan thu tuc vao wire: {n}")

def check_semicolons(fname, problems):
    lines = strip(open(fname, encoding='utf8').read()).split('\n')
    starters = re.compile(r'^(if|else|for|while|repeat|case|casez|casex|end|endcase|begin|assign|always|initial|wire|reg|'
                          r'integer|localparam|parameter|task|function|endtask|endfunction|endmodule|generate|endgenerate|'
                          r'fork|join|\$\w+|[A-Za-z_]\w*\s*(\[[^\]]*\]\s*)?(<=|=)[^=]|[A-Za-z_]\w*\s*;|[A-Za-z_]\w*\s*\()')
    depth = 0
    for i, ln in enumerate(lines):
        t = ln.strip()
        d0 = depth
        depth += ln.count('(') - ln.count(')') + ln.count('{') - ln.count('}')
        if not t or d0 != 0 or depth != 0:
            continue
        if not re.search(r"[\w\)\]\}]$", t):
            continue
        if re.match(r'^(if|else|for|while|repeat|always|initial|case|casez|casex|begin|end|endcase|task|function|'
                    r'endtask|endfunction|module|endmodule|generate|endgenerate|fork|join|default|@|forever)\b', t) \
           or re.search(r'\b(begin|end|else|endcase|endtask|endfunction|endgenerate|endmodule|join|fork|generate)$', t) \
           or re.search(r'\bbegin\s*:\s*\w+$', t) or t.startswith('@') or t.startswith('#') \
           or re.match(r'^[\w\'\s,]+:', t) and not re.search(r'[;=]', t.split(':', 1)[1]):
            continue
        nxt = next((x.strip() for x in lines[i + 1:] if x.strip()), '')
        if starters.match(nxt):
            problems.append(f"{fname}:{i + 1}: co the thieu ';' : {t[:60]}")

def check_calls(mod, problems):
    body = mod.body
    sig = {}
    for m in re.finditer(r'\b(task|function)\s+(?:automatic\s+)?(?:integer\s+|\[[^\]]*\]\s*)?([A-Za-z_]\w*)\s*(\((.*?)\))?\s*;(.*?)\bend(task|function)\b', body, re.S):
        name = m.group(2)
        if m.group(3):
            n = len(re.findall(r'\b(input|output|inout)\b', m.group(4)))
        else:
            n = 0
            for dm in re.finditer(r'\b(?:input|output|inout)\b\s*(?:(?:reg|integer|signed)\b\s*)*(?:\[[^\]]*\]\s*)?([^;]*);', m.group(5)):
                n += len(split_names(dm.group(1)))
        sig[name] = (n, m.start(), m.end())
    for name, (n, a, b) in sig.items():
        for c in re.finditer(r'\b%s\b\s*(\(((?:[^()]|\((?:[^()]|\([^()]*\))*\))*)\))?' % name, body):
            if a <= c.start() < b and (c.start() < a + 80 or not c.group(1)):
                continue
            pre = body[max(0, c.start() - 12):c.start()]
            if re.search(r'\b(task|function|integer)\s*$', pre) or re.search(r'\]\s*$', pre) and 'function' in body[max(0, c.start() - 40):c.start()]:
                continue
            if re.match(r'\s*=', body[c.end():c.end() + 3]) and not c.group(1):
                continue
            args = c.group(2)
            k = 0 if args is None or not args.strip() else len(split_args(args))
            if k != n:
                problems.append(f"{mod.fname}:{mod.name}: goi {name} voi {k} doi so (khai bao {n})")

def split_args(lst):
    out, depth, cur = [], 0, ''
    for ch in lst:
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
        if ch == ',' and depth == 0:
            out.append(cur); cur = ''
        else:
            cur += ch
    out.append(cur)
    return out

def main(files):
    problems, allmods, per_file = [], {}, []
    for f in files:
        mods = check_file(f, allmods, problems)
        check_semicolons(f, problems)
        per_file.append(mods)
        for m in mods:
            if m.name in allmods:
                problems.append(f"{f}: module trung ten: {m.name}")
            allmods[m.name] = m
    for mods in per_file:
        for m in mods:
            check_mod(m, allmods, problems)
            check_calls(m, problems)
    for p in problems:
        print(p)
    print(f"vlint: {len(files)} tep, {len(allmods)} module, {len(problems)} van de")
    return 1 if problems else 0

if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
