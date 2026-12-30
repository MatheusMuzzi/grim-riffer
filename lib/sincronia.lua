-- sincronia.lua: converte tempo do projeto <-> posição na tab, usando sempre o mapa de tempo do REAPER.
-- `mapa` é a única porta para o REAPER (ou para um mapa de mentira nos testes):
--   mapa.compasso(t) -> m (0..), tempo, tempos no compasso, denominador
--   mapa.tempo(m, tempo) -> segundos ; mapa.info(m) -> num, den ; mapa.qn(t) -> semínimas ; mapa.t_qn(qn) -> segundos
--
-- Âncoras: "compasso X da tab = compasso Y do projeto". cfg.ancoras = { {c=, vez=, m=, b=} }
--   c = compasso escrito na tab, vez = passagem (repetições), m = compasso do projeto (0..), b = tempo dentro dele.
--   Entre duas âncoras: as semínimas da tab são distribuídas em proporção no trecho do projeto. Se o trecho tem o
--   mesmo número de compassos dos dois lados, casa compasso a compasso (mais preciso quando só a fórmula difere).
--   Antes da primeira e depois da última: 1 para 1.
local M = require("modelo")
local S = {}
S.__index = S

function S.nova(mus, seq, cfg, mapa)
  local o = setmetatable({ mus = mus, seq = seq, cfg = cfg, mapa = mapa }, S)
  o.acum = { [1] = 0 } -- semínimas acumuladas na tab
  o.indice = {}
  for k, s in ipairs(seq) do
    o.acum[k + 1] = o.acum[k] + M.ticks_compasso(mus.compassos[s.c]) / M.PPQ
    o.indice[s.c .. ":" .. s.vez] = k
  end
  o:atualiza()
  return o
end

-- Relê o mapa de tempo: chamar quando o projeto mudar.
function S:atualiza()
  local l = {}
  for _, a in ipairs(self.cfg.ancoras or {}) do
    local k = self.indice[a.c .. ":" .. (a.vez or 1)] or self.indice[a.c .. ":1"]
    if k then l[#l + 1] = { k = k, m = a.m, b = a.b or 0, qt = self.acum[k], qp = self.mapa.qn(self.mapa.tempo(a.m, a.b or 0)), orig = a } end
  end
  table.sort(l, function(x, y) return x.k < y.k end)
  self.ignoradas = {}
  local r = {}
  for _, a in ipairs(l) do
    local u = r[#r]
    if u and (a.k == u.k or a.qp <= u.qp + 1e-6) then self.ignoradas[#self.ignoradas + 1] = a else r[#r + 1] = a end
  end
  if #r == 0 then r[1] = { k = 1, m = 0, b = 0, qt = 0, qp = self.mapa.qn(self.mapa.tempo(0, 0)) } end
  self.anc = r
  for i, a in ipairs(r) do
    local p = r[i + 1]
    a.barra = self.cfg.modo ~= "corrido" and a.b == 0
    if p then
      a.fator = (p.qt - a.qt) / (p.qp - a.qp)
      a.igual = a.barra and p.b == 0 and p.k - a.k == p.m - a.m
    end
  end
end

-- semínima da tab -> k, ticks, fração
function S:_acha(q)
  local n = #self.seq
  if q < 0 then local k = math.floor(q / 4); return k + 1, (q - k * 4) * M.PPQ, q / 4 - k end
  if q >= self.acum[n + 1] - 1e-9 then return n + 1, (q - self.acum[n + 1]) * M.PPQ, 0 end
  local a, b = 1, n
  while a < b do local m = (a + b + 1) // 2; if self.acum[m] <= q + 1e-9 then a = m else b = m - 1 end end
  local d = math.max(0, q - self.acum[a])
  return a, d * M.PPQ, d / (self.acum[a + 1] - self.acum[a])
end

function S:_por_compasso(a, t)
  local m, beat, cml, den = self.mapa.compasso(t)
  local k = m - a.m + a.k
  local fr = cml > 0 and math.max(0, beat / cml) or 0
  local s = self.seq[k]
  local tam = s and M.ticks_compasso(self.mus.compassos[s.c]) or M.PPQ * 4 * cml / den
  return k, fr * tam, fr
end

-- Tempo do projeto -> k (posição na sequência; pode ser < 1 ou > n), ticks dentro do compasso da tab, fração 0..1
function S:posicao(t)
  t = t - (self.cfg.ajuste_ms or 0) / 1000
  local anc = self.anc
  local q = self.mapa.qn(t)
  local i = 1
  while anc[i + 1] and anc[i + 1].qp <= q + 1e-6 do i = i + 1 end
  local a, p = anc[i], anc[i + 1]
  if p and q >= a.qp - 1e-6 then
    if a.igual then return self:_por_compasso(a, t) end
    return self:_acha(a.qt + math.max(0, q - a.qp) * a.fator)
  end
  if a.barra then return self:_por_compasso(a, t) end
  return self:_acha(a.qt + q - a.qp)
end

-- Posição na tab -> tempo do projeto
function S:tempo(k, ticks)
  ticks = ticks or 0
  local anc, mapa, n = self.anc, self.mapa, #self.seq
  local aj = (self.cfg.ajuste_ms or 0) / 1000
  local i = 1
  while anc[i + 1] and anc[i + 1].k <= k do i = i + 1 end
  local a, p = anc[i], anc[i + 1]
  local dentro = p and k >= a.k
  if (dentro and a.igual) or (not dentro and a.barra) then
    local m = a.m + k - a.k
    local s = self.seq[k]
    local num = mapa.info(m)
    local tam = s and M.ticks_compasso(self.mus.compassos[s.c]) or M.PPQ * 4
    return mapa.tempo(m, ticks / tam * num) + aj
  end
  local q = (k > n and self.acum[n + 1] + (k - n - 1) * 4 or k < 1 and (k - 1) * 4 or self.acum[k]) + ticks / M.PPQ
  if dentro then return mapa.t_qn(a.qp + (q - a.qt) / a.fator) + aj end
  return mapa.t_qn(a.qp + q - a.qt) + aj
end

-- Tempo do projeto em que a tab acaba
function S:fim() return self:tempo(#self.seq, M.ticks_compasso(self.mus.compassos[self.seq[#self.seq].c])) end

-- Compassos em que a fórmula da tab não bate com a do projeto: { [k] = {tab, projeto} }, total, primeiro
-- e trechos esticados entre âncoras: { {k0, k1, ct = compassos da tab, cp = compassos do projeto, fator} }
function S:divergencias()
  local r, n, prim, trechos = {}, 0, nil, {}
  local anc = self.anc
  for i, a in ipairs(anc) do
    local p = anc[i + 1]
    if p and not a.igual and (math.abs(a.fator - 1) > 1e-3 or p.k - a.k ~= p.m - a.m) then
      trechos[#trechos + 1] = { k0 = a.k, k1 = p.k - 1, ct = p.k - a.k, cp = p.m - a.m, fator = a.fator }
    end
  end
  if self.mus.sem_ritmo then return r, 0, nil, trechos end
  for k, s in ipairs(self.seq) do
    local i = 1
    while anc[i + 1] and anc[i + 1].k <= k do i = i + 1 end
    local a = anc[i]
    local barra = (anc[i + 1] and k >= a.k) and a.igual or (not (anc[i + 1] and k >= a.k) and a.barra)
    if barra then
      local c = self.mus.compassos[s.c]
      local m = a.m + k - a.k
      if m >= 0 then
        local num, den = self.mapa.info(m)
        if num ~= c.num or den ~= c.den then
          r[k] = { c.num .. "/" .. c.den, num .. "/" .. den }
          n = n + 1; prim = prim or k
        end
      end
    end
  end
  return r, n, prim, trechos
end

---------------------------------------------------------------- edição das âncoras
-- Põe (ou troca) a âncora do compasso k. Devolve mensagem de erro se ela cruzar com outra.
function S:ancora(k, m, b)
  local s = self.seq[k]
  if not s then return "Clique num compasso da tab." end
  local q = self.mapa.qn(self.mapa.tempo(m, b or 0))
  local novas = {}
  for _, a in ipairs(self.cfg.ancoras or {}) do
    local ka = self.indice[a.c .. ":" .. (a.vez or 1)]
    if ka and ka ~= k then
      local qa = self.mapa.qn(self.mapa.tempo(a.m, a.b or 0))
      if (ka < k) ~= (qa < q - 1e-6) or math.abs(qa - q) < 1e-6 then
        return ("Essa âncora cruza com a do compasso %d da tab (compasso %d do projeto). Apague aquela primeiro."):format(a.c, a.m + 1)
      end
      novas[#novas + 1] = a
    end
  end
  novas[#novas + 1] = { c = s.c, vez = s.vez, m = m, b = b or 0 }
  table.sort(novas, function(x, y) return (self.indice[x.c .. ":" .. x.vez] or 0) < (self.indice[y.c .. ":" .. y.vez] or 0) end)
  self.cfg.ancoras = novas
  self:atualiza()
end

function S:apaga_ancora(k)
  local novas = {}
  for _, a in ipairs(self.cfg.ancoras or {}) do
    if self.indice[a.c .. ":" .. (a.vez or 1)] ~= k then novas[#novas + 1] = a end
  end
  self.cfg.ancoras = novas
  self:atualiza()
end
function S:ancora_em(k) for _, a in ipairs(self.anc) do if a.k == k and a.orig then return a end end end

return S
