#!/usr/bin/env python3
"""Desenha o ícone (capuz + palheta em forma de caveira) e o logotipo. Precisa do Pillow. Uso: python3 gera_icones.py"""
import math, os
from PIL import Image, ImageDraw
AQUI = os.path.dirname(os.path.abspath(__file__))
OSSO, NOITE, CINZA, LARANJA, VERM = '#f4ead5', '#1c1e26', '#6b7288', '#ffae3b', '#ff5a4f'


def curva(p0, p1, p2, p3, n=40):
    return [tuple((1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d for a, b, c, d in zip(p0, p1, p2, p3)) for t in (i / n for i in range(n + 1))]


class Tela:
    def __init__(s, lado, k): s.im = Image.new('RGBA', (lado * 4, lado * 4), (0, 0, 0, 0)); s.d = ImageDraw.Draw(s.im); s.l = lado; s.k = lado * 4 * k; s.o = lado * 4 * (1 - k) / 2
    def p(s, pts): return [(s.o + x * s.k, s.o + y * s.k) for x, y in pts]
    def poli(s, pts, c): s.d.polygon(s.p(pts), fill=c)
    def bola(s, x, y, rx, c, ry=None): ry = ry or rx; a, b = s.p([(x - rx, y - ry), (x + rx, y + ry)]); s.d.ellipse([a, b], fill=c)
    def traco(s, a, b, g, c): s.d.line(s.p([a, b]), fill=c, width=max(1, round(g * s.k))); s.bola(*a, g / 2, c); s.bola(*b, g / 2, c)
    def fundo(s, c, r=.2): m = s.l * 4; s.d.rounded_rectangle([m * .02, m * .02, m * .98, m * .98], radius=m * r, fill=c)
    def fim(s): return s.im.resize((s.l, s.l), Image.LANCZOS)


def capuz(t, cor, dentro):
    e = curva((.50, .02), (.30, .08), (.17, .28), (.17, .52)) + curva((.17, .52), (.16, .74), (.09, .86), (.02, .98))
    d = curva((.98, .98), (.91, .86), (.84, .74), (.83, .52)) + curva((.83, .52), (.83, .28), (.72, .10), (.50, .02))
    t.poli(e + d, cor)
    t.poli(curva((.50, .14), (.34, .18), (.26, .34), (.27, .52)) + curva((.27, .52), (.28, .74), (.38, .88), (.50, .95)) + curva((.50, .95), (.62, .88), (.72, .74), (.73, .52)) + curva((.73, .52), (.74, .34), (.66, .18), (.50, .14)), dentro)


def palheta(t, cor, furo, detalhe):
    cs = [(.39, .405, .075), (.61, .405, .075), (.50, .77, .055)]
    t.poli([c[:2] for c in cs], cor)
    for i in range(3):
        (x1, y1, r1), (x2, y2, r2) = cs[i], cs[(i + 1) % 3]
        for j in range(61): f = j / 60; t.bola(x1 + (x2 - x1) * f, y1 + (y2 - y1) * f, r1 + (r2 - r1) * f, cor)
    for lado in (-1, 1): t.bola(.5 + lado * .083, .475, .058, furo, .068)
    t.poli([(.5, .565), (.474, .615), (.526, .615)], furo)
    if detalhe:
        for x in (-.036, 0, .036): t.traco((.5 + x, .665), (.5 + x, .715), .011, furo)


def guitarra(t):
    """A guitarra no lugar da foice: braço na vertical, corpo em V embaixo."""
    x = .965
    t.poli([(x, .60), (x + .045, .64), (x + .105, .955), (x + .05, .97), (x, .82), (x - .05, .97), (x - .105, .955), (x - .045, .64)], VERM)
    t.poli([(x - .017, .13), (x + .017, .13), (x + .02, .74), (x - .02, .74)], '#c98a4b')
    for i in range(9): y = .18 + i * .05; t.traco((x - .015, y), (x + .015, y), .005, OSSO)
    t.poli([(x - .017, .14), (x - .034, .02), (x + .05, -.02), (x + .017, .14)], '#2f3340')
    for i in range(3): t.bola(x - .038 + i * .004, .045 + i * .03, .009, OSSO); t.bola(x + .047 - i * .009, .025 + i * .035, .009, OSSO)
    for y in (.70, .765): t.traco((x - .024, y), (x + .024, y), .018, NOITE)


def icone(lado, fundo, cor, dentro):
    t = Tela(lado, .86); t.fundo(fundo); capuz(t, cor, dentro); palheta(t, OSSO, dentro, lado >= 60); return t.fim()


def barra(lado):
    im = Image.new('RGBA', (lado * 3, lado), (0, 0, 0, 0))
    for i, c in enumerate([('#2b2e39', CINZA, '#14151b'), ('#3d4252', '#8b93ab', '#14151b'), (LARANJA, '#3a2f22', '#14151b')]): im.paste(icone(lado, *c), (i * lado, 0))
    return im


if __name__ == '__main__':
    for sub, lado in (('', 30), ('150', 45), ('200', 60)):
        os.makedirs(os.path.join(AQUI, sub), exist_ok=True); barra(lado).save(os.path.join(AQUI, sub, 'grim-riffer.png'))
    t = Tela(512, .8); t.fundo(NOITE, .16); guitarra(t); capuz(t, '#5d6479', '#0d0e12'); palheta(t, OSSO, '#0d0e12', True)
    t.bola(.5 - .083, .48, .018, LARANJA); t.bola(.5 + .083, .48, .018, LARANJA)
    t.fim().save(os.path.join(AQUI, 'logo.png'))
