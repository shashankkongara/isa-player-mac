#!/usr/bin/env python3
"""Draws the start and end marks of ISASceneArt.swift on a web page, to judge a change without building the app.
Usage: python3 isa-build/tools/scenemarks.py <out.html>   (open it in any browser)"""
import os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, '../../ISAPlayer/ISASceneArt.swift')).read()
shape = dict(re.findall(r'static let (\w+) = #"""\n(.*?)\n    """#', src, re.S))

def shade(h, f, add=0):
    return ''.join('%02X' % min(255, round(int(h[i:i + 2], 16) * f + add * 255)) for i in (0, 2, 4))

def mix(a, b, f):
    return ''.join('%02X' % round(int(a[i:i + 2], 16) * (1 - f) + int(b[i:i + 2], 16) * f) for i in (0, 2, 4))

count = 0
def mark(kind, c, x, y, k=1, end=False, part='whole'):
    global count
    count += 1
    rim, post, head, stub = (shape[kind + n] for n in ('Rim', 'Post', 'Head', 'Stub'))
    lift, size = {'iron': 1.8}.get(kind, 0), {'plain': .58, 'armour': .56}.get(kind, .62)
    small = lambda x: f'<g transform="translate(0 {-13.2 - lift}) scale({size}) translate(0 14.8)">{x}</g>'
    s = f'<defs>{shape[kind + "Paints"]}</defs>' + {'whole': small(rim) + post + small(head), 'head': small(rim) + stub + small(head), 'post': post}[part]
    c = dict(c, GLOSS=shade(c['LACQUER'], 1.5, .06), SHADE=shade(c['LACQUER'], .5), SHINE=shade(c['TRIM'], 1.1, .12), BRONZE=shade(c['TRIM'], .6))
    for n, v in c.items(): s = s.replace(f'"{n}"', f'"#{v}"')
    s = re.sub(r'(id="|url\(#)', lambda m: f'{m[1]}m{count}', s)
    return f'<g transform="translate({x} {y}) scale({-k if end else k} {k})">{s}</g>'

base = dict(POST='FFFFFF', HALO='000000', LACQUER='8E1418', TRIM='C9A14A')
def theme(c, paler): return dict(base, LIGHT=mix(c, 'FFFFFF', paler), MID=c, DEEP=mix(c, '000000', .4))
rows = [('Normal', 'plain', dict(base, LIGHT='7FE0FF', MID='38A8FF', DEEP='2F6BFF'), '14171C'),
        ('Light panel', 'plain', dict(base, LIGHT='38A8FF', MID='2F6BFF', DEEP='2F6BFF', POST='10141C', HALO='FFFFFF'), 'EEF1F5'),
        ('Ghost Rider', 'fire', theme('FF7A2A', .6), '14100E'), ('Doom', 'iron', theme('33E08A', .7), '0E1311'),
        ('Iron Man', 'armour', theme('62C8FF', .85), '120E10')]
out = ''
for i, (name, kind, c, bg) in enumerate(rows):
    y = i * 160
    m = y + 95
    out += f'<rect y="{y}" width="900" height="160" fill="#{bg}"/><rect x="20" y="{m - 3}" width="860" height="6" rx="3" fill="#888" opacity=".4"/>'
    out += f'<text x="20" y="{y + 22}" fill="#999">{name}</text>'
    for x, k in ((150, 3.5), (450, 2), (650, 1)):
        w = 100 if k > 3 else 60
        out += f'<rect x="{x}" y="{m - (11.1 + {'iron': 1.8}.get(kind, 0)) * k}" width="{w}" height="{1.8 * k}" rx="{.9 * k}" fill="#{c["LIGHT"] if kind == "plain" else mix(c["LIGHT"], c["MID"], .4)}"/>'
        out += mark(kind, c, x, m, k) + mark(kind, c, x + w, m, k, True)
    out += mark(kind, c, 770, m, part='head') + f'<circle cx="770" cy="{m}" r="{ {"fire": 8.8, "iron": 11, "armour": 8.4}.get(kind, 9) }" fill="#fff"/>' + mark(kind, c, 830, m) + mark(kind, c, 836, m, end=True)
open(sys.argv[1], 'w').write(f'<body style="margin:0;font:13px sans-serif"><svg width="900" height="{160 * len(rows)}">{out}</svg>')
