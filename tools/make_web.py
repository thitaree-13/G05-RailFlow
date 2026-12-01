#!/usr/bin/env python3
"""make_web.py -- builds web/railflow_play.html (a JavaScript port of the game) from the real mem/ ROM data."""
import json, os, re
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def mem(name, width):
    vals = [l.split('//')[0].strip() for l in open(os.path.join(root, 'mem', name))]
    return ''.join(v.zfill(width)[-width:] for v in vals if v)
strs = {}
for line in open(os.path.join(root, 'rtl', 'hud_strings.vh')):
    m = re.match(r'`define (STR|LEN)_(\w+)\s+(\d+)', line)
    if m:
        strs.setdefault(m.group(2), [0, 0])[0 if m.group(1) == 'STR' else 1] = int(m.group(3))
data = {'map': mem('map.mem', 3), 'spr': mem('sprite.mem', 1), 'font': mem('font.mem', 2), 'str': mem('str.mem', 2),
        'ctl': mem('ctl.mem', 5), 'hdr': mem('hdr.mem', 8), 'ent': mem('ent.mem', 11), 'strs': strs}
html = open(os.path.join(root, 'web', 'template.html')).read().replace('__DATA__', json.dumps(data, separators=(',', ':')))
open(os.path.join(root, 'web', 'railflow_play.html'), 'w').write(html)
print('wrote web/railflow_play.html', len(html), 'bytes')
