-- app.lua: estado, importação, tela e controles do Grim Riffer.
local U, M, Y, T, D, J = require("util"), require("modelo"), require("layout"), require("traco"), require("desenho"), require("projeto")
local S, L, P, N, TEMAS = require("sincronia"), require("letra"), require("pauta"), require("menu"), require("tema")
local X = require("transporte")
local F = T.F
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local r = reaper
local A = { geral = nil, est = nil, msg = nil }
local SEC = "Teleprompter_Tab" -- nome antigo do app; mudar aqui faz os projetos já salvos perderem a tab

---------------------------------------------------------------- preferências do usuário (valem para todos os projetos)
local function le_geral()
  local t = U.desserializa(U.desescapa(r.GetExtState(SEC, "geral"))) or {}
  if t.tema ~= "claro" then t.tema = "escuro" end
  t.zoom = U.limita(tonumber(t.zoom) or 1, .4, 4)
  t.zoom_letra = U.limita(tonumber(t.zoom_letra) or 1, .4, 3)
  t.rolagem = t.rolagem or "auto"
  if t.contagem == nil then t.contagem = true end
  t.antec = U.limita(tonumber(t.antec) or 2, 0, 10) -- segundos que cada linha da letra aparece antes da hora
  return t
end
local function salva_geral() r.SetExtState(SEC, "geral", U.escapa(U.serializa(A.geral)), true) end

---------------------------------------------------------------- estado por projeto
local function avisa(txt, tempo, tipo) A.msg = { txt = txt, ate = r.time_precise() + (tempo or 6), tipo = tipo or "info" }; A.sujo = true end
A.avisa = avisa

function A.salva() if A.est then A.est.bruto = J.salva(A.est.proj, "cfg", A.est.cfg) end end

local function cfg_padrao() return { versao = 1, ancoras = {}, ajuste_ms = 0, modo = "compasso", auto = true, lig = {}, pista = 1, ver = "tab", letra_junto = true, expandir = true } end

-- (re)monta tudo que depende da música e das configurações
function A.remonta()
  local e = A.est
  e.lay, e.erro_layout = nil, nil
  A.limpa_cache()
  if e.mus then
    e.seq = M.expande(e.mus, { expandir = e.cfg.expandir, rep_apos_salto = e.cfg.rep_apos_salto })
    e.sync = S.nova(e.mus, e.seq, e.cfg, e.mapa)
    e.pautas, e.sil = {}, {}
    if not e.mus.pistas[e.cfg.pista] then e.cfg.pista = 1 end
  else e.seq, e.sync = nil, nil end
  e.mudou_mapa = true
  A.sujo = true
end

local function le_fonte(e, f)
  if f.tipo == "texto" then return require("ascii").le(f.txt, f.num, f.den) end
  if f.tipo == "midi" then
    local I = require("midi")
    return I.converte(f.notas, f.comps, I.AFINACOES[f.afinacao][2], f.nome)
  end
  local cam = U.absoluto(f.cam, J.pasta(e.proj))
  if not U.existe(cam) then
    U.falha("Não achei o arquivo da tab:\n" .. cam .. "\nEle foi movido? Use Abrir para escolher de novo. As âncoras e ligações continuam guardadas.")
  end
  return A.importa_arquivo(cam)
end

function A.importa_arquivo(cam)
  local ext = U.extensao(cam)
  if ext == "musicxml" or ext == "xml" or ext == "mxl" then U.falha("MusicXML ainda não é suportado.\nAbra no Guitar Pro ou MuseScore e exporte como .gp5 ou .gp.") end
  if ext == "mid" or ext == "midi" then U.falha("Para usar MIDI, arraste o arquivo para uma faixa do REAPER, selecione o item e use Abrir > MIDI do item selecionado.") end
  if ext == "ptb" or ext == "tef" or ext == "tg" then U.falha("Formato ." .. ext .. " não suportado. Exporte como .gp5 ou .gp.") end
  local s = U.le_arquivo(cam)
  if s:sub(1, 2) == "PK" then return require("gpif").le_gp(s) end
  if s:sub(1, 4) == "BCFZ" or s:sub(1, 4) == "BCFS" then return require("gpif").le_gpx(s) end
  if s:sub(2, 15) == "FICHIER GUITAR" or ext:match("^gp[345]$") then return require("gp345").le(s) end
  if ext == "gp" then return require("gpif").le_gp(s) end
  if ext == "txt" or ext == "tab" then
    if require("ascii").parece_tab(s) then
      local _, _, _, num, den = r.TimeMap_GetMeasureInfo(A.est.proj, 0)
      return require("ascii").le(s, num, den)
    end
    U.falha("Esse texto não parece uma tablatura. Se for a letra, use Letra > Abrir arquivo.")
  end
  U.falha("Não reconheço esse arquivo. Formatos aceitos: .gp3, .gp4, .gp5, .gp, .gpx e tab em texto (.txt).")
end

-- Ícone de carregar um projeto (ou voltar para ele numa troca de aba)
function A.abre_projeto(proj)
  local e = { proj = proj, mapa = J.mapa(proj), caminho = J.caminho() }
  e.cfg, e.bruto = J.carrega(proj, "cfg")
  if type(e.cfg) ~= "table" then e.cfg = nil end
  local pad = cfg_padrao()
  e.cfg = e.cfg or pad
  for k, v in pairs(pad) do if e.cfg[k] == nil then e.cfg[k] = v end end
  A.est = e
  e.faixas = J.faixas(proj); e.marcas = {}
  e.rolar, e.rolar_x, e.manual = 0, 0, 0
  A.marcando = nil
  if e.cfg.fonte then
    local ok, m = pcall(le_fonte, e, e.cfg.fonte)
    if ok then e.mus = m else e.erro = U.texto_erro(m) end
  end
  A.remonta()
end

-- Troca a música do projeto atual
function A.usa_fonte(f, mus)
  local e = A.est
  e.cfg.fonte, e.mus, e.erro = f, mus, nil
  e.cfg.pista = 1
  for i, p in ipairs(mus.pistas) do if not p.percussao then e.cfg.pista = i break end end
  -- mantém ligações que ainda fazem sentido; sugere o resto pelo nome
  for id, v in pairs(e.cfg.lig) do if v ~= "letra" then e.cfg.lig[id] = nil end end
  local sug = M.sugere(e.faixas, mus.pistas)
  for id, v in pairs(sug) do if e.cfg.lig[id] == nil then e.cfg.lig[id] = v end end
  A.remonta(); A.salva()
  local av = {}
  for _, a in ipairs(mus.avisos) do av[#av + 1] = a end
  avisa(("Aberto: %s · %d pistas · %d compassos (%d tocados)%s"):format(mus.titulo ~= "" and mus.titulo or mus.formato, #mus.pistas, #mus.compassos, #e.seq, #av > 0 and "\n" .. table.concat(av, "\n") or ""), 8)
end

function A.abre_arquivo(cam)
  local e = A.est
  local ok, m = pcall(A.importa_arquivo, cam)
  if not ok then avisa(U.texto_erro(m), 15, "erro") return false end
  if not e.cfg.fonte then e.cfg.ancoras = {} elseif e.cfg.fonte.cam ~= U.relativo(cam, J.pasta(e.proj)) then
    -- outro arquivo: âncoras antigas ficam guardadas, mas só a primeira continua valendo
    e.cfg.ancoras_antes = e.cfg.ancoras
    e.cfg.ancoras = {}
  end
  A.usa_fonte({ tipo = "arquivo", cam = U.relativo(cam, J.pasta(e.proj)) }, m)
  return true
end

local function protege(fn) return function(...) local ok, x = pcall(fn, ...); if not ok then avisa(U.texto_erro(x), 15, "erro") end return x end end

-- No Windows, o PowerShell grava o texto num arquivo temporário: ler pela saída do ExecProcess trava acima de 4 KB.
-- ExecProcess em vez de io.popen: não abre janela preta. A.quadro_teste troca a origem do texto nos testes.
local function cola_windows()
  local ps = (os.getenv("SystemRoot") or "C:\\Windows") .. "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
  local cam = r.GetResourcePath() .. "\\grim-riffer-colar.tmp"
  local lit = cam
  for _, a in ipairs({ "'", "‘", "’", "‚", "‛" }) do lit = lit:gsub(a, a .. a) end -- para o PowerShell, todas são aspas simples
  os.remove(cam)
  r.ExecProcess(('"%s" -NoProfile -NonInteractive -Command "[IO.File]::WriteAllText(\'%s\', [string](%s))"'):format(ps, lit, A.quadro_teste or "Get-Clipboard -Raw"), 15000)
  local ok, s = pcall(U.le_arquivo, cam)
  os.remove(cam)
  if not ok then U.falha("Não consegui ler a área de transferência do Windows. Salve o texto num arquivo .txt e abra por ele.") end
  return (s:gsub("\r\n", "\n"))
end
local function area_transferencia()
  local s
  if r.GetOS():find("Win") then s = cola_windows()
  elseif r.GetOS():find("OSX") or r.GetOS():find("macOS") then
    local f = io.popen("LC_CTYPE=UTF-8 /usr/bin/pbpaste " .. (A.quadro_teste or ""), "r")
    s = f and f:read("a") or ""; if f then f:close() end
  else U.falha("Colar só funciona no Mac e no Windows. Salve o texto num arquivo .txt e abra por ele.") end
  if not s:find("%S") then U.falha("A área de transferência está vazia. Copie o texto e tente de novo.") end
  return s
end

function A.cola_tab()
  local s = area_transferencia()
  local _, _, _, num, den = r.TimeMap_GetMeasureInfo(A.est.proj, 0)
  local m = require("ascii").le(s, num, den)
  A.usa_fonte({ tipo = "texto", txt = s, num = num, den = den }, m)
end
function A.usa_midi(af)
  local I = require("midi")
  local notas, comps, m0, nome = J.midi_selecionado(A.est.proj)
  local f = { tipo = "midi", notas = notas, comps = comps, nome = nome, afinacao = af }
  local m = I.converte(notas, comps, I.AFINACOES[af][2], nome)
  A.est.cfg.ancoras = { { c = 1, vez = 1, m = m0, b = 0 } }
  A.usa_fonte(f, m)
end

---------------------------------------------------------------- letra
function A.usa_letra(linhas) A.est.cfg.letra = linhas; A.est.cfg.letra_junto = true; A.salva(); A.sujo = true end
local function para_mb(t) local m, b = A.est.mapa.compasso(t); return m, floor(b * 1000 + .5) / 1000 end
function A.letra_de_texto(s)
  if L.e_lrc(s) then
    local ok, v = r.GetUserInputs("Letra com tempos (.lrc)", 1, "O 0:00 da letra cai em (segundos do projeto),extrawidth=60", "0")
    if not ok then return end
    A.usa_letra(L.de_lrc(s, para_mb, tonumber((v:gsub(",", "."))) or 0))
    avisa("Letra aberta com os tempos do arquivo.")
  else
    A.usa_letra(L.de_texto(s))
    avisa("Letra aberta. Para sincronizar: Letra > Marcar com a música tocando.", 8)
  end
end
function A.letra_do_arquivo_gp()
  local e = A.est
  local ls = e.mus and L.do_guitarpro(e.mus, e.seq)
  if not ls then U.falha("O arquivo da tab não traz letra.") end
  local r2 = {}
  for _, l in ipairs(ls) do local m, b = para_mb(e.sync:tempo(l.k, l.ticks) + 1e-6); r2[#r2 + 1] = { texto = l.texto, m = m, b = b } end
  A.usa_letra(r2); avisa("Letra da tab aberta, já com os tempos.")
end
function A.comeca_marcar(tudo)
  local e = A.est
  local ls = e.cfg.letra
  if not ls then return end
  local ini
  if tudo then L.limpa_a_partir(ls, 1); ini = L.proxima_sem_marca(ls)
  else -- a partir da posição atual do projeto: refaz dali em diante
    local m, b = para_mb(A.tempo_atual())
    local a = L.atual(ls, m, b)
    ini = a and a + 1 or 1
    while ls[ini] and ls[ini].titulo do ini = ini + 1 end
    if not ls[ini] then ini = L.proxima_sem_marca(ls) or 1 end
    L.limpa_a_partir(ls, ini)
  end
  A.marcando = { i = ini, hist = {} }
  A.sujo = true
end
function A.marca_linha()
  local e, mk = A.est, A.marcando
  local ls = e.cfg.letra
  if not mk or not ls[mk.i] then return end
  local m, b = para_mb(A.tempo_atual())
  L.marca(ls, mk.i, m, b)
  mk.hist[#mk.hist + 1] = mk.i
  mk.i = L.proxima_sem_marca(ls, mk.i + 1)
  if not mk.i then A.marcando = nil; avisa("Todas as linhas estão marcadas.") end
  A.salva(); A.sujo = true
end
function A.desmarca_linha()
  local mk, ls = A.marcando, A.est.cfg.letra
  local i = mk and table.remove(mk.hist)
  if i then L.desmarca(ls[i]); mk.i = i; A.salva(); A.sujo = true end
end

---------------------------------------------------------------- posição no projeto
function A.tempo_atual()
  local p = A.est.proj
  local st = r.GetPlayStateEx(p)
  local cur = r.GetCursorPositionEx(p)
  A.play, A.grava, A.pausa = st & 1 ~= 0 and st & 2 == 0, st & 4 ~= 0, st & 2 ~= 0
  if A.play then A.cur_pausa = nil; return r.GetPlayPositionEx(p) end
  if A.pausa then -- pausado: fica onde parou, até o usuário mexer no cursor
    A.cur_pausa = A.cur_pausa or cur
    if abs(cur - A.cur_pausa) < 1e-6 then return r.GetPlayPositionEx(p) end
    return cur
  end
  A.cur_pausa = nil
  return cur
end

---------------------------------------------------------------- escolha do que mostrar (faixa armada)
function A.escolhe()
  local e = A.est
  local c = e.cfg
  local pistas, voz, sem, primeira = {}, false, nil, nil
  for _, f in ipairs(e.faixas) do
    if f.armada then
      local v = c.lig[f.id]
      if v == "letra" or (v == nil and M.familia(f.nome) == M.F_VOZ) then voz = true
      elseif v and e.mus and e.mus.pistas[v] then pistas[v] = true; primeira = primeira or v
      else sem = sem or f.nome end
    end
  end
  local pista, so_letra, junto = c.pista, c.ver == "letra", c.letra_junto and c.letra ~= nil
  if c.auto then
    if primeira then pista = pistas[c.pista] and c.pista or primeira; so_letra = false end
    if voz and not primeira and c.letra then so_letra = true end
    if voz and primeira and c.letra then junto = true end
  end
  if not e.mus and c.letra then so_letra = true end
  if so_letra and not c.letra then so_letra = false end
  return pista, so_letra, junto and not so_letra, sem, primeira ~= nil or voz
end

---------------------------------------------------------------- leituras periódicas do projeto
function A.observa(agora)
  local e = A.est
  if agora < (A.prox_obs or 0) then return end
  A.prox_obs = agora + .2
  local n = r.GetProjectStateChangeCount(e.proj)
  -- o mapa de tempo só fica confiável alguns ciclos depois de abrir: relê também no começo
  A.obs_ini = (A.obs_ini or 0) + 1
  -- outro projeto aberto na mesma aba (o REAPER reaproveita o ponteiro), reverter, desfazer ou "salvar como"
  local cam = J.caminho()
  if cam ~= e.caminho or n ~= e.contador then
    if J.bruto(e.proj, "cfg") ~= e.bruto then A.abre_projeto(e.proj); A.obs_ini, A.prox_obs = 0, 0; return end
    if cam ~= e.caminho then
      local f = e.cfg.fonte
      if f and f.tipo == "arquivo" then f.cam = U.relativo(U.absoluto(f.cam, J.pasta(e.proj, e.caminho)), J.pasta(e.proj, cam)) end
      e.caminho = cam
      if f then A.salva() elseif e.bruto == "" then A.abre_projeto(e.proj); return end
    end
  end
  e.faixas = J.faixas(e.proj) -- armar faixa não mexe no contador de estado
  if n ~= e.contador or e.mudou_mapa or A.obs_ini < 12 then
    e.contador, e.mudou_mapa = n, false
    e.num1 = J.primeiro_numero(e.proj)
    e.marcas = J.marcadores(e.proj)
    if e.sync then
      e.sync:atualiza()
      e.div, e.ndiv, e.pdiv, e.trechos = e.sync:divergencias()
      e.nomes, e.ancora, e.esticado = {}, {}, {}
      for k, s in ipairs(e.seq) do local nm = e.mus.compassos[s.c].secao; if nm then e.nomes[k] = { txt = nm } end end
      for _, m in ipairs(e.marcas) do
        local k = e.sync:posicao(m.t + 1e-4)
        if k >= 1 and k <= #e.seq then e.nomes[k] = { txt = m.nome, projeto = true } end
      end
      for _, a in ipairs(e.sync.anc) do if a.orig then e.ancora[a.k] = a end end
      for _, t in ipairs(e.trechos) do for k = t.k0, t.k1 do e.esticado[k] = t end end
      local ch = {}
      for k, v in pairs(e.nomes) do ch[#ch + 1] = k .. v.txt end
      for k, v in pairs(e.div) do ch[#ch + 1] = k .. v[1] .. v[2] end
      for k in pairs(e.ancora) do ch[#ch + 1] = "a" .. k end
      for k in pairs(e.esticado) do ch[#ch + 1] = "e" .. k end
      table.sort(ch); ch = table.concat(ch, "|")
      if ch ~= e.chave_ctx then e.chave_ctx = ch; e.lay = nil; A.limpa_cache() end
    end
    A.sujo = true
  end
end

---------------------------------------------------------------- cache de imagens
local cache = { livre = {}, uso = {}, seq = 0, px = 0 }
A.cache = cache
for i = 60, 20, -1 do cache.livre[#cache.livre + 1] = i end
function A.limpa_cache()
  for bl, c in pairs(cache.uso) do cache.livre[#cache.livre + 1] = c.img; gfx.setimgdim(c.img, 0, 0) end
  cache.uso, cache.px = {}, 0
  A.barra_img, A.bloco_ant = nil, nil
end
local TETO = 14e6 -- pixels guardados (~56 MB)
local function imagem(lay, bl, tm, ctx, pt)
  local c = cache.uso[bl]
  cache.seq = cache.seq + 1
  if c then c.t = cache.seq return c.img end
  while #cache.livre == 0 or cache.px > TETO do
    local v, q
    for b, x in pairs(cache.uso) do if x.t < cache.seq - 24 or #cache.livre == 0 then if not v or x.t < q.t then v, q = b, x end end end
    if not v then break end
    cache.uso[v] = nil; cache.px = cache.px - q.px; cache.livre[#cache.livre + 1] = q.img; gfx.setimgdim(q.img, 0, 0)
  end
  local img = table.remove(cache.livre)
  local w, h = D.bloco(lay, bl, img, tm, ctx, pt)
  cache.uso[bl] = { img = img, t = cache.seq, px = w * h }
  cache.px = cache.px + w * h
  A.desenhou = (A.desenhou or 0) + 1
  return img
end

---------------------------------------------------------------- tela
local function botao(x, y, h, txt, ativo, fn, tm, e)
  local w = T.medida(F.ui, txt) + 16 * e
  local mx, my = gfx.mouse_x, gfx.mouse_y
  local sobre = mx >= x and mx < x + w and my >= y and my < y + h
  T.cor(ativo and tm.realce or sobre and tm.botao2 or tm.botao)
  gfx.roundrect(x, y, w, h, 5 * e, 1); T.ret(x + 1, y + 1, w - 1, h - 1)
  T.cor(ativo and tm.marca or tm.texto); T.centro(F.ui, txt, x + w / 2, y + h / 2)
  A.zonas[#A.zonas + 1] = { x, y, w, h, fn }
  return x + w + 6 * e
end

local function visao() local v = A.est.cfg.ver; if v == "pauta" then return false, true elseif v == "ambas" then return true, true end return true, false end

function A.layout(pista, W, H, e2)
  local e = A.est
  local tab, pauta = visao()
  local p = e.mus.pistas[pista]
  if p.sem_tab or #p.cordas == 0 then tab, pauta = false, true end
  local ch = table.concat({ pista, W, H, e.cfg.ver, A.geral.zoom, A.geral.rolagem, A.geral.tema, e2 }, ":")
  if e.lay and e.lay_ch == ch then return e.lay end
  A.limpa_cache()
  local nc = #p.cordas
  local un = 2.6 + (tab and nc - 1 + 1.1 + ((pauta or e.mus.sem_ritmo) and 0 or 1.75) or 0) + (pauta and 5.6 or 0)
  local sz = min(W / 46, max(H / (un * 2.4), min(H / (un * 1.15), 22 * e2)))
  sz = sz * A.geral.zoom
  local maior = Y.maior_compasso({ mus = e.mus, pista = p, tab = tab, pauta = pauta })
  sz = max(min(sz, W * 1.15 / (maior + 3)), sz * .62)
  sz = max(sz, 7 * e2)
  local cont = A.geral.rolagem == "faixa" or (A.geral.rolagem == "auto" and H < un * sz * 1.5)
  local pt
  if pauta then pt = e.pautas[pista] or P.nova(e.mus, p); e.pautas[pista] = pt end
  local tom = 0
  if pauta then for _, c in ipairs(e.mus.compassos) do tom = max(tom, abs(c.tom or 0)) end end
  for _ = 1, 3 do
    T.fontes_tab(sz, sz * .62)
    gfx.setfont(F.num)
    e.lay = Y.nova({ mus = e.mus, pista = p, seq = e.seq, S = sz, larg = W, tab = tab, pauta = pauta, continuo = cont, nomes = e.nomes or {}, tom_max = tom,
      mede = function(t) return (gfx.measurestr(t)) end, extensao = pauta and function(c) return pt:extensao(c) end })
    -- na faixa contínua a altura inteira precisa caber na janela
    if not cont or e.lay.altura <= H or sz <= 7 * e2 then break end
    sz = max(7 * e2, sz * H / e.lay.altura * .985)
  end
  e.lay.pt = pt
  e.lay_ch = ch
  e.lay_pista = pista
  A.salto = true
  return e.lay
end

-- faixa verde em cima dos compassos que estão no loop
local function marca_loop(tm, y_so)
  local e, st = A.est, A.trans
  if not (st and st.loop and st.lf > st.li and e.sync) then return end
  local k0, k1 = e.sync:posicao(st.li + 1e-4), e.sync:posicao(st.lf - 1e-4)
  local g = max(3, floor(e.lay.S * .16))
  T.cor(tm.ancora)
  for _, z in ipairs(A.barras_vis) do
    local q = z[5]
    if q.k >= k0 and q.k <= k1 and (not y_so or z[2] == y_so) then T.ret(z[7] + q.x, z[2] + z[6].y_num - g, q.w, g) end
  end
end

local function pilula(txt, x, y, f, corT, corF, e, alinha)
  local w, h = T.medida(f, txt)
  local pw, ph = w + 18 * e, h + 8 * e
  if alinha == "d" then x = x - pw elseif alinha == "c" then x = x - pw / 2 end
  T.cor(corF, .94); T.ret(x, y, pw, ph); T.cor(corT); T.txt(f, txt, x + 9 * e, y + 4 * e)
  return pw, ph
end

-- cópia opaca (gfx.mode 2 ignora o alfa da imagem): metade do custo da cópia normal
local function copia(img, sx, sy, w, h, dx, dy)
  gfx.a = 1; gfx.mode = 2; gfx.blit(img, 1, 0, sx, sy, w, h, dx, dy, w, h); gfx.mode = 0
end
local IMG_BARRA = 99 -- compasso atual já com o realce, para o quadro leve

-- desenha a área da música; devolve a posição (k, ticks)
local function desenha_musica(x0, y0, W, H, t, tm, e2, dt, leve)
  local e = A.est
  local pista = A.pista_atual
  local lay = A.layout(pista, W, H, e2)
  local ctx = { nomes = e.nomes or {}, div = e.div or {}, ancora = e.ancora or {}, esticado = e.esticado or {} }
  local k, tk = e.sync:posicao(t)
  local n = #e.seq
  local kk = U.limita(k, 1, n)
  local bl = lay.por_k[kk]
  local x, bar = Y.x_de(bl, kk, k < 1 and 0 or k > n and 1e9 or tk)
  local dentro = k >= 1 and k <= n
  local pos_ch = floor(t * 1000)
  if A.play or pos_ch ~= A.pos_ch then if A.pos_ch ~= pos_ch then e.manual = 0 end A.pos_ch = pos_ch end
  -- a rolagem manual para nas pontas da tab: guarda só o que coube, para a volta responder na hora
  local function com_limite(livre, a, b)
    if e.manual ~= 0 then e.manual = U.limita(livre + e.manual, min(a, livre), max(b, livre)) - livre; if abs(e.manual) < 1 then e.manual = 0 end end
    return livre + e.manual
  end
  if leve then
    -- só a linha atual muda: recoloca a imagem e redesenha cursor e notas por cima
    local img = imagem(lay, bl, tm, ctx, lay.pt)
    local mg = math.ceil(lay.S * .5)
    local xa = max(0, floor(bar.x) - mg)
    local lb = min(W, math.ceil(bar.x + bar.w) + mg) - xa
    if A.barra_img ~= bar then
      copia(img, 0, 0, W, bl.h, x0, e.bl_y)
      gfx.setimgdim(IMG_BARRA, lb, bl.h)
      gfx.dest = IMG_BARRA
      copia(img, xa, 0, lb, bl.h, 0, 0)
      T.cor(tm.compasso, tm.compasso_a); T.ret(bar.x - xa, bl.y_num, bar.w, bl.h - bl.y_num - lay.S * .2)
      gfx.dest = -1
      A.barra_img = bar
    end
    copia(IMG_BARRA, 0, 0, lb, bl.h, x0 + xa, e.bl_y)
    marca_loop(tm, e.bl_y)
    goto cursor
  end
  A.barras_vis = {}
  if lay.continuo then
    local alvo = bl.x + x - W * .24
    local a, b = -lay.S * 1.4, max(-lay.S * 1.4, lay.total - W * .5)
    alvo = com_limite(U.limita(alvo, a, b), a, b)
    if A.salto or abs(alvo - e.rolar_x) > W * 1.2 then e.rolar_x = alvo else e.rolar_x = e.rolar_x + (alvo - e.rolar_x) * min(1, dt * (A.play and 14 or 9)) end
    if abs(alvo - e.rolar_x) < .6 then e.rolar_x = alvo end
    A.rolando = e.rolar_x ~= alvo
    local yb = y0 + max(0, (H - lay.altura) / 2)
    for _, b in ipairs(lay.blocos) do
      local bx = floor(b.x - e.rolar_x + .5) -- posição inteira: cópia sem filtro, bem mais barata
      if bx > W then break end
      if bx + b.w > 0 then
        local img = imagem(lay, b, tm, ctx, lay.pt)
        copia(img, 0, 0, math.ceil(b.w), b.h, x0 + bx, yb)
        A.barras_vis[#A.barras_vis + 1] = { x0 + bx, yb, b.w, b.h, b.bars[1], b, x0 + bx }
      end
    end
    e.bl_y, e.bl_x = yb, x0 + floor(bl.x - e.rolar_x + .5)
  else
    local folga = H * .06
    local alvo = bl.y - folga
    if bl.h > H * .62 then alvo = bl.y - max(0, (H - bl.h) * .15) end
    -- se a linha seguinte não cabe na tela, começa a subir na segunda metade da linha atual
    local prox = lay.blocos[bl.i + 1]
    if prox and dentro and A.play and prox.y + prox.h - alvo > H then
      local fr = (x - lay.calha) / max(1, W - lay.calha)
      if fr > .5 then alvo = alvo + min(1, (fr - .5) / .4) * min(prox.y + prox.h - alvo - H, bl.h * .55) end
    end
    local a, b = -H * .03, max(-H * .03, lay.altura - H * .55)
    alvo = com_limite(U.limita(alvo, a, b), a, b)
    if A.salto or abs(alvo - e.rolar) > H * 1.5 then e.rolar = alvo else e.rolar = e.rolar + (alvo - e.rolar) * min(1, dt * 9) end
    if abs(alvo - e.rolar) < .6 then e.rolar = alvo end
    A.rolando = e.rolar ~= alvo
    local rol = floor(e.rolar + .5)
    for _, b in ipairs(lay.blocos) do
      local by = b.y - rol
      if by > H then break end
      if by + b.h > 0 then
        local img = imagem(lay, b, tm, ctx, lay.pt)
        copia(img, 0, 0, W, b.h, x0, y0 + by)
        for _, q in ipairs(b.bars) do A.barras_vis[#A.barras_vis + 1] = { x0 + q.x, y0 + by, q.w, b.h, q, b, x0 } end
      end
    end
    e.bl_y, e.bl_x = y0 + bl.y - rol, x0
    local fy = y0 + lay.altura - rol
    if fy < y0 + H then T.cor(tm.fraco); T.centro(F.sec, "fim da tab", x0 + W / 2, fy + lay.S * 1.2) end
  end
  A.salto = false
  marca_loop(tm)
  ::cursor::
  do
  -- compasso atual, notas atuais e cursor
  local bx, by = e.bl_x, e.bl_y
  local topo = by + (bl.pauta and bl.pauta - lay.sp * .8 or bl.tab - lay.S * .42)
  local base = by + (bl.tab and bl.tab + (lay.ncordas - 1) * lay.S + lay.S * .7 or bl.pauta + 4 * lay.sp + lay.sp * .8)
  if not leve then A.barra_img = nil end
  if dentro then
    if not leve then T.cor(tm.compasso, tm.compasso_a); T.ret(bx + bar.x, by + bl.y_num, bar.w, bl.h - bl.y_num - lay.S * .2) end
    if bl.tab then
      for _, voz in ipairs(lay.pista.compassos[bar.c].vozes) do
        for _, b in ipairs(voz) do
          if not b.pausa and tk >= b.ini - 1 and tk < b.ini + b.dur - 1 then
            local nx = bx + D.px_de(bar, b.ini)
            for _, nt in ipairs(b.notas) do
              if nt.corda then
                local s = Y.rotulo_nota(nt)
                local w = T.medida(F.num, s)
                local ny = by + bl.tab + (nt.corda - 1) * lay.S
                T.cor(tm.realce); T.ret(nx - w / 2 - lay.S * .12, ny - lay.S * .47, w + lay.S * .24, lay.S * .94)
                T.cor(tm.marca); T.centro(F.num, s, nx, ny)
              end
            end
          end
        end
      end
    end
  end
  if k >= 1 or lay.continuo then
    T.cor(A.grava and tm.gravando or tm.cursor, dentro and 1 or .4)
    local g = max(2, lay.S * .11)
    T.ret(bx + x - g / 2, topo, g, base - topo)
    local ta = lay.S * (bl.pauta and .3 or .14) -- em cima da tab há pouco espaço até o “P.M.”
    gfx.triangle(bx + x - lay.S * .26, topo - ta, bx + x + lay.S * .26, topo - ta, bx + x, topo - ta + lay.S * .36)
  end
  if lay.continuo and bl.tab and not lay.pista.percussao then -- nomes das cordas fixos à esquerda
    T.cor(tm.fundo); T.ret(x0, by + bl.tab - lay.S * .6, lay.S * 1.1, (lay.ncordas - 1) * lay.S + lay.S * 1.2)
    T.cor(tm.apagado)
    for c = 1, lay.ncordas do T.centro(F.ncomp, M.nome_nota(lay.pista.cordas[c] + lay.pista.capo, true), x0 + lay.S * .55, by + bl.tab + (c - 1) * lay.S) end
  end
  end
  A.bloco_ant = bl
  return k, tk
end

-- Dá para redesenhar só a linha atual? Precisa estar tocando, sem rolagem e com a linha inteira à vista.
local function pode_leve(t, y0, H)
  local e, lay = A.est, A.est.lay
  if not A.play or A.rolando or not lay or lay.continuo or not e.bl_y or A.salto then return false end
  local k = e.sync:posicao(t)
  local bl = lay.por_k[k]
  if not bl or bl ~= A.bloco_ant or bl.h > H * .62 or e.bl_y < y0 or e.bl_y + bl.h > y0 + H then return false end
  local px = lay.blocos[bl.i + 1]
  return not px or e.bl_y + bl.h + px.h <= y0 + H -- senão a tela vai subir no fim da linha
end

-- contagem para a próxima entrada depois de pausa longa
function A.entrada(t, k, tk)
  local e = A.est
  local pi = A.pista_atual
  local sil = e.sil[pi]
  if not sil then sil = M.silencios(e.mus, e.mus.pistas[pi], e.seq, 4); e.sil[pi] = sil; local p1
    -- primeira nota da pista (para quem começa antes do compasso 1 da tab)
    for kk, s in ipairs(e.seq) do
      for _, v in ipairs(e.mus.pistas[pi].compassos[s.c].vozes) do for _, b in ipairs(v) do if not b.pausa and (not p1 or b.ini < p1[2]) then p1 = { kk, b.ini } end end end
      if p1 then break end
    end
    sil.primeira = p1
  end
  local alvo
  if k < 1 then alvo = sil.primeira
  else for _, s in ipairs(sil) do if (k > s.k0 or (k == s.k0 and tk >= s.t0 - 1)) and (k < s.k1 or (k == s.k1 and tk < s.t1 - 1)) then alvo = { s.k1, s.t1 } break end end end
  if not alvo then return nil end
  local te = e.sync:tempo(alvo[1], alvo[2])
  if te <= t then return nil end
  local falta = e.mapa.cheio(te) - e.mapa.cheio(t)
  local _, _, cml = e.mapa.compasso(t)
  return falta, cml, te
end

local function desenha_contagem(falta, cml, x0, y0, W, H, tm, e2)
  if falta <= 4.02 and A.play then
    local n = max(1, math.ceil(falta - .02))
    local sz = min(150 * e2, H * .32)
    T.fonte(F.cont, T.TEXTO, sz, T.BOLD)
    local w, h = sz * 1.3, sz * 1.15
    local x, y = x0 + W / 2 - w / 2, y0 + H - h - 18 * e2
    T.cor(tm.painel, .93); T.ret(x, y, w, h)
    local fr = falta - math.floor(falta - 1e-6)
    T.cor(tm.realce, .35 + .65 * fr); T.centro(F.cont, tostring(n), x + w / 2, y + h / 2)
  elseif falta > .05 then
    local c = falta / cml
    local s
    if c >= 1.5 then s = ("entra em %d compassos"):format(floor(c + .5)) else local q = math.ceil(falta - .02); s = q == 1 and "entra em 1 tempo" or ("entra em %d tempos"):format(q) end
    T.fonte(F.cont, T.TEXTO, min(34 * e2, H * .09), T.BOLD)
    pilula(s, x0 + W / 2, y0 + H - min(34 * e2, H * .09) - 34 * e2, F.cont, tm.realce, tm.painel, e2, "c")
  end
end

local function desenha_letra(x0, y0, W, H, t, tm, e2, cheia)
  local ls = A.est.cfg.letra
  local mp = A.est.mapa
  local m, b = mp.compasso(t)
  local a, prox = L.atual(ls, m, b)
  local mk = A.marcando
  local antec = A.geral.antec
  local fc, estado = L.fase(ls, a, prox, t, mp.tempo, antec)
  local cor_foco = estado == "canta" and tm.realce or estado == "vem" and tm.numero or tm.apagado
  local depois = L.seguinte(ls, fc or 0)
  local y_bolas
  local zl = A.geral.zoom_letra
  if cheia then
    local tam = min(W / 17, H / 7.5) * zl
    T.fonte(F.letra, T.TEXTO, tam, T.BOLD); T.fonte(F.letra_p, T.TEXTO, tam * .66)
    local larg = W * .92
    local sem = select(1, L.marcadas(ls)) == 0
    local foco = mk and mk.i or fc or 1
    if sem and not mk then -- sem tempos: texto corrido, com rolagem manual
      foco = 1
    end
    -- alturas a partir do foco
    local function mede(f) return function(s) return (T.medida(f, s)) end end
    local yf = y0 + H * (sem and not mk and .12 or .3)
    local function bloco(i, y, f, cor, h)
      local l = ls[i]
      local partes = L.quebra(l.texto, larg, mede(f))
      for _, s in ipairs(partes) do
        if y > y0 - h and y < y0 + H then T.cor(l.titulo and tm.secao or cor); T.txt(f, s, x0 + W / 2 - T.medida(f, s) / 2, y) end
        y = y + h
      end
      return y
    end
    local hg, hp = tam * 1.18, tam * .66 * 1.3
    if sem and not mk and A.est.manual ~= 0 then
      local alt = tam * .35
      for i = 1, #ls do alt = alt + hp * (#L.quebra(ls[i].texto, larg, mede(F.letra_p)) + (ls[i].espaco and .4 or 0)) end
      A.est.manual = U.limita(A.est.manual, 0, max(0, alt - H * .5))
    end
    local rolagem = sem and not mk and A.est.manual or 0
    -- antes
    local y = yf
    for i = foco - 1, max(1, foco - 2), -1 do
      local np = #L.quebra(ls[i].texto, larg, mede(F.letra_p))
      y = y - hp * np - tam * .1
      bloco(i, y, F.letra_p, tm.fraco, hp)
    end
    y = yf - rolagem
    local ativo = mk or a
    y = bloco(foco, y, (sem and not mk) and F.letra_p or F.letra, mk and tm.realce or cor_foco, (sem and not mk) and hp or hg)
    y_bolas = y + tam * .24
    if estado == "canta" and not mk and (ls[a].mf or prox) then
      -- barra de progresso até o fim da linha (ou até a próxima, se o fim não foi marcado)
      local ta, tp = mp.tempo(ls[a].m, ls[a].b), ls[a].mf and mp.tempo(ls[a].mf, ls[a].bf) or mp.tempo(ls[prox].m, ls[prox].b)
      local fr = U.limita((t - ta) / max(.01, tp - ta), 0, 1)
      T.cor(tm.botao2); T.ret(x0 + W * .3, y + tam * .08, W * .4, 4 * e2)
      T.cor(tm.realce); T.ret(x0 + W * .3, y + tam * .08, W * .4 * fr, 4 * e2)
    end
    y = y + tam * .62
    for i = foco + 1, #ls do
      if y > y0 + H then break end
      if ls[i].espaco then y = y + hp * .4 end
      y = bloco(i, y, F.letra_p, i == depois and tm.texto or tm.apagado, hp)
    end
  else
    local tam = H * .36 * min(zl, 1.25)
    T.fonte(F.letra, T.TEXTO, tam, T.BOLD); T.fonte(F.letra_p, T.TEXTO, tam * .72)
    T.cor(tm.painel); T.ret(x0, y0, W, H)
    local i1 = mk and mk.i or fc
    local i2 = mk and L.proxima_sem_marca(ls, mk.i + 1) or not mk and depois
    if not i1 and not i2 then i2 = 1 end
    local function linha(i, f, cor, y)
      if not ls[i] then return end
      local s = ls[i].texto
      T.cor(ls[i].titulo and tm.secao or cor); s = T.corta(f, s, W * .96)
      T.txt(f, s, x0 + W / 2 - T.medida(f, s) / 2, y)
    end
    if i1 then linha(i1, F.letra, mk and tm.realce or cor_foco, y0 + H * .07) end
    if i2 then linha(i2, F.letra_p, tm.apagado, y0 + H * .57) end
  end
  -- quatro últimos tempos antes da próxima linha, quando há folga
  if prox and not mk and A.play then
    local tp = mp.tempo(ls[prox].m, ls[prox].b)
    local fim = a and ls[a].mf and mp.tempo(ls[a].mf, ls[a].bf)
    local ta = fim or a and mp.tempo(ls[a].m, ls[a].b) or 0
    local falta = mp.cheio(tp) - mp.cheio(t)
    if falta <= 4.02 and (estado == "vem" or antec == 0) and mp.cheio(tp) - mp.cheio(ta) >= (fim and 2 or 6) then
      local rr = cheia and 9 * e2 or 5 * e2
      local y = cheia and y_bolas or y0 + rr * 1.8
      local n = math.ceil(falta - .02)
      for i = 1, 4 do T.cor(i <= n and tm.realce or tm.botao2); gfx.circle(x0 + W / 2 + (i - 2.5) * rr * 3.4, y, rr, 1, 1) end
    end
  end
end

---------------------------------------------------------------- menus
local function num_proj(m) return m + (A.est.num1 or 1) end
local function texto_ancora(a) return ("compasso %d%s da tab = compasso %d do projeto%s"):format(a.c, (a.vez or 1) > 1 and (" (" .. a.vez .. "ª vez)") or "", num_proj(a.m), (a.b or 0) > 0 and (", tempo " .. (floor((a.b + 1) * 100) / 100)) or "") end
-- posição atual do projeto, encostada no tempo mais próximo
function A.batida_atual()
  local m, b, cml = A.est.mapa.compasso(A.tempo_atual() + 1e-6)
  b = floor(b + .5)
  if b >= cml - 1e-6 then m, b = m + 1, 0 end
  return m, b
end
function A.poe_ancora(k, m, b)
  local e = A.est
  if #(e.cfg.ancoras or {}) == 0 and k ~= 1 then
    -- a primeira âncora explícita substitui o alinhamento implícito (compasso 1 = compasso 1)
    e.cfg.ancoras = {}
  end
  local err = e.sync:ancora(k, m, b)
  if err then avisa(err, 10, "erro") return end
  local s = e.seq[k]
  e.mudou_mapa = true; e.manual = 0; A.prox_obs = 0
  A.salva(); avisa("Âncora: " .. texto_ancora({ c = s.c, vez = s.vez, m = m, b = b }))
end
local function edita_ancora(a)
  local e = A.est
  local ok, v = r.GetUserInputs(a and "Editar âncora" or "Nova âncora", 4, "Compasso da tab,Passagem (1 = 1ª vez),Compasso do projeto,Tempo no compasso (1 = início)",
    a and ("%d,%d,%d,%s"):format(a.c, a.vez or 1, num_proj(a.m), tostring((a.b or 0) + 1)) or "1,1," .. num_proj(0) .. ",1")
  if not ok then return end
  local c, vez, m, b = v:match("^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%-?%d+)%s*,%s*([%d%.]+)%s*$")
  if not c then avisa("Preencha só com números.", 6, "erro") return end
  local k = e.sync.indice[tonumber(c) .. ":" .. tonumber(vez)]
  if not k then avisa(("A tab não toca o compasso %s pela %sª vez."):format(c, vez), 8, "erro") return end
  local antes = e.cfg.ancoras
  if a then local ka = e.sync.indice[a.c .. ":" .. (a.vez or 1)]; if ka then e.sync:apaga_ancora(ka) end end
  A.poe_ancora(k, tonumber(m) - (e.num1 or 1), max(0, tonumber(b) - 1))
  if A.msg and A.msg.tipo == "erro" then e.cfg.ancoras = antes; e.sync:atualiza() end
end

function A.vai_para(k, ticks, sem_foco)
  local e = A.est
  local t = max(0, e.sync:tempo(k, ticks or 0))
  r.SetEditCurPos2(e.proj, t, true, A.play and not A.grava)
  if not sem_foco then A.devolve_foco() end
end
function A.devolve_foco() if not A.marcando then r.SetCursorContext(1) end end

function A.aplica_bpm()
  local e = A.est
  local a = e.sync.anc[1]
  local m0 = a.barra and a.m - a.k + 1 or a.m
  if m0 < 0 then m0 = 0 end
  local nt, ni = J.resumo_andamento(e.proj, m0)
  local txt = ("Isto ALTERA o mapa de tempo do projeto.\n\nA partir do compasso %d do projeto, os %d ponto(s) de andamento existentes serão apagados e trocados pelo BPM e pelas fórmulas do arquivo “%s”.\n\n%s\n\nAs âncoras voltam para uma só, no começo da tab. Dá para desfazer com %s+Z no REAPER.\n\nAplicar?")
    :format(num_proj(m0), nt, e.mus.titulo ~= "" and e.mus.titulo or e.mus.formato,
      ni > 0 and ("ATENÇÃO: há " .. ni .. " item(ns) no projeto. Dependendo da base de tempo deles, o áudio pode mudar de lugar. Se o mapa atual foi feito em cima da gravação, responda Não.") or "O projeto não tem itens, então nada se desloca.", r.GetOS():find("Win") and "Ctrl" or "Cmd")
  if A.confirma then if not A.confirma(txt) then return end
  elseif r.MB(txt, "Grim Riffer: aplicar BPM e compassos", 4) ~= 6 then return end
  e.cfg.ancoras_antes = e.cfg.ancoras
  J.aplica_andamento(e.proj, e.mus, e.seq, m0)
  e.cfg.ancoras = { { c = e.seq[1].c, vez = 1, m = m0, b = 0 } }
  A.remonta(); A.salva()
  avisa("BPM e compassos do arquivo aplicados ao projeto.")
end

function A.menu_abrir()
  local e = A.est
  local af = {}
  for i, a in ipairs(require("midi").AFINACOES) do af[i] = { a[1], protege(function() A.usa_midi(i) end) } end
  local fonte = e.cfg.fonte
  return {
    { "Arquivo de tab (.gp3 .gp4 .gp5 .gp .gpx .txt)…", protege(function()
      local ok, cam = r.GetUserFileNameForRead(J.pasta(e.proj) .. "/", "Abrir tablatura", "")
      if ok then A.abre_arquivo(cam) end
    end) },
    { "Colar tab em texto (copiada antes)", protege(A.cola_tab) },
    { "MIDI do item selecionado", sub = af },
    "-",
    { "Recarregar o arquivo", fonte and fonte.tipo == "arquivo" and function() A.abre_projeto(e.proj); if not A.est.erro then avisa("Arquivo recarregado.") end end },
    { "Tirar a tab deste projeto", fonte and function() e.cfg.fonte, e.mus, e.erro = nil, nil, nil; A.remonta(); A.salva() end },
  }
end
function A.menu_instrumento()
  local e = A.est
  local it = { { "Automático: segue a faixa armada", function() e.cfg.auto = not e.cfg.auto; A.salva() end, marcado = e.cfg.auto }, "-" }
  for i, p in ipairs(e.mus and e.mus.pistas or {}) do
    local s = p.nome .. (p.percussao and "  (bateria)" or #p.cordas > 0 and ("  (" .. M.nome_afinacao(p.cordas) .. (p.capo > 0 and ", capo " .. p.capo or "") .. ")") or "")
    it[#it + 1] = { s, function() e.cfg.pista = i; if e.cfg.ver == "letra" then e.cfg.ver = "tab" end A.salva() end, marcado = A.pista_atual == i and not A.so_letra }
  end
  if not e.mus then it[#it + 1] = { "(abra uma tab primeiro)" } end
  it[#it + 1] = "-"
  local fx = {}
  for _, f in ipairs(e.faixas) do
    local v = e.cfg.lig[f.id]
    local sub = { { "Nada", function() e.cfg.lig[f.id] = false; A.salva() end, marcado = not v }, { "Letra", function() e.cfg.lig[f.id] = "letra"; A.salva() end, marcado = v == "letra" } }
    for i, p in ipairs(e.mus and e.mus.pistas or {}) do sub[#sub + 1] = { p.nome, function() e.cfg.lig[f.id] = i; A.salva() end, marcado = v == i } end
    fx[#fx + 1] = { ("%d. %s  →  %s"):format(f.n, f.nome, v == "letra" and "letra" or v and e.mus and e.mus.pistas[v] and e.mus.pistas[v].nome or "nada"), sub = sub }
  end
  if #fx == 0 then fx[1] = { "(o projeto não tem faixas)" } end
  -- fica por último de propósito: um submenu nunca deve ser o último item de outro submenu (formato do gfx.showmenu)
  fx[#fx + 1] = "-"
  fx[#fx + 1] = { "Sugerir pelos nomes", e.mus and function() for id, v in pairs(M.sugere(e.faixas, e.mus.pistas)) do e.cfg.lig[id] = v end A.salva(); avisa("Ligações sugeridas pelos nomes. Confira em Instrumento > Ligar faixas.") end }
  it[#it + 1] = { "Ligar faixas do REAPER às pistas da tab", sub = fx }
  return it
end
function A.troca_tema() local g = A.geral; g.tema = g.tema == "claro" and "escuro" or "claro"; A.limpa_cache(); salva_geral(); A.sujo = true end
function A.menu_ver()
  local e, g = A.est, A.geral
  local function v(nome, id) return { nome, function() e.cfg.ver = id; A.salva() end, marcado = e.cfg.ver == id } end
  local function rl(nome, id) return { nome, function() g.rolagem = id; salva_geral() end, marcado = g.rolagem == id } end
  return { v("Tablatura", "tab"), v("Partitura", "pauta"), v("Tablatura + partitura", "ambas"), v("Só a letra", "letra"), "-",
    { "Letra embaixo da tab", function() e.cfg.letra_junto = not e.cfg.letra_junto; A.salva() end, marcado = e.cfg.letra_junto },
    { "Contagem antes de entrar", function() g.contagem = not g.contagem; salva_geral() end, marcado = g.contagem },
    { "Controles do REAPER embaixo", function() g.controles = g.controles == false; salva_geral() end, marcado = g.controles ~= false }, "-",
    rl("Rolagem automática (escolhe pela altura da janela)", "auto"), rl("Rolagem em linhas", "linhas"), rl("Rolagem em faixa contínua", "faixa"), "-",
    { "Tema claro", A.troca_tema, marcado = g.tema == "claro" },
    { "Letra maior", function() g.zoom_letra = min(3, g.zoom_letra * 1.15); salva_geral() end }, { "Letra menor", function() g.zoom_letra = max(.4, g.zoom_letra / 1.15); salva_geral() end },
    { "Tamanho padrão", function() g.zoom, g.zoom_letra = 1, 1; salva_geral() end }, "-",
    { gfx.dock(-1) & 1 == 1 and "Soltar a janela" or "Acoplar a janela", function() gfx.dock(gfx.dock(-1) & 1 == 1 and 0 or 1); A.salva_janela() end } }
end
function A.menu_letra()
  local e = A.est
  local ls = e.cfg.letra
  local n, tot = 0, 0
  if ls then n, tot = L.marcadas(ls) end
  local antecs = {}
  for _, s in ipairs({ 0, 1, 2, 3, 4 }) do
    antecs[#antecs + 1] = { s == 0 and "Não" or s == 1 and "1 segundo" or s .. " segundos", function() A.geral.antec = s; salva_geral(); A.sujo = true end, marcado = A.geral.antec == s }
  end
  return {
    { "Abrir arquivo (.txt ou .lrc)…", protege(function()
      local ok, cam = r.GetUserFileNameForRead(J.pasta(e.proj) .. "/", "Abrir letra", "")
      if ok then A.letra_de_texto(U.le_arquivo(cam, 4 * 1024 * 1024)) end
    end) },
    { "Colar letra (copiada antes)", protege(function() A.letra_de_texto(area_transferencia()) end) },
    { "Usar a letra que vem na tab", e.mus and e.mus.letra and protege(A.letra_do_arquivo_gp) }, "-",
    { ls and ("%d de %d linhas marcadas"):format(n, tot) or "(sem letra)" },
    { "Marcar do começo (apaga os tempos)", ls and function() if n == 0 or r.MB("Apagar os tempos das " .. n .. " linhas já marcadas e começar de novo?", "Grim Riffer", 4) == 6 then A.comeca_marcar(true) end end },
    { "Marcar a partir da posição atual", ls and function() A.comeca_marcar(false) end },
    { "Mostrar cada linha antes da hora", sub = antecs }, "-",
    { "Tirar a letra deste projeto", ls and function() if r.MB("Tirar a letra e os tempos marcados deste projeto?", "Grim Riffer", 4) == 6 then e.cfg.letra = nil; A.marcando = nil; A.salva() end end },
  }
end
function A.menu_sincronia()
  local e = A.est
  if not e.mus then return { { "(abra uma tab primeiro)" } } end
  local c = e.cfg
  local it = { { "Âncoras (clique com o botão direito num compasso para criar)" } }
  for _, a in ipairs(c.ancoras) do
    local k = e.sync.indice[a.c .. ":" .. (a.vez or 1)]
    it[#it + 1] = { texto_ancora(a), sub = {
      { "Ir para lá", k and function() A.vai_para(k, 0) end }, { "Editar…", function() edita_ancora(a) end },
      { "Apagar", function() if k then e.sync:apaga_ancora(k) else local nv = {} for _, x in ipairs(c.ancoras) do if x ~= a then nv[#nv + 1] = x end end c.ancoras = nv end e.mudou_mapa = true; A.salva() end } } }
  end
  if #c.ancoras == 0 then it[#it + 1] = { "nenhuma: compasso 1 da tab = compasso " .. num_proj(0) .. " do projeto" } end
  it[#it + 1] = { "Nova âncora com números…", function() edita_ancora() end }
  if #c.ancoras > 1 then it[#it + 1] = { "Apagar todas menos a primeira", function() c.ancoras_antes = c.ancoras; c.ancoras = { c.ancoras[1] }; e.sync:atualiza(); e.mudou_mapa = true; A.salva() end } end
  if c.ancoras_antes and #c.ancoras_antes > 0 then it[#it + 1] = { "Restaurar as " .. #c.ancoras_antes .. " âncoras anteriores", function() c.ancoras, c.ancoras_antes = c.ancoras_antes, c.ancoras; e.sync:atualiza(); e.mudou_mapa = true; A.salva() end } end
  for _, t in ipairs(e.trechos or {}) do
    it[#it + 1] = { ("Trecho ajustado: %d compassos da tab (a partir do %d) em %d do projeto"):format(t.ct, e.seq[t.k0].c, t.cp), function() A.vai_para(t.k0, 0) end }
  end
  it[#it + 1] = "-"
  if (e.ndiv or 0) > 0 then it[#it + 1] = { ("%d compasso(s) com fórmula diferente da do projeto: ir ao primeiro"):format(e.ndiv), function() A.vai_para(e.pdiv, 0) end } end
  it[#it + 1] = { ("Ajuste fino: %d ms…"):format(c.ajuste_ms), function()
    local ok, v = r.GetUserInputs("Ajuste fino", 1, "Atrasar a tab em ms (negativo adianta)", tostring(c.ajuste_ms))
    v = ok and tonumber((v:gsub(",", "."))); if v then c.ajuste_ms = U.limita(v, -5000, 5000); e.mudou_mapa = true; A.salva() end
  end }
  it[#it + 1] = { "Encaixar compasso a compasso (padrão)", function() c.modo = "compasso"; e.sync:atualiza(); e.mudou_mapa = true; A.salva() end, marcado = c.modo ~= "corrido" }
  it[#it + 1] = { "Tempo corrido (projeto sem as fórmulas de compasso da tab)", function() c.modo = "corrido"; e.sync:atualiza(); e.mudou_mapa = true; A.salva() end, marcado = c.modo == "corrido" }
  it[#it + 1] = "-"
  it[#it + 1] = { "Expandir repetições", function() c.expandir = not c.expandir; A.remonta(); A.salva() end, marcado = c.expandir }
  it[#it + 1] = { "Repetir também depois de D.C./D.S.", function() c.rep_apos_salto = not c.rep_apos_salto; A.remonta(); A.salva() end, marcado = c.rep_apos_salto }
  it[#it + 1] = "-"
  it[#it + 1] = { "Aplicar BPM e compassos do arquivo ao projeto…", protege(A.aplica_bpm) }
  return it
end
function A.menu_compasso(q, ticks)
  local e = A.est
  local m, b = A.batida_atual()
  local s = e.seq[q.k]
  local tem = e.sync:ancora_em(q.k)
  return {
    { "Ancorar aqui: " .. texto_ancora({ c = s.c, vez = s.vez, m = m, b = b }), function() A.poe_ancora(q.k, m, b) end },
    { "Apagar a âncora deste compasso", tem and function() e.sync:apaga_ancora(q.k); e.mudou_mapa = true; A.salva(); avisa("Âncora apagada.") end }, "-",
    { "Levar o cursor do REAPER para este compasso", function() A.vai_para(q.k, 0) end },
    { "Levar o cursor para esta nota", function() A.vai_para(q.k, ticks) end }, "-",
    table.unpack(X.menu_loop(A, q.k)),
  }
end

---------------------------------------------------------------- barra de cima
local function barra(W, h, t, k, tm, e2)
  T.cor(tm.painel); T.ret(0, 0, W, h)
  local e = A.est
  local x, y, bh = 8 * e2, 6 * e2, h - 12 * e2
  local function m(f) return function(zx) N.abre(f(), zx, h); A.sujo = true; A.devolve_foco() end end
  x = botao(x, y, bh, "Abrir", false, m(A.menu_abrir), tm, e2)
  local nome = e.mus and not A.so_letra and e.mus.pistas[A.pista_atual].nome or "Instrumento"
  x = botao(x, y, bh, T.corta(F.ui, nome, 170 * e2) .. " ▾", false, m(A.menu_instrumento), tm, e2)
  x = botao(x, y, bh, "Ver ▾", false, m(A.menu_ver), tm, e2)
  x = botao(x, y, bh, "Letra ▾", A.marcando ~= nil, m(A.menu_letra), tm, e2)
  x = botao(x, y, bh, "Sincronia ▾", false, m(A.menu_sincronia), tm, e2)
  x = botao(x, y, bh, "−", false, function() A.zoom(1 / 1.12) end, tm, e2)
  x = botao(x, y, bh, "+", false, function() A.zoom(1.12) end, tm, e2)
  -- à direita: onde estamos
  local mp, beat = e.mapa.compasso(t + 1e-6)
  local num, den = e.mapa.info(mp)
  local _, _, bpm = r.TimeMap_GetTimeSigAtTime(e.proj, t)
  local partes = {}
  if e.sync and k and not A.so_letra then partes[#partes + 1] = k < 1 and "antes da tab" or k > #e.seq and "fim da tab" or ("tab c. " .. e.seq[k].c) end
  partes[#partes + 1] = ("projeto %d.%d"):format(num_proj(mp), floor(beat) + 1)
  partes[#partes + 1] = ("%s BPM %d/%d"):format(("%.1f"):format(bpm):gsub("%.0$", ""), num, den)
  if A.pausa then partes[#partes + 1] = "pausado" end
  local s = table.concat(partes, "  ·  ")
  local w = T.medida(F.ui_b, s)
  local xd = W - 10 * e2
  if A.grava then local g = "● GRAVANDO"; local gw = T.medida(F.ui_b, g); if xd - gw > x then T.cor(tm.gravando); T.txt(F.ui_b, g, xd - gw, h / 2 - gfx.texth / 2); xd = xd - gw - 14 * e2 end end
  while xd - w < x and #partes > 1 do table.remove(partes, 1); s = table.concat(partes, "  ·  "); w = T.medida(F.ui_b, s) end
  if xd - w > x then T.cor(tm.texto); T.txt(F.ui_b, s, xd - w, h / 2 - gfx.texth / 2); xd = xd - w - 14 * e2 end
  -- avisos permanentes
  local av, fn
  if e.mus and not A.so_letra then
    if #(e.sync.ignoradas or {}) > 0 then av = #e.sync.ignoradas .. " âncora(s) fora de ordem ignorada(s)"
    elseif A.sem_lig and e.cfg.auto then av = "faixa armada sem tab: " .. A.sem_lig; fn = m(A.menu_instrumento)
    elseif (e.ndiv or 0) > 0 then av = "⚠ " .. e.ndiv .. " compassos com fórmula diferente do projeto"; fn = m(A.menu_sincronia) end
  end
  if av then
    local aw = T.medida(F.ui, av) + 16 * e2
    if xd - aw > x then T.cor(tm.aviso); T.txt(F.ui, av, xd - aw + 8 * e2, h / 2 - gfx.texth / 2); A.zonas[#A.zonas + 1] = { xd - aw, 0, aw, h, fn or m(A.menu_sincronia) } end
  end
end

function A.zoom(f) if A.so_letra then A.geral.zoom_letra = U.limita(A.geral.zoom_letra * f, .4, 3) else A.geral.zoom = U.limita(A.geral.zoom * f, .4, 4) end salva_geral(); A.sujo = true end

local function boas_vindas(y0, W, H, tm, e2)
  local e = A.est
  local ls
  if e.erro then ls = U.linhas("Não consegui abrir a tab deste projeto\n" .. e.erro)
  else ls = { "O que você vai gravar?", "Abra a tab ou a letra, ou arraste o arquivo para cá. A tela acompanha o REAPER." } end
  T.fonte(F.sec, T.TEXTO, 22 * e2, T.BOLD)
  local y = y0 + H * .34
  for i, s in ipairs(ls) do
    T.cor(i == 1 and (e.erro and tm.aviso or tm.texto) or tm.apagado)
    local f = i == 1 and F.sec or F.aviso
    for _, q in ipairs(L.quebra(s, W * .9, function(z) return (T.medida(f, z)) end)) do T.centro(f, q, W / 2, y); y = y + (i == 1 and 40 or 24) * e2 end
  end
  y = y + 14 * e2
  local bs = { { "Abrir uma tab", A.menu_abrir }, { "Abrir uma letra", A.menu_letra } }
  local lw, h = -10 * e2, 38 * e2
  for _, b in ipairs(bs) do b.w = T.medida(F.aviso, b[1]) + 36 * e2; lw = lw + b.w + 10 * e2 end
  local x = (W - lw) / 2
  for i, b in ipairs(bs) do
    T.cor(i == 1 and tm.realce or tm.botao); gfx.roundrect(x, y, b.w, h, 6 * e2, 1); T.ret(x + 1, y + 1, b.w - 1, h - 1)
    T.cor(i == 1 and tm.marca or tm.texto); T.centro(F.aviso, b[1], x + b.w / 2, y + h / 2)
    A.zonas[#A.zonas + 1] = { x, y, b.w, h, function(zx) N.abre(b[2](), zx, y + h); A.sujo = true; A.devolve_foco() end, nome = "abrir" .. i }
    x = x + b.w + 10 * e2
  end
  T.esquece_fontes() -- a fonte de seção muda de tamanho na tab
end

---------------------------------------------------------------- quadro
function A.quadro(forcado)
  local agora = r.time_precise()
  local proj = r.EnumProjects(-1)
  if not A.est or proj ~= A.est.proj or not r.ValidatePtr(A.est.proj, "ReaProject*") then A.abre_projeto(proj); A.obs_ini = 0; A.prox_obs = 0 end
  local e = A.est
  A.observa(agora)
  e = A.est
  local dt = min(.2, agora - (A.ultimo or agora)); A.ultimo = agora
  local t = A.tempo_atual()
  local pista, so_letra, junto, sem = A.escolhe()
  if pista ~= A.pista_atual or so_letra ~= A.so_letra or junto ~= A.junto then
    A.pista_atual, A.so_letra, A.junto = pista, so_letra, junto; A.sujo = true
  end
  A.sem_lig = sem
  A.trans = X.estado(A)
  if A.msg and agora > A.msg.ate then A.msg = nil; A.sujo = true end
  local fixo = table.concat({ gfx.w, gfx.h, gfx.mouse_x, gfx.mouse_y, tostring(A.play), tostring(A.grava), tostring(A.pausa), tostring(sem), A.trans.ch }, ":")
  local ms = floor(t * 1000)
  local igual = not forcado and not A.sujo and not A.rolando and fixo == A.ch
  if igual and ms == A.ch_ms then return false end
  A.ch, A.ch_ms, A.sujo = fixo, ms, false
  local e2 = max(1, gfx.ext_retina or 1)
  if e2 ~= A.e2 then A.e2 = e2; T.esquece_fontes(); e.lay = nil end
  local tm = TEMAS[A.geral.tema]
  T.fontes_ui(e2)
  local W, H = gfx.w, gfx.h
  gfx.clear = -1 -- sem isto o gfx apaga a janela a cada ciclo, e o quadro leve ficaria preto em volta
  gfx.dest = -1; gfx.mode = 0; gfx.a = 1
  local hb = 38 * e2
  local k, tk
  local hl = (junto or (A.marcando and not so_letra)) and e.cfg.letra and floor(min(H * .24, 120 * e2)) or 0
  local ht = A.geral.controles ~= false and X.altura(H, e2) or 0
  local area = H - hb - hl - ht
  -- quadro leve: enquanto toca, troca só o que mudou
  local seg, bat = e.mapa.compasso(t + 1e-6)
  local ch_info = seg .. ":" .. floor(bat) .. ":" .. (ht > 0 and floor(t) or 0)
  local ch_letra = ""
  if hl > 0 then
    local a, px = L.atual(e.cfg.letra, seg, bat)
    local fc, est = L.fase(e.cfg.letra, a, px, t, e.mapa.tempo, A.geral.antec)
    ch_letra = (a or 0) .. ":" .. (fc or 0) .. (est or "") .. ":" .. (px or 0) .. ":" .. (px and math.ceil(min(5, e.mapa.cheio(e.mapa.tempo(e.cfg.letra[px].m, e.cfg.letra[px].b)) - e.mapa.cheio(t) - .02)) or 0)
  end
  if igual and e.mus and not so_letra and not A.msg and not A.marcando and not A.com_contagem and pode_leve(t, hb, area) then
    local k1, tk1 = e.sync:posicao(t)
    if not (A.geral.contagem and A.entrada(t, k1, tk1)) then
      k = desenha_musica(0, hb, W, area, t, tm, e2, dt, true)
      if ch_letra ~= A.ch_letra then desenha_letra(0, H - hl - ht, W, hl, t, tm, e2, false); A.ch_letra = ch_letra end
      if ch_info ~= A.ch_info then
        A.zonas = {}; barra(W, hb, t, k, tm, e2); A.ch_info = ch_info
        if ht > 0 then X.desenha(A, H - ht, W, ht, t, tm, e2) end
      end
      gfx.update()
      A.leves = (A.leves or 0) + 1
      return true
    end
  end
  A.ch_letra, A.ch_info, A.com_contagem = ch_letra, ch_info, false
  A.zonas = {}
  T.cor(tm.fundo); gfx.rect(0, 0, W, H, 1)
  A.barras_vis = {}
  if so_letra then
    desenha_letra(0, hb, W, H - hb - ht, t, tm, e2, true); A.rolando = false
  elseif e.mus then
    if area > 40 * e2 then
      k, tk = desenha_musica(0, hb, W, area, t, tm, e2, dt)
      if A.geral.contagem then
        local falta, cml = A.entrada(t, k, tk)
        if falta then A.com_contagem = true; desenha_contagem(falta, cml, 0, hb, W, area, tm, e2) end
      end
      if k > #e.seq and A.play then
        T.fonte(F.cont, T.TEXTO, min(34 * e2, area * .1), T.BOLD)
        pilula("fim da tab", W / 2, hb + area - min(34 * e2, area * .1) - 34 * e2, F.cont, tm.apagado, tm.painel, e2, "c")
      end
    end
    if hl > 0 then desenha_letra(0, H - hl - ht, W, hl, t, tm, e2, false) end
  else boas_vindas(hb, W, H - hb - ht, tm, e2); A.rolando = false end
  barra(W, hb, t, k, tm, e2)
  if ht > 0 then X.desenha(A, H - ht, W, ht, t, tm, e2) end
  if e.manual ~= 0 and not A.play and not (so_letra and not e.cfg.letra) then -- espiando adiante: um clique traz de volta
    local s = "Voltar para onde o cursor está"
    local w, y2 = T.medida(F.aviso, s) + 24 * e2, H - ht - hl - 44 * e2
    pilula(s, W - w / 2 - 14 * e2, y2, F.aviso, tm.marca, tm.realce, e2, "c")
    A.zonas[#A.zonas + 1] = { W - w - 14 * e2, y2, w, 32 * e2, function() e.manual = 0; A.sujo = true; A.devolve_foco() end, nome = "voltar" }
  end
  if A.marcando then
    local s = "MARCANDO A LETRA:  espaço ou Enter = esta linha começou   ·   Backspace = desfaz   ·   P = play/stop   ·   Esc = terminar"
    if gfx.getchar(65536) & 2 == 0 then s = "Clique aqui na janela para o teclado marcar a letra" end
    s = T.corta(F.ui_b, s, W * .95)
    pilula(s, W / 2, hb + 8 * e2, F.ui_b, tm.marca, tm.realce, e2, "c")
  elseif A.msg then
    local y = hb + 10 * e2
    for _, l in ipairs(U.linhas(A.msg.txt)) do
      for _, q in ipairs(L.quebra(l, W * .9, function(z) return (T.medida(F.aviso, z)) end)) do
        local _, ph = pilula(q, W / 2, y, F.aviso, A.msg.tipo == "erro" and tm.marca or tm.texto, A.msg.tipo == "erro" and tm.aviso or tm.botao, e2, "c"); y = y + ph
      end
    end
  end
  gfx.update()
  return true
end

---------------------------------------------------------------- mouse e teclado
local function dentro(z, x, y) return x >= z[1] and x < z[1] + z[3] and y >= z[2] and y < z[2] + z[4] end
function A.barra_em(x, y) for _, z in ipairs(A.barras_vis or {}) do if dentro(z, x, y) then return z[5], Y.ticks_em(z[5], x - z[7]) end end end
function A.entrada_usuario()
  local cap = gfx.mouse_cap
  local novo = cap & ~(A.cap or 0)
  A.cap = cap
  local x, y = gfx.mouse_x, gfx.mouse_y
  if novo & 1 ~= 0 then
    for _, z in ipairs(A.zonas or {}) do if dentro(z, x, y) then A.cap = 0; z[5](z[1]); A.sujo = true return end end
    if A.msg then A.msg = nil; A.sujo = true end
    if not A.marcando then
      local q, tk = A.barra_em(x, y)
      if q then A.vai_para(q.k, cap & 16 ~= 0 and tk or 0) end
    end
  elseif novo & 2 ~= 0 then
    local q, tk = A.barra_em(x, y)
    A.cap = 0
    if q then N.abre(A.menu_compasso(q, tk), x, y); A.sujo = true; A.devolve_foco() end
  end
  if gfx.mouse_wheel ~= 0 then
    local d = gfx.mouse_wheel; gfx.mouse_wheel = 0
    if cap & 4 ~= 0 then A.zoom(d > 0 and 1.06 or 1 / 1.06)
    elseif not A.play then
      local cont = A.est.lay and A.est.lay.continuo
      A.est.manual = (A.est.manual or 0) - d * (A.e2 or 1) * (cont and 1 or .5); A.sujo = true
    end
  end
  if gfx.mouse_hwheel ~= 0 then
    local d = gfx.mouse_hwheel; gfx.mouse_hwheel = 0
    if not A.play and A.est.lay and A.est.lay.continuo then A.est.manual = (A.est.manual or 0) + d * (A.e2 or 1); A.sujo = true end
  end
  local ok, arq = gfx.getdropfile(0)
  if ok > 0 then
    gfx.getdropfile(-1)
    protege(function()
      local ext = U.extensao(arq)
      if ext == "lrc" then A.letra_de_texto(U.le_arquivo(arq, 4 * 1024 * 1024))
      elseif ext == "txt" and not require("ascii").parece_tab(U.le_arquivo(arq, 4 * 1024 * 1024)) then A.letra_de_texto(U.le_arquivo(arq, 4 * 1024 * 1024))
      else A.abre_arquivo(arq) end
    end)()
  end
end
-- Devolve false quando a janela deve fechar
function A.tecla(c)
  if c < 0 then return false end
  if c == 0 then return true end
  A.sujo = true
  if A.marcando then
    if c == 32 or c == 13 then A.marca_linha()
    elseif c == 8 then A.desmarca_linha()
    elseif c == 27 then A.marcando = nil; A.devolve_foco()
    elseif c == 112 or c == 80 then r.Main_OnCommand(40044, 0) end
    return true
  end
  if c == 32 then r.Main_OnCommand(40044, 0) -- Transport: Play/stop, o mesmo espaço do REAPER
  elseif c == 43 or c == 61 then A.zoom(1.12)
  elseif c == 45 then A.zoom(1 / 1.12)
  elseif c == 116 then A.troca_tema() -- t
  elseif c == 109 and A.est.cfg.letra then A.comeca_marcar(false) -- m: marcar letra
  elseif c == 18 then X.gravar(A) -- Cmd+R, o mesmo do REAPER
  elseif c == 114 then X.loop(A) -- r: liga e desliga o loop, o mesmo do REAPER
  elseif c == 1752132965 then X.inicio(A) -- Home
  elseif c == 27 and A.msg then A.msg = nil
  elseif c == 27 and A.est.manual ~= 0 then A.est.manual = 0
  else -- tecla que o Grim Riffer não usa: devolve o teclado ao REAPER
    A.devolve_foco()
    if c > 32 and c < 0x10000000 and c ~= 27 then avisa("Essa tecla é do REAPER: o teclado voltou para ele, aperte de novo.", 2.5) end
  end
  return true
end

function A.salva_janela() local d, x, y, w, h = gfx.dock(-1, 0, 0, 0, 0); local e = max(1, gfx.ext_retina or 1)
  A.geral.jan = { d = d, x = x, y = y, w = d & 1 == 1 and (A.geral.jan and A.geral.jan.w) or w, h = d & 1 == 1 and (A.geral.jan and A.geral.jan.h) or h }; salva_geral() end

function A.inicia()
  A.geral = le_geral()
  T.sistema(r.GetOS(), r.GetExePath())
  gfx.ext_retina = 1
  local j = A.geral.jan or {}
  gfx.init("Grim Riffer", j.w or 1000, j.h or 620, j.d or 0, j.x or 120, j.y or 120)
  A.sujo = true
end
return A
