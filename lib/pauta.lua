-- pauta.lua: partitura (clave, armadura, notas, acidentes, ritmo, pausas). A parte de cálculo é lógica pura.
local M = require("modelo")
local P = {}
local max, min, abs, floor = math.max, math.min, math.abs, math.floor

-- letra (0=C..6=B) e acidente por classe de altura
local SUST = { [0]={0,0},{0,1},{1,0},{1,1},{2,0},{3,0},{3,1},{4,0},{4,1},{5,0},{5,1},{6,0} }
local BEM  = { [0]={0,0},{1,-1},{1,0},{2,-1},{2,0},{3,0},{4,-1},{4,0},{5,-1},{5,0},{6,-1},{6,0} }
local MISTO = { [0]={0,0},{0,1},{1,0},{2,-1},{2,0},{3,0},{3,1},{4,0},{4,1},{5,0},{6,-1},{6,0} }
local BASE = { [0]=0,2,4,5,7,9,11 }
local ORD_S, ORD_B = { 3, 0, 4, 1, 5, 2, 6 }, { 6, 2, 5, 1, 4, 0, 3 }

-- acidentes da armadura: letra -> -1/0/1
function P.armadura(tom)
  local a = { [0]=0,0,0,0,0,0,0 }
  for i = 1, abs(tom) do if tom > 0 then a[ORD_S[i]] = 1 else a[ORD_B[i]] = -1 end end
  return a
end

-- Grafia: prefere a nota da escala; fora dela, sustenido ou bemol conforme a armadura
function P.grafia(midi, tom, arm)
  local pc = midi % 12
  local letra, ac
  for l = 0, 6 do if (BASE[l] + arm[l]) % 12 == pc then letra, ac = l, arm[l] break end end
  if not letra then local t = (tom > 0 and SUST or tom < 0 and BEM or MISTO)[pc]; letra, ac = t[1], t[2] end
  local oit = (midi - ac) // 12 - 1
  return oit * 7 + letra, ac, letra
end

local BATERIA = { [35]={31},[36]={31},[37]={35,1},[38]={35},[40]={35},[41]={32},[43]={32},[45]={33},[47]={34},[48]={36},[50]={37},
  [42]={39,1},[44]={29,1},[46]={39,1},[49]={40,1},[57]={40,1},[51]={38,1},[59]={38,1},[53]={38,1},[52]={40,1},[55]={40,1} }

function P.nova(mus, pista)
  local o = { mus = mus, pista = pista, cache = {} }
  if pista.percussao then o.clave, o.base, o.oit = "perc", 30, 0
  elseif #pista.cordas > 0 then
    o.oit = 12
    if pista.cordas[1] <= 48 then o.clave, o.base = "fa", 18 else o.clave, o.base = "sol", 30 end
  else
    o.oit = 0
    local s, n = 0, 0
    for _, c in ipairs(pista.compassos) do for _, v in ipairs(c.vozes) do for _, b in ipairs(v) do for _, x in ipairs(b.notas) do s = s + x.midi; n = n + 1 end end end end
    if n > 0 and s / n < 57 then o.clave, o.base = "fa", 18 else o.clave, o.base = "sol", 30 end
  end
  return setmetatable(o, { __index = P })
end

-- Notação de um compasso escrito, independente da posição na tela
function P:compasso(c, tom)
  local ch = c .. ":" .. tom
  local r = self.cache[ch]
  if r then return r end
  local comp, cc = self.pista.compassos[c], self.mus.compassos[c]
  local arm = P.armadura(tom)
  local lim = M.grupos(cc.num, cc.den)
  local meio = self.base + 4
  r = { evs = {}, topo = self.base + 8, baixo = self.base }
  local duas = comp.vozes[2] ~= nil
  local todos = {}
  for vi, voz in ipairs(comp.vozes) do
    local evs, run, gAt = {}, nil, nil
    for _, b in ipairs(voz) do
      if b.dur > 0 and b.ini < M.ticks_compasso(cc) - 1 then
        local e = { b = b, ini = b.ini, v = vi, ps = {} }
        for _, n in ipairs(b.notas) do
          if self.clave == "perc" then local d = BATERIA[n.midi] or { 34 }; e.ps[#e.ps + 1] = { p = d[1], x = d[2], n = n }
          else
            local p, ac, l = P.grafia(n.midi + self.oit, tom, arm)
            e.ps[#e.ps + 1] = { p = p, ac = ac, l = l, n = n, x = n.morta }
          end
        end
        table.sort(e.ps, function(a, z) return a.p < z.p end)
        for i = #e.ps, 2, -1 do if e.ps[i].p == e.ps[i - 1].p and e.ps[i].ac == e.ps[i - 1].ac then table.remove(e.ps, i) end end
        evs[#evs + 1] = e; todos[#todos + 1] = e
        local g = 1
        while lim[g] and b.ini >= lim[g] - .5 do g = g + 1 end
        if b.pausa or b.val < 8 then run = nil
        else
          if not run or g ~= gAt then run = {}; gAt = g end
          run[#run + 1] = e; e.run = run
        end
      end
    end
    local vistos = {}
    for _, e in ipairs(evs) do
      if #e.ps > 0 then
        local grupo = e.run or { e }
        if not vistos[grupo] then
          vistos[grupo] = true
          local mx, mn = -99, 99
          for _, q in ipairs(grupo) do mx = max(mx, q.ps[#q.ps].p); mn = min(mn, q.ps[1].p) end
          local dir
          if duas then dir = vi == 1 and 1 or -1 else dir = (mx - meio) >= (meio - mn) and -1 or 1 end
          grupo.dir, grupo.mx, grupo.mn = dir, mx, mn
          for _, q in ipairs(grupo) do q.dir = dir; q.grupo = grupo end
          if dir == 1 then r.topo = max(r.topo, mx + 7); r.baixo = min(r.baixo, mn) else r.topo = max(r.topo, mx); r.baixo = min(r.baixo, mn - 7) end
        end
      end
    end
    r.evs[vi] = evs
  end
  -- acidentes na ordem em que aparecem
  table.sort(todos, function(a, z) if a.ini ~= z.ini then return a.ini < z.ini end return a.v < z.v end)
  local est = {}
  for _, e in ipairs(todos) do
    for _, x in ipairs(e.ps) do
      if x.ac then
        local atual = est[x.p] or arm[x.l]
        if x.ac ~= atual and not x.n.lig and not x.n.morta then x.mostra = x.ac; est[x.p] = x.ac end
      end
    end
  end
  self.cache[ch] = r
  return r
end

function P:extensao(c)
  local r = self:compasso(c, 0)
  return max(0, r.topo - (self.base + 8)), max(0, self.base - r.baixo)
end

---------------------------------------------------------------- desenho
local AC = { [-1] = 0xE260, [0] = 0xE261, [1] = 0xE262 }
function P.desenha(self, L, bl, tm)
  local T, D = require("traco"), require("desenho")
  local F = T.F
  local sp, S = L.sp, L.S
  local yt = bl.pauta
  local base = self.base
  local function yp(p) return yt + 4 * sp - (p - base) * sp / 2 end
  local x0, u = bl.bars[1].x, bl.bars[#bl.bars]
  local x1 = u.x + u.w
  local g = max(1, floor(sp / 11 + .5))
  local cs = L.mus.compassos
  local tom = cs[bl.bars[1].c].tom or 0 -- a linha toda usa a armadura do seu primeiro compasso
  if self.clave == "perc" then tom = 0 end
  local xe = L.continuo and x0 or S * .3
  T.cor(tm.linha)
  for i = 0, 4 do T.ret(xe, yt + i * sp - g / 2, x1 - xe, g) end
  D.barras(L, bl, tm, yt, yt + 4 * sp + g, { yt + 1.5 * sp, yt + 2.5 * sp })
  if not L.continuo then
    T.cor(tm.numero)
    if self.clave == "sol" then T.simbolo(F.mus, self.oit == 12 and 0xE052 or 0xE050, S * .45, yt + 3 * sp)
    elseif self.clave == "fa" then T.simbolo(F.mus, self.oit == 12 and 0xE064 or 0xE062, S * .45, yt + sp)
    else T.simbolo(F.mus, 0xE069, S * .6, yt + 2 * sp) end
    local pos = tom > 0 and { 38, 35, 39, 36, 33, 37, 34 } or { 34, 37, 33, 36, 32, 35, 31 }
    for i = 1, abs(tom) do T.simbolo(F.mus, tom > 0 and 0xE262 or 0xE260, S * .45 + 3.1 * sp + (i - 1) * sp, yp(pos[i] - (self.clave == "fa" and 14 or 0))) end
  end
  local ultimo = {}
  local fim_texto = -1e9
  for _, bar in ipairs(bl.bars) do
    local c = cs[bar.c]
    if bar.formula then
      T.cor(tm.numero)
      local x = bar.xn - S * .75
      local function num(n, y) local s = tostring(n); for i = 1, #s do T.simbolo(F.mus, 0xE080 + s:byte(i) - 48, x + (i - 1 - (#s - 1) / 2) * 1.8 * sp, y, true) end end
      num(c.num, yt + sp); num(c.den, yt + 3 * sp)
    end
    local nt = self:compasso(bar.c, tom)
    local duas = #nt.evs > 1
    for vi, evs in ipairs(nt.evs) do
      local corr = {}
      for _, e in ipairs(evs) do
        local b = e.b
        local x = b.inteira and (bar.xn + bar.x + bar.w) / 2 or D.px_de(bar, b.ini)
        e.x = x
        corr[#corr + 1] = { b = b, bar = bar, x = x, run = e.run, ev = e }
        if b.pausa then
          if vi == 1 then
            local y = yt + 2 * sp - (duas and 2 * sp or 0)
            T.cor(tm.numero, .85); T.simbolo(F.mus, b.inteira and 0xE4E3 or D.PAUSA[b.val] or 0xE4E9, x, (b.inteira or b.val == 1) and y - sp or y, true)
            if b.pontos > 0 then gfx.circle(x + sp * 1.1, y - sp * .5, sp * .2, 1, 1) end
          end
        else
          local ps, dir = e.ps, e.dir
          -- cabeças em segundas vão para o outro lado da haste
          local desl = {}
          if dir == 1 then for i = 2, #ps do if ps[i].p - ps[i - 1].p == 1 and not desl[i - 1] then desl[i] = 1 end end
          else for i = #ps - 1, 1, -1 do if ps[i + 1].p - ps[i].p == 1 and not desl[i + 1] then desl[i] = -1 end end end
          T.cor(tm.apagado)
          for p = base - 2, ps[1].p, -2 do T.ret(x - sp * .95, yp(p) - g / 2, sp * 1.9, g) end
          for p = base + 10, ps[#ps].p, 2 do T.ret(x - sp * .95, yp(p) - g / 2, sp * 1.9, g) end
          local colAc = 0
          for i, q in ipairs(ps) do
            local y = yp(q.p)
            local xn = x + (desl[i] or 0) * sp * 1.12
            T.cor(q.n.lig and tm.apagado or tm.numero)
            local cod = q.x and 0xE0A9 or b.val == 1 and 0xE0A2 or b.val == 2 and 0xE0A3 or 0xE0A4
            T.simbolo(F.mus, cod, xn, y, true)
            if q.mostra then
              local perto = ps[i - 1] and ps[i - 1].mostra and q.p - ps[i - 1].p < 5
              colAc = perto and colAc + 1 or 0
              T.simbolo(F.mus, AC[q.mostra], x - sp * (1.75 + colAc * 1.05) - (desl[1] == -1 and sp or 0), y)
            end
            if b.pontos > 0 then
              local yd = (q.p - base) % 2 == 0 and y - sp / 2 or y
              for k = 1, b.pontos do gfx.circle(x + sp * (.75 + .55 * k), yd, sp * .2, 1, 1) end
            end
            if q.n.lig then
              local xa = ultimo[vi .. ":" .. q.p] or bar.x - sp
              T.cor(tm.apagado); T.arco(xa + sp * .4, x - sp * .4, y + dir * sp * .7, -dir * sp * .55, g * 1.3)
            end
            ultimo[vi .. ":" .. q.p] = x
          end
          -- haste
          if b.val >= 2 then
            T.cor(tm.numero)
            local xh = dir == 1 and x + sp * .56 or x - sp * .56
            local gp = e.grupo
            local yf
            local nv = b.val >= 32 and .7 or 0
            if dir == 1 then yf = min(yp(gp.mx) - sp * (3.4 + nv), e.run and yt + 2 * sp or 1e9) else yf = max(yp(gp.mn) + sp * (3.4 + nv), e.run and yt + 2 * sp or -1e9) end
            e.xh, e.yf = xh, yf
            local yi = dir == 1 and yp(ps[1].p) - sp * .15 or yp(ps[#ps].p) + sp * .15
            T.ret(xh - g * .5, min(yi, yf), max(g, sp * .13), abs(yf - yi))
            if e.run and #e.run == 1 then
              local cod = b.val >= 32 and 0xE244 or b.val >= 16 and 0xE242 or 0xE240
              T.simbolo(F.mus, dir == 1 and cod or cod + 1, xh - g * .5, yf)
            end
          end
        end
      end
      T.cor(tm.numero)
      local feito = {}
      for _, e in ipairs(evs) do
        if e.run and #e.run > 1 and not feito[e.run] and e.yf then
          feito[e.run] = true
          D.feixes(e.run, function(q) return q.xh end, e.yf + e.dir * sp * .2, e.dir * sp * .75, sp * .5)
        end
      end
      for _, q in ipairs(D.quialteras(corr)) do
        local d, y = 1, nil
        for _, c2 in ipairs(q) do
          local e = c2.ev
          if e.yf then d = e.dir; if d == 1 then y = min(y or 1e9, e.yf) else y = max(y or -1e9, e.yf) end end
        end
        T.cor(tm.apagado)
        T.centro(F.rot, tostring(q.tn), (q[1].x + q[#q].x) / 2, (y or yt - sp) - d * sp * 1.0)
      end
      if not L.tem_tab and bl.faixa.texto then
        for _, e in ipairs(evs) do
          local b = e.b
          if b.acorde or b.texto then
            local x = max(e.x - S * .3, fim_texto + S * .3)
            if b.acorde then T.cor(tm.realce); T.txt(F.sec, b.acorde, x, bl.faixa.texto); x = x + T.medida(F.sec, b.acorde) + S * .3 end
            if b.texto then T.cor(tm.apagado); T.txt(F.rot, b.texto, x, bl.faixa.texto + S * .15); x = x + T.medida(F.rot, b.texto) end
            fim_texto = x
          end
        end
      end
    end
  end
end

return P
