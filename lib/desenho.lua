-- desenho.lua: desenha um bloco (linha de compassos) da tablatura numa imagem do gfx.
local M = require("modelo")
local Y = require("layout")
local T = require("traco")
local F = T.F
local D = {}
local max, min, abs, floor = math.max, math.min, math.abs, math.floor

local function px_de(bar, ini)
  local t = floor(ini + .5)
  for i, x in ipairs(bar.xs) do if x == t then return bar.px[i] end end
  return bar.px[1] or bar.xn
end
D.px_de = px_de

-- Lista corrida dos tempos de uma voz no bloco, com vizinhos fora dele para ligar as pontas
function D.corrida(L, bl, vi)
  local r = {}
  local function voz(k) local s = L.seq[k]; if not s then return end return L.pista.compassos[s.c].vozes[vi] end
  local v = voz(bl.k0 - 1)
  if v and v[#v] then r[#r + 1] = { b = v[#v], fora = -1, x = bl.bars[1].x } end
  for _, bar in ipairs(bl.bars) do
    for _, b in ipairs(voz(bar.k) or {}) do
      if b.dur > 0 and b.ini < bar.tam - 1 then r[#r + 1] = { b = b, bar = bar, x = b.inteira and (bar.xn + bar.x + bar.w) / 2 or px_de(bar, b.ini) } end
    end
  end
  v = voz(bl.k1 + 1)
  local u = bl.bars[#bl.bars]
  if v and v[1] then r[#r + 1] = { b = v[1], fora = 1, x = u.x + u.w } end
  return r
end

local function na_corda(e, corda) if e and e.b then for _, n in ipairs(e.b.notas) do if n.corda == corda then return n end end end end

local FRACAO = { [25] = "¼", [50] = "½", [75] = "¾" }
local function altura_bend(t)
  local c = floor(abs(t) * 100 + .5)
  if c == 100 then return "full" end
  local i, f = c // 100, c % 100
  local s = FRACAO[f - f % 25] or ""
  return (i > 0 and tostring(i) or "") .. s
end

local HARM = { artificial = "A.H.", pinch = "P.H.", tap = "T.H.", semi = "S.H.", feedback = "Fdbk." }

---------------------------------------------------------------- partes comuns (número, seção, barras)
function D.cabecalho(L, bl, tm, ctx)
  local S = L.S
  local ocupado = -1e9 -- até onde vai o nome de seção do compasso anterior
  for _, bar in ipairs(bl.bars) do
    local x, y = bar.x + S * .12, bl.y_num
    local nome = ctx.nomes[bar.k]
    local anc = ctx.ancora[bar.k]
    if anc then -- bandeirinha da âncora
      T.cor(tm.ancora); T.ret(x, y + S * .06, S * .1, S * .75)
      gfx.triangle(x, y + S * .06, x + S * .62, y + S * .3, x, y + S * .54); x = x + S * .72
    end
    T.cor(tm.fraco)
    local num = tostring(bar.c)
    x = max(x, ocupado)
    local cabe = x + T.medida(F.ncomp, num) < bar.x + bar.w
    if cabe then T.txt(F.ncomp, num, x, y + (nome and S * .16 or 0)); x = x + T.medida(F.ncomp, num) + S * .25 end
    if bar.vez > 1 and cabe then T.cor(tm.fraco); local s = bar.vez .. "ª vez"; T.txt(F.ncomp, s, x, y + (nome and S * .16 or 0)); x = x + T.medida(F.ncomp, s) + S * .25 end
    if nome then
      T.cor(nome.projeto and tm.secao or tm.apagado)
      local s = T.corta(F.sec, nome.txt, max(S * 3, bar.x + bar.w - x + (L.por_k[bar.k + 1] == bl and not ctx.nomes[bar.k + 1] and S * 4 or 0)))
      T.txt(F.sec, s, x, y); x = x + T.medida(F.sec, s) + S * .3; ocupado = x
    end
    local dv = ctx.div[bar.k]
    if dv then
      T.cor(tm.aviso)
      local s = T.corta(F.ncomp, ("tab %s · projeto %s"):format(dv[1], dv[2]), bar.x + bar.w - x)
      if #s > 5 then T.txt(F.ncomp, s, x, y + (nome and S * .16 or 0)) end
    elseif ctx.esticado[bar.k] then
      T.cor(tm.ancora, .8); T.tracejado(x, bar.x + bar.w - S * .1, y + S * .45, S * .3, max(1, S * .06))
    end
  end
end

function D.barras(L, bl, tm, y0, y1, pontos)
  local S = L.S
  local g = max(1, floor(S / 20 + .5))
  local cs = L.mus.compassos
  for i, bar in ipairs(bl.bars) do
    local c = cs[bar.c]
    T.cor(tm.barra)
    if c.rep_ini then
      T.ret(bar.x, y0, S * .16, y1 - y0); T.ret(bar.x + S * .26, y0, g, y1 - y0)
      for _, py in ipairs(pontos) do gfx.circle(bar.x + S * .48, py, S * .1, 1, 1) end
    else T.ret(bar.x, y0, g, y1 - y0) end
    local fx = bar.x + bar.w
    if c.rep_fim then
      T.ret(fx - S * .16, y0, S * .16, y1 - y0); T.ret(fx - S * .3, y0, g, y1 - y0)
      for _, py in ipairs(pontos) do gfx.circle(fx - S * .48, py, S * .1, 1, 1) end
    elseif i == #bl.bars then T.ret(fx - g, y0, g, y1 - y0) end
    if c.barra_dupla and not c.rep_fim then T.ret(fx - S * .2, y0, g, y1 - y0) end
    if bar.k == #L.seq and not c.rep_fim then T.ret(fx - S * .16, y0, S * .16, y1 - y0); T.ret(fx - S * .3, y0, g, y1 - y0) end
  end
end

---------------------------------------------------------------- ritmo: grupos de colcheias e quiálteras
-- Junta tempos seguidos com colchete, por grupo do compasso. Usado na tab e na pauta.
function D.agrupa(L, corrida)
  local runs, atual, barAt, gAt, lim = {}, nil, nil, nil, nil
  for _, e in ipairs(corrida) do
    if e.bar then
      if e.bar ~= barAt then
        barAt = e.bar; atual = nil
        local c = L.mus.compassos[e.bar.c]; lim = M.grupos(c.num, c.den)
      end
      local g = 1
      while lim[g] and e.b.ini >= lim[g] - .5 do g = g + 1 end
      if e.b.pausa or e.b.val < 8 then atual = nil
      else
        if not atual or g ~= gAt then atual = {}; runs[#runs + 1] = atual; gAt = g end
        atual[#atual + 1] = e; e.run = atual
      end
    end
  end
  return runs
end
function D.quialteras(corrida)
  local r, at = {}, nil
  for _, e in ipairs(corrida) do
    if e.bar and e.b.tn then
      local bruto = M.PPQ * 4 / e.b.val
      if not at or at.bar ~= e.bar or at.tn ~= e.b.tn then at = { bar = e.bar, tn = e.b.tn, soma = 0, menor = bruto }; r[#r + 1] = at end
      at[#at + 1] = e; at.soma = at.soma + e.b.dur; at.menor = min(at.menor, bruto)
      local total = at.menor * (e.b.td or 2)
      local q = at.soma / total
      if q > .99 and abs(q - floor(q + .5)) < .01 then at = nil end
    else at = nil end
  end
  return r
end
-- desenha barras de ligação das hastes; f(nivel) -> y ; dir = sentido em que os níveis crescem
function D.feixes(run, xh, ybase, dy, esp)
  local maxn = 1
  local function niveis(e) return e.b.val >= 64 and 4 or e.b.val >= 32 and 3 or e.b.val >= 16 and 2 or 1 end
  for _, e in ipairs(run) do maxn = max(maxn, niveis(e)) end
  for n = 1, maxn do
    local y = ybase + (n - 1) * dy
    local i = 1
    while i <= #run do
      if niveis(run[i]) >= n then
        local j = i
        while run[j + 1] and niveis(run[j + 1]) >= n do j = j + 1 end
        local x0, x1 = xh(run[i]), xh(run[j])
        if i == j then local w = abs(dy) * 1.1; if i > 1 then x0 = x0 - w else x1 = x1 + w end end
        T.ret(x0, y - esp / 2, x1 - x0 + max(1, esp * .3), esp)
        i = j + 1
      else i = i + 1 end
    end
  end
end

local PAUSA = { [1] = 0xE4E3, [2] = 0xE4E4, [4] = 0xE4E5, [8] = 0xE4E6, [16] = 0xE4E7, [32] = 0xE4E8, [64] = 0xE4E9 }
D.PAUSA = PAUSA

---------------------------------------------------------------- tablatura
function D.tab(L, bl, tm)
  local S, nc = L.S, L.ncordas
  local yt = bl.tab
  local yb = yt + (nc - 1) * S
  local function yc(c) return yt + (c - 1) * S end
  local g = max(1, floor(S / 22 + .5))
  local x0, x1 = bl.bars[1].x, bl.bars[#bl.bars].x + bl.bars[#bl.bars].w
  T.cor(tm.linha)
  for c = 1, nc do T.ret(x0, yc(c) - g / 2, x1 - x0, g) end
  local m = (yt + yb) / 2
  D.barras(L, bl, tm, yt, yb + g, { m - S * (nc % 2 == 0 and 1 or .5), m + S * (nc % 2 == 0 and 1 or .5) })
  if not L.continuo or bl.k0 == 1 then
    T.cor(tm.apagado)
    if not L.pista.percussao then
      for c = 1, nc do
        local s = M.nome_nota((L.pista.cordas[c] or 0) + (L.pista.capo or 0), true); if c == 1 and nc >= 6 then s = s:lower() end
        if not L.continuo then T.centro(F.ncomp, s, L.calha * .5, yc(c)) end
      end
    end
  end
  for _, bar in ipairs(bl.bars) do
    if bar.formula then
      local c = L.mus.compassos[bar.c]
      T.cor(tm.apagado)
      local x = bar.xn - S * .8
      if T.tem_musica then
        local function num(n, y) local s = tostring(n); local w = S * .62 * (#s - 1); for i = 1, #s do T.simbolo(F.mus_t, 0xE080 + s:byte(i) - 48, x - w / 2 + (i - 1) * S * .95, y, true) end end
        num(c.num, m - S * .6); num(c.den, m + S * .6)
      else T.centro(F.num, tostring(c.num), x, m - S * .6); T.centro(F.num, tostring(c.den), x, m + S * .6) end
    end
  end

  local faixa = bl.faixa
  local fim_texto = -1e9
  for vi = 1, 4 do
    local cor = D.corrida(L, bl, vi)
    local tem = false
    for _, e in ipairs(cor) do if e.bar then tem = true break end end
    if tem then
      local pm, ring = {}, {}
      -- 1) ligações e efeitos por trás dos números
      for i, e in ipairs(cor) do
        local prox = cor[i + 1]
        for _, n in ipairs(e.b.notas) do
          if n.corda then
            local y = yc(n.corda)
            local w = e.fora and 0 or T.medida(F.num, Y.rotulo_nota(n)) / 2
            local np = na_corda(prox, n.corda)
            local xf = prox and prox.x
            local wp = np and not prox.fora and T.medida(F.num, Y.rotulo_nota(np)) / 2 or 0
            local sai, entra = (e.fora ~= 1) and e.x + w + S * .06, xf and xf - wp - S * .06
            if sai and np then
              T.cor(tm.apagado)
              if np.lig then T.arco(e.x + w * .6, entra + wp * .4, y - S * .42, S * .3, g) end
              if n.hopo or (n.slide and n.slide & 2 ~= 0) then T.arco(e.x + (e.fora and 0 or w * .3), xf - (prox.fora and 0 or wp * .3), y - S * .46, S * .34, g * 1.4) end
              if n.slide and n.slide & 3 ~= 0 and entra > sai then
                local d = (np.casa or 0) >= (n.casa or 0) and S * .24 or -S * .24
                T.cor(tm.numero, .8); T.linha(sai, y + d, entra, y - d, g * 1.5)
              end
            end
            if not e.fora then
              T.cor(tm.numero, .8)
              if n.slide then
                if n.slide & 4 ~= 0 then T.linha(sai, y - S * .05, sai + S * .6, y + S * .38, g * 1.5) end
                if n.slide & 8 ~= 0 then T.linha(sai, y + S * .05, sai + S * .6, y - S * .38, g * 1.5) end
                if n.slide & 16 ~= 0 then T.linha(e.x - w - S * .55, y + S * .38, e.x - w - S * .05, y, g * 1.5) end
                if n.slide & 32 ~= 0 then T.linha(e.x - w - S * .55, y - S * .38, e.x - w - S * .05, y, g * 1.5) end
              end
              if n.vib and faixa.vib then T.cor(tm.apagado); T.onda(e.x - S * .3, max(e.x + S * .7, min((xf or e.x + S) - S * .35, e.x + S * 3.2)), faixa.vib + S * .35, S * .17, g * 1.3) end
            end
          end
        end
        if e.bar and e.b.vib and faixa.vib then T.cor(tm.apagado); T.onda(e.x - S * .3, max(e.x + S * .7, min((prox and prox.x or e.x + S) - S * .35, e.x + S * 3.2)), faixa.vib + S * .35, S * .17, g * 1.3) end
      end
      -- 2) números
      for _, e in ipairs(cor) do
        if e.bar then
          local b = e.b
          local tem_pm, tem_ring, bend = false, false, nil
          local efeitos = {}
          local function ef(s) for _, o in ipairs(efeitos) do if o == s then return end end efeitos[#efeitos + 1] = s end
          for _, n in ipairs(b.notas) do
            if n.corda then
              local y = yc(n.corda)
              local s = Y.rotulo_nota(n)
              local w = T.medida(F.num, s)
              T.cor(tm.fundo); T.ret(e.x - w / 2 - S * .06, y - S * .46, w + S * .12, S * .92)
              T.cor(n.lig and tm.fraco or n.fantasma and tm.apagado or tm.numero); T.centro(F.num, s, e.x, y)
              local gs = Y.lista_grace(n)
              for gi = #gs, 1, -1 do
                local gn = gs[gi]
                local gx, gy = e.x - w / 2 - S * (.42 + .72 * (#gs - gi)), gn.corda and yc(gn.corda) or y
                local t = gn.morta and "X" or tostring(gn.casa)
                local gw = T.medida(F.num_p, t)
                T.cor(tm.fundo); T.ret(gx - gw / 2 - 1, gy - S * .32, gw + 2, S * .64)
                T.cor(tm.apagado); T.centro(F.num_p, t, gx, gy)
                if gi == #gs and gy == y then T.arco(gx, e.x - w * .1, y - S * .42, S * .2, g) end
              end
              if n.pm then tem_pm = true end
              if n.letring then tem_ring = true end
              if n.bend then bend = bend or {}; bend[#bend + 1] = { n, w } end
              if n.harm and HARM[n.harm] then ef(HARM[n.harm]) end
              if n.trinado then ef("tr") end
              if n.trem and not L.ritmo then ef("trem.") end
              if n.acento then ef(n.acento == 2 and "^" or ">") end
              if n.stac then ef("•") end
            end
          end
          if bend and faixa.bend then
            table.sort(bend, function(a, c) return a[1].corda < c[1].corda end)
            local topo = faixa.bend + S * .78
            for bi, x in ipairs(bend) do
              local n, w = x[1], x[2]
              local pts = n.bend.pontos
              local y = yc(n.corda)
              local mx = 0
              for _, p in ipairs(pts) do mx = max(mx, p[2]) end
              local ult, prim = pts[#pts][2], pts[1][2]
              T.cor(tm.numero, .9)
              local xa = e.x + w / 2 + S * .04
              local xb
              if prim > .01 then xb = e.x + w / 2 + S * .25; T.linha(xb, y, xb, topo + S * .2, g * 1.4)
              else xb = xa + S * .55; T.curva(xa, y, xb, y, xb, topo + S * .2, g * 1.4) end
              T.seta(xb, topo, S * .28, -1)
              if ult < mx - .01 then
                local xc = xb + S * .75
                T.curva(xb, topo + S * .05, xc, topo, xc, y - S * .35, g * 1.4); T.seta(xc, y - S * .12, S * .28, 1)
              end
              if bi == 1 then T.cor(tm.realce); T.centro(F.rot, altura_bend(mx), xb, faixa.bend + S * .36) end
            end
          end
          if tem_pm then pm[#pm + 1] = e elseif not b.pausa or b.inteira then pm[#pm + 1] = false end
          if tem_ring then ring[#ring + 1] = e else ring[#ring + 1] = false end
          if b.tap then ef("T") end
          if b.slap then ef("S") end
          if b.pop then ef("P") end
          if b.palheta then ef(b.palheta == "baixo" and "#D" or "#U") end
          if b.batida then ef(b.batida == "baixo" and "↓" or "↑") end
          if b.rasgueado then ef("rasg.") end
          if b.fade then ef("fade") end
          if b.alavanca then
            local v = 0
            for _, p in ipairs(b.alavanca) do if abs(p[2]) > abs(v) then v = p[2] end end
            ef("alav. " .. (v < 0 and "−" or "+") .. (altura_bend(v):gsub("full", "1")))
          end
          if faixa.efeito and #efeitos > 0 then
            T.cor(tm.apagado)
            local x = e.x - S * .3
            for _, s in ipairs(efeitos) do
              if s:sub(1, 1) == "#" then
                if T.tem_musica then T.simbolo(F.mus_p, s == "#D" and 0xE610 or 0xE612, x, faixa.efeito + S * .75) end
                x = x + S * .6
              else T.txt(F.rot, s, x, faixa.efeito + S * .1); x = x + T.medida(F.rot, s) + S * .15 end
            end
          end
          if faixa.texto and (b.acorde or b.texto) then
            local x = max(e.x - S * .3, fim_texto + S * .3)
            if b.acorde then T.cor(tm.realce); T.txt(F.sec, b.acorde, x, faixa.texto); x = x + T.medida(F.sec, b.acorde) + S * .3 end
            if b.texto then T.cor(tm.apagado); T.txt(F.rot, b.texto, x, faixa.texto + S * .15); x = x + T.medida(F.rot, b.texto) end
            fim_texto = x
          end
          if b.pausa and vi == 1 and T.tem_musica then
            T.cor(tm.apagado); T.simbolo(F.mus_t, b.inteira and PAUSA[1] or PAUSA[b.val] or PAUSA[64], e.x, m, true)
          end
        end
      end
      -- 3) trechos de palm mute e let ring
      local function trechos(lista, fx, rot)
        local i = 1
        while i <= #lista do
          if lista[i] then
            local j = i
            while lista[j + 1] do j = j + 1 end
            local xa, xb = lista[i].x - S * .35, lista[j].x + S * .4
            T.cor(tm.apagado); T.txt(F.rot, rot, xa, fx)
            local w = T.medida(F.rot, rot) + S * .15
            if xb > xa + w + S * .2 then T.tracejado(xa + w, xb, fx + S * .42, S * .34, g); T.ret(xb, fx + S * .22, g, S * .4) end
            i = j + 1
          else i = i + 1 end
        end
      end
      if faixa.pm then trechos(pm, faixa.pm, "P.M.") end
      if faixa.ring then trechos(ring, faixa.ring, "let ring") end
      -- 4) ritmo
      if L.ritmo and vi == 1 then D.ritmo_tab(L, bl, tm, cor, g) end
    end
  end
end

function D.ritmo_tab(L, bl, tm, cor, g)
  local S = L.S
  local y0, y1 = bl.ritmo, bl.ritmo + S * 1.05
  local esp = max(2, S * .17)
  local gh = max(1, floor(S / 14 + .5))
  T.cor(tm.apagado)
  D.agrupa(L, cor)
  local feitos = {}
  for _, e in ipairs(cor) do
    local b = e.b
    if e.bar and not b.pausa then
      if b.val >= 2 then T.ret(e.x - gh / 2, b.val == 2 and y0 + S * .5 or y0, gh, b.val == 2 and y1 - y0 - S * .5 or y1 - y0) end
      if e.run then
        if #e.run == 1 then
          local cod = b.val >= 32 and 0xE245 or b.val >= 16 and 0xE243 or 0xE241
          if T.tem_musica then T.simbolo(F.mus_t, cod, e.x - gh / 2, y1) end
        elseif not feitos[e.run] then
          feitos[e.run] = true
          D.feixes(e.run, function(q) return q.x - gh / 2 end, y1 - esp / 2, -S * .28, esp)
        end
      end
      if b.pontos > 0 then for p = 1, b.pontos do gfx.circle(e.x + S * (.1 + .22 * p), y1 - S * .5, S * .085, 1, 1) end end
      local tr
      for _, n in ipairs(b.notas) do tr = n.trem or tr end
      if tr then for q = 0, tr - 1 do T.linha(e.x - S * .3, y0 + S * (.42 + .2 * q), e.x + S * .3, y0 + S * (.25 + .2 * q), g * 1.6) end end
    end
  end
  for _, q in ipairs(D.quialteras(cor)) do
    local xa, xb = q[1].x, q[#q].x
    local liga = true
    for _, e in ipairs(q) do if not e.run or #e.run < 2 then liga = false end end
    local y = y1 + S * .4
    if not liga and #q > 1 then T.ret(xa, y1 + S * .22, g, S * .2); T.ret(xb, y1 + S * .22, g, S * .2); T.ret(xa, y1 + S * .42, xb - xa, g) end
    local s = tostring(q.tn)
    local w = T.medida(F.rot, s)
    if not liga then T.cor(tm.fundo); T.ret((xa + xb) / 2 - w / 2 - 3, y1 + S * .15, w + 6, S * .55); T.cor(tm.apagado) end
    T.centro(F.rot, s, (xa + xb) / 2, y)
  end
end

-- Desenha o bloco inteiro na imagem `img`
function D.bloco(L, bl, img, tm, ctx, pauta)
  local w = L.continuo and math.ceil(bl.w) or L.larg
  gfx.setimgdim(img, 0, 0); gfx.setimgdim(img, w, bl.h)
  local ant = gfx.dest
  gfx.dest = img
  T.cor(tm.fundo); gfx.rect(0, 0, w, bl.h, 1)
  D.cabecalho(L, bl, tm, ctx)
  if L.tem_pauta then pauta:desenha(L, bl, tm) end
  if L.tem_tab then D.tab(L, bl, tm) end
  gfx.dest = ant
  return w, bl.h
end

return D
