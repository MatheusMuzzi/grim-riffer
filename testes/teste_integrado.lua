-- Testes dentro do REAPER, com projeto de verdade. Rode só em instância isolada e com projetos de teste.
-- Só roda em instância isolada: arma faixas e muda o mapa de tempo do projeto DE TESTE.
return function(A, DIR, out, quadros, passo)
  local U, M = require("util"), require("modelo")
  local r = reaper
  local ok, ruim = 0, 0
  local function testa(nome, cond, det) if cond then ok = ok + 1 else ruim = ruim + 1; out("FALHOU  " .. nome .. "  " .. tostring(det or "")) end end
  local function igual(nome, a, b) testa(nome, a == b, ("obtido=%s esperado=%s"):format(tostring(a), tostring(b))) end
  local function abre(n) r.Main_openProject("noprompt:" .. DIR .. "/" .. n); A.prox_obs = 0; quadros(15) end

  ---------------------------------------------------------------- 1) sincronia contra a conta independente do Python
  abre("riff.RPP")
  passo(function() A.abre_arquivo(DIR .. "/riff.gp5") end)
  A.poe_ancora(1, 2, 0); quadros(14)
  local n, erro_max = 0, 0
  for l in io.lines(DIR .. "/riff.mapa.txt") do
    local t, k, fr = l:match("(%S+) (%S+) (%S+)"); t, k, fr = tonumber(t), tonumber(k), tonumber(fr)
    r.SetEditCurPos2(0, t + 1e-7, false, false)
    local ta = A.tempo_atual()
    local kk, _, f = A.est.sync:posicao(ta)
    if fr == 0 and kk == k - 1 and f > .9999 then kk, f = k, 0 end
    n = n + 1
    local e = math.abs((kk + f) - (k + fr)); erro_max = math.max(erro_max, e)
    if e > 1e-4 then testa("sincronia em " .. t, false, kk .. "+" .. f .. " esperado " .. k .. "+" .. fr) end
    -- e contra o próprio TimeMap
    local _, m = r.TimeMap2_timeToBeats(0, ta)
    if kk ~= m - 2 + 1 and fr ~= 0 then testa("TimeMap em " .. t, false, kk .. " x " .. m) end
  end
  testa("sincronia em " .. n .. " posições do mapa variável", n > 80 and erro_max < 1e-4, erro_max)
  out(("  %d posições, erro máximo %.2e compasso"):format(n, erro_max))
  igual("sem divergência de fórmula", A.est.ndiv, 0)
  r.SetEditCurPos2(0, 30, false, false); quadros(3)
  igual("30 s mostra o compasso certo", A.est.seq[(A.est.sync:posicao(30))].c, 11)

  ---------------------------------------------------------------- 2) play: segue a reprodução
  r.SetEditCurPos2(0, 12, false, false); quadros(2)
  r.CSurf_OnPlay(); quadros(25)
  local pp = r.GetPlayPositionEx(0)
  testa("play anda", A.play and pp > 12.05 and math.abs(A.tempo_atual() - pp) < .1, tostring(A.play) .. " " .. pp)
  r.CSurf_OnPlayRateChange(1.5); quadros(8); testa("velocidade 1,5x", math.abs(A.tempo_atual() - r.GetPlayPositionEx(0)) < .1); r.CSurf_OnPlayRateChange(1)
  r.SetEditCurPos2(0, 25, false, true); quadros(12)
  testa("salto no meio do play", A.tempo_atual() > 24.9 and A.tempo_atual() < 27, A.tempo_atual())
  r.CSurf_OnPause(); quadros(4); local t1 = A.tempo_atual(); quadros(4)
  testa("pausa fica parada", A.pausa and math.abs(A.tempo_atual() - t1) < 1e-6)
  r.SetEditCurPos2(0, 7, false, false); quadros(2); testa("pausado, mexer no cursor leva a tela", math.abs(A.tempo_atual() - 7) < 1e-6, A.tempo_atual())
  r.CSurf_OnStop(); quadros(3)

  ---------------------------------------------------------------- 3) faixa armada
  local function faixa(i) return r.GetTrack(0, i) end
  local function arma(...) for i = 0, r.CountTracks(0) - 1 do r.SetMediaTrackInfo_Value(faixa(i), "I_RECARM", 0) end for _, i in ipairs({ ... }) do r.SetMediaTrackInfo_Value(faixa(i), "I_RECARM", 1) end A.prox_obs = 0; quadros(3) end
  A.usa_letra(require("letra").de_texto("linha um\nlinha dois\nlinha três")); quadros(2)
  arma(3); igual("baixo armado mostra o baixo", A.est.mus.pistas[A.pista_atual].nome, "Baixo 5 cordas")
  arma(2); igual("solo armado mostra a guitarra 2", A.est.mus.pistas[A.pista_atual].nome, "Guitarra 2 (solo)")
  arma(4); testa("só voz armada: letra ocupa a tela", A.so_letra)
  arma(1, 4); testa("guitarra e voz: tab com letra junto", not A.so_letra and A.junto and A.pista_atual == 1, A.pista_atual)
  arma(); testa("nada armado: volta à escolha manual", not A.so_letra and A.pista_atual == A.est.cfg.pista)

  ---------------------------------------------------------------- 4) marcar letra e sobreviver a mudança de mapa
  A.comeca_marcar(true)
  for _, t in ipairs({ 6, 9.5, 14 }) do r.SetEditCurPos2(0, t, false, false); A.tecla(32) end
  local ls = A.est.cfg.letra
  testa("marcação com espaço", ls[1].m and ls[2].m and ls[3].m and not A.marcando)
  testa("tempo marcado volta igual", math.abs(A.est.mapa.tempo(ls[2].m, ls[2].b) - 9.5) < .003, A.est.mapa.tempo(ls[2].m, ls[2].b))
  igual("espaço marcando não dá play", r.GetPlayState(), 0)

  ---------------------------------------------------------------- 5) âncoras pela interface
  r.SetEditCurPos2(0, 21.1, false, false); quadros(2)
  local m, b = A.batida_atual()
  A.poe_ancora(9, m, b); igual("âncora criada", #A.est.cfg.ancoras, 2)
  quadros(12)
  local k, tk = A.est.sync:posicao(A.est.mapa.tempo(m, b) + 1e-7); igual("âncora vale na posição do cursor", k .. ":" .. math.floor(tk + .5), "9:0")
  A.poe_ancora(5, m + 3, 0); testa("âncora cruzada avisa", A.msg and A.msg.tipo == "erro"); igual("e não entra", #A.est.cfg.ancoras, 2)
  A.est.sync:apaga_ancora(9); A.salva()

  ---------------------------------------------------------------- 6) persistência
  A.est.cfg.ajuste_ms = 35; A.salva()
  local tmp = DIR .. "/salvo.RPP"
  r.Main_SaveProjectEx(0, tmp, 0)
  abre("Exemplo.RPP")
  testa("projeto sem dados abre vazio", not A.est.mus and not A.est.cfg.letra)
  abre("salvo.RPP")
  testa("reabre a tab", A.est.mus and #A.est.seq == 17, A.est.erro)
  igual("caminho relativo", A.est.cfg.fonte and A.est.cfg.fonte.cam, "riff.gp5")
  igual("reabre âncora, ajuste e letra", ("%d %d %d %s"):format(A.est.cfg.ancoras[1].m, A.est.cfg.ajuste_ms, #A.est.cfg.letra, A.est.cfg.letra[3].texto), "2 35 3 linha três")
  igual("tempo da letra", ("%.2f"):format(A.est.mapa.tempo(A.est.cfg.letra[2].m, A.est.cfg.letra[2].b)), "9.50")
  local grande = {}
  for i = 1, 400 do grande[i] = { texto = "linha número " .. i .. " com acentuação: ção ñ “aspas” %|", m = i, b = 1.25 } end
  A.est.cfg.letra = grande; A.salva()
  local lido = require("projeto").carrega(0, "cfg")
  testa("dados grandes (400 linhas) voltam inteiros", lido and #lido.letra == 400 and lido.letra[400].texto == grande[400].texto)

  ---------------------------------------------------------------- 7) troca de aba de projeto
  local aba = r.EnumProjects(-1)
  r.Main_OnCommand(40859, 0); quadros(4) -- nova aba
  testa("aba nova: vazio", not A.est.mus)
  r.SelectProjectInstance(aba); quadros(15)
  testa("volta para a aba com a tab", A.est.mus ~= nil)

  ---------------------------------------------------------------- 8) aplicar BPM e compassos
  abre("Exemplo.RPP")
  passo(function() A.abre_arquivo(DIR .. "/riff.gp") end)
  A.poe_ancora(1, 2, 0)
  local antes = r.CountTempoTimeSigMarkers(0)
  A.confirma = function() return false end; A.aplica_bpm(); igual("sem confirmar, não muda", r.CountTempoTimeSigMarkers(0), antes)
  local visto; A.confirma = function(t) visto = t return true end; A.aplica_bpm(); A.confirma = nil
  testa("pede confirmação explicando", visto and visto:find("ALTERA o mapa de tempo", 1, true))
  local bom = true
  for i, s in ipairs(A.est.seq) do local c = A.est.mus.compassos[s.c]; local num, den = A.est.mapa.info(1 + i); if num ~= c.num or den ~= c.den then bom = false end end
  testa("fórmulas aplicadas", bom)
  local tsolo = A.est.sync:tempo(15, 0); local _, _, bpm = r.TimeMap_GetTimeSigAtTime(0, tsolo + .01); igual("BPM do solo", ("%.1f"):format(bpm), "120.0")
  local pre = r.TimeMap_GetMeasureInfo(0, 2); testa("compassos anteriores intactos", math.abs(pre - 2 * 4 * 60 / 132) < 1e-6, pre)
  r.Undo_DoUndo2(0); igual("desfazer devolve o mapa", r.CountTempoTimeSigMarkers(0), antes)

  ---------------------------------------------------------------- 9) arquivos ruins e arquivo sumido
  for _, x in ipairs({ "cortado.gp5", "lixo.gp5", "vazio.gp", "embaralhado.gp" }) do
    A.msg = nil; local c = pcall(A.abre_arquivo, DIR .. "/" .. x); testa(x .. " vira mensagem", c and A.msg and A.msg.tipo == "erro"); quadros(2)
  end
  testa("tab anterior continua aberta", A.est.mus ~= nil)
  A.est.cfg.fonte.cam = "nao_existe.gp5"; A.salva(); A.abre_projeto(A.est.proj); quadros(3)
  testa("arquivo sumido vira mensagem", A.est.erro and A.est.erro:find("Não achei"))

  ---------------------------------------------------------------- 10) mais compassos no projeto do que na tab, com .gp3 e âncoras (mapa real do REAPER)
  abre("desencontrada.RPP")
  passo(function() A.abre_arquivo(DIR .. "/desencontrada.gp3") end)
  local s = A.est.sync
  A.poe_ancora(1, 2, 0); A.poe_ancora(9, 10, 0); A.poe_ancora(17, 20, 0); quadros(14)
  local mp = A.est.mapa
  local function em(m2, b2) local k2, tk2 = A.est.sync:posicao(mp.tempo(m2, b2) + 1e-7); return ("%d+%.1f"):format(k2, tk2 / M.PPQ) end
  igual("antes do trecho", em(9, 2), "8+2.0"); igual("entrada do trecho", em(10, 0), "9+0.0")
  igual("dentro (12 semínimas da tab em 10 do projeto)", em(12, 2), "11+0.0"); igual("dentro, 8/4", em(17, 2), "15+4.0")
  igual("saída", em(20, 0), "17+0.0"); igual("depois", em(23, 1), "20+1.0")
  testa("fim da tab", (A.est.sync:posicao(mp.tempo(26, 1))) > #A.est.seq)
  igual("trecho avisado", #A.est.trechos .. " " .. A.est.trechos[1].ct .. "/" .. A.est.trechos[1].cp, "1 8/10")

  ---------------------------------------------------------------- 11) menus: toda ação clicável tem função e os submenus fecham
  local N = require("menu")
  local function confere(nome, itens)
    local txt, ac = N.monta(itens)
    local n, prof, feio = 0, 0, false
    for p in (txt .. "|"):gmatch("([^|]*)|") do
      if p ~= "" then
        local abre2 = p:match("^[<#!]*>") ~= nil
        if p:match("^<") then prof = prof - 1 end
        if abre2 then prof = prof + 1 else n = n + 1; if not p:match("^<*#") and not ac[n] then feio = true end end
      end
    end
    testa("menu " .. nome, n == #ac and prof == 0 and not feio, n .. "/" .. #ac .. " prof " .. prof)
  end
  A.usa_letra(require("letra").de_texto("uma\nduas"))
  confere("abrir", A.menu_abrir()); confere("instrumento", A.menu_instrumento()); confere("ver", A.menu_ver())
  confere("letra", A.menu_letra()); confere("sincronia", A.menu_sincronia()); confere("compasso", A.menu_compasso({ k = 3 }, 0))

  ---------------------------------------------------------------- 12) nada de armar, gravar ou criar mídia
  local arm, itens = 0, r.CountMediaItems(0)
  for i = 0, r.CountTracks(0) - 1 do arm = arm + math.floor(r.GetMediaTrackInfo_Value(faixa(i), "I_RECARM")) end
  igual("nenhuma faixa armada, nenhum item criado, transporte parado", arm .. " " .. itens .. " " .. r.GetPlayState(), "0 0 0")
  ---------------------------------------------------------------- 13) controles do REAPER, loop e limite da rolagem
  local X = require("transporte")
  abre("Exemplo.RPP")
  passo(function() A.abre_arquivo(DIR .. "/riff.gp5") end); quadros(12)
  local function rola(d) for _ = 1, 40 do passo(function() gfx.mouse_wheel = d; A.entrada_usuario(); A.quadro() end) end quadros(50) end
  for _, modo in ipairs({ "linhas", "faixa" }) do
    A.geral.rolagem = modo; quadros(6)
    rola(-8000); local z = A.barras_vis[#A.barras_vis]; testa("rolagem " .. modo .. " para no fim da tab", z and z[5].k == #A.est.seq, z and z[5].k)
    local m1 = A.est.manual; passo(function() gfx.mouse_wheel = 240; A.entrada_usuario(); A.quadro() end); testa("e volta na hora (" .. modo .. ")", A.est.manual < m1)
    rola(8000); z = A.barras_vis[1]; testa("rolagem " .. modo .. " para no começo", z and z[5].k == 1, z and z[5].k)
    A.est.manual = 0
  end
  A.geral.rolagem = "auto"; quadros(4)
  X.poe_loop(A, 3, "ini"); X.poe_loop(A, 5, "fim")
  local li, lf = r.GetSet_LoopTimeRange2(0, false, true, 0, 0, false)
  testa("loop do compasso 3 ao 5", math.abs(li - A.est.sync:tempo(3, 0)) < 1e-6 and math.abs(lf - A.est.sync:tempo(6, 0)) < 1e-6 and r.GetSetRepeat(-1) == 1, li .. " " .. lf)
  X.poe_loop(A, 1, "fim"); li, lf = r.GetSet_LoopTimeRange2(0, false, true, 0, 0, false); testa("fim antes do começo vira um compasso só", lf > li and math.abs(li - A.est.sync:tempo(1, 0)) < 1e-6)
  X.tira_loop(A); li, lf = r.GetSet_LoopTimeRange2(0, false, true, 0, 0, false); testa("tirar o loop", lf <= li and r.GetSetRepeat(-1) == 0)
  arma()
  confere("armar", X.menu_armar(A)); igual("menu de armar não arma sozinho", r.GetPlayState(), 0)
  passo(function() X.tocar(A) end); quadros(12); igual("tocar", r.GetPlayState(), 1)
  passo(function() X.pausar(A) end); quadros(5); igual("pausar", r.GetPlayState(), 2)
  passo(function() X.parar(A) end); quadros(5); igual("parar", r.GetPlayState(), 0)
  passo(function() X.inicio(A) end); quadros(3); igual("início", r.GetCursorPosition(), 0.0)

  ---------------------------------------------------------------- 14) colar no Windows: texto grande e com acento, sem mexer na área de transferência de quem roda
  if r.GetOS():find("Win") then
    A.quadro_teste = "('Canção nº 1 “ré” →' + [char]13 + [char]10) * 2000"
    for _, it in ipairs(A.menu_letra()) do if it[1] and it[1]:find("Colar letra", 1, true) then it[2]() end end
    local ls = A.est.cfg.letra or {}
    igual("colar letra no Windows", #ls .. " " .. tostring(ls[2000] and ls[2000].texto), "2000 Canção nº 1 “ré” →")
    A.quadro_teste = "'e|--0--|' + [char]10 + 'B|--1--|' + [char]10 + 'G|--0--|' + [char]10 + 'D|--2--|' + [char]10 + 'A|--3--|' + [char]10 + 'E|-----|'"
    for _, it in ipairs(A.menu_abrir()) do if it[1] and it[1]:find("Colar tab", 1, true) then it[2]() end end
    igual("colar tab no Windows", A.est.cfg.fonte.tipo .. " " .. #A.est.mus.pistas[1].compassos[1].vozes[1][1].notas, "texto 5")
    A.quadro_teste = "''"
    for _, it in ipairs(A.menu_letra()) do if it[1] and it[1]:find("Colar letra", 1, true) then it[2]() end end
    testa("colar sem nada copiado avisa", A.msg and A.msg.tipo == "erro" and A.msg.txt:find("vazia"), A.msg and A.msg.txt)
    A.quadro_teste = nil
    testa("colar não deixa arquivo para trás", not U.existe(r.GetResourcePath() .. "/grim-riffer-colar.tmp"))
  end

  out(("INTEGRADO: %d ok, %d falhas"):format(ok, ruim))
  return ruim
end
