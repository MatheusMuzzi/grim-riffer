-- @description Grim Riffer: teleprompter de tablatura, partitura e letra
-- @version 1.0
-- @about
--   Janela acoplável que mostra a tab (ou partitura, ou letra) do ponto do projeto em que o REAPER está.
--   Parado, segue o cursor de edição; tocando ou gravando, segue a reprodução, pelo mapa de tempo do projeto.
--   Abre .gp3 .gp4 .gp5 .gp .gpx, MIDI de um item, tab em texto, e letra em .txt/.lrc.
--   Tem os controles do REAPER embaixo. Só grava ou arma faixa quando você clica. Instruções no LEIA-ME.md.

local _, arquivo, _, cmd = reaper.get_action_context()
if TP_TESTE then arquivo = TP_TESTE.arquivo end
local base = arquivo:match("^(.*[/\\])")
package.path = base .. "lib/?.lua;" .. package.path

if not reaper.TimeMap2_timeToBeats or not gfx or not utf8 then
  reaper.MB("Este script precisa do REAPER 6 ou mais novo.", "Grim Riffer", 0)
  return
end
local carregou, A = pcall(require, "app")
if not carregou then
  reaper.MB("Não consegui carregar o Grim Riffer. A pasta “lib” precisa ficar ao lado do Grim Riffer.lua.\n\n" .. tostring(A), "Grim Riffer", 0)
  return
end
if TP_TESTE then TP_TESTE.app = A return end

local function botao_ligado(v)
  if cmd and cmd > 0 then reaper.SetToggleCommandState(0, cmd, v); reaper.RefreshToolbar2(0, cmd) end
end

A.inicia()
botao_ligado(1)
reaper.atexit(function() pcall(A.salva_janela); botao_ligado(0); gfx.quit() end)
A.devolve_foco()

-- Um erro num quadro vira mensagem na própria janela; o laço continua e o REAPER não trava.
local erros, ultimo_erro = 0, 0
local function mostra_erro(e)
  gfx.dest = -1
  gfx.set(.12, .12, .14, 1); gfx.rect(0, 0, gfx.w, gfx.h, 1)
  local s = math.max(1, gfx.ext_retina or 1)
  gfx.set(1, .65, .25, 1); gfx.setfont(16, "Helvetica", 15 * s)
  gfx.x, gfx.y = 20 * s, 20 * s
  gfx.drawstr("O Grim Riffer tropeçou, mas o REAPER está normal.\nClique para tentar de novo. Se repetir, anote o texto abaixo.\n\n" .. e)
  gfx.update()
end
local function laco()
  local parado = erros >= 3
  if parado then
    if gfx.getchar() < 0 then return end
    if gfx.mouse_cap & 1 ~= 0 then erros = 0; A.sujo = true; if A.est then A.est.lay = nil end end
    reaper.defer(laco) return
  end
  local seguir = true
  local ok, e = xpcall(function()
    for _ = 1, 8 do
      local c = gfx.getchar()
      if not A.tecla(c) then seguir = false return end
      if c == 0 then break end
    end
    A.quadro()
    A.entrada_usuario()
  end, function(m) return type(m) == "table" and (m.amigavel or "?") or debug.traceback(tostring(m), 2) end)
  if not seguir then return end
  if not ok then
    local agora = reaper.time_precise()
    erros = agora - ultimo_erro < 2 and erros + 1 or 1
    ultimo_erro = agora
    pcall(mostra_erro, e)
    pcall(A.limpa_cache)
  end
  reaper.defer(laco)
end
laco()
