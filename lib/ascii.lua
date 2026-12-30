-- ascii.lua: tablatura em texto ("e|--0--3--|"). Lógica pura.
-- Texto não traz ritmo: as notas ficam no compasso na proporção em que foram digitadas.
local U = require("util")
local M = require("modelo")
local A = {}

local PADRAO = { [4] = { 43, 38, 33, 28 }, [5] = { 43, 38, 33, 28, 23 }, [6] = { 64, 59, 55, 50, 45, 40 }, [7] = { 64, 59, 55, 50, 45, 40, 35 } }
local CLASSE = { c = 0, d = 2, e = 4, f = 5, g = 7, a = 9, b = 11 }

-- "e|---" / "Eb|--" / "|---" / "G ---": devolve rótulo e corpo
local function linha_tab(l)
  local rot, corpo = l:match("^%s*([A-Ga-g][#b♯♭]?)%s*[|:]?(%s*[%-|].*)$")
  if not rot then corpo = l:match("^%s*(|.*)$"); rot = "" end
  if not corpo then corpo = l:match("^%s*(%-%-.*)$"); rot = "" end
  if not corpo then return nil end
  local util = corpo:gsub("[^%-|]", "")
  if #util < 4 or #util < #corpo * 0.25 then return nil end
  return rot, corpo
end

function A.parece_tab(s)
  local n = 0
  for _, l in ipairs(U.linhas(s)) do if linha_tab(l) then n = n + 1; if n >= 4 then return true end else if n > 0 and n < 4 then n = 0 end end end
  return false
end

function A.le(s, num, den)
  s = U.texto_de_arquivo(s)
  local mus = M.nova("Tab em texto")
  mus.sem_ritmo = true
  num, den = num or 4, den or 4
  local blocos, bloco, titulo = {}, nil, nil
  for _, l in ipairs(U.linhas(s)) do
    local rot, corpo = linha_tab(l)
    if rot then
      if not bloco then bloco = { titulo = titulo }; titulo = nil end
      bloco[#bloco + 1] = { rot, corpo }
    else
      if bloco then if #bloco >= 4 and #bloco <= 7 then blocos[#blocos + 1] = bloco end; bloco = nil end
      local t = U.apara(l)
      if t:match("^%[.+%]$") then titulo = t:sub(2, -2) elseif t:match("^[^%-|]+:$") then titulo = t:sub(1, -2) elseif t == "" then titulo = titulo end
      if bloco == nil and l:upper():match("^%s*P%.?M") then titulo = titulo end
    end
  end
  if bloco and #bloco >= 4 and #bloco <= 7 then blocos[#blocos + 1] = bloco end
  if #blocos == 0 then U.falha("Não achei tablatura nesse texto. Cada grupo precisa de 4 a 7 linhas como e|--0--3--|.") end
  local nc = #blocos[1]
  local cordas = {}
  for i = 1, nc do cordas[i] = PADRAO[nc][i] end
  for i = 1, nc do -- afinação pelo rótulo: nota mais próxima da corda padrão
    local r = blocos[1][i][1]
    if r ~= "" then
      local c = CLASSE[r:sub(1, 1):lower()]
      local ac = r:sub(2)
      if ac == "#" or ac == "♯" then c = c + 1 elseif ac == "b" or ac == "♭" then c = c - 1 end
      local d = (c - cordas[i]) % 12; if d > 6 then d = d - 12 end
      cordas[i] = cordas[i] + d
    end
  end
  local p = { nome = "Tab em texto", cordas = cordas, capo = 0, compassos = {} }
  local ignorados = 0
  for _, b in ipairs(blocos) do
    if #b ~= nc then ignorados = ignorados + 1
    else
      -- colunas das barras: posição em que a maioria das linhas tem '|'
      local larg = 0
      for i = 1, nc do larg = math.max(larg, #b[i][2]) end
      local barras = {}
      for x = 1, larg do
        local n = 0
        for i = 1, nc do if b[i][2]:sub(x, x) == "|" then n = n + 1 end end
        if n >= math.ceil(nc / 2) then barras[#barras + 1] = x end
      end
      if barras[1] ~= 1 then table.insert(barras, 1, 0) end
      if barras[#barras] < larg then barras[#barras + 1] = larg + 1 end
      local primeiro = true
      for bi = 1, #barras - 1 do
        local x0, x1 = barras[bi] + 1, barras[bi + 1] - 1
        local largura = x1 - x0 + 1
        local eventos, tem = {}, false
        for i = 1, nc do
          local seg = b[i][2]:sub(x0, x1)
          if seg:find("%-") then tem = true end
          local x, ultima = 1, nil
          while x <= #seg do
            local a1, a2 = seg:match("^<(%d%d?)>()", x)
            local g1, g2 = seg:match("^%((%d%d?)%)()", x)
            local d1, d2 = seg:match("^(%d%d?)()", x)
            local n, fim
            if a1 then n = { casa = tonumber(a1), harm = "natural" }; fim = a2
            elseif g1 then n = { casa = tonumber(g1), fantasma = true }; fim = g2
            elseif d1 then n = { casa = tonumber(d1) }; fim = d2
              if n.casa > 29 then n.casa = tonumber(d1:sub(1, 1)); fim = d2 - 1 end
            elseif seg:match("^[xX]", x) then n = { casa = 0, morta = true }; fim = x + 1 end
            if n then
              n.corda = i
              eventos[x] = eventos[x] or {}
              table.insert(eventos[x], n); ultima = n; x = fim
            else
              local c = seg:sub(x, x)
              if ultima then
                if c == "h" or c == "p" or c == "H" or c == "P" or c == "^" then ultima.hopo = true
                elseif c == "/" or c == "\\" or c == "s" then ultima.slide = seg:match("^.%d", x) and 1 or (c == "/" and 8 or 4)
                elseif c == "b" then ultima.bend = { pontos = { { 0, 0 }, { .5, 1 }, { 1, 1 } } }
                  local alvo = seg:match("^b%(?(%d%d?)", x)
                  if alvo then
                    local tons = (tonumber(alvo) - ultima.casa) / 2
                    if tons > 0 and tons <= 3 then ultima.bend.pontos = { { 0, 0 }, { .5, tons }, { 1, tons } } end
                    x = x + #seg:match("^b(%(?%d%d?%)?)", x)
                  end
                elseif c == "r" and ultima.bend then
                  local pt = ultima.bend.pontos; pt[#pt] = { 1, 0 }
                  x = x + #(seg:match("^r(%(?%d*%)?)", x) or "")
                elseif c == "~" or c == "v" then ultima.vib = true
                elseif c == "t" then ultima.tap = true end
              end
              x = x + 1
            end
          end
        end
        if tem and largura >= 2 then
          local tam = M.PPQ * 4 * num / den
          local xs = {}
          for x in pairs(eventos) do xs[#xs + 1] = x end
          table.sort(xs)
          -- o traço antes da primeira nota costuma ser só margem
          local margem = (xs[1] and xs[1] >= 2) and 1 or 0
          local util = math.max(1, largura - margem)
          local voz = {}
          for j, x in ipairs(xs) do
            local ini = math.max(0, (x - 1 - margem)) / util * tam
            local prox = xs[j + 1] and (xs[j + 1] - 1 - margem) / util * tam or tam
            voz[j] = { ini = ini, dur = math.max(1, prox - ini), val = 4, pontos = 0, notas = eventos[x] }
          end
          if #voz == 0 then voz[1] = { ini = 0, dur = tam, val = 1, pontos = 0, notas = {}, pausa = true, inteira = true } end
          mus.compassos[#mus.compassos + 1] = { num = num, den = den, tom = 0, secao = primeiro and b.titulo or nil }
          primeiro = false
          p.compassos[#mus.compassos] = { vozes = { voz } }
        end
      end
    end
  end
  if #mus.compassos == 0 then U.falha("Achei as cordas, mas nenhum compasso com notas. Separe os compassos com |.") end
  mus.pistas[1] = p
  mus.avisos[#mus.avisos + 1] = "Tab em texto não traz ritmo: a posição dentro do compasso é aproximada."
  if ignorados > 0 then mus.avisos[#mus.avisos + 1] = ignorados .. " trecho(s) com número diferente de cordas foram ignorados." end
  return M.finaliza(mus)
end

return A
