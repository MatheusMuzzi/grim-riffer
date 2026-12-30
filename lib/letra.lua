-- letra.lua: letra em texto ou .lrc, com tempos presos a compasso/tempo do projeto. Lógica pura.
-- linha = { texto=, m=compasso do projeto (0 = primeiro), b=tempo dentro dele, mf=, bf= (onde ela acaba, se souber) } ; titulo=true para [Refrão]
local U = require("util")
local L = {}

function L.de_texto(s)
  s = U.texto_de_arquivo(s)
  local r, vazia = {}, false
  for _, l in ipairs(U.linhas(s)) do
    local t = U.apara(l:gsub("\t", " "))
    if t == "" then vazia = #r > 0
    else
      local tit = t:match("^%[(.-)%]$")
      r[#r + 1] = { texto = tit or t, titulo = tit and true or nil, espaco = vazia or nil }
      vazia = false
    end
  end
  if #r == 0 then U.falha("O texto da letra está vazio.") end
  return r
end

function L.e_lrc(s) return s:find("%[%d+:%d%d[%.:]?%d*%]") ~= nil end

-- t_para_mb(segundos do projeto) -> compasso (0..), tempo; origem = onde o 0:00 do .lrc cai no projeto
function L.de_lrc(s, t_para_mb, origem)
  s = U.texto_de_arquivo(s)
  local itens, desloc = {}, 0
  local off = s:match("%[offset:%s*([%+%-]?%d+)%s*%]")
  if off then desloc = -tonumber(off) / 1000 end
  local ordem = 0
  for _, l in ipairs(U.linhas(s)) do
    local ts, resto = {}, l
    while true do
      local mi, se, fr, r = resto:match("^%s*%[(%d+):(%d%d)[%.:]?(%d*)%](.*)$")
      if not mi then break end
      ts[#ts + 1] = tonumber(mi) * 60 + tonumber(se) + (fr ~= "" and tonumber("0." .. fr) or 0)
      resto = r
    end
    local t = U.apara(resto:gsub("<%d+:%d%d[%.:]?%d*>", ""))
    for _, x in ipairs(ts) do ordem = ordem + 1; itens[#itens + 1] = { t = x + desloc, texto = t, o = ordem } end
  end
  if #itens == 0 then U.falha("O arquivo .lrc não tem nenhuma linha com tempo.") end
  table.sort(itens, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.o < b.o end)
  local r = {}
  for _, x in ipairs(itens) do
    local m, b = t_para_mb(math.max(0, x.t + origem))
    if x.texto ~= "" then r[#r + 1] = { texto = x.texto, m = m, b = b }
    elseif r[#r] and not r[#r].mf then r[#r].mf, r[#r].bf = m, b end -- tempo sem texto = fim da linha anterior
  end
  if #r == 0 then U.falha("O arquivo .lrc não tem nenhuma linha com texto.") end
  return r
end

function L.marcavel(l) return not l.titulo end
function L.marcadas(ls) local n, t = 0, 0 for _, l in ipairs(ls) do if not l.titulo then t = t + 1; if l.m then n = n + 1 end end end return n, t end

local function antes(m1, b1, m2, b2) return m1 < m2 or (m1 == m2 and b1 <= b2 + 1e-6) end

-- Índice da linha em curso na posição (m,b), ou nil se ainda não começou; e a próxima linha marcada.
function L.atual(ls, m, b)
  local a, prox
  for i, l in ipairs(ls) do
    if l.m then
      if antes(l.m, l.b, m, b) then a = i elseif not prox then prox = i end
    end
  end
  return a, prox
end

-- Próxima linha de texto depois da i, pulando títulos
function L.seguinte(ls, i) for j = i + 1, #ls do if not ls[j].titulo then return j end end end

-- Linha em destaque no instante t, dadas a atual e a próxima. tempo(m,b) -> segundos; antec = segundos antes da hora.
-- Estados: "canta" (em curso), "feita" (acabou e a próxima está longe), "vem" (a próxima, mostrada antes da hora)
function L.fase(ls, a, prox, t, tempo, antec)
  local fim = a and ls[a].mf and tempo(ls[a].mf, ls[a].bf)
  if prox then
    local tp, ta = tempo(ls[prox].m, ls[prox].b), a and tempo(ls[a].m, ls[a].b)
    if fim and fim > tp then fim = tp end
    -- sem saber onde a linha acaba, ela fica com 3/4 do intervalo
    local livre = fim or ta and ta + (tp - ta) * .75 or -math.huge
    if t >= math.max(livre, tp - antec) then return prox, "vem" end
  end
  return a, a and (fim and t >= fim and "feita" or "canta") or nil
end

-- Marcação ao vivo: primeira linha sem tempo depois da última marcada (ou a partir de `de`)
function L.proxima_sem_marca(ls, de)
  for i = de or 1, #ls do if not ls[i].titulo and not ls[i].m then return i end end
end
function L.desmarca(l) l.m, l.b, l.mf, l.bf = nil, nil, nil, nil end
function L.marca(ls, i, m, b)
  ls[i].m, ls[i].b, ls[i].mf, ls[i].bf = m, b, nil, nil
  -- mantém a ordem: apaga marcas posteriores que ficaram antes desta
  for j = i + 1, #ls do if ls[j].m and not antes(m, b, ls[j].m, ls[j].b) then L.desmarca(ls[j]) end end
end
function L.limpa_a_partir(ls, i) for j = i, #ls do L.desmarca(ls[j]) end end

-- Quebra o texto em linhas que cabem na largura; mede(texto) -> px
function L.quebra(texto, larg, mede)
  if mede(texto) <= larg then return { texto } end
  local r, atual = {}, ""
  for w in texto:gmatch("%S+") do
    local t = atual == "" and w or atual .. " " .. w
    if mede(t) <= larg or atual == "" then atual = t else r[#r + 1] = atual; atual = w end
  end
  if atual ~= "" then r[#r + 1] = atual end
  return r
end

-- Letra embutida no Guitar Pro: sílabas distribuídas pelas notas da pista. Devolve linhas com compasso da TAB.
function L.do_guitarpro(mus, seq)
  local lt = mus.letra
  if not lt then return nil end
  local p = mus.pistas[lt.pista] or mus.pistas[1]
  local r = {}
  for _, l in ipairs(lt.linhas) do
    if l.texto:find("%S") then
      local txt = l.texto:gsub("\r\n", "\n"):gsub("\r", "\n"):gsub("%b[]", "")
      -- pedaços: espaço e quebra de linha separam palavras; hífen separa sílabas; + junta
      local pecas = {}
      local pos = 1
      while pos <= #txt do
        local a, b, sil, sep = txt:find("([^%s%-]*)([%s%-]*)", pos)
        if b < pos then break end
        if sil ~= "" or sep:find("%-") then pecas[#pecas + 1] = { sil:gsub("%+", " "), hifen = sep:find("^%-") and true, nl = sep:find("\n") and true } end
        pos = b + 1
      end
      local pi, linha = 1, nil
      local usados = {}
      for k, s in ipairs(seq) do
        if s.c >= l.compasso and not usados[s.c] and pecas[pi] then
          usados[s.c] = true
          local voz = p.compassos[s.c].vozes[1] or {}
          for _, b in ipairs(voz) do
            local lig = b.notas[1] and b.notas[1].lig
            if not b.pausa and not lig and pecas[pi] then
              local x = pecas[pi]; pi = pi + 1
              if not linha then linha = { texto = "", k = k, ticks = b.ini }; r[#r + 1] = linha end
              linha.texto = linha.texto .. x[1] .. (x.hifen and "" or " ")
              if x.nl or (not x.hifen and #linha.texto > 44) then linha.texto = U.apara(linha.texto); linha = nil end
            end
          end
        end
      end
      if linha then linha.texto = U.apara(linha.texto) end
      break -- só a primeira linha de letra preenchida
    end
  end
  return #r > 0 and r or nil
end

return L
