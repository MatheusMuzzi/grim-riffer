-- @noindex
-- Registra o Grim Riffer no REAPER, instala o ícone e oferece um atalho. Pode rodar de novo sem problema.
local r = reaper
local base = select(2, r.get_action_context()):match("^(.*[/\\])")
if TP_TESTE then base = TP_TESTE.arquivo:match("^(.*[/\\])") end

local function copia(de, para)
  local e = io.open(de, "rb"); if not e then return false end
  local d = e:read("a"); e:close()
  local s = io.open(para, "wb"); if not s then return false end
  s:write(d); s:close(); return true
end

if not r.file_exists(base .. "lib/app.lua") then
  r.MB("Não achei a pasta “lib” ao lado deste arquivo. Baixe o Grim Riffer inteiro e tente de novo.", "Grim Riffer", 0)
  return
end
local cmd = r.AddRemoveReaScript(true, 0, base .. "Grim Riffer.lua", true)
if not cmd or cmd == 0 then
  r.MB("O REAPER não aceitou registrar o Grim Riffer.lua.", "Grim Riffer", 0)
  return
end
local icones = r.GetResourcePath() .. "/Data/toolbar_icons/"
local tem_icone = true
for _, sub in ipairs({ "", "150/", "200/" }) do
  r.RecursiveCreateDirectory(icones .. sub, 0)
  tem_icone = copia(base .. "icones/" .. sub .. "grim-riffer.png", icones .. sub .. "grim-riffer.png") and tem_icone
end
local resp = r.MB("Pronto! O Grim Riffer já está na lista de ações do REAPER.\n\n" ..
  "Para ter um botão: botão direito na barra de ferramentas > Customize toolbar > Add, e procure “Grim Riffer”." ..
  (tem_icone and " O ícone se chama “grim-riffer”." or "") .. "\n\nQuer escolher um atalho de teclado agora?", "Grim Riffer", 4)
if resp == 6 then r.DoActionShortcutDialog(r.GetMainHwnd(), r.SectionFromUniqueID(0), cmd, -1) end
