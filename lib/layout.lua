-- layout.lua: onde cada compasso e cada nota caem na tela. Lógica pura (as medidas de texto vêm de fora).
-- Unidade S = distância entre cordas, em pixels.
local M = require("modelo")
local Y = {}

local function rotulo_nota(n)
  if n.morta then return "X" end
  local t = tostring(n.casa)
  if n.harm == "natural" then return "<" .. t .. ">" end
  if n.fantasma or n.lig then return "(" .. t .. ")" end
  return t
end
Y.rotulo_nota = rotulo_nota

local function lista_grace(n) local r = {} local g = n.grace if g then r[1] = g for _, x in ipairs(g.mais or {}) do r[#r + 1] = x end end return r end
Y.lista_grace = lista_grace

-- Posições naturais de um compasso escrito (em pixels, a partir do começo da área de notas)
local function natural(L, c)
  local r = L.nat[c]
  if r then return r end
  local mus, S = L.mus, L.S
  local comp = L.pista.compassos[c]
  local tam = M.ticks_compasso(mus.compassos[c])
  local por_t, ts = {}, {}
  for _, voz in ipairs(comp.vozes) do
    for _, b in ipairs(voz) do
      if b.dur > 0 and b.ini < tam - 1 and not b.inteira then
        local t = math.floor(b.ini + .5)
        local e = por_t[t]
        if not e then e = { t = t, w = 0, antes = 0 }; por_t[t] = e; ts[#ts + 1] = e end
        local w = b.pausa and S * .9 or 0
        for _, n in ipairs(b.notas) do
          if L.tem_tab and n.corda then w = math.max(w, L.mede(rotulo_nota(n))) end
          if L.tem_pauta then w = math.max(w, S * .95) end
          local gs = lista_grace(n)
          if #gs > 0 then e.antes = math.max(e.antes, S * .8 * #gs) end
        end
        if L.tem_pauta and #b.notas > 0 then e.antes = math.max(e.antes, S * .45) end
        if b.pontos > 0 then w = w + S * .25 end
        e.w = math.max(e.w, w)
      end
    end
  end
  table.sort(ts, function(a, b) return a.t < b.t end)
  local x, xs, px = 0, {}, {}
  if #ts == 0 or ts[1].t > 0 then xs[1], px[1] = 0, S * .6 end
  x = S * .75
  for i, e in ipairs(ts) do
    x = x + e.antes
    if e.t == 0 or i > 1 or #xs > 0 then
      if i == 1 and #xs == 1 then x = x + S * 1.2 end
      xs[#xs + 1], px[#px + 1] = e.t, x + e.w * .5
    end
    local d = (ts[i + 1] and ts[i + 1].t or tam) - e.t
    local w = S * 1.32 * (math.max(d, 60) / 240) ^ .55
    x = x + math.max(e.w + S * .38, w)
  end
  if #ts == 0 then x = S * 4 end
  r = { xs = xs, px = px, w = x + S * .15, tam = tam }
  L.nat[c] = r
  return r
end

-- cabeçalho fixo do compasso: barra de repetição e fórmula quando muda
local function cabeca(L, k)
  local cs, seq = L.mus.compassos, L.seq
  local c = cs[seq[k].c]
  local w = 0
  local ant = k > 1 and cs[seq[k - 1].c]
  local formula = not ant or ant.num ~= c.num or ant.den ~= c.den
  if L.mus.sem_ritmo then formula = false end
  if c.rep_ini then w = w + L.S * .55 end
  if formula then w = w + L.S * 1.7 end
  return w, formula, c.rep_fim and L.S * .45 or 0
end

-- Quais faixas de anotação um bloco usa
local function faixas(L, bl, nomes)
  local u = {}
  for _, bar in ipairs(bl.bars) do
    if nomes[bar.k] then u.secao = true end
    for _, voz in ipairs(L.pista.compassos[bar.c].vozes) do
      for _, b in ipairs(voz) do
        if b.texto or b.acorde then u.texto = true end
        if b.fade or b.tap or b.slap or b.pop or b.alavanca or b.batida or b.palheta or b.rasgueado then u.efeito = true end
        if b.vib then u.vib = true end
        for _, n in ipairs(b.notas) do
          if n.pm then u.pm = true end
          if n.letring then u.ring = true end
          if n.vib then u.vib = true end
          if n.bend then u.bend = true end
          if n.trinado or n.trem or n.acento or n.stac or (n.harm and n.harm ~= "natural") then u.efeito = true end
        end
      end
    end
  end
  return u
end

local ORDEM = { { "texto", 1.05 }, { "efeito", .95 }, { "ring", .85 }, { "pm", .85 }, { "vib", .7 }, { "bend", 1.45 } }

-- Alturas de um bloco, de cima para baixo
local function alturas(L, bl, u)
  local S = L.S
  local y = S * .12
  bl.y_num = y; y = y + S * (u.secao and 1.2 or .85)
  bl.faixa = {}
  local function anota()
    if not L.tem_tab then u = { texto = u.texto } end
    for _, f in ipairs(ORDEM) do if u[f[1]] then bl.faixa[f[1]] = y; y = y + S * f[2] end end
  end
  if L.tem_pauta then
    local sp = L.sp
    if not L.tem_tab then anota() end
    bl.pauta = y + bl.sobe * sp / 2 + sp * .8
    y = bl.pauta + 4 * sp + bl.desce * sp / 2 + sp * 1.2
  end
  if L.tem_tab then
    anota()
    y = y + S * .55
    bl.tab = y
    y = y + (L.ncordas - 1) * S + S * .55
    if L.ritmo then bl.ritmo = y; y = y + S * 1.75 end
  end
  bl.h = math.ceil(y + S * .25)
end

--[[ opc = { mus, pista, seq, S, larg, tab, pauta, continuo, mede(txt)->px, nomes = {[k]=nome de seção},
            extensao(c) -> passos acima e abaixo da pauta } ]]
function Y.nova(opc)
  local L = { mus = opc.mus, pista = opc.pista, seq = opc.seq, S = opc.S, tem_tab = opc.tab, tem_pauta = opc.pauta, mede = opc.mede, nat = {},
    ncordas = math.max(1, #opc.pista.cordas), blocos = {}, continuo = opc.continuo, larg = opc.larg }
  L.ritmo = opc.tab and not opc.pauta and not opc.mus.sem_ritmo
  L.sp = opc.S * .62
  local S, seq = L.S, L.seq
  local calha = S * (opc.pauta and (2.6 + .62 * math.min(7, math.abs(opc.tom_max or 0))) or 1.15)
  L.calha = calha
  local util = opc.larg - calha - S * .5
  local function ext(bl)
    bl.sobe, bl.desce = 0, 0
    if opc.pauta then
      for _, b in ipairs(bl.bars) do local a, d = opc.extensao(b.c); bl.sobe = math.max(bl.sobe, a); bl.desce = math.max(bl.desce, d) end
    end
  end
  -- compasso curto com nome de seção comprido ganha largura para o nome não invadir o vizinho
  local function larg(k, n)
    local nome = opc.nomes[k]
    return nome and math.max(n.w, S * math.min(9, (utf8.len(nome.txt) or #nome.txt) * .47 + 2)) or n.w
  end
  local function monta(k0, k1, esc, x0)
    local bl = { k0 = k0, k1 = k1, bars = {} }
    local x = x0
    for k = k0, k1 do
      local n = natural(L, seq[k].c)
      local cab, formula, fim = cabeca(L, k)
      local b = { k = k, c = seq[k].c, vez = seq[k].vez, x = x, xn = x + cab, formula = formula, xs = n.xs, px = {}, tam = n.tam }
      for i, p in ipairs(n.px) do b.px[i] = b.xn + p * esc end
      b.w = cab + larg(k, n) * esc + fim
      x = x + b.w
      bl.bars[#bl.bars + 1] = b
    end
    bl.w = x
    ext(bl)
    return bl
  end
  if opc.continuo then
    -- faixa contínua: um bloco por compasso, todos com a mesma altura
    local u, x, sobe, desce = {}, 0, 0, 0
    for k = 1, #seq do
      local bl = monta(k, k, 1, 0)
      for f in pairs(faixas(L, bl, opc.nomes)) do u[f] = true end
      bl.x = x; x = x + bl.w
      sobe = math.max(sobe, bl.sobe); desce = math.max(desce, bl.desce)
      L.blocos[k] = bl
    end
    for _, bl in ipairs(L.blocos) do bl.sobe, bl.desce = sobe, desce; alturas(L, bl, u); bl.y = 0 end
    L.total = x; L.altura = L.blocos[1] and L.blocos[1].h or 0
    L.por_k = L.blocos
    return L
  end
  local k, y = 1, 0
  L.por_k = {}
  while k <= #seq do
    local soma, fixo, j = 0, 0, k
    while j <= #seq do
      local n = natural(L, seq[j].c)
      local cab, _, fim = cabeca(L, j)
      if j > k and soma + larg(j, n) + fixo + cab + fim > util * 1.04 then break end
      soma = soma + larg(j, n); fixo = fixo + cab + fim
      j = j + 1
    end
    local esc = (util - fixo) / soma
    if j > #seq then esc = math.min(esc, 1.25) end
    esc = math.min(esc, 2.2)
    local bl = monta(k, j - 1, esc, calha)
    alturas(L, bl, faixas(L, bl, opc.nomes))
    bl.y = y; y = y + bl.h
    L.blocos[#L.blocos + 1] = bl
    bl.i = #L.blocos
    for q = k, j - 1 do L.por_k[q] = bl end
    k = j
  end
  L.altura = y
  return L
end

-- Largura natural do compasso mais largo, em unidades de S (para limitar o tamanho automático)
function Y.maior_compasso(opc)
  local L = { mus = opc.mus, pista = opc.pista, S = 100, tem_tab = opc.tab, tem_pauta = opc.pauta, mede = function(t) return #t * 64 end, nat = {} }
  local m = 0
  for c = 1, #opc.mus.compassos do m = math.max(m, natural(L, c).w) end
  return m / 100
end

-- x do cursor dentro do bloco para uma posição em ticks do compasso k
function Y.x_de(bl, k, ticks)
  for _, b in ipairs(bl.bars) do
    if b.k == k then
      local xs, px = b.xs, b.px
      local fim = b.x + b.w
      for i = #xs, 1, -1 do
        if ticks >= xs[i] then
          local t1, x1 = xs[i + 1] or b.tam, px[i + 1] or fim
          if t1 <= xs[i] then return px[i], b end
          return px[i] + (x1 - px[i]) * math.min(1, (ticks - xs[i]) / (t1 - xs[i])), b
        end
      end
      return px[1] or b.xn, b
    end
  end
end

-- inverso aproximado: x dentro do compasso -> ticks da nota mais próxima
function Y.ticks_em(b, x)
  local melhor, dist = 0, math.huge
  for i, p in ipairs(b.px) do local d = math.abs(p - x); if d < dist then melhor, dist = b.xs[i], d end end
  return melhor
end

return Y
