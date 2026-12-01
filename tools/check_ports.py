#!/usr/bin/env python3
"""check_ports.py - quick integration check for RailFlow (no simulator needed).

Reads rtl/*.v and checks railflow_top.v against every module's port list:
  * every instance connects every port of its module, and no unknown port
  * every net used in a connection is declared in the top (or is a top port)
  * the width of each connected net equals the width of the port
  * every internal net has exactly one driver (one module output or one assign)

Run from the repo root:   python3 tools/check_ports.py
Exit code 0 = all good. Run it after any change to a port list.
Limits: only understands the simple ANSI style used in this repo
("input wire [N:0] name,"). It does not replace a real compile.
"""
import re, sys, glob, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RTL = os.path.join(ROOT, 'rtl')

def strip_comments(s):
    s = re.sub(r'/\*.*?\*/', '', s, flags=re.S)
    return re.sub(r'//[^\n]*', '', s)

def width(rng):
    if not rng:
        return 1
    a, b = rng.strip('[]').split(':')
    return abs(int(eval(a)) - int(eval(b))) + 1

PORT_RE = re.compile(r'\b(input|output|inout)\s+(?:wire|reg)?\s*(\[[^\]]+\])?\s*([A-Za-z_][\w\s,]*?)\s*(?=[,)]\s*(?:input|output|inout|\)|$))', re.S)

def parse_modules():
    mods = {}
    for path in glob.glob(os.path.join(RTL, '*.v')):
        src = strip_comments(open(path).read())
        for m in re.finditer(r'\bmodule\s+(\w+)\s*(?:#\s*\(.*?\)\s*)?\((.*?)\);', src, re.S):
            name, body = m.group(1), m.group(2)
            ports = {}
            # split on direction keywords
            parts = re.split(r'\b(input|output|inout)\b', body)
            for i in range(1, len(parts), 2):
                d = parts[i]
                rest = parts[i + 1].strip().rstrip(',')
                rest = re.sub(r'^(wire|reg)\b', '', rest).strip()
                rng = None
                mm = re.match(r'(\[[^\]]+\])\s*(.*)', rest, re.S)
                if mm:
                    rng, rest = mm.group(1), mm.group(2)
                for pn in [x.strip() for x in rest.split(',') if x.strip()]:
                    ports[pn] = (d, width(rng))
            mods[name] = (ports, src, path)
    return mods

def main():
    mods = parse_modules()
    if 'railflow_top' not in mods:
        print('FAIL no railflow_top'); return 1
    top_ports, top_src, _ = mods['railflow_top']
    nets = {n: (w, d) for n, (d, w) in top_ports.items()}
    for m in re.finditer(r'\bwire\s*(\[[^\]]+\])?\s*([\w\s,]+?)\s*(=[^;]*)?;', top_src):
        for n in [x.strip() for x in m.group(2).split(',') if x.strip()]:
            nets.setdefault(n, (width(m.group(1)), 'wire'))
    errors = []
    drivers = {}
    for inst in re.finditer(r'\n\s*(\w+)\s*(?:#\s*\((?:[^()]|\([^()]*\))*\))?\s+(u_\w+)\s*\((.*?)\);', top_src, re.S):
        mname, iname, body = inst.groups()
        if mname not in mods:
            errors.append(f'{iname}: module {mname} not found'); continue
        ports = mods[mname][0]
        conns = dict(re.findall(r'\.(\w+)\s*\(\s*([^()]*?)\s*\)', body))
        for p in ports:
            if p not in conns:
                errors.append(f'{iname}: port {p} not connected')
        for p, net in conns.items():
            if p not in ports:
                errors.append(f'{iname}: unknown port .{p}'); continue
            d, pw = ports[p]
            if net.startswith('{'):
                items = [x.strip() for x in net.strip('{}').split(',')]
                nw = 0
                for it in items:
                    if it not in nets:
                        errors.append(f'{iname}.{p}: net {it} not declared'); break
                    nw += nets[it][0]
                else:
                    if nw != pw:
                        errors.append(f'{iname}.{p}: width {nw} != port {pw}')
                    if d == 'output':
                        for it in items:
                            drivers.setdefault(it, []).append(f'{iname}.{p}')
                continue
            if net not in nets:
                errors.append(f'{iname}.{p}: net {net} not declared'); continue
            if nets[net][0] != pw:
                errors.append(f'{iname}.{p}: net {net} is {nets[net][0]} bit, port is {pw} bit')
            if d == 'output':
                drivers.setdefault(net, []).append(f'{iname}.{p}')
    for m in re.finditer(r'\bassign\s+(\w+)\s*=', top_src):          # glue logic in the top also drives nets
        drivers.setdefault(m.group(1), []).append('assign')
    for n, (w, d) in nets.items():
        if d in ('input',) or n == 'clk':
            continue
        dr = drivers.get(n, [])
        if len(dr) == 0:
            errors.append(f'net {n} has no driver')
        elif len(dr) > 1:
            errors.append(f'net {n} has {len(dr)} drivers: {dr}')
    for e in errors:
        print('FAIL', e)
    n_inst = len(re.findall(r'\bu_\w+\s*\(', top_src))
    if errors:
        print(f'FAIL check_ports: {len(errors)} problem(s)'); return 1
    print(f'PASS check_ports: {len(mods) - 1} modules, {n_inst} instances, {len(nets)} nets')
    return 0

if __name__ == '__main__':
    sys.exit(main())
