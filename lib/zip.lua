-- zip.lua: abre um arquivo de dentro de um .zip (o .gp do Guitar Pro 7/8 é um zip). Lógica pura:
-- descompacta aqui mesmo, sem chamar programa externo, então não há problema com caminhos estranhos.
local U = require("util")
local Z = {}

local BASE_C, EXTRA_C, BASE_D, EXTRA_D = {}, {}, {}, {}
do
  local b = 3
  for i = 0, 27 do EXTRA_C[i] = i < 8 and 0 or (i - 4) // 4; BASE_C[i] = b; b = b + (1 << EXTRA_C[i]) end
  BASE_C[28], EXTRA_C[28] = 258, 0
  b = 1
  for i = 0, 29 do EXTRA_D[i] = i < 4 and 0 or (i - 2) // 2; BASE_D[i] = b; b = b + (1 << EXTRA_D[i]) end
end
local ORDEM = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

-- Tabela direta: índice = próximos `max` bits; valor = símbolo<<4 | tamanho
local function huffman(tam, n)
  local cont, max = {}, 0
  for i = 0, 15 do cont[i] = 0 end
  for i = 0, n - 1 do local l = tam[i] or 0; cont[l] = cont[l] + 1; if l > max then max = l end end
  if max == 0 then return { [0] = 0 }, 1 end
  cont[0] = 0
  local cod, prox = 0, {}
  for l = 1, 15 do cod = (cod + cont[l - 1]) << 1; prox[l] = cod end
  local t, total = {}, 1 << max
  for i = 0, total - 1 do t[i] = 0 end
  for i = 0, n - 1 do
    local l = tam[i] or 0
    if l > 0 then
      local c = prox[l]; prox[l] = c + 1
      local inv = 0
      for _ = 1, l do inv = inv << 1 | c & 1; c = c >> 1 end
      local passo, v = 1 << l, i << 4 | l
      for j = inv, total - 1, passo do t[j] = v end
    end
  end
  return t, max
end

local fixoL, fixoD, fixoLm, fixoDm
function Z.infla(s, p, esperado)
  local fim = #s
  local acc, nb = 0, 0
  local byte = string.byte
  local partes, buf, n = {}, {}, 0
  local function mais() -- garante pelo menos 32 bits no acumulador (zeros depois do fim)
    while nb <= 48 do
      if p > fim + 16 then U.falha("Arquivo .gp compactado está cortado ou corrompido.") end
      acc = acc | (byte(s, p) or 0) << nb; p = p + 1; nb = nb + 8
    end
  end
  local function bits(k)
    if nb < k then mais() end
    local v = acc & ((1 << k) - 1); acc = acc >> k; nb = nb - k
    return v
  end
  local function descarrega(tudo)
    local ate = tudo and n or n - 32768
    local i = 1
    while i <= ate do
      local j = math.min(ate, i + 4095)
      partes[#partes + 1] = string.char(table.unpack(buf, i, j)); i = j + 1
    end
    if not tudo then table.move(buf, ate + 1, n, 1); n = n - ate end
  end
  repeat
    local ultimo, tipo = bits(1), bits(2)
    if tipo == 0 then
      local sobra = nb % 8; bits(sobra)
      local len = bits(16); bits(16)
      for _ = 1, len do n = n + 1; buf[n] = bits(8); if n > 98304 then descarrega() end end
    elseif tipo == 3 then U.falha("Arquivo .gp compactado está corrompido.")
    else
      local tl, ml, td, md
      if tipo == 1 then
        if not fixoL then
          local a = {}
          for i = 0, 143 do a[i] = 8 end for i = 144, 255 do a[i] = 9 end
          for i = 256, 279 do a[i] = 7 end for i = 280, 287 do a[i] = 8 end
          fixoL, fixoLm = huffman(a, 288)
          local d = {} for i = 0, 29 do d[i] = 5 end
          fixoD, fixoDm = huffman(d, 30)
        end
        tl, ml, td, md = fixoL, fixoLm, fixoD, fixoDm
      else
        local hl, hd, hc = bits(5) + 257, bits(5) + 1, bits(4) + 4
        local a = {}
        for i = 1, hc do a[ORDEM[i]] = bits(3) end
        local tc, mc = huffman(a, 19)
        local lens, i = {}, 0
        while i < hl + hd do
          if nb < 16 then mais() end
          local v = tc[acc & ((1 << mc) - 1)]; local l = v & 15
          if l == 0 then U.falha("Arquivo .gp compactado está corrompido.") end
          acc = acc >> l; nb = nb - l; v = v >> 4
          if v < 16 then lens[i] = v; i = i + 1
          else
            local rep, val = 0, 0
            if v == 16 then rep = 3 + bits(2); val = lens[i - 1] or 0
            elseif v == 17 then rep = 3 + bits(3) else rep = 11 + bits(7) end
            for _ = 1, rep do lens[i] = val; i = i + 1 end
          end
        end
        tl, ml = huffman(lens, hl)
        local d = {}
        for j = 0, hd - 1 do d[j] = lens[hl + j] end
        td, md = huffman(d, hd)
      end
      local mkl, mkd = (1 << ml) - 1, (1 << md) - 1
      while true do
        if nb < 48 then mais() end
        local v = tl[acc & mkl]; local l = v & 15
        if l == 0 then U.falha("Arquivo .gp compactado está corrompido.") end
        acc = acc >> l; nb = nb - l; v = v >> 4
        if v < 256 then n = n + 1; buf[n] = v
        elseif v == 256 then break
        else
          v = v - 257
          if v > 28 then U.falha("Arquivo .gp compactado está corrompido.") end
          local e = EXTRA_C[v]
          local len = BASE_C[v] + (acc & ((1 << e) - 1)); acc = acc >> e; nb = nb - e
          local d = td[acc & mkd]; l = d & 15
          if l == 0 then U.falha("Arquivo .gp compactado está corrompido.") end
          acc = acc >> l; nb = nb - l; d = d >> 4
          e = EXTRA_D[d]
          local dist = BASE_D[d] + (acc & ((1 << e) - 1)); acc = acc >> e; nb = nb - e
          if dist > n then U.falha("Arquivo .gp compactado está corrompido.") end
          for i = n + 1, n + len do buf[i] = buf[i - dist] end
          n = n + len
        end
        if n > 98304 then
          descarrega()
          if #partes * 4096 > 128 * 1024 * 1024 then U.falha("Arquivo .gp grande demais.") end
        end
      end
    end
  until ultimo == 1
  descarrega(true)
  local r = table.concat(partes)
  if esperado and #r ~= esperado then U.falha("Arquivo .gp compactado está corrompido (tamanho não confere).") end
  return r
end

-- Lista { nome = {metodo, comprimido, tamanho, posicao} }
function Z.lista(s)
  local e
  for i = #s - 21, math.max(1, #s - 65600), -1 do
    if s:byte(i) == 0x50 and s:sub(i, i + 3) == "PK\5\6" then e = i break end
  end
  if not e then U.falha("Arquivo .gp inválido: não é um pacote zip completo.") end
  local total, _, pos = string.unpack("<I2I4I4", s, e + 10)
  local r, p = {}, pos + 1
  for _ = 1, total do
    if s:sub(p, p + 3) ~= "PK\1\2" then U.falha("Arquivo .gp inválido: índice do pacote corrompido.") end
    local metodo = string.unpack("<I2", s, p + 10)
    local comp, tam, nn, ne, nc = string.unpack("<I4I4I2I2I2", s, p + 20)
    local loc = string.unpack("<I4", s, p + 42)
    r[s:sub(p + 46, p + 45 + nn)] = { metodo, comp, tam, loc }
    p = p + 46 + nn + ne + nc
  end
  return r
end

function Z.extrai(s, nome)
  local e = Z.lista(s)[nome]
  if not e then return nil end
  local p = e[4] + 1
  if s:sub(p, p + 3) ~= "PK\3\4" then U.falha("Arquivo .gp inválido: conteúdo do pacote corrompido.") end
  local nn, ne = string.unpack("<I2I2", s, p + 26)
  p = p + 30 + nn + ne
  if e[1] == 0 then return s:sub(p, p + e[3] - 1) end
  if e[1] ~= 8 then U.falha("Arquivo .gp usa uma compactação não suportada.") end
  return Z.infla(s, p, e[3])
end

---------------------------------------------------------------- .gpx (Guitar Pro 6): contêiner BCFZ/BCFS
function Z.gpx(s)
  local dados
  if s:sub(1, 4) == "BCFZ" then
    local esperado = string.unpack("<I4", s, 5)
    if esperado > 128 * 1024 * 1024 then U.falha("Arquivo .gpx corrompido.") end
    local pos, bit, fim = 9, 7, #s
    local byte = string.byte
    local atual = byte(s, 9)
    local function b1()
      if not atual then return nil end
      local v = atual >> bit & 1
      bit = bit - 1
      if bit < 0 then bit = 7; pos = pos + 1; atual = byte(s, pos) end
      return v
    end
    local function b(k) local v = 0 for _ = 1, k do local x = b1(); if not x then return nil end v = v << 1 | x end return v end
    local function bi(k) local v = 0 for i = 0, k - 1 do local x = b1(); if not x then return nil end v = v | x << i end return v end
    local o, n = {}, 0
    while n < esperado do
      local f = b(1)
      if not f then break end
      if f == 1 then
        local k = b(4); if not k then break end
        local off, tam = bi(k), bi(k)
        if not off or not tam then break end
        local ini = n - off
        if ini < 0 then U.falha("Arquivo .gpx corrompido.") end
        for i = 1, math.min(off, tam) do o[n + i] = o[ini + i] end
        n = n + math.min(off, tam)
      else
        local k = bi(2); if not k then break end
        for _ = 1, k do local x = b(8); if not x then break end n = n + 1; o[n] = x end
      end
    end
    local t = {}
    for i = 1, n, 4096 do t[#t + 1] = string.char(table.unpack(o, i, math.min(n, i + 4095))) end
    dados = table.concat(t)
  else dados = s end
  if dados:sub(1, 4) ~= "BCFS" then U.falha("Este arquivo .gpx não é válido.") end
  dados = dados:sub(5)
  local SET = 0x1000
  local function int(p) return p + 4 <= #dados and string.unpack("<i4", dados, p + 1) or 0 end
  local off = SET
  while off + 3 < #dados do
    if int(off) == 2 then
      local nome = dados:sub(off + 5, off + 4 + 127):match("^[^%z]*")
      local tam, pts, i, partes = int(off + 0x8C), off + 0x94, 0, {}
      while true do
        local set = int(pts + 4 * i); i = i + 1
        if set == 0 or i > 100000 then break end
        off = set * SET
        partes[#partes + 1] = dados:sub(off + 1, off + SET)
      end
      if nome == "score.gpif" then return table.concat(partes):sub(1, tam) end
    end
    off = off + SET
  end
  U.falha("Não achei a partitura dentro do arquivo .gpx.")
end

return Z
