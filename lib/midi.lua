-- midi.lua: transforma notas MIDI em tab (escolhe corda e casa) e em figuras de ritmo. Lógica pura.
-- notas = { {qn0=, qn1=, midi=, canal=} } em semínimas do projeto; compassos = { {num,den,qn0,qn1} }
local M = require("modelo")
local U = require("util")
local I = {}

I.AFINACOES = {
  { "Guitarra padrão (E)", { 64, 59, 55, 50, 45, 40 } },
  { "Guitarra Drop D", { 64, 59, 55, 50, 45, 38 } },
  { "Guitarra meio tom abaixo (Eb)", { 63, 58, 54, 49, 44, 39 } },
  { "Guitarra um tom abaixo (D)", { 62, 57, 53, 48, 43, 38 } },
  { "Baixo 4 cordas (E)", { 43, 38, 33, 28 } },
  { "Baixo 5 cordas (B)", { 43, 38, 33, 28, 23 } },
  { "Baixo 4 cordas, um tom abaixo (D)", { 41, 36, 31, 26 } },
  { "Baixo 5 cordas, um tom abaixo (A)", { 41, 36, 31, 26, 21 } },
}

-- Todas as formas de tocar um acorde (uma corda por nota), limitadas às melhores.
local function formas(ns, cordas)
  local r, usadas, atual = {}, {}, {}
  table.sort(ns, function(a, b) return a.midi > b.midi end)
  local function rec(i)
    if #r > 400 then return end
    if i > #ns then
      local mn, mx, soma, abertas = 99, 0, 0, 0
      for _, x in ipairs(atual) do
        if x[2] > 0 then mn = math.min(mn, x[2]); mx = math.max(mx, x[2]) else abertas = abertas + 1 end
        soma = soma + x[2]
      end
      local vao = mx > 0 and mx - mn or 0
      if vao > 5 then return end
      local f = { custo = vao * 1.2 + soma / #ns * 0.12 - abertas * 0.3, mao = mx > 0 and mn or nil }
      for k, x in ipairs(atual) do f[k] = { x[1], x[2] } end
      r[#r + 1] = f
      return
    end
    for c = 1, #cordas do
      local casa = ns[i].midi - cordas[c]
      if not usadas[c] and casa >= 0 and casa <= 24 then
        usadas[c] = true; atual[i] = { c, casa }; rec(i + 1); atual[i] = nil; usadas[c] = nil
      end
    end
  end
  rec(1)
  table.sort(r, function(a, b) return a.custo < b.custo end)
  for i = #r, 13, -1 do r[i] = nil end
  return r
end

-- Escolhe a sequência de formas com menos deslocamento de mão (programação dinâmica).
function I.dedilha(grupos, cordas)
  local ant, perdidas = nil, 0
  local camadas = {}
  for gi, g in ipairs(grupos) do
    local fs = formas(g, cordas)
    while #fs == 0 and #g > 0 do table.remove(g); perdidas = perdidas + 1; if #g > 0 then fs = formas(g, cordas) end end
    if #fs == 0 then fs = { { custo = 0 } } end
    for _, f in ipairs(fs) do
      f.total, f.de = f.custo, nil
      if ant then
        local melhor
        for ai, a in ipairs(ant) do
          local m = f.mao or a.maoReal
          local d = (m and a.maoReal) and math.abs(m - a.maoReal) or 0
          local c = a.total + d * 0.6
          if not melhor or c < melhor then melhor = c; f.de = ai; f.maoReal = m end
        end
        f.total = melhor + f.custo
      else f.maoReal = f.mao end
    end
    camadas[gi] = fs; ant = fs
  end
  local r = {}
  if #camadas == 0 then return r, perdidas end
  local bi, bt = 1, math.huge
  for i, f in ipairs(camadas[#camadas]) do if f.total < bt then bi, bt = i, f.total end end
  for gi = #camadas, 1, -1 do r[gi] = camadas[gi][bi]; bi = camadas[gi][bi].de or 1 end
  return r, perdidas
end

local FIG = {}
for _, v in ipairs({ 1, 2, 4, 8, 16, 32 }) do
  FIG[#FIG + 1] = { M.PPQ * 4 / v, v, 0 }
  if v < 32 then FIG[#FIG + 1] = { M.PPQ * 6 / v, v, 1 } end
end
table.sort(FIG, function(a, b) return a[1] > b[1] end)

function I.converte(notas, comps, cordas, nome)
  local mus = M.nova("MIDI do projeto")
  if #notas == 0 then U.falha("O item MIDI não tem notas.") end
  for i, c in ipairs(comps) do mus.compassos[i] = { num = c.num, den = c.den, tom = 0 } end
  local P = M.PPQ
  -- cada compasso, cada tempo: grade de semicolcheia ou de tercina, a que erra menos
  local grade = {}
  for i, c in ipairs(comps) do grade[i] = {} end
  local function acha(qn) -- compasso e ticks dentro dele
    local a, b = 1, #comps
    while a < b do local m = (a + b + 1) // 2; if comps[m].qn0 <= qn + 1e-6 then a = m else b = m - 1 end end
    return a, (qn - comps[a].qn0) * P
  end
  local erro = {}
  for _, n in ipairs(notas) do
    n.ci, n.tk = acha(n.qn0)
    local t = n.tk // P
    local f = n.tk - t * P
    local ch = n.ci * 1000 + t
    erro[ch] = erro[ch] or { 0, 0 }
    local function e(g) local r = f % g; return math.min(r, g - r) end
    erro[ch][1] = erro[ch][1] + e(P / 4); erro[ch][2] = erro[ch][2] + e(P / 3)
  end
  local function quant(ci, tk, fimNota)
    if tk < 0 then tk = 0 end
    local t = tk // P
    local e = erro[ci * 1000 + t]
    local ter = e and e[2] + 1 < e[1]
    local g = ter and P / 3 or P / 4
    return math.floor(tk / g + 0.5) * g
  end
  local ev = {}
  for _, n in ipairs(notas) do
    local q0 = quant(n.ci, n.tk)
    local ci = n.ci
    if q0 >= M.ticks_compasso(comps[ci]) - 1 and comps[ci + 1] then ci = ci + 1; q0 = 0 end
    local c1, t1 = acha(n.qn1 - 1e-4)
    local q1 = quant(c1, t1)
    local ch = ci * 1000000 + q0
    ev[ch] = ev[ch] or { ci = ci, t = q0, notas = {} }
    local g = ev[ch]
    local dup = false
    for _, o in ipairs(g.notas) do if o.midi == n.midi then dup = true end end
    if not dup then g.notas[#g.notas + 1] = { midi = n.midi } end
    if c1 > (g.cf or 0) or (c1 == g.cf and q1 > g.tf) then g.cf, g.tf = c1, q1 end
  end
  local gs = {}
  for _, g in pairs(ev) do gs[#gs + 1] = g end
  table.sort(gs, function(a, b) if a.ci ~= b.ci then return a.ci < b.ci end return a.t < b.t end)
  local lista = {}
  for i, g in ipairs(gs) do lista[i] = g.notas end
  local dedos, perdidas = I.dedilha(lista, cordas)
  local p = { nome = nome or "MIDI", cordas = cordas, capo = 0, compassos = {} }
  for i = 1, #comps do p.compassos[i] = { vozes = { {} } } end
  -- escreve um intervalo como figuras (com ligadura quando precisa de mais de uma)
  local function escreve(ci, t0, t1, notasF, cont)
    local primeira = not cont
    while t1 - t0 > 1 do
      local voz = p.compassos[ci].vozes[1]
      local noTempo = t0 % P
      local resto = t1 - t0
      local b
      local ter = math.abs((t0 % (P / 4))) > 1 or math.abs(resto % (P / 4)) > 1
      if ter then
        local limite = math.min(resto, P - noTempo)
        if limite < P / 3 - 1 then b = { val = 16, pontos = 0, tn = 3, td = 2 }
        elseif limite < P * 2 / 3 - 1 then b = { val = 8, pontos = 0, tn = 3, td = 2 }
        elseif limite < P - 1 then b = { val = 4, pontos = 0, tn = 3, td = 2 }
        else b = { val = 4, pontos = 0 } end
        b.dur = M.dur_ticks(b.val, b.pontos, b.tn, b.td)
      else
        local max = resto
        if noTempo > 1 then max = math.min(resto, P - noTempo) end
        for _, f in ipairs(FIG) do if f[1] <= max + 1 then b = { val = f[2], pontos = f[3], dur = f[1] } break end end
        b = b or { val = 32, pontos = 0, dur = resto }
      end
      b.ini = t0; b.notas = {}
      if notasF then
        for k, x in ipairs(notasF) do b.notas[k] = { corda = x[1], casa = x[2], lig = not primeira or nil } end
      else b.pausa = true end
      voz[#voz + 1] = b
      primeira = false
      t0 = t0 + b.dur
    end
  end
  local ci, t = 1, 0
  local function avanca(cj, tj, notasF)
    local cont = false
    while ci < cj do
      local tam = M.ticks_compasso(comps[ci])
      if tam > t then escreve(ci, t, tam, notasF, cont); cont = true end
      ci = ci + 1; t = 0
    end
    if tj > t then escreve(ci, t, tj, notasF, cont); t = tj end
  end
  for i, g in ipairs(gs) do
    avanca(g.ci, g.t, nil)
    local cf, tf = g.cf, g.tf
    local prox = gs[i + 1]
    if prox and (cf > prox.ci or (cf == prox.ci and tf > prox.t)) then cf, tf = prox.ci, prox.t end
    if cf < g.ci or (cf == g.ci and tf <= g.t) then cf, tf = g.ci, g.t + P / 4 end
    -- buraco menor que uma semicolcheia antes da próxima nota é só articulação
    if prox and prox.ci == cf and prox.t > tf and prox.t - tf <= P / 4 + 1 then tf = prox.t end
    tf = math.min(tf, M.ticks_compasso(comps[cf]))
    if #dedos[i] > 0 then avanca(cf, tf, dedos[i]) end
  end
  avanca(#comps, M.ticks_compasso(comps[#comps]), nil)
  for i, c in ipairs(p.compassos) do
    local v = c.vozes[1]
    local so = true
    for _, b in ipairs(v) do if not b.pausa then so = false end end
    if so then c.vozes[1] = { { ini = 0, dur = M.ticks_compasso(comps[i]), val = 1, pontos = 0, notas = {}, pausa = true, inteira = true } } end
  end
  if perdidas > 0 then mus.avisos[#mus.avisos + 1] = perdidas .. " nota(s) do MIDI não cabem na afinação escolhida e ficaram de fora." end
  mus.pistas[1] = p
  mus.tempo = 120
  return M.finaliza(mus)
end

return I
