-- Roda os testes dentro de um REAPER separado, aberto pelo roda.py. Nunca rode no seu REAPER: abre projetos e muda o mapa de tempo.
local r = reaper
local aqui = select(2, r.get_action_context()):match("^(.*[/\\])")
local base = aqui:match("^(.*[/\\])[^/\\]+[/\\]$")
local saida = r.GetResourcePath():match("^(.*)[/\\]reaper%-teste$")
if not saida then r.MB("Estes testes só rodam no REAPER separado que o testes/roda.py abre.", "Grim Riffer", 0) return end
local ARQ = saida .. "/arq"

local linhas, falhas = { "REAPER " .. r.GetAppVersion() .. "  " .. r.GetOS() }, 0
local function escreve(...) local t = { ... }; for i = 1, select("#", ...) do t[i] = tostring(t[i]) end linhas[#linhas + 1] = table.concat(t, "\t") end
-- anota onde está, para o roda.py dizer em que ponto parou se o REAPER travar
local function etapa(s) local f = io.open(saida .. "/andamento.txt", "a"); f:write(s .. "\n"); f:close() end
local function termina()
  linhas[#linhas + 1] = falhas == 0 and "TUDO CERTO" or falhas .. " FALHA(S)"
  local f = io.open(saida .. "/resultado.tmp", "w"); f:write(table.concat(linhas, "\n") .. "\n"); f:close()
  os.rename(saida .. "/resultado.tmp", saida .. "/resultado.txt")
end
r.MB = function(t) escreve("MENSAGEM: " .. tostring(t)) return 2 end -- nenhuma janela para o teste

-- desenhar texto não funciona dentro de corrotina: "passo" devolve a função para o laço principal
local function passo(f) coroutine.yield(f) end
local A
local function quadros(n) for _ = 1, n do passo(function() A.quadro(true) end) end end

-- guarda o quadro atual em PPM (roda.py converte em PNG se houver Pillow)
local function foto(nome)
  passo(function()
    A.quadro(true); gfx.dest = -1
    local w, h, fl, ch, L = gfx.w, gfx.h, math.floor, string.char, {}
    for y = 0, h - 1 do for x = 0, w - 1 do gfx.x, gfx.y = x, y; local a, b, c = gfx.getpixel(); L[#L + 1] = ch(fl(a * 255 + .5), fl(b * 255 + .5), fl(c * 255 + .5)) end end
    local f = io.open(saida .. "/" .. nome .. ".ppm", "wb"); f:write(("P6 %d %d 255\n"):format(w, h), table.concat(L)); f:close()
  end)
end

local function roteiro()
  package.path = base .. "lib/?.lua;" .. package.path
  etapa("lógica"); falhas = falhas + dofile(aqui .. "teste_logica.lua")(ARQ, escreve)
  TP_TESTE = { arquivo = base .. "Grim Riffer.lua" }; dofile(TP_TESTE.arquivo); A = TP_TESTE.app
  r.Main_openProject("noprompt:" .. ARQ .. "/riff.RPP")
  passo(function() A.inicia(); A.geral.jan = nil; gfx.quit(); gfx.ext_retina = 1; gfx.init("Grim Riffer (teste)", 1000, 600, 0, 60, 60) end)
  etapa("integrado"); falhas = falhas + dofile(aqui .. "teste_integrado.lua")(A, ARQ, escreve, quadros, passo)
  local function testa(nome, cond) if not cond then falhas = falhas + 1; escreve("FALHOU  " .. nome) end end
  -- o projeto de exemplo (cópia) abre com a tab, a letra e a âncora que vão junto com o programa
  etapa("projeto de exemplo"); r.Main_openProject("noprompt:" .. saida .. "/exemplo/Exemplo.RPP"); A.prox_obs = 0; quadros(15)
  testa("projeto de exemplo", A.est.mus and #A.est.seq == 17 and #A.est.cfg.letra == 14 and #A.est.cfg.ancoras == 1)
  -- instalador: registra a ação e copia os três ícones para a configuração separada
  etapa("instalador"); dofile(base .. "Instalar.lua")
  local kb = io.open(r.GetResourcePath() .. "/reaper-kb.ini", "r"); local lista = kb and kb:read("a") or ""; if kb then kb:close() end
  testa("instalador registra a ação", lista:find("Grim Riffer.lua", 1, true))
  for _, sub in ipairs({ "", "150/", "200/" }) do testa("instalador copia o ícone " .. sub, r.file_exists(r.GetResourcePath() .. "/Data/toolbar_icons/" .. sub .. "grim-riffer.png")) end
  -- telas para conferir de olho: fontes, símbolos e acentos mudam de um sistema para outro
  etapa("telas"); r.Main_openProject("noprompt:" .. ARQ .. "/Exemplo.RPP"); A.prox_obs = 0; quadros(15)
  passo(function() A.abre_arquivo(ARQ .. "/riff.gp5") end); A.poe_ancora(1, 2, 0)
  r.SetEditCurPos2(0, 12, false, false); quadros(20); A.msg = nil; foto("tela-tab")
  A.usa_letra(require("letra").de_texto("Conta quatro e segura a mão\nO metrônomo é meu chão\nCada compasso no lugar")); A.geral.antec = 2
  for i, l in ipairs(A.est.cfg.letra) do l.m, l.b = 4 + 2 * i, 0 end
  r.SetMediaTrackInfo_Value(r.GetTrack(0, 4), "I_RECARM", 1); A.prox_obs = 0; quadros(15); A.msg = nil; foto("tela-letra")
  r.SetMediaTrackInfo_Value(r.GetTrack(0, 4), "I_RECARM", 0)
end

local co = coroutine.create(roteiro)
local function laco()
  local ok, e = coroutine.resume(co)
  if ok and type(e) == "function" then ok, e = xpcall(e, debug.traceback) elseif not ok then e = debug.traceback(co, tostring(e)) end
  if not ok then escreve("ERRO: " .. tostring(e)); falhas = falhas + 1; termina() return end
  if coroutine.status(co) == "dead" then termina() return end
  r.defer(laco)
end
laco()
