#!/usr/bin/env python3
"""make_sprites.py - pixel art -> mem/sprite.mem, mem/font.mem, mem/str.mem, rtl/hud_strings.vh  (T-32)

Owner: Napassanan.  Look: "V1 Pixel" artboard.  All art below is drawn for this project.

sprite.mem : 16 slots x 16 rows x 32 columns, 4-bit palette index per pixel
             address = {slot[3:0], y[3:0], x[4:0]}   (8192 words)
font.mem   : 64 characters x 8 rows, 8 bits per row, bit 7 = leftmost pixel
             address = {code[5:0], row[2:0]}          (512 words)
str.mem    : 6-bit character codes of every on-screen string (hud_draw)
hud_strings.vh : `define STR_<NAME> offset and `define LEN_<NAME> length
Run `python3 tools/make_sprites.py --show` to print the art as text.
"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# palette index: '.' transparent, the rest map to colours in renderer.v / hud_draw.v
PAL = {'.': 0, 'k': 1, 'd': 2, 'w': 3, 'B': 4, 'b': 5, 'W': 6, 'r': 7, 'e': 8,
       'g': 9, 'G': 10, 't': 11, 'R': 12, 'c': 13, 'l': 14, 'K': 15}

SPRITES = {
    0: ('loco', [            # 20 x 10, faces right
        '..............dd....',
        '.ddddd........dd....',
        '.dwwwd........dd....',
        '.dwwwdBBBBBBBBBBB...',
        '.dddddBBBBBBBBBBB...',
        '.dddddbbbbbbbbbbbdd.',
        '.dddddBBBBBBBBBBBdd.',
        '.dddddBBBBBBBBBBBdd.',
        '...KK...KK...KK.....',
        '...KK...KK...KK.....']),
    1: ('express', [         # 20 x 10, faces right
        '....................',
        '....................',
        '.BBBBBBBBBBBBBBB....',
        '.BBBBBBBBBBBBwwwBB..',
        '.BBBBBBBBBBBBwwwBB..',
        '.WWWWWWWWWWWWWWWWWB.',
        '.BBBBBBBBBBBBBBBBBB.',
        '.bbbbbbbbbbbbbbbbbb.',
        '...KK...KK...KK.....',
        '...KK...KK...KK.....']),
    2: ('tree', [            # 6 x 7, drawn x4
        '.gggg.',
        'gGGggg',
        'gGgggg',
        'gggggg',
        '.gggg.',
        '..tt..',
        '..tt..']),
    3: ('house', [           # 7 x 7, drawn x4
        '...R...',
        '..RRR..',
        '.RRRRR.',
        'RRRRRRR',
        '.ccccc.',
        '.lctcl.',
        '.cctcc.']),
    4: ('heart', ['.rr.rr.', 'rrrrrrr', 'rrrrrrr', '.rrrrr.', '..rrr..', '...r...']),
    5: ('heart_empty', ['.ee.ee.', 'eeeeeee', 'eeeeeee', '.eeeee.', '..eee..', '...e...']),
    6: ('shape_circle', ['.BBBB.', 'BBBBBB', 'BBBBBB', 'BBBBBB', 'BBBBBB', '.BBBB.']),
    7: ('shape_square', ['BBBBBB'] * 6),
    8: ('shape_triangle', ['..BB..', '..BB..', '.BBBB.', '.BBBB.', 'BBBBBB', 'BBBBBB']),
    9: ('shape_diamond', ['..BB..', '.BBBB.', 'BBBBBB', 'BBBBBB', '.BBBB.', '..BB..']),
    10: ('shape_star', ['..BB..', 'BBBBBB', '.BBBB.', '.BBBB.', 'BB..BB', 'B....B']),
    11: ('shape_cross', ['..BB..', '..BB..', 'BBBBBB', 'BBBBBB', '..BB..', '..BB..']),
}

GLYPHS = {
 '0': [' ### ', '#   #', '#  ##', '# # #', '##  #', '#   #', ' ### '],
 '1': ['  #  ', ' ##  ', '  #  ', '  #  ', '  #  ', '  #  ', ' ### '],
 '2': [' ### ', '#   #', '    #', '   # ', '  #  ', ' #   ', '#####'],
 '3': ['#####', '   # ', '  #  ', '   # ', '    #', '#   #', ' ### '],
 '4': ['   # ', '  ## ', ' # # ', '#  # ', '#####', '   # ', '   # '],
 '5': ['#####', '#    ', '#### ', '    #', '    #', '#   #', ' ### '],
 '6': ['  ## ', ' #   ', '#    ', '#### ', '#   #', '#   #', ' ### '],
 '7': ['#####', '    #', '   # ', '  #  ', ' #   ', ' #   ', ' #   '],
 '8': [' ### ', '#   #', '#   #', ' ### ', '#   #', '#   #', ' ### '],
 '9': [' ### ', '#   #', '#   #', ' ####', '    #', '   # ', ' ##  '],
 'A': [' ### ', '#   #', '#   #', '#####', '#   #', '#   #', '#   #'],
 'B': ['#### ', '#   #', '#   #', '#### ', '#   #', '#   #', '#### '],
 'C': [' ### ', '#   #', '#    ', '#    ', '#    ', '#   #', ' ### '],
 'D': ['#### ', '#   #', '#   #', '#   #', '#   #', '#   #', '#### '],
 'E': ['#####', '#    ', '#    ', '#### ', '#    ', '#    ', '#####'],
 'F': ['#####', '#    ', '#    ', '#### ', '#    ', '#    ', '#    '],
 'G': [' ### ', '#   #', '#    ', '# ###', '#   #', '#   #', ' ####'],
 'H': ['#   #', '#   #', '#   #', '#####', '#   #', '#   #', '#   #'],
 'I': [' ### ', '  #  ', '  #  ', '  #  ', '  #  ', '  #  ', ' ### '],
 'J': ['  ###', '   # ', '   # ', '   # ', '   # ', '#  # ', ' ##  '],
 'K': ['#   #', '#  # ', '# #  ', '##   ', '# #  ', '#  # ', '#   #'],
 'L': ['#    ', '#    ', '#    ', '#    ', '#    ', '#    ', '#####'],
 'M': ['#   #', '## ##', '# # #', '# # #', '#   #', '#   #', '#   #'],
 'N': ['#   #', '#   #', '##  #', '# # #', '#  ##', '#   #', '#   #'],
 'O': [' ### ', '#   #', '#   #', '#   #', '#   #', '#   #', ' ### '],
 'P': ['#### ', '#   #', '#   #', '#### ', '#    ', '#    ', '#    '],
 'Q': [' ### ', '#   #', '#   #', '#   #', '# # #', '#  # ', ' ## #'],
 'R': ['#### ', '#   #', '#   #', '#### ', '# #  ', '#  # ', '#   #'],
 'S': [' ####', '#    ', '#    ', ' ### ', '    #', '    #', '#### '],
 'T': ['#####', '  #  ', '  #  ', '  #  ', '  #  ', '  #  ', '  #  '],
 'U': ['#   #', '#   #', '#   #', '#   #', '#   #', '#   #', ' ### '],
 'V': ['#   #', '#   #', '#   #', '#   #', '#   #', ' # # ', '  #  '],
 'W': ['#   #', '#   #', '#   #', '# # #', '# # #', '# # #', ' # # '],
 'X': ['#   #', '#   #', ' # # ', '  #  ', ' # # ', '#   #', '#   #'],
 'Y': ['#   #', '#   #', ' # # ', '  #  ', '  #  ', '  #  ', '  #  '],
 'Z': ['#####', '    #', '   # ', '  #  ', ' #   ', '#    ', '#####'],
 ' ': ['     '] * 7,
 '!': ['  #  ', '  #  ', '  #  ', '  #  ', '  #  ', '     ', '  #  '],
 '<': ['   # ', '  #  ', ' #   ', '#    ', ' #   ', '  #  ', '   # '],
 '>': [' #   ', '  #  ', '   # ', '    #', '   # ', '  #  ', ' #   '],
 ':': ['     ', ' ##  ', ' ##  ', '     ', ' ##  ', ' ##  ', '     '],
 '-': ['     ', '     ', '     ', '#####', '     ', '     ', '     '],
 '.': ['     ', '     ', '     ', '     ', '     ', ' ##  ', ' ##  '],
 '/': ['    #', '    #', '   # ', '  #  ', ' #   ', '#    ', '#    '],
 '+': ['     ', '  #  ', '  #  ', '#####', '  #  ', '  #  ', '     '],
}

def code(ch):
    if ch.isdigit():
        return int(ch)
    if 'A' <= ch <= 'Z':
        return 10 + ord(ch) - ord('A')
    return {' ': 36, '!': 37, '<': 38, '>': 39, ':': 40, '-': 41, '.': 42, '/': 43, '+': 44}[ch]

# dynamic characters filled in by hud_draw.v
DYN = {'{LV}': 48, '{T2}': 49, '{T1}': 50, '{T0}': 51, '{L1}': 52, '{L0}': 53, '{CD}': 54, '{N0}': 55, '{N1}': 56}
# score / best digits: 0x80 | pos (score) and 0x88 | pos (best), pos 7 = most significant; leading zeros blank
DYN.update({'{S%d}' % k: 0x80 | k for k in range(8)})
DYN.update({'{B%d}' % k: 0x88 | k for k in range(8)})

STRINGS = [
    ('LEVEL', 'LEVEL'), ('TIME', 'TIME'), ('LEFT', 'LEFT'), ('NEXT', 'NEXT'),
    ('V_LEVEL', '{LV}'), ('V_TIME', '{T2}{T1}{T0}'), ('V_LEFT', '{L1}{L0}'),
    ('PAUSED', 'PAUSED'), ('RESUME', 'SW14 DOWN TO RESUME'), ('CD', '{CD}'),
    ('CLEAR', 'CLEAR!'), ('OVER', 'GAME OVER'), ('PRESS', 'PRESS BTNC'),
    ('TITLE', 'RAILFLOW'), ('MENU_LV', 'LEVEL < {LV} >'), ('HELP1', 'BTNL BTNR SELECT'),
    ('HELP2', 'BTNC START'), ('HELP3', 'SW15 SPEED X2'), ('N0', '{N0}'), ('N1', '{N1}'),
    ('QUIT', 'BTND MENU'), ('HELP4', 'SW14 PAUSE'), ('ALLCLR', 'ALL CLEAR'),
    ('SCORE', 'SCORE ' + ''.join('{S%d}' % k for k in range(7, -1, -1))),
    ('BEST', 'BEST ' + ''.join('{B%d}' % k for k in range(7, -1, -1))),
    ('RETRY', 'TRY AGAIN'),
    ('R_TITLE', 'HOW TO PLAY'),
    ('R1', 'SEND EACH TRAIN TO THE'), ('R2', 'STATION OF THE SAME COLOR'),
    ('R3', 'ARROWS: MOVE THE CURSOR'), ('R4', 'BTNC: SWITCH THE POINT'),
    ('R5', 'RIGHT +100   WRONG -50'),
    ('R6', 'LOSE A HEART:'), ('R7', 'CRASH - EVERY 3RD WRONG - TIME UP'),
    ('R8', 'NO HEARTS LEFT: GAME OVER'), ('R9', 'PRESS BTNC TO START'),
]

def tokens(s):
    out = []
    i = 0
    while i < len(s):
        if s[i] == '{':
            j = s.index('}', i)
            out.append(DYN[s[i:j + 1]])
            i = j + 1
        else:
            out.append(code(s[i]))
            i += 1
    return out

def main():
    show = '--show' in sys.argv
    spr = [0] * 8192
    for slot, (name, rows) in SPRITES.items():
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                spr[(slot << 9) | (y << 5) | x] = PAL[ch]
        if show:
            print(f'slot {slot} {name}:')
            print('\n'.join('  ' + r for r in rows))
    font = [0] * 512
    for ch, rows in GLYPHS.items():
        c = code(ch)
        for r, row in enumerate(rows):
            b = 0
            for j, p in enumerate(row):
                if p == '#':
                    b |= 1 << (7 - (j + 1))
            font[(c << 3) | r] = b
    strmem, defs = [], []
    for name, s in STRINGS:
        t = tokens(s)
        defs.append(f'`define STR_{name:<8} {len(strmem)}')
        defs.append(f'`define LEN_{name:<8} {len(t)}')
        strmem += t
    assert len(strmem) <= 512
    os.makedirs(os.path.join(ROOT, 'mem'), exist_ok=True)
    open(os.path.join(ROOT, 'mem', 'sprite.mem'), 'w').write('\n'.join(f'{v:x}' for v in spr) + '\n')
    open(os.path.join(ROOT, 'mem', 'font.mem'), 'w').write('\n'.join(f'{v:02x}' for v in font) + '\n')
    open(os.path.join(ROOT, 'mem', 'str.mem'), 'w').write('\n'.join(f'{v:02x}' for v in strmem + [36] * (512 - len(strmem))) + '\n')
    with open(os.path.join(ROOT, 'rtl', 'hud_strings.vh'), 'w') as f:
        f.write('// generated by tools/make_sprites.py - do not edit\n`ifndef HUD_STRINGS_VH\n`define HUD_STRINGS_VH\n')
        f.write('\n'.join(defs) + '\n`endif\n')
    print(f'PASS make_sprites: {len(SPRITES)} sprites, {len(GLYPHS)} glyphs, {len(STRINGS)} strings ({len(strmem)} chars)')

if __name__ == '__main__':
    main()
