-- reavura.lua: lê os símbolos musicais direto do Reavura.otf que vem com o REAPER. Lógica pura (não usa reaper.* nem gfx.*).
-- No Mac a fonte já está disponível para o gfx. No Windows o REAPER só a carrega quando alguém abre a notação do editor MIDI,
-- e até lá gfx.setfont("Reavura") cai em Arial. Aqui os contornos (CFF, Type 2) viram faixas horizontais prontas para gfx.rect.
local U = require("util")
local R = {}
R.__index = R
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local unpack = string.unpack

---------------------------------------------------------------- estrutura do arquivo
-- INDEX do CFF: devolve função(i) -> trecho i (a partir de 0), quantidade e posição seguinte
local function indice(s, p)
  local n = unpack(">I2", s, p)
  if n == 0 then return function() end, 0, p + 2 end
  local tam = s:byte(p + 2)
  local fmt, base = ">I" .. tam, p + 3 + (n + 1) * tam - 1
  local function pos(i) return base + unpack(fmt, s, p + 3 + i * tam) end
  return function(i) if i >= 0 and i < n then return s:sub(pos(i), pos(i + 1) - 1) end end, n, pos(n)
end
-- DICT do CFF: operador -> lista de números (só inteiros: é o que os deslocamentos usam)
local function dicionario(s)
  local d, pilha, p = {}, {}, 1
  while p <= #s do
    local b = s:byte(p); p = p + 1
    if b <= 21 then
      if b == 12 then b = 1200 + s:byte(p); p = p + 1 end
      d[b] = pilha; pilha = {}
    elseif b == 28 then pilha[#pilha + 1] = unpack(">i2", s, p); p = p + 2
    elseif b == 29 then pilha[#pilha + 1] = unpack(">i4", s, p); p = p + 4
    elseif b == 30 then repeat local c = s:byte(p); p = p + 1 until c & 15 == 15 or c >> 4 == 15; pilha[#pilha + 1] = 0
    elseif b <= 246 then pilha[#pilha + 1] = b - 139
    elseif b <= 250 then pilha[#pilha + 1] = (b - 247) * 256 + s:byte(p) + 108; p = p + 1
    else pilha[#pilha + 1] = -(b - 251) * 256 - s:byte(p) - 108; p = p + 1 end
  end
  return d
end
-- cmap formato 4 (Unicode básico, onde ficam os símbolos): código -> número do símbolo
local function mapa(s, p)
  for i = 0, unpack(">I2", s, p + 2) - 1 do
    local plat, _, desl = unpack(">I2I2I4", s, p + 4 + i * 8)
    local q = p + desl
    if (plat == 3 or plat == 0) and unpack(">I2", s, q) == 4 then
      local seg = unpack(">I2", s, q + 6)
      return function(cod)
        for k = 0, seg - 2, 2 do
          if cod <= unpack(">I2", s, q + 14 + k) then
            local ini = unpack(">I2", s, q + 16 + seg + k)
            if cod < ini then return 0 end
            local delta, pr = unpack(">I2", s, q + 16 + seg * 2 + k), q + 16 + seg * 3 + k
            local rng = unpack(">I2", s, pr)
            if rng == 0 then return (cod + delta) & 0xFFFF end
            local g = unpack(">I2", s, pr + rng + (cod - ini) * 2)
            return g == 0 and 0 or (g + delta) & 0xFFFF
          end
        end
        return 0
      end
    end
  end
end

function R.le(s)
  if s:sub(1, 4) ~= "OTTO" then return nil end
  local tab = {}
  for i = 0, unpack(">I2", s, 5) - 1 do
    local nome, _, desl = unpack(">c4I4I4", s, 13 + i * 16); tab[nome] = desl + 1
  end
  local o = setmetatable({ s = s, cache = {}, n = 0 }, R)
  o.gid = mapa(s, tab.cmap)
  local upem = unpack(">I2", s, tab.head + 18)
  -- o tamanho pedido ao gfx é a altura da célula (subida + descida), não o quadratim
  o.celula = (unpack(">I2", s, tab["OS/2"] + 74) + unpack(">I2", s, tab["OS/2"] + 76)) / upem
  o.upem, o.hmtx, o.nh = upem, tab.hmtx, unpack(">I2", s, tab.hhea + 34)
  local c = tab["CFF "]
  local _, _, p = indice(s, c + s:byte(c + 2))
  local topo, _, p2 = indice(s, p)
  local _, _, p3 = indice(s, p2)
  o.gsubr, o.ng = indice(s, p3)
  local d = dicionario(topo(0))
  o.simbolos = indice(s, c + d[17][1])
  local tam, desl = d[18][1], d[18][2]
  local priv = dicionario(s:sub(c + desl, c + desl + tam - 1))
  o.subr, o.nl = function() end, 0
  if priv[19] then o.subr, o.nl = indice(s, c + desl + priv[19][1]) end
  return o
end
-- Abre a fonte; nil se não existir ou não for o que se espera (o desenho segue sem ela)
function R.abre(cam)
  if not U.existe(cam) then return nil end
  local ok, o = pcall(function() local f = R.le(U.le_arquivo(cam)); return f and #f:contorno(0xE084) > 0 and f end)
  return ok and o or nil
end

function R:largura(cod) local g = min(self.gid(cod), self.nh - 1); return unpack(">I2", self.s, self.hmtx + g * 4) / self.upem end

---------------------------------------------------------------- contorno: lista de segmentos { x0, y0, x1, y1 } em unidades da fonte
local PASSOS = 10 -- segmentos por curva
function R:contorno(cod)
  local seg, pilha, x, y, ix, iy, dicas, fim = {}, {}, 0, 0, 0, 0, 0, false
  local function reta(nx, ny) if nx ~= x or ny ~= y then seg[#seg + 1] = { x, y, nx, ny } end x, y = nx, ny end
  local function fecha() local ux, uy = x, y; reta(ix, iy); x, y = ux, uy end -- o próximo contorno parte do último ponto, não do começo deste
  local function move(dx, dy) fecha(); x, y = x + dx, y + dy; ix, iy = x, y end
  local function curva(a, b, c, d, e, f)
    local x0, y0 = x, y
    local x1, y1 = x0 + a, y0 + b
    local x2, y2 = x1 + c, y1 + d
    local x3, y3 = x2 + e, y2 + f
    for i = 1, PASSOS do
      local t = i / PASSOS; local u = 1 - t
      local k0, k1, k2, k3 = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
      reta(k0 * x0 + k1 * x1 + k2 * x2 + k3 * x3, k0 * y0 + k1 * y1 + k2 * y2 + k3 * y3)
    end
  end
  local function vies(n) return n < 1240 and 107 or n < 33900 and 1131 or 32768 end
  local function alterna(v, horiz) -- hvcurveto e vhcurveto: a direção alterna a cada curva
    local i, n = 1, #v
    while i + 3 <= n do
      local ult = n - i == 4 and v[i + 4] or 0
      if horiz then curva(v[i], 0, v[i + 1], v[i + 2], ult, v[i + 3]) else curva(0, v[i], v[i + 1], v[i + 2], v[i + 3], ult) end
      horiz = not horiz; i = i + 4
    end
  end
  local function roda(s, prof)
    if prof > 10 then error("profundo") end
    local p = 1
    while p <= #s and not fim do
      local b = s:byte(p); p = p + 1
      local v = pilha
      if b >= 32 or b == 28 then
        if b == 28 then v[#v + 1] = unpack(">i2", s, p); p = p + 2
        elseif b <= 246 then v[#v + 1] = b - 139
        elseif b <= 250 then v[#v + 1] = (b - 247) * 256 + s:byte(p) + 108; p = p + 1
        elseif b <= 254 then v[#v + 1] = -(b - 251) * 256 - s:byte(p) - 108; p = p + 1
        else v[#v + 1] = unpack(">i4", s, p) / 65536; p = p + 4 end
      elseif b == 10 or b == 29 then
        local f, n = self.subr, self.nl
        if b == 29 then f, n = self.gsubr, self.ng end
        roda(f(table.remove(v) + vies(n)), prof + 1)
      elseif b == 11 then return
      else
        pilha = {}
        local n = #v
        if b == 14 then fecha(); fim = true
        elseif b == 1 or b == 3 or b == 18 or b == 23 then dicas = dicas + n // 2
        elseif b == 19 or b == 20 then dicas = dicas + n // 2; p = p + (dicas + 7) // 8
        elseif b == 21 then move(v[n - 1], v[n])
        elseif b == 22 then move(v[n], 0)
        elseif b == 4 then move(0, v[n])
        elseif b == 5 then for i = 1, n - 1, 2 do reta(x + v[i], y + v[i + 1]) end
        elseif b == 6 or b == 7 then
          local h = b == 6
          for i = 1, n do if h then reta(x + v[i], y) else reta(x, y + v[i]) end h = not h end
        elseif b == 8 or b == 24 then
          local i = 1
          while i + 5 <= n do curva(v[i], v[i + 1], v[i + 2], v[i + 3], v[i + 4], v[i + 5]); i = i + 6 end
          if b == 24 then reta(x + v[i], y + v[i + 1]) end
        elseif b == 25 then
          local i = 1
          while i + 7 <= n do reta(x + v[i], y + v[i + 1]); i = i + 2 end
          curva(v[i], v[i + 1], v[i + 2], v[i + 3], v[i + 4], v[i + 5])
        elseif b == 26 or b == 27 then
          local i, d = 1, 0
          if n % 4 == 1 then d = v[1]; i = 2 end
          while i + 3 <= n do
            if b == 26 then curva(d, v[i], v[i + 1], v[i + 2], 0, v[i + 3]) else curva(v[i], d, v[i + 1], v[i + 2], v[i + 3], 0) end
            d = 0; i = i + 4
          end
        elseif b == 30 then alterna(v, false)
        elseif b == 31 then alterna(v, true)
        else error("operador " .. b) end
      end
    end
  end
  roda(self.simbolos(self.gid(cod)), 0)
  return seg
end

---------------------------------------------------------------- pintura: faixas { x, y, largura, opacidade } em pixels; (0, 0) é a origem na linha de base
local SUB = 4 -- linhas de amostra por pixel; na horizontal a cobertura é exata
function R:faixas(cod, em)
  local ch = cod .. ":" .. em
  local r = self.cache[ch]
  if r then return r end
  if self.n > 300 then self.cache, self.n = {}, 0 end
  local ok, seg = pcall(self.contorno, self, cod)
  r = {}
  local e, y0, y1 = em / self.upem, 1e9, -1e9
  for _, q in ipairs(ok and seg or {}) do y0 = min(y0, -q[2] * e, -q[4] * e); y1 = max(y1, -q[2] * e, -q[4] * e) end
  for py = floor(y0), ceil(y1) - 1 do
    local cob, xa, xb = {}, 1e9, -1e9
    for k = 0, SUB - 1 do
      local yy = -(py + (k + .5) / SUB) / e
      local cruz = {}
      for _, q in ipairs(seg) do
        local a, b = q[2], q[4]
        if (a <= yy and b > yy) or (b <= yy and a > yy) then cruz[#cruz + 1] = { (q[1] + (yy - a) / (b - a) * (q[3] - q[1])) * e, a < b and 1 or -1 } end
      end
      table.sort(cruz, function(a, b) return a[1] < b[1] end)
      local volta = 0
      for i = 1, #cruz - 1 do
        volta = volta + cruz[i][2]
        local a, b = cruz[i][1], cruz[i + 1][1]
        if volta ~= 0 and b > a then
          xa, xb = min(xa, floor(a)), max(xb, ceil(b) - 1)
          for px = floor(a), ceil(b) - 1 do cob[px] = (cob[px] or 0) + (min(b, px + 1) - max(a, px)) / SUB end
        end
      end
    end
    local px = xa
    while px <= xb do
      local c, ini = floor(min(1, cob[px] or 0) * 32 + .5), px
      repeat px = px + 1 until px > xb or floor(min(1, cob[px] or 0) * 32 + .5) ~= c
      if c > 0 then r[#r + 1] = { ini, py, px - ini, c / 32 } end
    end
  end
  self.cache[ch] = r; self.n = self.n + 1
  return r
end

return R
