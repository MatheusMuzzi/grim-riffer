-- projeto.lua: tudo que conversa com o projeto do REAPER (mapa de tempo, faixas, marcadores, gravação dos dados).
-- Só lê o projeto, com duas exceções explícitas: guardar os dados do Grim Riffer (ProjExtState) e
-- "aplicar BPM e compassos", que só roda por pedido do usuário.
local U = require("util")
local M = require("modelo")
local J = {}
local SEC = "Teleprompter_Tab" -- nome antigo do app; mudar aqui faz os projetos já salvos perderem a tab

function J.mapa(proj)
  local r = reaper
  return {
    compasso = function(t) local b, m, cml, _, den = r.TimeMap2_timeToBeats(proj, t); return m, b, cml, den end,
    tempo = function(m, b) if m < 0 then return r.TimeMap2_beatsToTime(proj, 0, 0) end return r.TimeMap2_beatsToTime(proj, b or 0, m) end,
    info = function(m) local _, _, _, num, den = r.TimeMap_GetMeasureInfo(proj, math.max(0, m)); return num, den end,
    qn = function(t) return r.TimeMap2_timeToQN(proj, t) end,
    t_qn = function(q) return r.TimeMap2_QNToTime(proj, q) end,
    cheio = function(t) local _, _, _, f = r.TimeMap2_timeToBeats(proj, t); return f end,
  }
end

-- Número que a régua do REAPER mostra para o primeiro compasso (o projeto pode começar em outro número)
function J.primeiro_numero(proj)
  local s = reaper.format_timestr_pos(reaper.TimeMap2_beatsToTime(proj, 0, 0), "", 2)
  return math.tointeger(tonumber(s:match("^%-?%d+") or "1")) or 1
end

function J.faixas(proj)
  local r = {}
  for i = 0, reaper.CountTracks(proj) - 1 do
    local t = reaper.GetTrack(proj, i)
    local _, nome = reaper.GetTrackName(t)
    r[#r + 1] = { id = reaper.GetTrackGUID(t), nome = nome, armada = reaper.GetMediaTrackInfo_Value(t, "I_RECARM") == 1, n = i + 1 }
  end
  return r
end

function J.marcadores(proj)
  local r, i = {}, 0
  while true do
    local ok, reg, pos, _, nome = reaper.EnumProjectMarkers3(proj, i)
    if ok == 0 then break end
    if nome ~= "" then r[#r + 1] = { t = pos, nome = nome, regiao = reg } end
    i = i + 1
    if i > 2000 then break end
  end
  return r
end

---------------------------------------------------------------- dados salvos no .RPP
local PEDACO = 8000
function J.salva(proj, chave, tab)
  local s = U.escapa(U.serializa(tab))
  local n = math.ceil(#s / PEDACO)
  local _, antes = reaper.GetProjExtState(proj, SEC, chave .. "_n")
  for i = 1, n do reaper.SetProjExtState(proj, SEC, chave .. "_" .. i, s:sub((i - 1) * PEDACO + 1, i * PEDACO)) end
  for i = n + 1, tonumber(antes) or 0 do reaper.SetProjExtState(proj, SEC, chave .. "_" .. i, "") end
  reaper.SetProjExtState(proj, SEC, chave .. "_n", tostring(n))
  reaper.MarkProjectDirty(proj)
  return s
end
-- Texto guardado, como está: serve para notar que o projeto foi trocado, revertido ou desfeito
function J.bruto(proj, chave)
  local ok, n = reaper.GetProjExtState(proj, SEC, chave .. "_n")
  n = ok > 0 and tonumber(n) or 0
  if n < 1 then return "" end
  local t = {}
  for i = 1, n do local _, s = reaper.GetProjExtState(proj, SEC, chave .. "_" .. i); t[i] = s end
  return table.concat(t)
end
function J.carrega(proj, chave)
  local s = J.bruto(proj, chave)
  return s ~= "" and U.desserializa(U.desescapa(s)) or nil, s
end
function J.caminho() local _, cam = reaper.EnumProjects(-1); return cam or "" end
function J.pasta(proj, cam) return (cam or J.caminho()):match("^(.*)[/\\][^/\\]+$") or "" end

---------------------------------------------------------------- MIDI do item selecionado
function J.midi_selecionado(proj)
  local item = reaper.GetSelectedMediaItem(proj, 0)
  local take = item and reaper.GetActiveTake(item)
  if not take or not reaper.TakeIsMIDI(take) then U.falha("Selecione um item MIDI no projeto e tente de novo.") end
  local _, n = reaper.MIDI_CountEvts(take)
  if n == 0 then U.falha("O item MIDI selecionado não tem notas.") end
  local ini = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
  local fim = ini + reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  local notas = {}
  for i = 0, n - 1 do
    local ok, _, muda, p0, p1, _, alt = reaper.MIDI_GetNote(take, i)
    if ok and not muda then
      local q0, q1 = reaper.MIDI_GetProjQNFromPPQPos(take, p0), reaper.MIDI_GetProjQNFromPPQPos(take, p1)
      local t0 = reaper.TimeMap2_QNToTime(proj, q0)
      if t0 >= ini - 1e-4 and t0 < fim - 1e-4 then notas[#notas + 1] = { qn0 = q0, qn1 = q1, midi = alt } end
    end
  end
  if #notas == 0 then U.falha("Nenhuma nota dentro do item MIDI selecionado.") end
  local _, m0 = reaper.TimeMap2_timeToBeats(proj, ini + 1e-6)
  local _, m1 = reaper.TimeMap2_timeToBeats(proj, fim - 1e-6)
  local comps = {}
  for m = m0, math.max(m0, math.min(m1, m0 + 3000)) do
    local _, q0, q1, num, den = reaper.TimeMap_GetMeasureInfo(proj, m)
    comps[#comps + 1] = { num = num, den = den, qn0 = q0, qn1 = q1 }
  end
  local _, nome = reaper.GetTrackName(reaper.GetMediaItem_Track(item))
  return notas, comps, m0, nome
end

---------------------------------------------------------------- aplicar andamento e fórmulas do arquivo (altera o projeto)
function J.resumo_andamento(proj, m0)
  local t0 = reaper.TimeMap2_beatsToTime(proj, 0, m0)
  local n = 0
  for i = 0, reaper.CountTempoTimeSigMarkers(proj) - 1 do
    local _, t = reaper.GetTempoTimeSigMarker(proj, i); if t >= t0 - 1e-6 then n = n + 1 end
  end
  return n, reaper.CountMediaItems(proj), t0
end

function J.aplica_andamento(proj, mus, seq, m0)
  local _, _, t0 = J.resumo_andamento(proj, m0)
  reaper.Undo_BeginBlock2(proj)
  reaper.PreventUIRefresh(1)
  local ok, e = pcall(function()
    for i = reaper.CountTempoTimeSigMarkers(proj) - 1, 0, -1 do
      local _, t = reaper.GetTempoTimeSigMarker(proj, i)
      if t >= t0 - 1e-6 then reaper.DeleteTempoTimeSigMarker(proj, i) end
    end
    local por_c = {}
    for _, t in ipairs(mus.tempos) do por_c[t.compasso] = por_c[t.compasso] or {}; table.insert(por_c[t.compasso], t) end
    local bpm, num, den, t = mus.tempo, nil, nil, t0
    for _, s in ipairs(seq) do
      local c = mus.compassos[s.c]
      local qn = c.num * 4 / c.den
      local muds = por_c[s.c] or {}
      local novo = bpm
      if muds[1] and muds[1].pos <= 1e-6 then novo = muds[1].bpm end
      if c.num ~= num or c.den ~= den then
        reaper.SetTempoTimeSigMarker(proj, -1, t, -1, -1, novo, c.num, c.den, false); num, den = c.num, c.den
      elseif novo ~= bpm then reaper.SetTempoTimeSigMarker(proj, -1, t, -1, -1, novo, 0, 0, false) end
      bpm = novo
      local feito = 0
      for _, x in ipairs(muds) do
        if x.pos > 1e-6 and x.pos < 1 then
          t = t + (x.pos - feito) * qn * 60 / bpm; feito = x.pos; bpm = x.bpm
          reaper.SetTempoTimeSigMarker(proj, -1, t, -1, -1, bpm, 0, 0, false)
        end
      end
      t = t + (1 - feito) * qn * 60 / bpm
    end
  end)
  reaper.PreventUIRefresh(-1)
  reaper.UpdateTimeline()
  reaper.Undo_EndBlock2(proj, "Grim Riffer: aplicar BPM e compassos do arquivo", -1)
  if not ok then error(e, 0) end
end

return J
