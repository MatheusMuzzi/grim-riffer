-- traco.lua: primitivas de desenho sobre gfx (linhas grossas, arcos, fontes, símbolos musicais).
local T = {}
local floor, max, min, abs, sqrt = math.floor, math.max, math.min, math.abs, math.sqrt

-- fontes por número de vaga do gfx
T.F = { num = 1, num_p = 2, ui = 3, ui_b = 4, rot = 5, mus = 6, mus_p = 7, letra = 8, letra_p = 9, cont = 10, ncomp = 11, sec = 12, aviso = 13, mus_t = 14 }
local BOLD, ITAL = string.byte("b"), string.byte("i")
local mac = true
T.TEXTO = "Helvetica Neue" -- fonte dos textos grandes (letra, contagem)
function T.sistema(os, programa)
  mac = os:find("OSX") or os:find("macOS"); T.TEXTO = mac and "Helvetica Neue" or "Segoe UI"
  -- fora do Mac, "Reavura" só existe para o gfx depois que alguém abre a notação do editor MIDI: desenha pelos contornos do arquivo
  T.contornos = not mac and programa and require("reavura").abre(programa .. "/Plugins/Reavura.otf") or nil
end
local atual = {}
function T.fonte(id, nome, tam, estilo)
  tam = max(6, floor(tam + .5))
  local ch = nome .. tam .. (estilo or 0)
  if atual[id] ~= ch then gfx.setfont(id, nome, tam, estilo or 0); atual[id] = ch end
end
function T.esquece_fontes() atual = {} end
T.BOLD, T.ITAL = BOLD, ITAL

function T.fontes_ui(e)
  local tx = mac and "Helvetica Neue" or "Segoe UI"
  T.fonte(3, tx, 13 * e); T.fonte(4, tx, 14 * e, BOLD); T.fonte(13, tx, 15 * e)
end
function T.fontes_tab(S, sp)
  local tx = mac and "Helvetica Neue" or "Arial"
  T.fonte(1, tx, S * 1.18, BOLD); T.fonte(2, tx, S * .82, BOLD)
  T.fonte(5, tx, S * .72, BOLD); T.fonte(11, tx, S * .66); T.fonte(12, tx, S * .92, BOLD)
  T.fonte(6, "Reavura", sp * 16); T.fonte(7, "Reavura", sp * 10); T.fonte(14, "Reavura", S * 8)
  gfx.setfont(6); local _, n = gfx.getfont(); T.tem_musica = T.contornos ~= nil or n == "Reavura"
  T.tam_mus = { [6] = max(6, floor(sp * 16 + .5)), [7] = max(6, floor(sp * 10 + .5)), [14] = max(6, floor(S * 8 + .5)) }
end

function T.cor(c, a) gfx.set(c[1], c[2], c[3], a or 1) end
function T.ret(x, y, w, h) gfx.rect(floor(x + .5), floor(y + .5), max(1, floor(w + .5)), max(1, floor(h + .5)), 1) end
function T.quad(x1, y1, x2, y2, x3, y3, x4, y4) gfx.triangle(x1, y1, x2, y2, x3, y3, x4, y4) end
function T.linha(x1, y1, x2, y2, g)
  g = g or 1
  if abs(x1 - x2) < .5 then T.ret(x1 - g / 2, min(y1, y2), g, abs(y2 - y1)) return end
  if abs(y1 - y2) < .5 then T.ret(min(x1, x2), y1 - g / 2, abs(x2 - x1), g) return end
  if g <= 1.3 then gfx.line(x1, y1, x2, y2, 1) return end
  local d = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
  local nx, ny = -(y2 - y1) / d, (x2 - x1) / d
  local n = floor(g + .5)
  for i = 0, n - 1 do local o = i - (n - 1) / 2; gfx.line(x1 + nx * o, y1 + ny * o, x2 + nx * o, y2 + ny * o, 1) end
end
-- curva quadrática com espessura
function T.curva(x0, y0, cx, cy, x1, y1, g)
  local n = max(6, min(28, floor((abs(x1 - x0) + abs(y1 - y0)) / 5)))
  local px, py = x0, y0
  for i = 1, n do
    local t = i / n; local u = 1 - t
    local x, y = u * u * x0 + 2 * u * t * cx + t * t * x1, u * u * y0 + 2 * u * t * cy + t * t * y1
    T.linha(px, py, x, y, g); px, py = x, y
  end
end
function T.arco(x0, x1, y, alt, g) T.curva(x0, y, (x0 + x1) / 2, y - alt * 2, x1, y, g) end
function T.txt(f, s, x, y) gfx.setfont(f); gfx.x, gfx.y = floor(x + .5), floor(y + .5); gfx.drawstr(s) end
function T.medida(f, s) gfx.setfont(f); return gfx.measurestr(s) end
function T.centro(f, s, x, y) local w, h = T.medida(f, s); gfx.x, gfx.y = floor(x - w / 2 + .5), floor(y - h / 2 + .5); gfx.drawstr(s); return w, h end
-- símbolo da fonte musical com a linha de base em y
function T.simbolo(f, cod, x, y, centro)
  local c = T.contornos
  if c then
    local em, a = T.tam_mus[f] / c.celula, gfx.a
    if centro then x = x - c:largura(cod) * em / 2 end
    x, y = floor(x + .5), floor(y + .5)
    for _, q in ipairs(c:faixas(cod, em)) do gfx.a = a * q[4]; gfx.rect(x + q[1], y + q[2], q[3], 1, 1) end
    gfx.a = a
    return
  end
  gfx.setfont(f)
  local s = utf8.char(cod)
  if centro then x = x - gfx.measurestr(s) / 2 end
  gfx.x, gfx.y = floor(x + .5), floor(y - T.tam_mus[f] / 2 + .5)
  gfx.drawstr(s)
end
function T.seta(x, y, tam, dy) -- ponta de seta vertical; dy=-1 aponta para cima
  gfx.triangle(x, y, x - tam * .5, y - dy * tam, x + tam * .5, y - dy * tam)
end
function T.onda(x0, x1, y, alt, g)
  local passo = alt * 1.3
  local x, s = x0, 1
  while x < x1 - 1 do local n = min(x1, x + passo); T.curva(x, y, (x + n) / 2, y - s * alt, n, y, g); x = n; s = -s end
end
function T.tracejado(x0, x1, y, passo, g) local x = x0 while x < x1 do T.ret(x, y - g / 2, min(passo * .6, x1 - x), g); x = x + passo end end
function T.corta(f, s, larg)
  if T.medida(f, s) <= larg then return s end
  while #s > 0 and T.medida(f, s .. "…") > larg do s = s:sub(1, (utf8.offset(s, -1) or 1) - 1) end
  return s .. "…"
end
return T
