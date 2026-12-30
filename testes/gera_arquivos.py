#!/usr/bin/env python3
"""Gera tablaturas de teste com riffs ORIGINAIS (inventados para isto), em .gp3, .gp4, .gp5 (5.00 e 5.10) e .gp.
Escritor próprio, só biblioteca padrão. Uso: python3 gera_arquivos.py <pasta de saída>
"""
import struct, sys, os, zipfile, re, random

# ------------------------------------------------------------------ mini-linguagem dos riffs
# "8:6.0p"  colcheia, corda 6 casa 0, palm mute | "16.:" pontuada | "8t:" tercina | "4r" pausa | "+" junta notas
FLAGS = dict(p='pm', h='hopo', s='slide', l='slidel', b='bend', B='bendrel', v='vib', x='morta', g='fant', t='lig',
             n='harm', q='pinch', L='letring', T='trem', a='acento', G='grace', o='slideout')

def tempo(tok):
    m = re.match(r'^(\d+)(\.?)(t?)(r|:(.*))$', tok)
    assert m, tok
    b = dict(d=int(m[1]), dot=bool(m[2]), tup=3 if m[3] else None, notas=[], rest=m[4] == 'r')
    if m[5]:
        corpo, *extra = m[5].split('!')
        for x in corpo.split('+'):
            k = re.match(r'^(\d)\.(\d+)([A-Za-z]*)$', x); assert k, x
            n = dict(s=int(k[1]), f=int(k[2]))
            for c in k[3]: n[FLAGS[c]] = True
            b['notas'].append(n)
        for e in extra:
            if '=' in e: a, v = e.split('=', 1); b[a] = v
            else: b[e] = True
    return b

def dur(b):
    d = 3840 / b['d']
    if b['dot']: d *= 1.5
    if b['tup']: d = d * 2 / 3
    return d

def compasso(txt, num, den):
    v = [tempo(t) for t in txt.split()]
    if len(v) == 1 and v[0]['rest']: return v
    assert abs(sum(map(dur, v)) - 3840 * num / den) < .01, (txt, sum(map(dur, v)), num, den)
    return v

def exemplo():
    c = [
        dict(num=4, den=4, secao='Intro', ini=True),
        dict(num=4, den=4, alt=1, fim=2),
        dict(num=4, den=4, alt=2),
        dict(num=5, den=4, secao='Verso'),
        dict(num=5, den=4),
        dict(num=7, den=8, secao='Ponte'),
        dict(num=7, den=8),
        dict(num=4, den=4, secao='Refrão', ini=True),
        dict(num=4, den=4, fim=2),
        dict(num=4, den=4, secao='Baixo sozinho'),
        dict(num=4, den=4),
        dict(num=4, den=4, secao='Solo'),
        dict(num=4, den=4),
        dict(num=4, den=4, secao='Final'),
    ]
    g1 = ['16:6.0p 16:6.0p 16:6.7 16:6.0p 16:6.0p 16:6.6 16:6.0p 16:6.0p 8:5.5h 8:5.7 8:6.3s 8:6.5',
          '16:6.0p 16:6.0p 16:6.7 16:6.0p 8:5.2+4.2 8:5.2t+4.2t 4:5.3+4.3a 8r 8:6.1',
          '8t:6.0p 8t:6.3 8t:6.5 8t:6.0p 8t:6.6 8t:6.5 4:5.7+4.7 8.:5.5+4.5 16:6.0p',
          '8:6.0p!texto=base_seca 8:5.2+4.2 8:6.0p 8:5.3+4.3 8:6.0p 8:5.5+4.5 16:6.0p 16:6.0p 16:6.0p 16:6.0p 8:6.10 8:6.12',
          '4.:5.7+4.7+3.7 8:6.0p 4:5.5+4.5 4:4.12n+3.12n 4:6.0x+5.0x',
          '8:6.0p 8:6.0p 8:5.1 8:6.0p 8:5.2 16:5.3h 16:5.4 8:4.2',
          '16:6.8 16:6.7 16:6.8 16:6.7 8:5.10s 8:5.12 4:5.12tv 8:6.0p',
          '4:6.3+5.5+4.5!acorde=G5 8:6.3+5.5+4.5 8:6.3x+5.3x 4:5.3+4.5+3.5!acorde=C5 4:6.5+5.7+4.7!acorde=A5',
          '8t:4.5 8t:4.7 8t:3.5 8t:3.7h 8t:3.9 8t:3.7 2:6.0+5.2+4.2L!acorde=E5',
          '1r', '1r',
          '4:3.7b 8:2.8 8:2.5 4:2.8B 8:3.7h 8:3.5',
          '8:1.12v 16:1.15h 16:1.12 8:2.15b 8:2.15t 16:3.14 16:3.12 16:4.14l 16:4.12 4:3.12Tq',
          '1:6.0+5.2+4.2+3.0+2.0+1.0L!acorde=Em']
    g2 = ['1r', '1r', '1r',
          '4:2.8 4:2.10s 4:2.12 2:2.12tv', '2.:1.7 2:1.8bv',
          '4:2.5 4:2.7 4.:2.8', '4.:2.8t 2:2.7v',
          '2:3.5+2.5L 2:3.7+2.8L', '8:1.5h 8:1.8 8:1.5 8:2.8 2:2.5v',
          '1r', '1r', '1r', '1r', '1:3.0+2.0+1.0L']
    bx = ['8:5.5 8:5.5 8:5.12 8:5.5 8:4.5 8:4.7 8:5.8 8:5.10',
          '8:5.5 8:5.5 8:5.12 8:5.5 4:4.3 8r 8:5.6',
          '8t:5.5 8t:5.8 8t:5.10 8t:5.5 8t:5.11 8t:5.10 4:4.7 8.:4.5 16:5.0',
          '4:5.5 4:5.5 4:5.8 4:5.5 8:4.5 8:4.7', '2.:5.5 4:3.5 4:5.0x',
          '8:5.5 8:5.5 8:4.1 8:5.5 8:4.2 8:4.3 8:3.2', '16:4.3 16:4.2 16:4.3 16:4.2 8:4.5s 8:4.7 4:4.7t 8:5.0',
          '4:5.8 8:5.8 8:5.8g 4:4.3 4:5.10', '8t:4.5 8t:4.7 8t:3.5 8t:3.7 8t:3.9 8t:3.7 2:5.5',
          '16:5.0 16:5.0 8:5.3 8:5.5 8:4.3 8:4.5h 8:4.7 8:3.5 8:3.7', '8.:5.5 16:5.5 8:4.5 8:4.8 4:3.5 8:2.7 8:1.9',
          '1:5.5', '2:5.8 2:5.10', '1:5.5']
    pistas = [dict(nome='Guitarra 1 (base)', cordas=[64, 59, 55, 50, 45, 40], prog=30, canal=1, c=g1),
              dict(nome='Guitarra 2 (solo)', cordas=[64, 59, 55, 50, 45, 40], prog=29, canal=3, c=g2),
              dict(nome='Baixo 5 cordas', cordas=[43, 38, 33, 28, 23], prog=33, canal=5, c=bx)]
    for p in pistas:
        assert len(p['c']) == len(c)
        p['c'] = [compasso(t, k['num'], k['den']) for t, k in zip(p['c'], c)]
    pistas[0]['c'][11][0]['bpm'] = 120  # muda o andamento no solo
    return dict(titulo='Riff de Teste', artista='Grim Riffer (original)', bpm=132, comp=c, pistas=pistas,
                letra='Es-ta li-nha é in-ven-ta-da\nsó pra tes-tar a te-la')

def desencontrada():
    """Perfil de um caso real: .gp3 em Ré, com um trecho em 6/4 e 8/4 cuja contagem não bate com a do projeto."""
    formulas = [(4, 4)] * 8 + [(6, 4)] * 4 + [(4, 4)] * 2 + [(8, 4)] * 2 + [(4, 4)] * 6   # 22 compassos
    c = [dict(num=n, den=d) for n, d in formulas]
    c[0].update(secao='Abertura', tom=-1); c[8]['secao'] = 'Trecho em 6'; c[14]['secao'] = 'Trecho em 8'; c[16]['secao'] = 'Volta'
    gtr, bx = [62, 57, 53, 48, 43, 38], [41, 36, 31, 26]
    r = random.Random(11)
    def riff(num, cordas, i):
        v = []
        for t in range(num):
            s = r.randint(3, 6) if len(cordas) == 6 else r.randint(2, 4)
            v.append(r.choice(['8:%d.%dL 8:%d.%d', '16:%d.%d 16:%d.%dh 8:%d.%d', '8:%d.%db 8:%d.%d', '4:%d.%dB', '8t:%d.%d 8t:%d.%d 8t:%d.%d', '8r 8:%d.%ds']))
            v[-1] = re.sub('%d.%d', lambda m: '%d.%d' % (s, r.randint(0, 12)), v[-1])
        return ' '.join(v)
    ps = []
    for nome, canal, prog, cs in (('Guitar 1', 1, 30, gtr), ('Guitar 2', 3, 30, gtr), ('Guitar 3', 5, 27, gtr), ('Bass', 7, 33, bx)):
        ps.append(dict(nome=nome, canal=canal, prog=prog, cordas=cs, c=[compasso(riff(k['num'], cs, i), k['num'], k['den']) for i, k in enumerate(c)]))
    ps.append(dict(nome='Drums', canal=10, prog=0, cordas=[0] * 6, c=[compasso(' '.join(['8:6.36 8:5.42', '8:4.38 8:5.42'][t % 2] for t in range(k['num'])), k['num'], k['den']) for k in c]))
    ps[0]['c'][0][0]['acorde'] = 'Dm'; ps[0]['c'][1][0]['acorde'] = 'Bb5'
    ps[0]['c'][2] = [tempo('2:4.12nL!alav=100'), tempo('2:1.0+2.0+3.0L')]
    ps[0]['c'][8][0]['bpm'] = 168; ps[0]['c'][14][0]['bpm'] = 200; ps[0]['c'][16][0]['bpm'] = 126
    return dict(titulo='Desencontrada', artista='gerado', bpm=126, comp=c, pistas=ps, letra='')

def grande(nc=200, np=6, seed=7):
    r = random.Random(seed)
    formulas = [(4, 4)] * 6 + [(3, 4), (5, 4), (7, 8), (6, 8)]
    c = []
    for i in range(nc):
        num, den = r.choice(formulas) if i % 4 == 0 else (c[-1]['num'], c[-1]['den'])
        k = dict(num=num, den=den)
        if i % 16 == 0: k['secao'] = 'Parte %d' % (i // 16 + 1)
        c.append(k)
    ps = []
    for p in range(np):
        baixo = p >= 4
        cs = []
        for k in c:
            n16 = 16 * k['num'] // k['den']
            v, t = [], 0
            while t < n16:
                op = [x for x in ((1, '16'), (1, '16'), (2, '8'), (2, '8'), (4, '4')) if t + x[0] <= n16 and t % x[0] == 0]
                w, d = r.choice(op)
                s = r.randint(3, 5) if baixo else r.randint(1, 6)
                f = r.randint(0, 14)
                fl = r.choice(['', '', 'p', 'p', 'h', 's', 'v', 'b' if not baixo else ''])
                if r.random() < .08: v.append(d + 'r')
                else: v.append('%s:%d.%d%s' % (d, s, f, fl))
                t += w
            cs.append(compasso(' '.join(v), k['num'], k['den']))
        ps.append(dict(nome=('Baixo %d' if baixo else 'Guitarra %d') % (p + 1), cordas=[43, 38, 33, 28, 23] if baixo else [64, 59, 55, 50, 45, 40],
                       prog=33 if baixo else 30, canal=p + 1, c=cs))
    return dict(titulo='Arquivo grande', artista='gerado', bpm=150, comp=c, pistas=ps, letra='')

# ------------------------------------------------------------------ escritor binário GP3/4/5
class W:
    def __init__(s): s.b = bytearray()
    def u8(s, *v):
        for x in v: s.b.append(x & 255)
    def i16(s, v): s.b += struct.pack('<h', v)
    def i32(s, *v):
        for x in v: s.b += struct.pack('<i', x)
    def sb(s, t, fixo): t = t.encode('cp1252')[:fixo]; s.u8(len(t)); s.b += t.ljust(fixo, b'\0')
    def sib(s, t): t = t.encode('cp1252'); s.i32(len(t) + 1); s.u8(len(t)); s.b += t
    def si(s, t): t = t.encode('cp1252'); s.i32(len(t)); s.b += t

DUR = {1: -2, 2: -1, 4: 0, 8: 1, 16: 2, 32: 3}

def bend(w, pts, tipo=1):
    w.u8(tipo); w.i32(max(v for _, v in pts), len(pts))
    for p, v in pts: w.i32(p, v); w.u8(0)

def nota(w, n, v):
    efx = [k for k in ('pm', 'hopo', 'slide', 'slidel', 'slideout', 'bend', 'bendrel', 'vib', 'harm', 'pinch', 'letring', 'trem', 'grace') if n.get(k)]
    if v < 400: efx = [k for k in efx if k in ('hopo', 'slide', 'slidel', 'bend', 'bendrel', 'letring', 'grace')]
    f = 0x20 | 0x10 | (0x08 if efx else 0) | (0x04 if n.get('fant') else 0) | (0x40 if n.get('acento') and v >= 400 else 0)
    w.u8(f); w.u8(2 if n.get('lig') else 3 if n.get('morta') else 1); w.u8(6); w.u8(n['f'])
    if v >= 500: w.u8(0)
    if not efx: return
    f1 = (1 if n.get('bend') or n.get('bendrel') else 0) | (2 if n.get('hopo') else 0) | (8 if n.get('letring') else 0) | (16 if n.get('grace') else 0)
    sl = n.get('slide') or n.get('slidel') or n.get('slideout')
    if v < 400:
        w.u8(f1 | (4 if sl else 0))
    else:
        f2 = (2 if n.get('pm') else 0) | (4 if n.get('trem') else 0) | (8 if sl else 0) | (16 if n.get('harm') or n.get('pinch') else 0) | (64 if n.get('vib') else 0)
        w.u8(f1, f2)
    if n.get('bend'): bend(w, [(0, 0), (30, 100), (60, 100)])
    elif n.get('bendrel'): bend(w, [(0, 0), (20, 100), (40, 100), (60, 0)], 2)
    if n.get('grace'):
        w.u8(max(0, n['f'] - 2), 6, 3, 1)
        if v >= 500: w.u8(0)
    if v >= 400:
        if n.get('trem'): w.u8(3)
        if sl:
            if v >= 500: w.u8(1 if n.get('slide') else 2 if n.get('slidel') else 4)
            else: w.u8(1 if n.get('slide') else 2 if n.get('slidel') else 3)
        if n.get('harm') or n.get('pinch'): w.u8(1 if n.get('harm') else 4)

def acorde(w, nome, v):
    if v >= 500 or v >= 400:
        w.u8(1); w.b += bytes(16); w.sb(nome, 21); w.b += bytes(4); w.i32(1, *([-1] * 7)); w.u8(0); w.b += bytes(5); w.b += bytes(26)
    else:
        # GP3 tem dois formatos de diagrama; alterna para testar os dois
        if len(nome) % 2: w.u8(0); w.sib(nome); w.i32(1, *([-1] * 6))
        else: w.u8(1); w.b += bytes(25); w.sb(nome, 34); w.i32(1, *([-1] * 6)); w.b += bytes(36)

def beat(w, b, v):
    e3 = 0
    if v < 400: e3 = (4 if any(n.get('harm') for n in b['notas']) else 0) | (8 if any(n.get('pinch') for n in b['notas']) else 0) | (0x20 if b.get('alav') else 0)
    f = (1 if b['dot'] else 0) | (2 if b.get('acorde') else 0) | (4 if b.get('texto') else 0) | (8 if e3 else 0) | (0x10 if b.get('bpm') else 0) | (0x20 if b['tup'] else 0) | (0x40 if b['rest'] else 0)
    w.u8(f)
    if b['rest']: w.u8(2)
    w.u8(DUR[b['d']])
    if b['tup']: w.i32(b['tup'])
    if b.get('acorde'): acorde(w, b['acorde'], v)
    if b.get('texto'): w.sib(b['texto'].replace('_', ' '))
    if e3:
        w.u8(e3)
        if e3 & 0x20: w.u8(0); w.i32(int(b['alav']))
    if b.get('bpm'):
        w.u8(255)
        if v >= 500: w.b += bytes(16)
        w.u8(*[255] * 6)
        if v >= 500: w.sib('')
        w.i32(b['bpm']); w.u8(0)
        if v >= 510: w.u8(0)
        if v >= 400: w.u8(0)
        if v >= 500: w.u8(255)
        if v >= 510: w.sib(''); w.sib('')
    m = 0
    for n in b['notas']: m |= 1 << (7 - n['s'])
    w.u8(m)
    for n in sorted(b['notas'], key=lambda n: n['s']): nota(w, n, v)
    if v >= 500: w.i16(0)

def escreve_gp(mus, cam, v):
    w = W()
    w.sb('FICHIER GUITAR PRO v%d.%02d' % (v // 100, v % 100), 30)
    for t in [mus['titulo'], '', mus['artista'], '', ''] + ([''] if v >= 500 else []) + ['', 'gera_arquivos.py', '']: w.sib(t)
    w.i32(1); w.sib('Material original de teste')
    if v < 500: w.u8(0)
    if v >= 400:
        w.i32(1)
        for i in range(5): w.i32(1); w.si(mus['letra'] if i == 0 else '')
    if v >= 510: w.i32(100, 0); w.b += bytes(11)
    if v >= 500:
        w.i32(210, 297, 10, 10, 15, 10, 100); w.i16(0x1ff)
        for t in ['%TITLE%', '%SUBTITLE%', '%ARTIST%', '%ALBUM%', 'Words by %WORDS%', 'Music by %MUSIC%', 'Words & Music by %WORDSMUSIC%', 'Copyright %COPYRIGHT%', 'All Rights Reserved', 'Page %N%/%P%']: w.sib(t)
        w.sib('Moderado')
    w.i32(mus['bpm'])
    if v >= 510: w.u8(0)
    w.i32(0)
    if v >= 400: w.u8(0)
    for i in range(64):
        prog = next((p['prog'] for p in mus['pistas'] if p['canal'] == i + 1), 25)
        w.i32(prog); w.u8(13, 8, 0, 0, 0, 0, 0, 0)
    if v >= 500:
        for _ in range(19): w.i16(-1)
        w.i32(0)
    w.i32(len(mus['comp']), len(mus['pistas']))
    num = den = None
    for i, c in enumerate(mus['comp']):
        if v >= 500 and i: w.u8(0)
        f = 0
        if c['num'] != num: f |= 1
        if c['den'] != den: f |= 2
        if c.get('ini'): f |= 4
        if c.get('fim'): f |= 8
        if c.get('alt'): f |= 16
        if c.get('secao'): f |= 32
        if 'tom' in c: f |= 64
        w.u8(f)
        if f & 1: w.u8(c['num'])
        if f & 2: w.u8(c['den'])
        num, den = c['num'], c['den']
        if f & 8: w.u8(c['fim'] if v >= 500 else c['fim'] - 1)
        if f & 16 and v < 500: w.u8(c['alt'])
        if f & 32: w.sib(c['secao']); w.u8(255, 0, 0, 0)
        if f & 64: w.u8(c['tom'], 0)
        if v >= 500:
            if f & 3: w.u8(2, 2, 2, 2)
            w.u8(1 << (c['alt'] - 1) if c.get('alt') else 0)
            w.u8(0)
    for i, p in enumerate(mus['pistas']):
        if v >= 500 and (i == 0 or v == 500): w.u8(0)
        w.u8((8 if v >= 500 else 0) | (1 if p['canal'] == 10 else 0)); w.sb(p['nome'], 40)
        w.i32(len(p['cordas']), *(p['cordas'] + [-1] * 7)[:7])
        w.i32(1, p['canal'], p['canal'] + 1, 24, 0); w.u8(255, 0, 0, 0)
        if v >= 500:
            w.i16(0x0f); w.u8(0, 0, 100); w.i32(0, 0, 100); w.b += bytes(12); w.i32(p['prog'], -1, -1)
            if v == 500: w.i16(-1); w.u8(0)
            else: w.i32(-1); w.b += bytes(4); w.sib(''); w.sib('')
    if v >= 500: w.b += bytes(2 if v == 500 else 1)
    n = len(mus['comp']) * len(mus['pistas']); feitos = 0
    for i in range(len(mus['comp'])):
        for p in mus['pistas']:
            bs = p['c'][i]
            w.i32(len(bs))
            for b in bs: beat(w, b, v)
            feitos += 1
            if v >= 500:
                w.i32(1); w.u8(0x40, 0, 0xfe); w.u8(0); w.i16(0)   # segunda voz vazia
                if feitos < n: w.u8(0)                             # quebra de linha
    open(cam, 'wb').write(w.b)

# ------------------------------------------------------------------ escritor .gp (GPIF)
NV = {1: 'Whole', 2: 'Half', 4: 'Quarter', 8: 'Eighth', 16: '16th', 32: '32nd'}
def escreve_gpif(mus, cam):
    cd = lambda t: '<![CDATA[%s]]>' % t
    ritmos, notas, beats, vozes, bars, mbs = {}, [], [], [], [], []
    def ritmo(b):
        k = (b['d'], b['dot'], b['tup']); ritmos.setdefault(k, len(ritmos)); return ritmos[k]
    def prop(n, c): return '<Property name="%s">%s</Property>' % (n, c)
    acordes = {}
    for i, c in enumerate(mus['comp']):
        ids = []
        for pi, p in enumerate(mus['pistas']):
            bids = []
            bs = p['c'][i]
            for bi, b in enumerate(bs):
                nids = []
                for n in b['notas']:
                    ps = prop('Fret', '<Fret>%d</Fret>' % n['f']) + prop('String', '<String>%d</String>' % (len(p['cordas']) - n['s']))
                    x = ''
                    if n.get('pm'): ps += prop('PalmMuted', '<Enable />')
                    if n.get('morta'): ps += prop('Muted', '<Enable />')
                    if n.get('hopo'): ps += prop('HopoOrigin', '<Enable />')
                    if n.get('slide'): ps += prop('Slide', '<Flags>1</Flags>')
                    if n.get('slidel'): ps += prop('Slide', '<Flags>2</Flags>')
                    if n.get('bend') or n.get('bendrel'):
                        d = 100 if n.get('bend') else 0
                        ps += prop('Bended', '<Enable />') + prop('BendOriginValue', '<Float>0.000000</Float>') + prop('BendMiddleValue', '<Float>100.000000</Float>') + prop('BendDestinationValue', '<Float>%f</Float>' % d) + prop('BendMiddleOffset1', '<Float>35.000000</Float>') + prop('BendMiddleOffset2', '<Float>60.000000</Float>')
                    if n.get('harm'): ps += prop('HarmonicType', '<HType>Natural</HType>') + prop('HarmonicFret', '<HFret>12.000000</HFret>')
                    if n.get('pinch'): ps += prop('HarmonicType', '<HType>Pinch</HType>') + prop('HarmonicFret', '<HFret>12.000000</HFret>')
                    if n.get('letring'): x += '<LetRing />'
                    if n.get('vib'): x += '<Vibrato>Slight</Vibrato>'
                    if n.get('fant'): x += '<AntiAccent>Normal</AntiAccent>'
                    if n.get('acento'): x += '<Accent>8</Accent>'
                    if n.get('lig'): x += '<Tie origin="false" destination="true" />'
                    nids.append(str(len(notas))); notas.append('<Note id="%d">%s<Properties>%s</Properties></Note>' % (len(notas), x, ps))
                x = '<Rhythm ref="%d" />' % ritmo(b)
                if nids: x += '<Notes>%s</Notes>' % ' '.join(nids)
                if b.get('texto'): x += '<FreeText>%s</FreeText>' % cd(b['texto'].replace('_', ' '))
                if b.get('acorde'): x += '<Chord>%d</Chord>' % acordes.setdefault((pi, b['acorde']), len(acordes))
                if any(n.get('trem') for n in b['notas']): x += '<Tremolo>1/8</Tremolo>'
                bids.append(str(len(beats))); beats.append('<Beat id="%d"><Dynamic>MF</Dynamic>%s</Beat>' % (len(beats), x))
            vozes.append('<Voice id="%d"><Beats>%s</Beats></Voice>' % (len(vozes), ' '.join(bids)))
            ids.append(str(len(bars))); bars.append('<Bar id="%d"><Clef>G2</Clef><Voices>%d -1 -1 -1</Voices></Bar>' % (len(bars), len(vozes) - 1))
        x = '<Key><AccidentalCount>0</AccidentalCount><Mode>Major</Mode></Key><Time>%d/%d</Time>' % (c['num'], c['den'])
        if c.get('ini') or c.get('fim'): x += '<Repeat start="%s" end="%s" count="%d" />' % (str(bool(c.get('ini'))).lower(), str(bool(c.get('fim'))).lower(), c.get('fim', 0))
        if c.get('alt'): x += '<AlternateEndings>%d</AlternateEndings>' % c['alt']
        if c.get('secao'): x += '<Section><Letter></Letter><Text>%s</Text></Section>' % cd(c['secao'])
        mbs.append('<MasterBar>%s<Bars>%s</Bars></MasterBar>' % (x, ' '.join(ids)))
    tr = ''
    for i, p in enumerate(mus['pistas']):
        itens = ''.join('<Item id="%d" name="%s"><Diagram stringCount="6" /></Item>' % (k, n) for (pi, n), k in acordes.items() if pi == i)
        tr += ('<Track id="%d"><Name>%s</Name><InstrumentSet><Type>%s</Type></InstrumentSet><Staves><Staff><Properties>%s%s%s</Properties></Staff></Staves></Track>' %
               (i, cd(p['nome']), 'electricBass' if len(p['cordas']) < 6 else 'electricGuitar', prop('CapoFret', '<Fret>0</Fret>'),
                prop('Tuning', '<Pitches>%s</Pitches>' % ' '.join(map(str, reversed(p['cordas'])))), prop('DiagramCollection', '<Items>%s</Items>' % itens)))
    au = '<Automation><Type>Tempo</Type><Linear>false</Linear><Bar>0</Bar><Position>0</Position><Visible>true</Visible><Value>%d 2</Value></Automation>' % mus['bpm']
    for i, bs in enumerate(mus['pistas'][0]['c']):
        for b in bs:
            if b.get('bpm'): au += '<Automation><Type>Tempo</Type><Linear>false</Linear><Bar>%d</Bar><Position>0</Position><Value>%d 2</Value></Automation>' % (i, b['bpm'])
    rt = ''.join('<Rhythm id="%d"><NoteValue>%s</NoteValue>%s%s</Rhythm>' % (i, NV[d], '<AugmentationDot count="1" />' if dot else '', '<PrimaryTuplet num="3" den="2" />' if tp else '') for (d, dot, tp), i in ritmos.items())
    xml = ('<?xml version="1.0" encoding="utf-8"?>\n<GPIF><GPVersion>7.5</GPVersion><Score><Title>%s</Title><SubTitle /><Artist>%s</Artist><Album /></Score><MasterTrack><Tracks>%s</Tracks><Automations>%s</Automations></MasterTrack>'
           '<Tracks>%s</Tracks><MasterBars>%s</MasterBars><Bars>%s</Bars><Voices>%s</Voices><Beats>%s</Beats><Notes>%s</Notes><Rhythms>%s</Rhythms></GPIF>') % (
        cd(mus['titulo']), cd(mus['artista']), ' '.join(str(i) for i in range(len(mus['pistas']))), au, tr, '\n'.join(mbs), '\n'.join(bars), '\n'.join(vozes), '\n'.join(beats), '\n'.join(notas), rt)
    with zipfile.ZipFile(cam, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('VERSION', '7.0'); z.writestr('Content/score.gpif', xml)

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    e = exemplo()
    escreve_gp(e, out + '/riff.gp5', 510); escreve_gp(e, out + '/riff_500.gp5', 500)
    escreve_gp(e, out + '/riff.gp4', 406); escreve_gp(e, out + '/riff.gp3', 300)
    escreve_gpif(e, out + '/riff.gp')
    escreve_gp(desencontrada(), out + '/desencontrada.gp3', 300)
    g = grande(); escreve_gp(g, out + '/grande.gp5', 510); escreve_gpif(g, out + '/grande.gp')
    d = open(out + '/riff.gp5', 'rb').read()
    open(out + '/cortado.gp5', 'wb').write(d[:len(d) * 2 // 3])
    r = random.Random(3); x = bytearray(d)
    for _ in range(60): x[r.randrange(900, len(x))] = r.randrange(256)
    open(out + '/embaralhado.gp5', 'wb').write(x)
    d = open(out + '/riff.gp', 'rb').read()
    open(out + '/cortado.gp', 'wb').write(d[:len(d) // 2])
    x = bytearray(d); 
    for i in range(len(x) // 3, len(x) // 3 + 40): x[i] ^= 0x5a
    open(out + '/embaralhado.gp', 'wb').write(x)
    open(out + '/lixo.gp5', 'wb').write(bytes(r.randrange(256) for _ in range(4000)))
    open(out + '/vazio.gp', 'wb').write(b'')
    print('ok', os.listdir(out))
