-- modelo.lua: formato único dos dados musicais, expansão de repetições e análises. Lógica pura.
--
-- musica = { titulo, artista, album, formato, tempo, tempos={{compasso,pos,bpm}}, avisos={},
--            compassos={ {num,den,rep_ini,rep_fim,alt,secao,tom,menor,alvo,salto,barra_dupla} }, pistas={} }
-- pista  = { nome, cordas={midi da mais aguda p/ a mais grave}, capo, percussao, compassos={[i]={vozes={ {tempos} }}} }
-- tempo  = { ini, dur (em ticks), val (1,2,4,8..), pontos, tn, td, pausa, notas={}, texto, acorde, ... }
-- nota   = { corda (1 = mais aguda), casa, midi, lig, morta, fantasma, pm, hopo, slide, bend, vib, harm, ... }
local M = {}
M.PPQ = 960
M.LIMITE = 6000 -- teto de compassos após expandir repetições

function M.nova(formato)
  return { titulo = "", artista = "", album = "", formato = formato, tempo = 120, tempos = {}, avisos = {}, compassos = {}, pistas = {} }
end

function M.dur_ticks(val, pontos, tn, td)
  local d = M.PPQ * 4 / val
  if pontos == 1 then d = d * 1.5 elseif pontos == 2 then d = d * 1.75 end
  if tn and td and tn > 0 then d = d * td / tn end
  return d
end
function M.ticks_compasso(c) return M.PPQ * 4 * c.num / c.den end

-- Divisor padrão da quiáltera: 3:2, 5:4, 6:4, 7:4, 9:8 ... 13:8
local divisor = { [3]=2, [5]=4, [6]=4, [7]=4, [9]=8, [10]=8, [11]=8, [12]=8, [13]=8 }
function M.divisor_quialtera(n) return divisor[n] end

-- Preenche ini de cada tempo, midi de cada nota e o que o desenho precisa saber.
function M.finaliza(mus)
  if #mus.compassos == 0 then require("util").falha("O arquivo não tem nenhum compasso.") end
  if #mus.pistas == 0 then require("util").falha("O arquivo não tem nenhuma pista.") end
  for _, p in ipairs(mus.pistas) do
    p.capo = p.capo or 0
    p.transp = p.transp or 0
    local ultima = {} -- última casa tocada em cada corda, para ligaduras
    for i = 1, #mus.compassos do
      local comp = p.compassos[i]
      if not comp then comp = { vozes = {} }; p.compassos[i] = comp end
      for _, voz in ipairs(comp.vozes) do
        local t = 0
        for _, b in ipairs(voz) do
          if not b.ini then b.ini = t end
          b.dur = b.dur or M.dur_ticks(b.val, b.pontos, b.tn, b.td)
          t = b.ini + b.dur
          for _, n in ipairs(b.notas or {}) do
            if n.corda then
              if n.lig and ultima[n.corda] then n.casa = ultima[n.corda] end
              n.casa = n.casa or 0
              ultima[n.corda] = n.casa
            end
            if not n.midi then n.midi = (p.cordas[n.corda] or 40) + n.casa + p.capo end
          end
          if not b.notas or #b.notas == 0 then b.pausa = true end
        end
      end
    end
  end
  return mus
end

---------------------------------------------------------------- repetições
-- Finais alternativos valem para os compassos seguintes até a barra que fecha a repetição.
local function mascaras(comps)
  local r, atual = {}, 0
  for i, c in ipairs(comps) do
    if c.rep_ini then atual = 0 end
    if (c.alt or 0) ~= 0 then atual = c.alt end
    r[i] = atual
    if c.rep_fim and c.rep_fim > 0 then atual = 0 end
  end
  return r
end

-- Devolve a sequência em que se toca: { {c=indice escrito, vez=passagem} ... }
-- opc.expandir=false devolve a ordem escrita; opc.rep_apos_salto repete também depois de D.C./D.S.
function M.expande(mus, opc)
  opc = opc or {}
  local cs, n, seq = mus.compassos, #mus.compassos, {}
  if opc.expandir == false then
    for i = 1, n do seq[i] = { c = i, vez = 1 } end
    return seq
  end
  local alt = mascaras(cs)
  local alvos = {}
  for i, c in ipairs(cs) do for _, a in ipairs(c.alvos or {}) do alvos[a] = alvos[a] or i end end
  local saltos_feitos, modo = {}, nil -- modo: depois do salto, "fine", "coda", "codadupla" ou "fim"
  local vezes = {}
  local i, inicio, passo = 1, 1, 1
  while i <= n and #seq < M.LIMITE do
    local c = cs[i]
    if c.rep_ini and inicio ~= i then inicio, passo = i, 1 end
    if alt[i] == 0 and i > 1 and alt[i - 1] ~= 0 and i ~= inicio and not c.rep_ini then inicio, passo = i, 1 end
    local pos_salto = modo ~= nil and not opc.rep_apos_salto
    local toca = true
    if alt[i] ~= 0 then
      if pos_salto then -- depois do salto, sem repetir: só o último final
        local maior = true
        for j = i + 1, n do
          if cs[j].rep_ini or (alt[j] == 0) then break end
          if alt[j] > alt[i] then maior = false break end
        end
        toca = maior
      else
        toca = (alt[i] >> (passo - 1)) & 1 == 1
      end
    end
    if not toca then i = i + 1
    else
      vezes[i] = (vezes[i] or 0) + 1
      seq[#seq + 1] = { c = i, vez = vezes[i] }
      local prox = i + 1
      local tem = {}
      for _, s in ipairs(c.saltos or {}) do tem[s] = true end
      if modo == "fine" and (function() for _, a in ipairs(c.alvos or {}) do if a == "Fine" then return true end end end)() then break end
      if modo == "coda" and tem.DaCoda and alvos.Coda then prox = alvos.Coda; modo = "fim"; inicio, passo = prox, 1
      elseif modo == "codadupla" and tem.DaDoubleCoda and alvos.DoubleCoda then prox = alvos.DoubleCoda; modo = "fim"; inicio, passo = prox, 1
      else
        local fim = c.rep_fim or 0
        local volta = false
        if fim > 0 and not pos_salto then
          volta = passo < fim
          if not volta and alt[i] ~= 0 then
            for j = inicio, n do -- existe um final para a próxima passagem?
              if j > i and cs[j].rep_ini then break end
              if (alt[j] >> passo) & 1 == 1 then volta = true break end
              if j > i and alt[j] == 0 then break end
            end
          end
        end
        if volta then prox, passo = inicio, passo + 1
        elseif fim > 0 then inicio, passo = i + 1, 1 end
        if not volta and not saltos_feitos[i] then
          for _, s in ipairs(c.saltos or {}) do
            local origem = s:match("^DaCapo") and 1 or s:match("^DaSegnoSegno") and (alvos.SegnoSegno or 0) or s:match("^DaSegno") and (alvos.Segno or 0)
            if origem and origem > 0 then
              saltos_feitos[i] = true
              modo = s:match("AlFine$") and "fine" or s:match("AlDoubleCoda$") and "codadupla" or s:match("AlCoda$") and "coda" or "fim"
              prox, inicio, passo = origem, origem, 1
              break
            end
          end
        end
      end
      i = prox
    end
  end
  return seq
end

---------------------------------------------------------------- pausas longas e próxima entrada
-- Lista onde a pista toca, na ordem expandida: { {k=posição na sequência, ini=, fim=} } em ticks do compasso.
-- silencios: { {k0,t0,k1,t1} } = pausa que termina com a entrada em k1/t1, com pelo menos `minimo` semínimas.
function M.silencios(mus, pista, seq, minimo)
  local r, k0, t0, acumulado = {}, 1, 0, 0
  local minTicks = (minimo or 4) * M.PPQ
  for k, s in ipairs(seq) do
    local comp = pista.compassos[s.c]
    local tam = M.ticks_compasso(mus.compassos[s.c])
    local sons = {}
    for _, voz in ipairs(comp.vozes) do
      for _, b in ipairs(voz) do
        if not b.pausa and b.dur > 0 then
          sons[#sons + 1] = { b.ini, math.min(tam, b.ini + b.dur) }
        end
      end
    end
    table.sort(sons, function(a, b) return a[1] < b[1] end)
    local cur = 0
    for _, x in ipairs(sons) do
      if x[1] > cur then acumulado = acumulado + x[1] - cur end
      if acumulado >= minTicks then r[#r + 1] = { k0 = k0, t0 = t0, k1 = k, t1 = x[1] } end
      if x[2] > cur or acumulado > 0 then cur = math.max(cur, x[2]); k0, t0 = k, cur; acumulado = 0 end
    end
    if cur < tam then acumulado = acumulado + tam - cur end
  end
  return r
end

---------------------------------------------------------------- nomes
local NOTAS = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
local BEMOIS = { "C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B" }
function M.nome_nota(midi, bemol) return (bemol and BEMOIS or NOTAS)[midi % 12 + 1] end
function M.nome_afinacao(cordas)
  local r = {}
  for i = #cordas, 1, -1 do r[#r + 1] = M.nome_nota(cordas[i], true) end
  return table.concat(r, " ")
end

-- Agrupamento de colcheias por tempo: devolve os limites dos grupos em ticks.
function M.grupos(num, den)
  local g, P = {}, M.PPQ
  local un = P * 4 / den
  local tam = un * num
  local passo = P
  if den >= 8 and num % 3 == 0 and num > 3 then passo = un * 3
  elseif den == 2 then passo = P
  elseif den == 1 then passo = P end
  local t = 0
  while t < tam - 1 do
    local resto = tam - t
    if den >= 8 and num % 2 == 1 and num % 3 ~= 0 and resto <= un * 3 + 1 then t = tam
    elseif den >= 8 and num == 3 then t = tam
    else t = math.min(tam, t + passo) end
    g[#g + 1] = t
  end
  return g
end

---------------------------------------------------------------- ligar pista da tab <-> faixa do REAPER por nome
local U = require("util")
local FAMILIA = {
  { "guitarra", "guitar", "guit", "gtr", "gt", "violao", "acoustic", "acustic", "acustico", "acustica", "nylon", "steel", "clean", "distortion", "overdriven" },
  { "baixo", "bass", "contrabaixo", "bx" },
  { "voz", "vocal", "vocals", "vox", "voice", "voices", "vocais", "canto", "cantor", "lead_voc", "backing", "letra", "lyrics" },
  { "bateria", "drums", "drum", "drumkit", "percussao", "percussion", "batera", "kit" },
  { "teclado", "teclados", "piano", "keys", "keyboard", "synth", "strings", "orgao", "organ" },
}
local SINONIMO = { acoustic="acustico", acustic="acustico", acustica="acustico", violao="acustico", nylon="acustico", steel="acustico",
  lead="solo", rhythm="base", rhytm="base", ritmica="base", ritmo="base", clean="limpa", limpo="limpa", left="esq", l="esq", e="esq", esquerda="esq",
  right="dir", r="dir", d="dir", direita="dir", i="1", ii="2", iii="3" }
local function palavras(nome)
  local fam, extra = nil, {}
  local limpo = U.normaliza(nome):gsub("_", " "):gsub("(%a)(%d)", "%1 %2"):gsub("(%w) e (%w)", "%1 %2") -- "limpa e solo": este "e" não é "esquerda"
  for w in limpo:gmatch("%w+") do
    local achou
    for i, f in ipairs(FAMILIA) do for _, x in ipairs(f) do if x == w then achou = i end end end
    if achou and not fam then fam = achou end
    local s = SINONIMO[w] or w
    if not achou or SINONIMO[w] then extra[s] = true end
  end
  return fam, extra
end
function M.familia(nome) return (palavras(nome)) end
M.F_GUITARRA, M.F_BAIXO, M.F_VOZ, M.F_BATERIA = 1, 2, 3, 4

function M.familia_pista(p)
  if p.percussao then return M.F_BATERIA end
  local f = palavras(p.nome)
  if f then return f end
  if #p.cordas > 0 and #p.cordas <= 5 and p.cordas[1] <= 48 then return M.F_BAIXO end
  if #p.cordas >= 6 then return M.F_GUITARRA end
end

-- Pontua a semelhança; 0 = não combina.
function M.semelhanca(nomeFaixa, pista)
  local f1, e1 = palavras(nomeFaixa)
  local _, e2 = palavras(pista.nome)
  local f2 = M.familia_pista(pista)
  local pts = 0
  if f1 and f2 then
    if f1 ~= f2 then return 0 end
    pts = 10
  end
  for w in pairs(e1) do if e2[w] then pts = pts + (tonumber(w) and 4 or 5) end end
  if U.normaliza(nomeFaixa) == U.normaliza(pista.nome) and nomeFaixa ~= "" then pts = pts + 20 end
  if not f1 and pts < 5 then return 0 end
  return pts
end

-- faixas = { {id=, nome=} } -> { [id] = "letra" | índice da pista }
function M.sugere(faixas, pistas)
  local r, usadas = {}, {}
  local cand = {}
  for fi, f in ipairs(faixas) do
    if M.familia(f.nome) == M.F_VOZ then r[f.id] = "letra"
    else
      for i, p in ipairs(pistas) do
        local s = M.semelhanca(f.nome, p)
        if s > 0 then cand[#cand + 1] = { s = s, f = f, fi = fi, p = i } end
      end
    end
  end
  table.sort(cand, function(a, b) if a.s ~= b.s then return a.s > b.s end if a.fi ~= b.fi then return a.fi < b.fi end return a.p < b.p end)
  for _, c in ipairs(cand) do -- primeiro sem repetir pista...
    if not r[c.f.id] and not usadas[c.p] then r[c.f.id] = c.p; usadas[c.p] = true end
  end
  for _, c in ipairs(cand) do if not r[c.f.id] then r[c.f.id] = c.p end end -- ...depois o que sobrar
  return r
end

return M
