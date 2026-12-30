-- gp345.lua: leitor de Guitar Pro 3, 4 e 5 (.gp3 .gp4 .gp5). Lógica pura.
-- Baseado na descrição pública do formato (documentação do PyGuitarPro e do DGuitar).
local U = require("util")
local M = require("modelo")
local G = {}

local function txt_i(r) -- int com o tamanho, seguido de texto
  local n = r:i32(); if n < 0 or n > 1e6 then U.falha("Texto com tamanho inválido (arquivo corrompido?).") end
  return U.para_utf8(r:bytes(n))
end
local function txt_ib(r) -- int (tamanho+1), byte tamanho, texto
  local total = r:i32()
  if total <= 0 then return "" end
  if total > 1e6 then U.falha("Texto com tamanho inválido (arquivo corrompido?).") end
  local n = r:u8()
  local s = r:bytes(total - 1)
  return U.para_utf8(s:sub(1, n))
end
local function txt_b(r, fixo) -- byte tamanho, campo de largura fixa
  local n = r:u8(); local s = r:bytes(fixo)
  return U.para_utf8(s:sub(1, math.min(n, fixo)):gsub("%z.*", ""))
end

local ALVOS = { "Coda", "DoubleCoda", "Segno", "SegnoSegno", "Fine" }
local SALTOS = { "DaCapo", "DaCapoAlCoda", "DaCapoAlDoubleCoda", "DaCapoAlFine", "DaSegno", "DaSegnoAlCoda",
  "DaSegnoAlDoubleCoda", "DaSegnoAlFine", "DaSegnoSegno", "DaSegnoSegnoAlCoda", "DaSegnoSegnoAlDoubleCoda",
  "DaSegnoSegnoAlFine", "DaCoda", "DaDoubleCoda" }

local DURACAO = { [-2]=1, [-1]=2, [0]=4, [1]=8, [2]=16, [3]=32, [4]=64, [5]=128 }

local function le_bend(r)
  local b = { tipo = r:i8(), valor = r:i32(), pontos = {} }
  local n = r:i32()
  if n < 0 or n > 512 then U.falha("Bend inválido (arquivo corrompido?).") end
  for i = 1, n do b.pontos[i] = { r:i32() / 60, r:i32() / 100 }; r:pula(1) end -- posição 0..1, altura em tons
  if #b.pontos == 0 then return nil end
  return b
end

local function le_acorde(r, v)
  local nome
  if v >= 500 then
    r:pula(17); nome = txt_b(r, 21); r:pula(4); r:pula(4 + 28 + 1 + 5 + 26)
  elseif r:u8() ~= 0 then
    if v >= 400 then r:pula(16); nome = txt_b(r, 21); r:pula(4); r:pula(4 + 28 + 1 + 5 + 26)
    else r:pula(25); nome = txt_b(r, 34); r:pula(4 + 24 + 36) end
  else
    nome = txt_ib(r)
    local casa = r:i32()
    if casa ~= 0 then r:pula(4 * (v >= 406 and 7 or 6)) end
  end
  return nome
end

local function le_efeitos_tempo(r, v, b)
  local f1 = r:u8()
  local f2 = v >= 400 and r:u8() or 0
  if f1 & 0x10 ~= 0 then b.fade = true end
  if f1 & 0x02 ~= 0 or (v < 400 and f1 & 0x01 ~= 0) then b.vib = true end
  if v < 400 then
    if f1 & 0x04 ~= 0 then b.harm = "natural" end
    if f1 & 0x08 ~= 0 then b.harm = "artificial" end
  end
  if f2 & 0x01 ~= 0 then b.rasgueado = true end
  if f1 & 0x20 ~= 0 then
    local x = r:u8()
    if x == 1 then b.tap = true elseif x == 2 then b.slap = true elseif x == 3 then b.pop = true end
    if v < 400 then
      local queda = r:i32()
      if x == 0 then b.alavanca = { { 0, 0 }, { .5, -math.abs(queda) / 100 }, { 1, 0 } } end
    end
  end
  if f2 & 0x04 ~= 0 then local w = le_bend(r); if w then b.alavanca = w.pontos end end
  if f1 & 0x40 ~= 0 then
    local a, c = r:u8(), r:u8()
    -- GP3/4: primeiro para baixo, depois para cima; GP5 inverte
    local baixo, cima = a, c
    if v >= 500 then baixo, cima = c, a end
    if baixo > 0 then b.batida = "baixo" elseif cima > 0 then b.batida = "cima" end
  end
  if f2 & 0x02 ~= 0 then
    local d = r:i8()
    if d == 1 then b.palheta = "cima" elseif d == 2 then b.palheta = "baixo" end
  end
end

local function le_mesa(r, v) -- mudança de mesa; só interessa o andamento
  r:pula(1)
  if v >= 500 then r:pula(16) end
  local q = {}
  for i = 1, 6 do q[i] = r:i8() end
  if v >= 500 then txt_ib(r) end
  local bpm = r:i32()
  for i = 1, 6 do if q[i] >= 0 then r:pula(1) end end
  if bpm >= 0 then
    r:pula(1)
    if v >= 510 then r:pula(1) end
  end
  if v >= 400 then r:pula(1) end
  if v >= 500 then r:pula(1) end
  if v >= 510 then txt_ib(r); txt_ib(r) end
  if bpm > 0 and bpm < 1000 then return bpm end
end

local function le_efeitos_nota(r, v, n)
  local f1 = r:u8()
  local f2 = v >= 400 and r:u8() or 0
  if f1 & 0x01 ~= 0 then n.bend = le_bend(r) end
  if f1 & 0x10 ~= 0 then
    local g = { casa = r:i8() }
    r:pula(1)
    local tr = r:u8()
    r:pula(1)
    if v >= 500 then local gf = r:u8(); if gf & 1 ~= 0 then g.morta = true end; if gf & 2 ~= 0 then g.no_tempo = true end end
    if tr == 1 then g.slide = true elseif tr == 2 then g.bend = true elseif tr == 3 then g.hopo = true end
    n.grace = g
  end
  if f2 & 0x04 ~= 0 then local t = r:u8(); n.trem = t >= 1 and t <= 3 and t or 1 end
  if f2 & 0x08 ~= 0 then
    if v >= 500 then n.slide = r:u8()
    else
      local s = r:i8()
      n.slide = ({ [1]=1, [2]=2, [3]=4, [4]=8, [-1]=16, [-2]=32 })[s]
    end
  elseif v < 400 and f1 & 0x04 ~= 0 then n.slide = 1 end
  if f2 & 0x10 ~= 0 then
    if v >= 500 then
      local t = r:u8()
      if t == 1 then n.harm = "natural"
      elseif t == 2 then n.harm = "artificial"; r:pula(3)
      elseif t == 3 then n.harm = "tap"; n.harm_casa = r:u8()
      elseif t == 4 then n.harm = "pinch"
      elseif t == 5 then n.harm = "semi" end
    else
      local t = r:i8()
      n.harm = ({ [1]="natural", [3]="tap", [4]="pinch", [5]="semi", [15]="artificial", [17]="artificial", [22]="artificial" })[t]
    end
  end
  if f2 & 0x20 ~= 0 then n.trinado = r:i8(); r:pula(1) end
  if f1 & 0x08 ~= 0 then n.letring = true end
  if f1 & 0x02 ~= 0 then n.hopo = true end
  if f2 & 0x40 ~= 0 then n.vib = true end
  if f2 & 0x02 ~= 0 then n.pm = true end
  if f2 & 0x01 ~= 0 then n.stac = true end
end

local function le_nota(r, v, corda)
  local f = r:u8()
  local n = { corda = corda }
  if f & 0x02 ~= 0 then n.acento = 2 elseif f & 0x40 ~= 0 then n.acento = 1 end
  if f & 0x04 ~= 0 then n.fantasma = true end
  if f & 0x20 ~= 0 then
    local t = r:u8()
    if t == 2 then n.lig = true elseif t == 3 then n.morta = true end
  end
  if f & 0x01 ~= 0 and v < 500 then r:pula(2) end
  if f & 0x10 ~= 0 then r:pula(1) end
  if f & 0x20 ~= 0 then n.casa = math.max(0, r:i8()) end
  if f & 0x80 ~= 0 then r:pula(2) end
  if v >= 500 then
    if f & 0x01 ~= 0 then r:pula(8) end
    r:pula(1)
  end
  if f & 0x08 ~= 0 then le_efeitos_nota(r, v, n) end
  return n
end

local function le_tempo(r, v, pista, mus, compasso, ini)
  local f = r:u8()
  local b = { ini = ini, notas = {}, pontos = f & 0x01 }
  local vazio
  if f & 0x40 ~= 0 then vazio = r:u8() & 0x02 == 0; b.pausa = true end
  local d = r:i8()
  b.val = DURACAO[d] or U.falha("Figura de ritmo desconhecida no compasso " .. compasso .. " (arquivo corrompido?).")
  if f & 0x20 ~= 0 then
    local tn = r:i32()
    local td = M.divisor_quialtera(tn)
    if td then b.tn, b.td = tn, td end
  end
  if f & 0x02 ~= 0 then b.acorde = le_acorde(r, v); if b.acorde == "" then b.acorde = nil end end
  if f & 0x04 ~= 0 then b.texto = txt_ib(r); if b.texto == "" then b.texto = nil end end
  if f & 0x08 ~= 0 then le_efeitos_tempo(r, v, b) end
  if f & 0x10 ~= 0 then
    local bpm = le_mesa(r, v)
    if bpm then mus._tempos[#mus._tempos + 1] = { compasso = compasso, ticks = ini, bpm = bpm } end
  end
  local cordas = r:u8()
  for i = 6, 0, -1 do
    if cordas & (1 << i) ~= 0 then
      local corda = 7 - i
      local n = le_nota(r, v, corda)
      if corda <= #pista.cordas then
        if b.harm and not n.harm then n.harm = b.harm end
        b.notas[#b.notas + 1] = n
      end
    end
  end
  if v >= 500 then
    r:pula(1)
    if r:u8() & 0x08 ~= 0 then r:pula(1) end
  end
  b.dur = M.dur_ticks(b.val, b.pontos, b.tn, b.td)
  if #b.notas > 0 then b.pausa = nil else b.pausa = true end
  if vazio and #b.notas == 0 then b.dur = 0; b.vazio = true end
  return b
end

local function le_compasso(r, v, pista, mus, i)
  local vozes = {}
  for vz = 1, v >= 500 and 2 or 1 do
    local n = r:i32()
    if n < 0 or n > 512 then U.falha(("Compasso %d da pista “%s” tem %d tempos: arquivo corrompido ou variação de formato não suportada."):format(i, pista.nome, n)) end
    local voz, t = {}, 0
    for _ = 1, n do
      local b = le_tempo(r, v, pista, mus, i, t)
      if not b.vazio then voz[#voz + 1] = b; t = t + b.dur end
    end
    vozes[vz] = voz
  end
  -- segunda voz só de pausas não interessa
  if vozes[2] then
    local som = false
    for _, b in ipairs(vozes[2]) do if not b.pausa then som = true end end
    if not som then vozes[2] = nil end
  end
  -- voz com uma única semibreve de pausa em compasso que não é 4/4 = pausa de compasso inteiro
  for _, voz in ipairs(vozes) do
    local tam = M.ticks_compasso(mus.compassos[i])
    if #voz == 1 and voz[1].pausa then voz[1].inteira = true; voz[1].dur = tam end
  end
  return { vozes = vozes }
end

function G.versao(s)
  local n = s:byte(1) or 0
  local t = s:sub(2, 1 + math.min(n, 30))
  if not t:find("^FICHIER GUITAR") then return nil end
  local a, b = t:match("[vL](%d)%.(%d%d)")
  if not a then return nil, t end
  return tonumber(a) * 100 + tonumber(b), t
end

function G.le(s)
  local v, rotulo = G.versao(s)
  if not v then U.falha("Este arquivo não é um Guitar Pro 3, 4 ou 5 válido" .. (rotulo and (" (" .. rotulo .. ")") or "") .. ".") end
  if v < 300 or v > 510 then U.falha("Versão de Guitar Pro não suportada: " .. rotulo .. ".\nAbra no Guitar Pro e salve como .gp5 ou .gp.") end
  local r = U.leitor(s, 32)
  local mus = M.nova("Guitar Pro " .. ("%.2f"):format(v / 100))
  mus._tempos = {}
  mus.titulo = txt_ib(r); mus.subtitulo = txt_ib(r); mus.artista = txt_ib(r); mus.album = txt_ib(r)
  txt_ib(r); if v >= 500 then txt_ib(r) end
  txt_ib(r); mus.transcritor = txt_ib(r); txt_ib(r)
  local avisos = r:i32(); if avisos < 0 or avisos > 10000 then U.falha("Cabeçalho inválido (arquivo corrompido?).") end
  for _ = 1, avisos do txt_ib(r) end
  if v < 500 then mus.swing = r:u8() ~= 0 end
  if v >= 400 then
    local letra = { pista = r:i32(), linhas = {} }
    for i = 1, 5 do letra.linhas[i] = { compasso = r:i32(), texto = txt_i(r) } end
    for _, l in ipairs(letra.linhas) do if l.texto:find("%S") then mus.letra = letra end end
  end
  if v >= 510 then r:pula(19) end
  if v >= 500 then r:pula(30); for _ = 1, 10 do txt_ib(r) end; txt_ib(r) end
  mus.tempo = r:i32()
  if mus.tempo <= 0 or mus.tempo > 1000 then mus.tempo = 120 end
  if v >= 510 then r:pula(1) end
  local tom = r:i8(); r:pula(3)
  if v >= 400 then r:pula(1) end
  local canais = {}
  for i = 1, 64 do canais[i] = r:i32(); r:pula(8) end
  local marcas = {}
  if v >= 500 then
    for i = 1, 5 do marcas[i] = { "alvos", ALVOS[i], r:i16() } end
    for i = 1, 14 do marcas[#marcas + 1] = { "saltos", SALTOS[i], r:i16() } end
    r:pula(4)
  end
  local nc, np = r:i32(), r:i32()
  if nc < 1 or nc > 5000 or np < 1 or np > 256 then U.falha("Número de compassos ou pistas inválido (arquivo corrompido?).") end

  local num, den, alt_usadas = 4, 4, 0
  local modo_menor = false
  if tom < -7 or tom > 7 then tom = 0 end
  for i = 1, nc do
    if v >= 500 and i > 1 then r:pula(1) end
    local f = r:u8()
    local c = {}
    if f & 0x01 ~= 0 then num = r:u8() end
    if f & 0x02 ~= 0 then den = r:u8() end
    if num < 1 or num > 64 or not (den == 1 or den == 2 or den == 4 or den == 8 or den == 16 or den == 32) then
      U.falha(("Fórmula de compasso inválida (%d/%d) no compasso %d: arquivo corrompido?"):format(num, den, i))
    end
    c.num, c.den = num, den
    c.rep_ini = f & 0x04 ~= 0 or nil
    if c.rep_ini then alt_usadas = 0 end
    if f & 0x08 ~= 0 then c.rep_fim = r:u8() + (v >= 500 and 0 or 1); if c.rep_fim < 2 then c.rep_fim = 2 end end
    if f & 0x10 ~= 0 and v < 500 then
      local x = math.min(r:u8(), 8)
      c.alt = ((1 << x) - 1) & ~alt_usadas; alt_usadas = alt_usadas | c.alt
    end
    if f & 0x20 ~= 0 then c.secao = txt_ib(r); r:pula(4) end
    if f & 0x40 ~= 0 then tom = r:i8(); modo_menor = r:u8() ~= 0 end
    if v >= 500 then
      if f & 0x03 ~= 0 then r:pula(4) end
      local a = r:u8(); if a ~= 0 then c.alt = a end
      local sw = r:u8(); if sw ~= 0 then c.swing = sw end
    end
    c.tom, c.menor = U.limita(tom, -7, 7), modo_menor
    c.barra_dupla = f & 0x80 ~= 0 or nil
    if c.secao == "" then c.secao = nil end
    mus.compassos[i] = c
  end
  for _, m in ipairs(marcas) do
    local c = mus.compassos[m[3]]
    if c then c[m[1]] = c[m[1]] or {}; table.insert(c[m[1]], m[2]) end
  end

  for i = 1, np do
    local f = 0
    if v >= 500 and (i == 1 or v == 500) then f = r:u8() end
    f = f | r:u8()
    local p = { compassos = {}, cordas = {} }
    p.nome = U.apara(txt_b(r, 40)); if p.nome == "" then p.nome = "Pista " .. i end
    local ncordas = r:i32()
    if ncordas < 1 or ncordas > 7 then U.falha(("Pista %d com %d cordas: arquivo corrompido?"):format(i, ncordas)) end
    for c = 1, 7 do local a = r:i32(); if c <= ncordas then p.cordas[c] = a end end
    local porta, canal = r:i32(), r:i32(); r:pula(8)
    p.capo = r:i32(); if p.capo < 0 or p.capo > 24 then p.capo = 0 end
    r:pula(4)
    p.percussao = (f & 0x01 ~= 0) or canal == 10 or nil
    p.programa = canais[(porta - 1) * 16 + canal]
    if v >= 500 then
      r:pula(v > 500 and 49 or 44)
      if v > 500 then txt_ib(r); txt_ib(r) end
    end
    mus.pistas[i] = p
  end
  if v >= 500 then r:pula(v == 500 and 2 or 1) end

  for i = 1, nc do
    for j = 1, np do
      mus.pistas[j].compassos[i] = le_compasso(r, v, mus.pistas[j], mus, i)
      if v >= 500 and r:resta() > 0 then r:pula(1) end
    end
  end

  -- mudanças de andamento: uma por posição
  local vistos = {}
  for _, t in ipairs(mus._tempos) do
    local pos = t.ticks / M.ticks_compasso(mus.compassos[t.compasso])
    local ch = t.compasso .. ":" .. ("%.4f"):format(pos)
    if not vistos[ch] then vistos[ch] = true; mus.tempos[#mus.tempos + 1] = { compasso = t.compasso, pos = pos, bpm = t.bpm } end
  end
  table.sort(mus.tempos, function(a, b) if a.compasso ~= b.compasso then return a.compasso < b.compasso end return a.pos < b.pos end)
  mus._tempos = nil
  return M.finaliza(mus)
end

return G
