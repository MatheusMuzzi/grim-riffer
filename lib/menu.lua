-- menu.lua: monta o menu nativo do gfx a partir de uma lista { {txt, fn, marcado=, cinza=, sub=}, "-" }
local N = {}
local function limpa(s) s = s:gsub("[|\n\r]", " "); if s:match("^[#!<>]") then s = " " .. s end return s == "" and " " or s end
function N.monta(itens)
  local partes, acoes = {}, {}
  local function rec(lista, dentro)
    local ult
    for i, it in ipairs(lista) do if it ~= "-" then ult = i end end
    local sep = false
    for i, it in ipairs(lista) do
      if it == "-" then sep = true
      else
        local pre = (sep and "|" or "")
        sep = false
        if it.sub and #it.sub > 0 then
          assert(not (dentro and i == ult), "submenu não pode ser o último item de outro submenu")
          partes[#partes + 1] = pre .. ">" .. limpa(it[1])
          rec(it.sub, true)
        else
          acoes[#acoes + 1] = it[2] or false
          partes[#partes + 1] = pre .. ((dentro and i == ult) and "<" or "") .. ((it.cinza or not it[2]) and "#" or "") .. (it.marcado and "!" or "") .. limpa(it[1])
        end
      end
    end
  end
  rec(itens, false)
  return table.concat(partes, "|"), acoes
end
function N.abre(itens, x, y)
  gfx.x, gfx.y = x, y
  local s, ac = N.monta(itens)
  local r = gfx.showmenu(s)
  if r > 0 and ac[r] then ac[r]() return true end
end
return N
