#!/usr/bin/env python3
"""vsim.py - a small Verilog simulator for the RailFlow project (Verilog-2001 subset).

Why: the team (and the cloud sandbox) may have no Icarus/Vivado at hand. vsim runs the
same rtl/*.v and sim/tb_*.v files that Icarus runs, so testbenches can be checked
anywhere Python 3 exists. Icarus/xsim remain the reference: if vsim and Icarus disagree,
trust Icarus and log it in docs/BUGS.md.

Usage:  python3 tools/vsim.py <top_tb_module> file1.v file2.v ... [-I dir] [-D NAME=val]
        [--max-time N] [--cwd dir]

Supported subset (what this repo uses):
  * modules with ANSI ports, parameters, localparam, wire/reg/integer, reg arrays
  * assign; always @(posedge clk); always @* / @(*); always #N clk = ~clk (tb clock)
  * initial blocks with: = and <=, if/else, case, for, while, repeat, begin/end,
    @(posedge x) / @(negedge x), #N delays, $display/$write/$finish/$time,
    $fopen/$fwrite/$fclose, $readmemh/$readmemb, $dumpfile/$dumpvars (ignored)
  * expressions: all unsigned operators, concat/replication, bit/part/+: selects,
    hierarchical references (dut.u_x.sig) in testbenches
  * `define (with/without args), `include, `ifdef/`ifndef/`else/`endif
Not supported: signed math, X/Z values (everything starts at 0), negedge/async logic in
RTL, functions, tasks, generate. Testbenches should drive and check on @(negedge clk).
"""
import re, sys, os

# ----------------------------------------------------------------------------- preprocess
class PreErr(Exception):
    pass

def preprocess(path, defines, incdirs, seen=None):
    text = open(path).read()
    out = []
    stack = []  # (active, taken)
    active = True
    lines = text.split('\n')
    i = 0
    while i < len(lines):
        line = lines[i]
        # join continuation lines for defines
        while line.rstrip().endswith('\\') and i + 1 < len(lines):
            line = line.rstrip()[:-1] + ' ' + lines[i + 1]
            i += 1
        i += 1
        s = line.strip()
        m = re.match(r'`(ifdef|ifndef|else|endif|elsif)\b\s*(\w*)', s)
        if m:
            kw, name = m.group(1), m.group(2)
            if kw in ('ifdef', 'ifndef'):
                cond = (name in defines) if kw == 'ifdef' else (name not in defines)
                stack.append((active, active and cond))
                active = active and cond
            elif kw == 'else':
                parent, taken = stack[-1]
                active = parent and not taken
                stack[-1] = (parent, True)
            elif kw == 'elsif':
                parent, taken = stack[-1]
                cond = name in defines
                active = parent and not taken and cond
                stack[-1] = (parent, taken or active)
            elif kw == 'endif':
                active, _ = stack.pop()
            out.append('')
            continue
        if not active:
            out.append('')
            continue
        m = re.match(r'`define\s+(\w+)(\(([^)]*)\))?\s*(.*)', s)
        if m:
            name = m.group(1)
            args = [a.strip() for a in m.group(3).split(',')] if m.group(2) else None
            body = re.sub(r'//.*', '', m.group(4)).strip()
            defines[name] = (args, body)
            out.append('')
            continue
        m = re.match(r'`include\s+"([^"]+)"', s)
        if m:
            fn = m.group(1)
            for d in [os.path.dirname(path)] + incdirs:
                p = os.path.join(d, fn)
                if os.path.exists(p):
                    out.append(preprocess(p, defines, incdirs))
                    break
            else:
                raise PreErr(f'include not found: {fn}')
            continue
        if re.match(r'`(timescale|default_nettype|resetall)', s):
            out.append('')
            continue
        out.append(expand(strip_line_comment(line), defines))
    return '\n'.join(out)

def strip_line_comment(line):
    inq = False
    for i, c in enumerate(line):
        if c == '"' and (i == 0 or line[i - 1] != '\\'):
            inq = not inq
        elif not inq and line.startswith('//', i):
            return line[:i]
    return line

def expand(line, defines, depth=0):
    if '`' not in line or depth > 20:
        return line
    def rep(m):
        name = m.group(1)
        if name not in defines:
            raise PreErr(f'undefined macro `{name}')
        args, body = defines[name]
        return body if args is None else '\x00' + name + '\x00'
    res = []
    pos = 0
    while True:
        m = re.search(r'`(\w+)', line[pos:])
        if not m:
            res.append(line[pos:])
            break
        st = pos + m.start()
        res.append(line[pos:st])
        name = m.group(1)
        if name not in defines:
            raise PreErr(f'undefined macro `{name}')
        args, body = defines[name]
        endp = pos + m.end()
        if args is None:
            res.append(body)
            pos = endp
        else:
            # parse (a, b) with nesting
            j = endp
            while line[j] == ' ':
                j += 1
            assert line[j] == '('
            depthp, k, cur, vals = 0, j, '', []
            k = j + 1
            depthp = 1
            while depthp:
                c = line[k]
                if c == '(':
                    depthp += 1
                elif c == ')':
                    depthp -= 1
                    if depthp == 0:
                        break
                if c == ',' and depthp == 1:
                    vals.append(cur); cur = ''
                else:
                    cur += c
                k += 1
            vals.append(cur)
            b = body
            for a, v in zip(args, vals):
                b = re.sub(r'\b%s\b' % re.escape(a), v.strip(), b)
            res.append(b)
            pos = k + 1
    return expand(''.join(res), defines, depth + 1)

# ----------------------------------------------------------------------------- lexer
TOK = re.compile(r'''
 (?P<ws>\s+|//[^\n]*|/\*.*?\*/)
|(?P<str>"(?:\\.|[^"\\])*")
|(?P<num>(?:\d[\d_]*)?\s*'[sS]?[bBoOdDhH]\s*[0-9a-fA-F_xXzZ?]+|\d[\d_]*(?:\.\d+)?)
|(?P<sys>\$[A-Za-z_]\w*)
|(?P<id>[A-Za-z_]\w*)
|(?P<op>===|!==|<<<|>>>|<=|>=|==|!=|&&|\|\||<<|>>|\+:|-:|~&|~\||~\^|\^~|\*\*|[-+*/%<>!~&|^?:;,.()\[\]{}@#=])
''', re.S | re.X)

def lex(src):
    toks = []
    pos = 0
    line = 1
    while pos < len(src):
        m = TOK.match(src, pos)
        if not m:
            raise SyntaxError(f'line {line}: bad char {src[pos]!r}')
        kind = m.lastgroup
        val = m.group(kind)
        if kind != 'ws':
            toks.append((kind, val, line))
        line += val.count('\n')
        pos = m.end()
    toks.append(('eof', '', line))
    return toks

def parse_num(s):
    s = s.replace('_', '').replace(' ', '')
    if "'" not in s:
        return int(float(s)), None
    w, rest = s.split("'")
    rest = rest.lstrip('sS')
    base = {'b': 2, 'o': 8, 'd': 10, 'h': 16}[rest[0].lower()]
    digits = re.sub(r'[xXzZ?]', '0', rest[1:])
    return int(digits, base), (int(w) if w else None)

# ----------------------------------------------------------------------------- parser
class Parser:
    def __init__(self, toks):
        self.t = toks
        self.p = 0

    def peek(self, k=0):
        return self.t[self.p + k]

    def next(self):
        tok = self.t[self.p]
        self.p += 1
        return tok

    def accept(self, val):
        if self.t[self.p][1] == val and self.t[self.p][0] in ('op', 'id'):
            self.p += 1
            return True
        return False

    def expect(self, val):
        tok = self.next()
        if tok[1] != val:
            raise SyntaxError(f'line {tok[2]}: expected {val!r}, got {tok[1]!r}')
        return tok

    def ident(self):
        tok = self.next()
        if tok[0] != 'id':
            raise SyntaxError(f'line {tok[2]}: expected identifier, got {tok[1]!r}')
        return tok[1]

    # --- source
    def source(self):
        mods = {}
        while self.peek()[0] != 'eof':
            if self.peek()[1] == 'module':
                m = self.module()
                mods[m['name']] = m
            else:
                raise SyntaxError(f'line {self.peek()[2]}: unexpected {self.peek()[1]!r}')
        return mods

    def module(self):
        self.expect('module')
        name = self.ident()
        params, ports, items = [], [], []
        if self.accept('#'):
            self.expect('(')
            while not self.accept(')'):
                self.accept('parameter')
                self.accept('integer')
                if self.peek()[1] == '[':
                    self.range_()
                pn = self.ident()
                self.expect('=')
                params.append((pn, self.expr()))
                self.accept(',')
        if self.accept('('):
            while not self.accept(')'):
                d = self.next()[1]
                assert d in ('input', 'output', 'inout'), d
                kind = 'wire'
                if self.peek()[1] in ('wire', 'reg'):
                    kind = self.next()[1]
                rng = self.range_() if self.peek()[1] == '[' else None
                while True:
                    pn = self.ident()
                    ports.append((d, kind, rng, pn))
                    if self.peek()[1] == ',' and self.peek(1)[1] not in ('input', 'output', 'inout'):
                        self.next()
                        continue
                    break
                self.accept(',')
        self.expect(';')
        while not self.accept('endmodule'):
            items.append(self.item())
        return dict(name=name, params=params, ports=ports, items=[i for i in items if i])

    def range_(self):
        self.expect('[')
        msb = self.expr()
        self.expect(':')
        lsb = self.expr()
        self.expect(']')
        return (msb, lsb)

    def item(self):
        tok = self.peek()
        v = tok[1]
        if v in ('wire', 'reg', 'integer', 'genvar'):
            self.next()
            if v == 'genvar':
                v = 'integer'
            rng = self.range_() if self.peek()[1] == '[' else None
            decls = []
            while True:
                n = self.ident()
                arr = self.range_() if self.peek()[1] == '[' else None
                init = self.expr() if self.accept('=') else None
                decls.append((n, arr, init))
                if not self.accept(','):
                    break
            self.expect(';')
            return ('decl', v, rng, decls)
        if v in ('localparam', 'parameter'):
            self.next()
            self.accept('integer')
            if self.peek()[1] == '[':
                self.range_()
            ps = []
            while True:
                n = self.ident()
                self.expect('=')
                ps.append((n, self.expr()))
                if not self.accept(','):
                    break
            self.expect(';')
            return ('param', v == 'localparam', ps)
        if v == 'assign':
            self.next()
            res = []
            while True:
                lhs = self.lvalue()
                self.expect('=')
                res.append(('assign', lhs, self.expr()))
                if not self.accept(','):
                    break
            self.expect(';')
            return res[0] if len(res) == 1 else ('multi', res)
        if v == 'always':
            self.next()
            if self.accept('@'):
                if self.accept('*'):
                    return ('always_comb', self.stmt())
                self.expect('(')
                if self.accept('*'):
                    self.expect(')')
                    return ('always_comb', self.stmt())
                edge = self.next()[1]
                if edge not in ('posedge', 'negedge'):
                    raise SyntaxError(f'line {tok[2]}: only always @(posedge clk) or @* supported')
                clk = self.ident()
                if self.peek()[1] == 'or':
                    raise SyntaxError(f'line {tok[2]}: async reset not supported (use synchronous reset)')
                self.expect(')')
                return ('always_ff', edge, clk, self.stmt())
            if self.accept('#'):
                d = self.primary()
                return ('always_delay', d, self.stmt())
            raise SyntaxError(f'line {tok[2]}: unsupported always')
        if v == 'initial':
            self.next()
            return ('initial', self.stmt())
        if tok[0] == 'id':
            # instantiation
            mod = self.ident()
            pov = {}
            if self.accept('#'):
                self.expect('(')
                while not self.accept(')'):
                    self.expect('.')
                    pn = self.ident()
                    self.expect('(')
                    pov[pn] = self.expr()
                    self.expect(')')
                    self.accept(',')
            iname = self.ident()
            self.expect('(')
            conns = {}
            while not self.accept(')'):
                self.expect('.')
                pn = self.ident()
                self.expect('(')
                conns[pn] = None if self.peek()[1] == ')' else self.expr()
                self.expect(')')
                self.accept(',')
            self.expect(';')
            return ('inst', mod, pov, iname, conns)
        raise SyntaxError(f'line {tok[2]}: unexpected {v!r}')

    # --- statements
    def stmt(self):
        tok = self.peek()
        v = tok[1]
        if v == ';':
            self.next()
            return ('null',)
        if v == 'begin':
            self.next()
            if self.accept(':'):
                self.ident()
            body = []
            while not self.accept('end'):
                if self.peek()[1] in ('integer', 'reg'):
                    raise SyntaxError(f'line {self.peek()[2]}: declare variables at module level')
                body.append(self.stmt())
            return ('block', body)
        if v == 'if':
            self.next()
            self.expect('(')
            c = self.expr()
            self.expect(')')
            t = self.stmt()
            f = self.stmt() if self.accept('else') else None
            return ('if', c, t, f)
        if v in ('case', 'casez', 'casex'):
            self.next()
            self.expect('(')
            e = self.expr()
            self.expect(')')
            items, dflt = [], None
            while not self.accept('endcase'):
                if self.accept('default'):
                    self.accept(':')
                    dflt = self.stmt()
                    continue
                labels = [self.expr()]
                while self.accept(','):
                    labels.append(self.expr())
                self.expect(':')
                items.append((labels, self.stmt()))
            return ('case', e, items, dflt)
        if v == 'for':
            self.next()
            self.expect('(')
            init = self.assign_stmt(False)
            self.expect(';')
            cond = self.expr()
            self.expect(';')
            step = self.assign_stmt(False)
            self.expect(')')
            return ('for', init, cond, step, self.stmt())
        if v == 'while':
            self.next()
            self.expect('(')
            c = self.expr()
            self.expect(')')
            return ('while', c, self.stmt())
        if v == 'repeat':
            self.next()
            self.expect('(')
            n = self.expr()
            self.expect(')')
            return ('repeat', n, self.stmt())
        if v == 'forever':
            self.next()
            return ('while', ('num', 1, 1), self.stmt())
        if v == '@':
            self.next()
            self.expect('(')
            edge = self.next()[1]
            sig = self.expr()
            self.expect(')')
            s = None if self.accept(';') else self.stmt()
            return ('event', edge, sig, s)
        if v == '#':
            self.next()
            d = self.primary()
            s = None if self.accept(';') else self.stmt()
            return ('delay', d, s)
        if tok[0] == 'sys':
            self.next()
            args = []
            if self.accept('('):
                while not self.accept(')'):
                    if self.peek()[1] == ',':
                        self.next()
                        args.append(None)
                        continue
                    args.append(self.expr())
                    self.accept(',')
            self.expect(';')
            return ('sys', v, args)
        s = self.assign_stmt(True)
        self.expect(';')
        return s

    def assign_stmt(self, allow_nb):
        lhs = self.lvalue()
        if self.accept('='):
            return ('asg', True, lhs, self.expr())
        if allow_nb and self.accept('<='):
            return ('asg', False, lhs, self.expr())
        raise SyntaxError(f'line {self.peek()[2]}: expected = or <=')

    def lvalue(self):
        if self.peek()[1] == '{':
            self.next()
            parts = [self.lvalue()]
            while self.accept(','):
                parts.append(self.lvalue())
            self.expect('}')
            return ('concat', parts)
        return self.postfix(self.name_expr())

    # --- expressions (precedence climbing)
    BIN = [['||'], ['&&'], ['|'], ['^', '~^', '^~'], ['&'], ['==', '!=', '===', '!=='],
           ['<', '<=', '>', '>='], ['<<', '>>', '<<<', '>>>'], ['+', '-'], ['*', '/', '%'], ['**']]

    def expr(self):
        c = self.binary(0)
        if self.accept('?'):
            t = self.expr()
            self.expect(':')
            f = self.expr()
            return ('tern', c, t, f)
        return c

    def binary(self, lvl):
        if lvl == len(self.BIN):
            return self.unary()
        lhs = self.binary(lvl + 1)
        while self.peek()[0] == 'op' and self.peek()[1] in self.BIN[lvl]:
            op = self.next()[1]
            rhs = self.binary(lvl + 1)
            lhs = ('bin', op, lhs, rhs)
        return lhs

    def unary(self):
        tok = self.peek()
        if tok[0] == 'op' and tok[1] in ('~', '!', '-', '+', '&', '|', '^', '~&', '~|', '~^', '^~'):
            self.next()
            return ('un', tok[1], self.unary())
        return self.postfix(self.primary())

    def name_expr(self):
        parts = [self.ident()]
        while self.peek()[1] == '.' and self.peek(1)[0] == 'id':
            self.next()
            parts.append(self.ident())
        return ('id', '.'.join(parts))

    def primary(self):
        tok = self.peek()
        if tok[0] == 'num':
            self.next()
            v, w = parse_num(tok[1])
            hasx = bool(re.search(r"'[sS]?[bBoOdDhH]\s*\S*[xXzZ?]", tok[1]))
            return ('num', v, w, hasx)
        if tok[0] == 'str':
            self.next()
            return ('str', bytes(tok[1][1:-1], 'utf-8').decode('unicode_escape'))
        if tok[0] == 'sys':
            self.next()
            args = []
            if self.accept('('):
                while not self.accept(')'):
                    args.append(self.expr())
                    self.accept(',')
            return ('sysf', tok[1], args)
        if tok[1] == '(':
            self.next()
            e = self.expr()
            self.expect(')')
            return e
        if tok[1] == '{':
            self.next()
            first = self.expr()
            if self.peek()[1] == '{':
                self.next()
                items = [self.expr()]
                while self.accept(','):
                    items.append(self.expr())
                self.expect('}')
                self.expect('}')
                return ('repl', first, items)
            items = [first]
            while self.accept(','):
                items.append(self.expr())
            self.expect('}')
            return ('concat', items)
        if tok[0] == 'id':
            return self.name_expr()
        raise SyntaxError(f'line {tok[2]}: unexpected {tok[1]!r} in expression')

    def postfix(self, e):
        while self.peek()[1] == '[':
            self.next()
            a = self.expr()
            if self.accept(':'):
                b = self.expr()
                self.expect(']')
                e = ('part', e, a, b)
            elif self.accept('+:'):
                w = self.expr()
                self.expect(']')
                e = ('ipart', e, a, w, '+')
            elif self.accept('-:'):
                w = self.expr()
                self.expect(']')
                e = ('ipart', e, a, w, '-')
            else:
                self.expect(']')
                e = ('idx', e, a)
        return e

# ----------------------------------------------------------------------------- elaboration
class Finish(Exception):
    pass

def mask(w):
    return (1 << w) - 1

class Sim:
    def __init__(self, mods, top, cwd='.'):
        self.mods = mods
        self.V = []          # values
        self.W = []          # widths
        self.names = []      # full names
        self.M = []          # memories (lists)
        self.MW = []         # memory widths
        self.comb = []       # (fn, reads, writes)
        self.ff = []         # fn(V, M, N)
        self.procs = []      # (scope, stmt) initial blocks
        self.clocks = []     # (sig index, half period)
        self.scopes = {}     # path -> scope dict
        self.files = {}
        self.cwd = cwd
        self.time = 0
        self.out = []
        self.elab(top, top, {}, None)

    # ---- signals
    def new_sig(self, name, width, init=0):
        self.V.append(init & mask(width))
        self.W.append(width)
        self.names.append(name)
        return len(self.V) - 1

    def const(self, e, env):
        k = e[0]
        if k == 'num':
            return e[1]
        if k == 'id':
            if e[1] in env:
                return env[e[1]]
            raise ValueError(f'not a constant: {e[1]}')
        if k == 'un':
            v = self.const(e[2], env)
            return {'-': -v, '+': v, '~': ~v, '!': int(not v)}[e[1]]
        if k == 'bin':
            a, b = self.const(e[2], env), self.const(e[3], env)
            op = e[1]
            return {'+': a + b, '-': a - b, '*': a * b, '/': a // b if b else 0, '%': a % b if b else 0,
                    '<<': a << b, '>>': a >> b, '**': a ** b, '&': a & b, '|': a | b, '^': a ^ b,
                    '==': int(a == b), '!=': int(a != b), '<': int(a < b), '>': int(a > b),
                    '<=': int(a <= b), '>=': int(a >= b), '&&': int(bool(a and b)), '||': int(bool(a or b))}[op]
        if k == 'tern':
            return self.const(e[2], env) if self.const(e[1], env) else self.const(e[3], env)
        if k == 'sysf' and e[1] == '$clog2':
            v = self.const(e[2][0], env)
            return max(0, (v - 1).bit_length())
        raise ValueError(f'not a constant expression: {e}')

    def width_of(self, rng, env):
        if rng is None:
            return 1
        return abs(self.const(rng[0], env) - self.const(rng[1], env)) + 1

    def elab(self, mname, path, overrides, parent_ctx):
        if mname not in self.mods:
            raise NameError(f'module {mname} not found')
        m = self.mods[mname]
        env = {}
        for pn, pe in m['params']:
            env[pn] = overrides[pn] if pn in overrides else self.const(pe, env)
        # params declared in body first (they may size ports? keep simple: header params only)
        for it in m['items']:
            if it[0] == 'param':
                for pn, pe in it[2]:
                    if pn in overrides and not it[1]:
                        env[pn] = overrides[pn]
                    else:
                        env[pn] = self.const(pe, env)
        scope = dict(path=path, env=env, sig={}, lsb={}, mem={}, ports={})
        self.scopes[path] = scope
        for d, kind, rng, pn in m['ports']:
            w = self.width_of(rng, env)
            scope['sig'][pn] = self.new_sig(f'{path}.{pn}', w)
            scope['lsb'][pn] = min(self.const(rng[0], env), self.const(rng[1], env)) if rng else 0
            scope['ports'][pn] = d
        inits = []
        for it in m['items']:
            if it[0] == 'decl':
                _, kind, rng, decls = it
                w = 32 if kind == 'integer' else self.width_of(rng, env)
                for n, arr, init in decls:
                    if arr is not None:
                        lo, hi = sorted((self.const(arr[0], env), self.const(arr[1], env)))
                        scope['mem'][n] = len(self.M)
                        self.M.append([0] * (hi + 1))
                        self.MW.append(w)
                    else:
                        if n in scope['sig']:
                            continue   # port redeclared
                        scope['sig'][n] = self.new_sig(f'{path}.{n}', w)
                        scope['lsb'][n] = min(self.const(rng[0], env), self.const(rng[1], env)) if rng else 0
                        if init is not None:
                            if kind == 'wire':
                                inits.append(('assign', ('id', n), init))
                            else:
                                self.V[scope['sig'][n]] = self.const(init, env) & mask(w)
        for it in m['items'] + inits:
            self.item(it, scope)
        # connect ports to parent
        if parent_ctx is not None:
            pscope, conns = parent_ctx
            for pn, expr in conns.items():
                if pn not in scope['ports']:
                    raise NameError(f'{path}: no port {pn}')
                if expr is None:
                    continue
                if scope['ports'][pn] == 'input':
                    self.add_comb(('assign', ('id', pn), expr), scope, src_scope=pscope)
                else:
                    self.add_comb(('assign', expr, ('id', pn)), pscope, src_scope=scope)
            for pn in scope['ports']:
                if pn not in conns:
                    raise NameError(f'{path}: port {pn} not connected')
        return scope

    def item(self, it, scope):
        k = it[0]
        if k in ('decl', 'param'):
            return
        if k == 'multi':
            for x in it[1]:
                self.item(x, scope)
            return
        if k == 'assign':
            self.add_comb(it, scope)
            return
        if k == 'always_comb':
            self.add_comb(it, scope)
            return
        if k == 'always_ff':
            if it[1] != 'posedge':
                raise SyntaxError('only posedge always blocks')
            fn, reads, writes = self.compile_block(it[3], scope, nb_ok=True)
            self.ff.append(fn)
            return
        if k == 'always_delay':
            st = it[2]
            # recognise  clk = ~clk;
            if st[0] == 'asg' and st[2][0] == 'id' and st[3][0] == 'un' and st[3][1] in ('~', '!'):
                idx = self.lookup(st[2][1], scope)
                self.clocks.append((idx, self.const(it[1], scope['env'])))
                return
            raise SyntaxError('only "always #N clk = ~clk;" is supported')
        if k == 'initial':
            self.procs.append((scope, it[1]))
            return
        if k == 'inst':
            _, mod, pov, iname, conns = it
            ov = {pn: self.const(pe, scope['env']) for pn, pe in pov.items()}
            self.elab(mod, scope['path'] + '.' + iname, ov, (scope, conns))
            return
        raise SyntaxError(f'item {k}')

    # ---- name lookup (supports dut.u_x.sig)
    def lookup(self, name, scope):
        if '.' in name:
            parts = name.split('.')
            path = scope['path'] + '.' + '.'.join(parts[:-1])
            sc = self.scopes.get(path)
            if sc is None:
                raise NameError(f'no scope {path}')
            return self.lookup(parts[-1], sc)
        if name in scope['sig']:
            return scope['sig'][name]
        raise NameError(f'{scope["path"]}: unknown signal {name}')

    def scope_of(self, name, scope):
        if '.' in name:
            parts = name.split('.')
            return self.scopes[scope['path'] + '.' + '.'.join(parts[:-1])], parts[-1]
        return scope, name

    # ---- widths
    def sw(self, e, scope):
        k = e[0]
        if k == 'num':
            return e[2] or 32
        if k == 'str':
            return 8 * max(1, len(e[1]))
        if k == 'id':
            sc, n = self.scope_of(e[1], scope)
            if n in sc['env'] and n not in sc['sig']:
                return 32
            if n in sc['mem']:
                return self.MW[sc['mem'][n]]
            return self.W[self.lookup(n, sc)]
        if k == 'idx':
            if e[1][0] == 'id':
                sc, n = self.scope_of(e[1][1], scope)
                if n in sc['mem']:
                    return self.MW[sc['mem'][n]]
            return 1
        if k == 'part':
            env = scope['env']
            return abs(self.const(e[2], env) - self.const(e[3], env)) + 1
        if k == 'ipart':
            return self.const(e[3], scope['env'])
        if k == 'concat':
            return sum(self.sw(x, scope) for x in e[1])
        if k == 'repl':
            return self.const(e[1], scope['env']) * sum(self.sw(x, scope) for x in e[2])
        if k == 'un':
            return self.sw(e[2], scope) if e[1] in ('~', '-', '+') else 1
        if k == 'bin':
            op = e[1]
            if op in ('==', '!=', '===', '!==', '<', '<=', '>', '>=', '&&', '||'):
                return 1
            if op in ('<<', '>>', '<<<', '>>>', '**'):
                return self.sw(e[2], scope)
            return max(self.sw(e[2], scope), self.sw(e[3], scope))
        if k == 'tern':
            return max(self.sw(e[2], scope), self.sw(e[3], scope))
        if k == 'sysf':
            return 64
        raise ValueError(k)

    # ---- expression codegen -> python source
    def gx(self, e, W, scope, reads):
        k = e[0]
        if k == 'num':
            return str(e[1] & mask(e[2] or 32))
        if k == 'str':
            return repr(e[1])
        if k == 'id':
            sc, n = self.scope_of(e[1], scope)
            if n not in sc['sig'] and n in sc['env']:
                return str(sc['env'][n])
            i = self.lookup(n, sc)
            reads.add(i)
            return f'V[{i}]'
        if k == 'sysf':
            if e[1] == '$time':
                return 'S.time'
            if e[1] == '$fopen':
                return f'S.fopen({self.gx(e[2][0], 0, scope, reads)}, {self.gx(e[2][1], 0, scope, reads) if len(e[2]) > 1 else repr("w")})'
            if e[1] == '$clog2':
                return str(self.const(e, scope['env']))
            raise SyntaxError(f'system function {e[1]}')
        if k == 'idx':
            base, ix = e[1], e[2]
            if base[0] == 'id':
                sc, n = self.scope_of(base[1], scope)
                if n in sc['mem']:
                    mi = sc['mem'][n]
                    reads.add(('M', mi))
                    a = self.gx(ix, self.sw(ix, scope), scope, reads)
                    return f'_mr(M[{mi}], {a})'
                lsb = sc['lsb'].get(n, 0)
            else:
                lsb = 0
            b = self.gx(base, self.sw(base, scope), scope, reads)
            a = self.gx(ix, self.sw(ix, scope), scope, reads)
            return f'(({b} >> (({a}) - {lsb})) & 1)' if lsb else f'(({b} >> ({a})) & 1)'
        if k == 'part':
            base = e[1]
            msb, lsb_ = self.const(e[2], scope['env']), self.const(e[3], scope['env'])
            lo, hi = min(msb, lsb_), max(msb, lsb_)
            blsb = 0
            if base[0] == 'id':
                sc, n = self.scope_of(base[1], scope)
                blsb = sc['lsb'].get(n, 0)
            b = self.gx(base, self.sw(base, scope), scope, reads)
            return f'(({b} >> {lo - blsb}) & {mask(hi - lo + 1)})'
        if k == 'ipart':
            base, st, wd, d = e[1], e[2], self.const(e[3], scope['env']), e[4]
            b = self.gx(base, self.sw(base, scope), scope, reads)
            s = self.gx(st, self.sw(st, scope), scope, reads)
            if d == '-':
                s = f'(({s}) - {wd - 1})'
            return f'(({b} >> ({s})) & {mask(wd)})'
        if k == 'concat':
            parts = []
            shift = 0
            for x in reversed(e[1]):
                w = self.sw(x, scope)
                c = self.gx(x, w, scope, reads)
                parts.append(f'(({c}) & {mask(w)}) << {shift}' if shift else f'(({c}) & {mask(w)})')
                shift += w
            return '(' + ' | '.join(parts) + ')'
        if k == 'repl':
            n = self.const(e[1], scope['env'])
            inner = ('concat', e[2])
            w = self.sw(inner, scope)
            c = self.gx(inner, w, scope, reads)
            return f'_repl({c}, {w}, {n})'
        if k == 'un':
            op = e[1]
            if op in ('~', '-', '+'):
                c = self.gx(e[2], W, scope, reads)
                mw = mask(max(W, self.sw(e[2], scope)))
                return {'~': f'((~({c})) & {mw})', '-': f'((-({c})) & {mw})', '+': c}[op]
            w = self.sw(e[2], scope)
            c = self.gx(e[2], w, scope, reads)
            return {'!': f'(0 if ({c}) else 1)', '&': f'(1 if ({c}) == {mask(w)} else 0)',
                    '|': f'(1 if ({c}) else 0)', '^': f'(bin({c}).count("1") & 1)',
                    '~&': f'(0 if ({c}) == {mask(w)} else 1)', '~|': f'(0 if ({c}) else 1)',
                    '~^': f'(1 - (bin({c}).count("1") & 1))', '^~': f'(1 - (bin({c}).count("1") & 1))'}[op]
        if k == 'bin':
            op = e[1]
            if op in ('==', '!=', '===', '!==') and any(x[0] == 'num' and len(x) > 3 and x[3] for x in (e[2], e[3])):
                return '0' if op in ('==', '===') else '1'   # vsim has no X/Z
            if op in ('==', '!=', '===', '!==', '<', '<=', '>', '>='):
                wc = max(self.sw(e[2], scope), self.sw(e[3], scope))
                a, b = self.gx(e[2], wc, scope, reads), self.gx(e[3], wc, scope, reads)
                pop = {'===': '==', '!==': '!='}.get(op, op)
                return f'(1 if ({a}) {pop} ({b}) else 0)'
            if op in ('&&', '||'):
                a = self.gx(e[2], self.sw(e[2], scope), scope, reads)
                b = self.gx(e[3], self.sw(e[3], scope), scope, reads)
                return f'(1 if (({a}) {"and" if op == "&&" else "or"} ({b})) else 0)'
            Wc = max(W, self.sw(e, scope))
            if op in ('<<', '>>', '<<<', '>>>', '**'):
                a = self.gx(e[2], Wc, scope, reads)
                b = self.gx(e[3], self.sw(e[3], scope), scope, reads)
                if op in ('<<', '<<<'):
                    return f'((({a}) << ({b})) & {mask(Wc)})'
                if op == '**':
                    return f'((({a}) ** ({b})) & {mask(Wc)})'
                return f'(({a}) >> ({b}))'
            a, b = self.gx(e[2], Wc, scope, reads), self.gx(e[3], Wc, scope, reads)
            if op in ('+', '-', '*'):
                return f'((({a}) {op} ({b})) & {mask(Wc)})'
            if op == '/':
                return f'_div({a}, {b})'
            if op == '%':
                return f'_mod({a}, {b})'
            if op in ('&', '|', '^'):
                return f'(({a}) {op} ({b}))'
            if op in ('~^', '^~'):
                return f'((~(({a}) ^ ({b}))) & {mask(Wc)})'
            raise SyntaxError(op)
        if k == 'tern':
            c = self.gx(e[1], self.sw(e[1], scope), scope, reads)
            return f'(({self.gx(e[2], W, scope, reads)}) if ({c}) else ({self.gx(e[3], W, scope, reads)}))'
        raise SyntaxError(f'expr {k}')

    # ---- lvalue codegen: returns list of python lines writing value `val`
    def glv(self, lhs, val, scope, blocking, writes, reads):
        k = lhs[0]
        if k == 'id':
            sc, n = self.scope_of(lhs[1], scope)
            i = self.lookup(n, sc)
            writes.add(i)
            if blocking:
                return [f'V[{i}] = ({val}) & {mask(self.W[i])}']
            return [f'N.append((0, {i}, ({val}) & {mask(self.W[i])}))']
        if k == 'idx' and lhs[1][0] == 'id':
            sc, n = self.scope_of(lhs[1][1], scope)
            ix = self.gx(lhs[2], self.sw(lhs[2], scope), scope, reads)
            if n in sc['mem']:
                mi = sc['mem'][n]
                writes.add(('M', mi))
                mw = mask(self.MW[mi])
                if blocking:
                    return [f'_mw(M[{mi}], {ix}, ({val}) & {mw})']
                return [f'N.append((2, {mi}, ({ix}), ({val}) & {mw}))']
            i = self.lookup(n, sc)
            writes.add(i)
            lsb = sc['lsb'].get(n, 0)
            pos = f'(({ix}) - {lsb})' if lsb else f'({ix})'
            if blocking:
                return [f'_p = {pos}', f'V[{i}] = (V[{i}] & ~(1 << _p) | ((({val}) & 1) << _p)) & {mask(self.W[i])}']
            return [f'N.append((1, {i}, {pos}, 1, ({val}) & 1))']
        if k in ('part', 'ipart') and lhs[1][0] == 'id':
            sc, n = self.scope_of(lhs[1][1], scope)
            i = self.lookup(n, sc)
            writes.add(i)
            lsb = sc['lsb'].get(n, 0)
            if k == 'part':
                a, b = self.const(lhs[2], scope['env']), self.const(lhs[3], scope['env'])
                lo, w = min(a, b) - lsb, abs(a - b) + 1
                pos = str(lo)
            else:
                w = self.const(lhs[3], scope['env'])
                s = self.gx(lhs[2], self.sw(lhs[2], scope), scope, reads)
                if lhs[4] == '-':
                    s = f'(({s}) - {w - 1})'
                pos = f'(({s}) - {lsb})' if lsb else f'({s})'
            if blocking:
                return [f'_p = {pos}', f'V[{i}] = ((V[{i}] & ~({mask(w)} << _p)) | ((({val}) & {mask(w)}) << _p)) & {mask(self.W[i])}']
            return [f'N.append((1, {i}, {pos}, {w}, ({val}) & {mask(w)}))']
        if k == 'concat':
            lines = [f'_cv = {val}']
            shift = 0
            tmp = []
            for part in reversed(lhs[1]):
                w = self.sw(part, scope)
                tmp.append((part, shift, w))
                shift += w
            for idx_, (part, sh, w) in enumerate(tmp):
                lines.append(f'_c{idx_} = (_cv >> {sh}) & {mask(w)}')
            for idx_, (part, sh, w) in enumerate(tmp):
                lines += self.glv(part, f'_c{idx_}', scope, blocking, writes, reads)
            return lines
        raise SyntaxError(f'bad lvalue {lhs}')

    # ---- statement codegen
    def gs(self, s, scope, blocking_default, lines, ind, writes, reads, nb_ok):
        pad = '    ' * ind
        k = s[0]
        if k == 'null':
            lines.append(pad + 'pass')
        elif k == 'block':
            if not s[1]:
                lines.append(pad + 'pass')
            for x in s[1]:
                self.gs(x, scope, blocking_default, lines, ind, writes, reads, nb_ok)
        elif k == 'asg':
            blocking = s[1]
            if not blocking and not nb_ok:
                blocking = True
            w = self.sw(s[2], scope)
            val = self.gx(s[3], w, scope, reads)
            for ln in self.glv(s[2], val, scope, blocking, writes, reads):
                lines.append(pad + ln)
        elif k == 'if':
            c = self.gx(s[1], self.sw(s[1], scope), scope, reads)
            lines.append(pad + f'if {c}:')
            self.gs(s[2], scope, blocking_default, lines, ind + 1, writes, reads, nb_ok)
            if s[3] is not None:
                lines.append(pad + 'else:')
                self.gs(s[3], scope, blocking_default, lines, ind + 1, writes, reads, nb_ok)
        elif k == 'case':
            wc = max([self.sw(s[1], scope)] + [self.sw(l, scope) for labels, _ in s[2] for l in labels])
            tmp = f'_k{len(lines)}'
            lines.append(pad + f'{tmp} = {self.gx(s[1], wc, scope, reads)}')
            first = True
            for labels, st in s[2]:
                conds = ' or '.join(f'{tmp} == ({self.gx(l, wc, scope, reads)})' for l in labels)
                lines.append(pad + ('if ' if first else 'elif ') + conds + ':')
                self.gs(st, scope, blocking_default, lines, ind + 1, writes, reads, nb_ok)
                first = False
            if s[3] is not None:
                if first:
                    self.gs(s[3], scope, blocking_default, lines, ind, writes, reads, nb_ok)
                else:
                    lines.append(pad + 'else:')
                    self.gs(s[3], scope, blocking_default, lines, ind + 1, writes, reads, nb_ok)
        elif k == 'for':
            self.gs(s[1], scope, blocking_default, lines, ind, writes, reads, nb_ok)
            c = self.gx(s[2], self.sw(s[2], scope), scope, reads)
            lines.append(pad + f'while {c}:')
            self.gs(s[4], scope, blocking_default, lines, ind + 1, writes, reads, nb_ok)
            self.gs(s[3], scope, blocking_default, lines, ind + 1, writes, reads, nb_ok)
        elif k == 'sys' and s[1] in ('$display', '$write'):
            lines.append(pad + f'S.display({self.fmt_args(s[2], scope, reads)}, {s[1] == "$display"})')
        else:
            raise SyntaxError(f'statement {k} not allowed in RTL')

    def fmt_args(self, args, scope, reads):
        return '[' + ', '.join(self.gx(a, self.sw(a, scope), scope, reads) if a is not None else 'None' for a in args) + ']'

    def compile_block(self, stmt, scope, nb_ok):
        lines, writes, reads = [], set(), set()
        self.gs(stmt, scope, True, lines, 1, writes, reads, nb_ok)
        src = 'def _f(V, M, N, S):\n' + '\n'.join(lines) + '\n'
        ns = dict(_mr=_mr, _mw=_mw, _repl=_repl, _div=_div, _mod=_mod)
        try:
            exec(compile(src, f'<{scope["path"]}>', 'exec'), ns)
        except SyntaxError as e:
            raise SyntaxError(f'codegen error in {scope["path"]}: {e}\n{src}')
        return ns['_f'], reads, writes

    def add_comb(self, it, scope, src_scope=None):
        if it[0] == 'assign':
            lhs, rhs = it[1], it[2]
            rsc = src_scope or scope
            lines, writes, reads = [], set(), set()
            w = self.sw(lhs, scope)
            val = self.gx(rhs, w, rsc, reads)
            for ln in self.glv(lhs, val, scope, True, writes, reads):
                lines.append('    ' + ln)
            src = 'def _f(V, M, N, S):\n' + '\n'.join(lines) + '\n'
            ns = dict(_mr=_mr, _mw=_mw, _repl=_repl, _div=_div, _mod=_mod)
            exec(compile(src, f'<{scope["path"]}>', 'exec'), ns)
            self.comb.append((ns['_f'], reads, writes))
        else:
            fn, reads, writes = self.compile_block(it[1], scope, nb_ok=False)
            self.comb.append((fn, reads, writes))

    # ---- scheduling
    def order_comb(self):
        writers = {}
        for ci, (_, r, w) in enumerate(self.comb):
            for s in w:
                writers.setdefault(s, []).append(ci)
        n = len(self.comb)
        deps = [set() for _ in range(n)]
        for ci, (_, r, w) in enumerate(self.comb):
            for s in r:
                for wi in writers.get(s, []):
                    if wi != ci:
                        deps[ci].add(wi)
        # Kahn
        indeg = [len(d) for d in deps]
        users = [[] for _ in range(n)]
        for ci in range(n):
            for d in deps[ci]:
                users[d].append(ci)
        order = [i for i in range(n) if indeg[i] == 0]
        k = 0
        while k < len(order):
            for u in users[order[k]]:
                indeg[u] -= 1
                if indeg[u] == 0:
                    order.append(u)
            k += 1
        self.cyclic = len(order) != n
        if self.cyclic:
            rest = [i for i in range(n) if i not in set(order)]
            order += rest
        self.comb_fns = [self.comb[i][0] for i in order]

    def settle(self):
        V, M = self.V, self.M
        fns = self.comb_fns
        if not self.cyclic:
            for f in fns:
                f(V, M, None, self)
            return
        for _ in range(100):
            before = V[:]
            for f in fns:
                f(V, M, None, self)
            if V == before:
                return
        raise RuntimeError('combinational loop does not settle')

    def posedge(self):
        N = []
        V, M = self.V, self.M
        for f in self.ff:
            f(V, M, N, self)
        for e in N:
            if e[0] == 0:
                V[e[1]] = e[2]
            elif e[0] == 1:
                _, i, p, w, v = e
                V[i] = ((V[i] & ~(mask(w) << p)) | (v << p)) & mask(self.W[i])
            else:
                _mw(M[e[1]], e[2], e[3])

    # ---- display
    def display(self, args, newline=True):
        if not args:
            s = ''
        elif isinstance(args[0], str):
            s = self.format(args[0], args[1:])
        else:
            s = ' '.join(str(a) for a in args)
        if newline:
            print(s, flush=True)
        else:
            print(s, end='', flush=True)

    def format(self, fmt, args):
        out = []
        ai = 0
        i = 0
        while i < len(fmt):
            c = fmt[i]
            if c != '%':
                out.append(c)
                i += 1
                continue
            m = re.match(r'%(0?)(\d*)([dhxbsctmo%])', fmt[i:], re.I)
            if not m:
                out.append(c)
                i += 1
                continue
            z, wd, f = m.group(1), m.group(2), m.group(3).lower()
            i += m.end()
            if f == '%':
                out.append('%')
                continue
            if f == 'm':
                out.append('?')
                continue
            v = args[ai] if ai < len(args) else 0
            ai += 1
            if f == 'd' or f == 't':
                s = str(v)
            elif f in 'hx':
                s = format(v, 'x')
            elif f == 'b':
                s = format(v, 'b')
            elif f == 'o':
                s = format(v, 'o')
            elif f == 'c':
                s = chr(v & 0xFF)
            elif f == 's':
                s = v if isinstance(v, str) else v.to_bytes((v.bit_length() + 7) // 8 or 1, 'big').decode('latin-1').lstrip('\x00')
            if wd and not z:
                s = s.rjust(int(wd))
            elif wd and z:
                s = s.rjust(int(wd), '0')
            out.append(s)
        return ''.join(out)

    def fopen(self, name, mode='w'):
        fd = len(self.files) + 3
        self.files[fd] = open(os.path.join(self.cwd, name), mode.replace('b', '') + 'b')
        return fd

    # ---- testbench interpreter (generators)
    def ev(self, e, scope, W=None):
        key = (id(e), id(scope), W)
        f = self._evc.get(key)
        if f is None:
            w = W if W is not None else self.sw(e, scope)
            src = 'lambda V, M, S: ' + self.gx(e, w, scope, set())
            f = eval(src, dict(_mr=_mr, _repl=_repl, _div=_div, _mod=_mod))
            self._evc[key] = f
        return f(self.V, self.M, self)

    def exec_asg(self, s, scope):
        key = (id(s), id(scope))
        f = self._asgc.get(key)
        if f is None:
            lines, writes, reads = [], set(), set()
            w = self.sw(s[2], scope)
            val = self.gx(s[3], w, scope, reads)
            for ln in self.glv(s[2], val, scope, True, writes, reads):
                lines.append('    ' + ln)
            src = 'def _f(V, M, N, S):\n' + '\n'.join(lines) + '\n'
            ns = dict(_mr=_mr, _mw=_mw, _repl=_repl, _div=_div, _mod=_mod)
            exec(src, ns)
            f = ns['_f']
            self._asgc[key] = f
        f(self.V, self.M, None, self)

    def run_stmt(self, s, scope):
        k = s[0]
        if k == 'null':
            return
        if k == 'block':
            for x in s[1]:
                yield from self.run_stmt(x, scope)
        elif k == 'asg':
            self.exec_asg(s, scope)
            self.dirty = True
        elif k == 'if':
            if self.ev(s[1], scope):
                yield from self.run_stmt(s[2], scope)
            elif s[3] is not None:
                yield from self.run_stmt(s[3], scope)
        elif k == 'case':
            v = self.ev(s[1], scope)
            for labels, st in s[2]:
                if any(self.ev(l, scope) == v for l in labels):
                    yield from self.run_stmt(st, scope)
                    break
            else:
                if s[3] is not None:
                    yield from self.run_stmt(s[3], scope)
        elif k == 'for':
            yield from self.run_stmt(s[1], scope)
            while self.ev(s[2], scope):
                yield from self.run_stmt(s[4], scope)
                yield from self.run_stmt(s[3], scope)
        elif k == 'while':
            while self.ev(s[1], scope):
                yield from self.run_stmt(s[2], scope)
        elif k == 'repeat':
            for _ in range(self.ev(s[1], scope)):
                yield from self.run_stmt(s[2], scope)
        elif k == 'event':
            sig = self.lookup(s[2][1], scope)
            yield ('edge', s[1], sig)
            if s[3] is not None:
                yield from self.run_stmt(s[3], scope)
        elif k == 'delay':
            d = self.ev(s[1], scope)
            yield ('time', self.time + d)
            if s[2] is not None:
                yield from self.run_stmt(s[2], scope)
        elif k == 'sys':
            self.systask(s[1], s[2], scope)
        else:
            raise SyntaxError(k)

    def systask(self, name, args, scope):
        if name in ('$display', '$write'):
            vals = [self.ev(a, scope) if a is not None else '' for a in args]
            self.display(vals, name == '$display')
        elif name == '$finish' or name == '$stop':
            raise Finish()
        elif name in ('$dumpfile', '$dumpvars', '$dumpoff', '$dumpon', '$timeformat'):
            pass
        elif name in ('$readmemh', '$readmemb'):
            fn = args[0][1]
            sc, n = self.scope_of(args[1][1], scope)
            mi = sc['mem'][n]
            base = 16 if name == '$readmemh' else 2
            path = os.path.join(self.cwd, fn)
            if not os.path.exists(path):
                print(f'WARNING: {name}: file {fn} not found (memory stays 0)')
                return
            addr = 0
            words = re.sub(r'//[^\n]*', '', open(path).read()).split()
            for wd in words:
                if wd.startswith('@'):
                    addr = int(wd[1:], 16)
                    continue
                if addr < len(self.M[mi]):
                    self.M[mi][addr] = int(wd.replace('_', ''), base) & mask(self.MW[mi])
                addr += 1
        elif name == '$fwrite':
            fd = self.ev(args[0], scope)
            fmt = args[1][1]
            vals = [self.ev(a, scope) for a in args[2:]]
            self.files[fd].write(self.format(fmt, vals).encode('latin-1'))
        elif name == '$fclose':
            fd = self.ev(args[0], scope)
            self.files.pop(fd).close()
        else:
            raise SyntaxError(f'system task {name} not supported')

    def run(self, max_time=10 ** 12):
        self._evc, self._asgc = {}, {}
        self.order_comb()
        self.dirty = True
        waits = []  # (gen, kind, arg)
        gens = [self.run_stmt(st, sc) for sc, st in self.procs]

        def advance(g):
            try:
                req = next(g)
            except StopIteration:
                return
            waits.append((g, req))

        try:
            self.settle()
            for g in gens:
                advance(g)
                self.settle()
            clk_next = {ci: half for ci, half in self.clocks}
            while True:
                times = list(clk_next.values()) + [r[1] for _, r in waits if r[0] == 'time']
                if not times:
                    break
                t = min(times)
                if t > max_time:
                    print(f'vsim: reached --max-time {max_time}')
                    break
                self.time = t
                rising, falling = set(), set()
                for ci, nt in list(clk_next.items()):
                    if nt == t:
                        half = dict(self.clocks)[ci]
                        old = self.V[ci]
                        self.V[ci] = 1 - old & 1
                        (rising if old == 0 else falling).add(ci)
                        clk_next[ci] = t + half
                if rising:
                    self.settle()
                    self.posedge()
                self.settle()
                ready = []
                rest = []
                for g, r in waits:
                    if r[0] == 'time' and r[1] == t:
                        ready.append(g)
                    elif r[0] == 'edge' and ((r[1] == 'posedge' and r[2] in rising) or (r[1] == 'negedge' and r[2] in falling)):
                        ready.append(g)
                    else:
                        rest.append((g, r))
                waits[:] = rest
                for g in ready:
                    advance(g)
                    self.settle()
        except Finish:
            pass
        for f in self.files.values():
            f.close()

# runtime helpers
def _mr(mem, a):
    return mem[a] if 0 <= a < len(mem) else 0

def _mw(mem, a, v):
    if 0 <= a < len(mem):
        mem[a] = v

def _repl(v, w, n):
    r = 0
    for _ in range(n):
        r = (r << w) | v
    return r

def _div(a, b):
    return a // b if b else 0

def _mod(a, b):
    return a % b if b else 0

def main(argv):
    top = None
    files, incdirs, defines = [], [], {}
    max_time = 10 ** 12
    cwd = '.'
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == '-I':
            incdirs.append(argv[i + 1]); i += 2; continue
        if a.startswith('-I'):
            incdirs.append(a[2:]); i += 1; continue
        if a == '-D':
            k, _, v = argv[i + 1].partition('='); defines[k] = (None, v or '1'); i += 2; continue
        if a == '--max-time':
            max_time = int(argv[i + 1]); i += 2; continue
        if a == '--cwd':
            cwd = argv[i + 1]; i += 2; continue
        if top is None and not a.endswith('.v'):
            top = a
        else:
            files.append(a)
        i += 1
    mods = {}
    for f in files:
        src = preprocess(f, defines, incdirs)
        try:
            mods.update(Parser(lex(src)).source())
        except SyntaxError as e:
            raise SyntaxError(f'{f}: {e}')
    sim = Sim(mods, top, cwd=cwd)
    sim.run(max_time)

if __name__ == '__main__':
    main(sys.argv[1:])
