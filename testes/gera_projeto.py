#!/usr/bin/env python3
"""Projeto de teste com mapa de tempo variável (BPM muda a cada compasso) e a resposta certa calculada aqui, sem o REAPER.
Uso: python3 gera_projeto.py <pasta> <pasta do exemplo>"""
import sys, random
from gera_arquivos import exemplo
ORDEM = [1, 2, 1, 3, 4, 5, 6, 7, 8, 9, 8, 9, 10, 11, 12, 13, 14]
def projeto(cam, comp, pts, faixas, marcas, extra=''):
    L = ['<REAPER_PROJECT 0.1 "7.0" 1700000000', '  RIPPLE 0', '  MASTERMUTESOLO 1', '  TEMPO %.6f %d %d' % pts[0][1:], '  <TEMPOENVEX', '    ACT 1 -1', '    VIS 1 0 1']
    for t, bpm, num, den in pts: L.append('    PT %.12f %.10f 1 %d 0 1' % (t, bpm, den * 65536 + num))
    L.append('  >')
    for i, (t, n) in enumerate(marcas): L.append('  MARKER %d %.9f "%s" 0' % (i + 1, t, n))
    for n, arm in faixas: L += ['  <TRACK', '    NAME "%s"' % n, '    REC %d 0 0 0 0 0 0 0' % arm, '  >']
    L.append('>')
    open(cam, 'w').write('\n'.join(L) + '\n')
if __name__ == '__main__':
    out, exe = sys.argv[1], sys.argv[2]
    c = exemplo()['comp']
    r = random.Random(5)
    pre = 2                                  # dois compassos antes da tab começar
    barras = [(4, 4)] * pre + [(c[i - 1]['num'], c[i - 1]['den']) for i in ORDEM] + [(4, 4)] * 2
    t, pts, resp, ini = 0.0, [], [], []
    for m, (n, d) in enumerate(barras):
        bpm = 100.0 if m < pre else 132 + r.uniform(-9, 9)
        pts.append((t, bpm, n, d)); ini.append(t)
        dur = n * 4 / d * 60 / bpm
        for fr in (0.0, .13, .5, .97): resp.append((t + fr * dur, m - pre + 1, fr))
        t += dur
    # o caso de uso pedido: cursor em 30 s
    m = max(i for i, x in enumerate(ini) if x <= 30.0); dur = barras[m][0] * 4 / barras[m][1] * 60 / pts[m][1]
    resp.append((30.0, m - pre + 1, (30.0 - ini[m]) / dur))
    faixas = [('Bateria (original)', 0), ('GTR base', 0), ('GTR solo', 0), ('Baixo Tajima', 0), ('Voz', 0)]
    projeto(out + '/riff.RPP', c, pts, faixas, [(ini[pre], 'Entrada da banda'), (ini[pre + 14], 'Solo gravado')])
    open(out + '/riff.mapa.txt', 'w').write('\n'.join('%.12f %d %.9f' % x for x in resp) + '\n')
    # projeto todo em 4/4, 26 compassos: o trecho do meio tem 10 onde a tab desencontrada tem 8
    t, pts = 0.0, []
    for m in range(28): bpm = 126 + r.uniform(-4, 4); pts.append((t, bpm, 4, 4)); t += 4 * 60 / bpm
    projeto(out + '/desencontrada.RPP', c, pts, faixas, [])
    # projeto do exemplo que vai com o plugin: BPM fixo, mesmas fórmulas
    t, pts = 0.0, []
    for m, (n, d) in enumerate(barras):
        bpm = 120 if ORDEM[m - pre:m - pre + 1] in ([12], [13], [14]) and m >= pre or m >= pre + 17 else 132
        pts.append((t, bpm, n, d)); t += n * 4 / d * 60 / bpm
    for pasta in (exe, out): projeto(pasta + '/Exemplo.RPP', c, pts, faixas, [])
