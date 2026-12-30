#!/usr/bin/env python3
"""Escreve, em texto simples, o que o importador deveria ler (sem passar pelo formato binário).
Uso: python3 esperado.py <pasta>"""
import sys
from gera_arquivos import exemplo, grande, desencontrada, dur
def despeja(m):
    L = ['tempo %d' % m['bpm']]
    for i, c in enumerate(m['comp']):
        L.append('c%d %d/%d ini=%s fim=%s alt=%s sec=%s' % (i + 1, c['num'], c['den'], int(bool(c.get('ini'))), c.get('fim', 0), 1 << (c['alt'] - 1) if c.get('alt') else 0, c.get('secao', '')))
    for p in m['pistas']:
        L.append('pista %s [%s]' % (p['nome'], ' '.join(map(str, p['cordas']))))
        for i, bs in enumerate(p['c']):
            t = 0
            for b in bs:
                d = dur(b)
                if b['rest'] and len(bs) == 1: d = 3840 * m['comp'][i]['num'] / m['comp'][i]['den']
                ns = []
                for n in sorted(b['notas'], key=lambda n: n['s']):
                    fl = ''.join(k for k, a in (('p', 'pm'), ('h', 'hopo'), ('s', 'slide'), ('l', 'slidel'), ('v', 'vib'), ('x', 'morta'), ('g', 'fant'), ('t', 'lig'), ('n', 'harm'), ('q', 'pinch'), ('L', 'letring'), ('T', 'trem'), ('a', 'acento'), ('b', 'bend'), ('B', 'bendrel')) if n.get(a))
                    ns.append('%d.%d%s' % (n['s'], n['f'], fl))
                L.append('%d @%.1f +%.1f %s %s%s' % (i + 1, t, d, '+'.join(ns) or 'r', b.get('acorde', ''), b.get('texto', '').replace('_', ' ')))
                t += d
    return '\n'.join(L) + '\n'
for nome, m in (('riff', exemplo()), ('grande', grande()), ('desencontrada', desencontrada())):
    open('%s/%s.esperado.txt' % (sys.argv[1], nome), 'w', newline='\n').write(despeja(m)) # sem CRLF no Windows: o teste compara byte a byte
