-- transporte.lua: controles do REAPER dentro da janela (início, parar, tocar, pausar, gravar, loop, clique).
-- Só age quando a pessoa clica. Nunca grava nem arma faixa por conta própria.
local T, N = require("traco"), require("menu")
local F, floor, max, min = T.F, math.floor, math.max, math.min
local r = reaper
local C = { INICIO = 40042, GRAVAR = 1013, METRONOMO = 40364 } -- ações nativas do REAPER
local X = {}

---------------------------------------------------------------- estado
function X.estado(A)
  local e = A.est
  local arm = {}
  for _, f in ipairs(e.faixas or {}) do if f.armada then arm[#arm + 1] = f.nome end end
  local li, lf = r.GetSet_LoopTimeRange2(e.proj, false, true, 0, 0, false)
  local st = { loop = r.GetSetRepeatEx(e.proj, -1) == 1, clique = r.GetToggleCommandState(C.METRONOMO) == 1, armadas = arm, li = li, lf = lf }
  st.ch = table.concat({ tostring(st.loop), tostring(st.clique), table.concat(arm, "/"), ("%.4f:%.4f"):format(li, lf) }, ";")
  return st
end

---------------------------------------------------------------- ações
function X.inicio(A)
  if A.grava then A.avisa("Pare a gravação antes de voltar ao início.", 4) return end
  r.Main_OnCommand(C.INICIO, 0); A.est.manual = 0
end
function X.parar(A) r.OnStopButtonEx(A.est.proj) end
function X.tocar(A)
  if A.grava then A.avisa("Está gravando. Pare a gravação para só tocar.", 4) return end
  A.est.manual = 0; r.OnPlayButtonEx(A.est.proj)
end
function X.pausar(A) r.OnPauseButtonEx(A.est.proj) end

-- escolher qual faixa vai gravar, quando nenhuma está armada
function X.menu_armar(A)
  local e, ligadas, outras = A.est, {}, {}
  for _, f in ipairs(e.faixas) do
    local item = { ("%d. %s"):format(f.n, f.nome), function()
      local t = r.GetTrack(e.proj, f.n - 1)
      if not t or r.GetTrackGUID(t) ~= f.id then return end
      r.SetMediaTrackInfo_Value(t, "I_RECARM", 1); A.prox_obs = 0
      A.avisa("Faixa armada: " .. f.nome .. "\nClique em Gravar de novo para começar.", 7)
    end }
    if e.cfg.lig[f.id] then ligadas[#ligadas + 1] = item else outras[#outras + 1] = item end
  end
  local it = { { "Nenhuma faixa está armada. Em qual você vai gravar?" }, "-" }
  for _, x in ipairs(ligadas) do it[#it + 1] = x end
  if #outras > 0 then
    if #ligadas == 0 then for _, x in ipairs(outras) do it[#it + 1] = x end
    else it[#it + 1] = "-"; it[#it + 1] = { "Outras faixas", sub = outras } end
  end
  if #ligadas + #outras == 0 then it = { { "O projeto não tem faixas" } } end
  return it
end
function X.gravar(A, zx, zy)
  if A.grava then return X.parar(A) end
  for _, f in ipairs(A.est.faixas) do if f.armada then A.est.manual = 0; r.Main_OnCommand(C.GRAVAR, 0) return end end
  N.abre(X.menu_armar(A), zx or gfx.mouse_x, zy or gfx.mouse_y)
end
function X.loop(A)
  local liga = r.GetSetRepeatEx(A.est.proj, 2) == 1
  local li, lf = r.GetSet_LoopTimeRange2(A.est.proj, false, true, 0, 0, false)
  if liga and lf <= li then A.avisa("Loop ligado, mas sem trecho: vai repetir o projeto todo.\nPara escolher, clique com o botão direito num compasso.", 8) end
end
function X.clique() r.Main_OnCommand(C.METRONOMO, 0) end

-- trecho do loop a partir dos compassos da tab
function X.poe_loop(A, k, qual)
  local e = A.est
  local M = require("modelo")
  local function lado(kk) return max(0, e.sync:tempo(kk, 0)), max(0, e.sync:tempo(kk, M.ticks_compasso(e.mus.compassos[e.seq[kk].c]))) end
  local a, b = lado(k)
  local li, lf = r.GetSet_LoopTimeRange2(e.proj, false, true, 0, 0, false)
  if qual == "ini" then li = a; if lf <= a + 1e-6 then lf = b end
  elseif qual == "fim" then if lf <= li or li >= b - 1e-6 then li = a end lf = b
  else li, lf = a, b end
  r.GetSet_LoopTimeRange2(e.proj, true, true, li, lf, false)
  r.GetSetRepeatEx(e.proj, 1)
  local k0, k1 = e.sync:posicao(li + 1e-4), e.sync:posicao(lf - 1e-4)
  local function c(kk) return e.seq[max(1, min(#e.seq, kk))].c end
  A.avisa(c(k0) == c(k1) and ("Loop no compasso %d."):format(c(k0)) or ("Loop do compasso %d ao %d."):format(c(k0), c(k1)), 4)
end
function X.tira_loop(A) r.GetSet_LoopTimeRange2(A.est.proj, true, true, 0, 0, false); r.GetSetRepeatEx(A.est.proj, 0) end
function X.menu_loop(A, k)
  local li, lf = r.GetSet_LoopTimeRange2(A.est.proj, false, true, 0, 0, false)
  return { { "Loop: repetir só este compasso", function() X.poe_loop(A, k) end }, { "Loop: começa neste compasso", function() X.poe_loop(A, k, "ini") end },
    { "Loop: termina neste compasso", function() X.poe_loop(A, k, "fim") end }, { "Tirar o loop", lf > li and function() X.tira_loop(A) end } }
end

---------------------------------------------------------------- desenho
local ICONE = {
  inicio = function(x, y, s) gfx.rect(x - s, y - s, max(2, s * .3), s * 2, 1); gfx.triangle(x + s, y - s, x + s, y + s, x - s * .55, y) end,
  parar = function(x, y, s) gfx.rect(x - s * .85, y - s * .85, s * 1.7, s * 1.7, 1) end,
  tocar = function(x, y, s) gfx.triangle(x - s * .75, y - s, x - s * .75, y + s, x + s, y) end,
  pausar = function(x, y, s) gfx.rect(x - s * .8, y - s * .9, s * .55, s * 1.8, 1); gfx.rect(x + s * .25, y - s * .9, s * .55, s * 1.8, 1) end,
  gravar = function(x, y, s) gfx.circle(x, y, s * .95, 1, 1) end,
  loop = function(x, y, s)
    local g = max(2, s * .24)
    T.ret(x - s, y - s * .7, s * 1.45, g); T.ret(x - s, y - s * .7, g, s * .95)
    T.ret(x - s * .45, y + s * .7 - g, s * 1.45, g); T.ret(x + s - g, y - s * .25, g, s * .95)
    gfx.triangle(x + s * .35, y - s * 1.15, x + s * .35, y - s * .05, x + s, y - s * .58)
    gfx.triangle(x - s * .35, y + s * .05, x - s * .35, y + s * 1.15, x - s, y + s * .58)
  end,
  clique = function(x, y, s)
    T.linha(x - s * .8, y + s, x - s * .3, y - s, 2); T.linha(x + s * .8, y + s, x + s * .3, y - s, 2)
    T.ret(x - s * .3, y - s, s * .6, 2); T.ret(x - s * .8, y + s - 1, s * 1.6, 2); T.linha(x, y + s * .6, x + s * .7, y - s * .6, 2)
  end,
}
function X.altura(H, e2) return H >= 250 * e2 and floor(46 * e2) or 0 end

function X.desenha(A, y, W, h, t, tm, e2)
  local st = A.trans or X.estado(A)
  T.cor(tm.painel); T.ret(0, y, W, h)
  local lista = {
    { "inicio", "Início", X.inicio }, { "parar", "Parar", X.parar }, { "tocar", "Tocar", X.tocar, A.play and not A.grava, tm.ancora },
    { "pausar", "Pausar", X.pausar, A.pausa, tm.realce }, { "gravar", "Gravar", X.gravar, A.grava, tm.gravando },
    { "loop", "Loop", X.loop, st.loop, tm.ancora }, { "clique", "Clique", X.clique, st.clique, tm.ancora } }
  local texto = W >= 760 * e2
  local s, bh, vao, pad = 7 * e2, h - 12 * e2, 6 * e2, 11 * e2
  local ws, tot = {}, -vao
  for i, b in ipairs(lista) do ws[i] = s * 2 + pad * 2 + (texto and T.medida(F.ui, b[2]) + 7 * e2 or 0); tot = tot + ws[i] + vao end
  local x = max(6 * e2, floor((W - tot) / 2))
  local x_ini = x
  for i, b in ipairs(lista) do
    local by, w = y + (h - bh) / 2, ws[i]
    local sobre = gfx.mouse_x >= x and gfx.mouse_x < x + w and gfx.mouse_y >= by and gfx.mouse_y < by + bh
    T.cor(b[4] and b[5] or sobre and tm.botao2 or tm.botao)
    gfx.roundrect(x, by, w, bh, 5 * e2, 1); T.ret(x + 1, by + 1, w - 1, bh - 1)
    T.cor(b[4] and tm.marca or b[1] == "gravar" and tm.gravando or tm.texto)
    ICONE[b[1]](x + pad + s, by + bh / 2, s)
    if texto then T.cor(b[4] and tm.marca or tm.texto); T.txt(F.ui, b[2], x + pad + s * 2 + 7 * e2, by + bh / 2 - gfx.texth / 2) end
    local acao = b[3]
    A.zonas[#A.zonas + 1] = { x, by, w, bh, function(zx) acao(A, zx, by); A.sujo = true; A.devolve_foco() end, nome = b[1] }
    x = x + w + vao
  end
  -- esquerda: relógio; direita: o que está armado
  local seg = max(0, t)
  local rel = ("%d:%02d"):format(floor(seg / 60), floor(seg % 60))
  local rw = T.medida(F.ui_b, rel)
  if 12 * e2 + rw < x_ini - 8 * e2 then T.cor(tm.texto); T.txt(F.ui_b, rel, 12 * e2, y + h / 2 - gfx.texth / 2) end
  local n = #st.armadas
  local a = n == 0 and "nenhuma faixa armada" or n == 1 and "armada: " .. st.armadas[1] or n .. " faixas armadas"
  local livre = W - x - 12 * e2
  if livre > 90 * e2 then
    a = T.corta(F.ui, a, livre)
    T.cor(n > 0 and tm.gravando or tm.apagado); T.txt(F.ui, a, W - 12 * e2 - T.medida(F.ui, a), y + h / 2 - gfx.texth / 2)
  end
end
return X
