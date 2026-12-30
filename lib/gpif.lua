-- gpif.lua: leitor de Guitar Pro 7/8 (.gp, zip com score.gpif em XML) e 6 (.gpx). Lógica pura.
local U = require("util")
local M = require("modelo")
local Z = require("zip")
local G = {}

---------------------------------------------------------------- XML mínimo
local ENT = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }
local function ent(s)
  if not s:find("&", 1, true) then return s end
  return (s:gsub("&(#?x?)(%w+);", function(p, c)
    if p == "" then return ENT[c] end
    local n = tonumber(c, p == "#x" and 16 or 10)
    return n and n < 0x110000 and utf8.char(n) or ""
  end))
end
-- partes pesadas que não interessam ao Grim Riffer
local IGNORA = { RSE = true, ScoreViews = true, Assets = true, XProperties = true, Diagram = true, PageSetup = true,
  Sounds = true, PlaybackState = true, AudioEngineState = true, BackingTrack = true, MultiVoice = true, EmbeddedFile = true }

function G.xml(s)
  local raiz = { n = "#", }
  local pilha, topo, no = { raiz }, 1, raiz
  local p, find, sub = 1, string.find, string.sub
  while true do
    local a = find(s, "<", p, true)
    if not a then break end
    if a > p then
      local t = sub(s, p, a - 1)
      if find(t, "%S") then no.t = (no.t or "") .. ent(t) end
    end
    if sub(s, a, a + 8) == "<![CDATA[" then
      local f = find(s, "]]>", a + 9, true) or U.falha("XML da partitura está incompleto.")
      no.t = (no.t or "") .. sub(s, a + 9, f - 1); p = f + 3
    elseif sub(s, a, a + 3) == "<!--" then
      local _, f = find(s, "-->", a + 4, true); p = (f or U.falha("XML da partitura está incompleto.")) + 1
    else
      local _, f, barra, nome, resto = find(s, "^<([/!%?]?)([%w_:%-%.]*)([^>]*)>", a)
      if not f then U.falha("XML da partitura está incompleto ou corrompido.") end
      if barra == "/" then
        if no.n ~= nome then U.falha("XML da partitura está corrompido (perto de " .. nome .. ").") end
        topo = topo - 1; no = pilha[topo]
      elseif barra == "" then
        local fecha = sub(resto, -1) == "/"
        if IGNORA[nome] then
          if not fecha then local _, g = find(s, "</" .. nome .. ">", f, true); f = g or U.falha("XML da partitura está incompleto.") end
        else
          local novo = { n = nome, a = resto ~= "" and resto ~= "/" and resto or nil }
          no[#no + 1] = novo
          if not fecha then topo = topo + 1; pilha[topo] = novo; no = novo end
        end
      end
      p = f + 1
    end
  end
  if topo ~= 1 then U.falha("XML da partitura está incompleto (arquivo cortado?).") end
  return raiz
end

local function filho(no, nome) if no then for i = 1, #no do if no[i].n == nome then return no[i] end end end end
local function texto(no, nome) local f = filho(no, nome); return f and f.t end
local function atr(no, nome) local v = no and no.a and no.a:match("[%s]" .. nome .. '%s*=%s*"([^"]*)"') ; return v and ent(v) end
local function lista(s) local r = {} for x in (s or ""):gmatch("%S+") do r[#r + 1] = x end return r end
local function por_id(no) local r = {} if no then for i = 1, #no do local id = atr(no[i], "id"); if id then r[id] = no[i] end end end return r end
local function props(no)
  local r = {}
  local ps = filho(no, "Properties")
  if ps then for i = 1, #ps do local nome = atr(ps[i], "name"); if nome then r[nome] = ps[i] end end end
  return r
end
local function pnum(p, campo) return p and tonumber(texto(p, campo)) end

local VALOR = { Whole = 1, Half = 2, Quarter = 4, Eighth = 8, ["16th"] = 16, ["32nd"] = 32, ["64th"] = 64, ["128th"] = 128, ["256th"] = 256,
  Long = 1, DoubleWhole = 1 }
local HARM = { Natural = "natural", Artificial = "artificial", Pinch = "pinch", Tap = "tap", Semi = "semi", Feedback = "feedback" }

local function pontos_bend(o, m, d, oo, m1, m2, dd)
  local function pc(x, pad) return U.limita((x or pad) / 100, 0, 1) end
  return { { pc(oo, 0), (o or 0) / 100 }, { pc(m1, 50), (m or 0) / 100 }, { pc(m2, 50), (m or 0) / 100 }, { pc(dd, 100), (d or 0) / 100 } }
end

function G.le_xml(s, rotulo)
  local g = filho(G.xml(s), "GPIF") or U.falha("O arquivo não contém uma partitura do Guitar Pro.")
  local mus = M.nova(rotulo)
  local sc = filho(g, "Score")
  mus.titulo = texto(sc, "Title") or ""; mus.subtitulo = texto(sc, "SubTitle") or ""; mus.artista = texto(sc, "Artist") or ""; mus.album = texto(sc, "Album") or ""
  local bars, voices, beats, notes, rhythms = por_id(filho(g, "Bars")), por_id(filho(g, "Voices")), por_id(filho(g, "Beats")),
    por_id(filho(g, "Notes")), por_id(filho(g, "Rhythms"))

  -- pistas (cada pauta de uma pista conta como um "bar" dentro do MasterBar)
  local ordem = lista(texto(filho(g, "MasterTrack"), "Tracks"))
  local tracks = por_id(filho(g, "Tracks"))
  if #ordem == 0 then for _, t in ipairs(filho(g, "Tracks") or {}) do ordem[#ordem + 1] = atr(t, "id") end end
  local colunas = {}
  for _, id in ipairs(ordem) do
    local t = tracks[id]
    if t then
      local nome = U.apara(texto(t, "Name") or ""); if nome == "" then nome = "Pista " .. (#colunas + 1) end
      local tipo = (texto(filho(t, "InstrumentSet"), "Type") or "") .. " " .. (atr(filho(t, "Instrument"), "ref") or "")
      local perc = tipo:lower():find("drum") or tipo:lower():find("percussion") or nil
      local artic = {}
      for _, el in ipairs(filho(filho(t, "InstrumentSet"), "Elements") or {}) do
        for _, ar in ipairs(filho(el, "Articulations") or {}) do artic[#artic + 1] = tonumber(texto(ar, "OutputMidiNumber")) or 38 end
      end
      local acordes = {}
      local function pega_acordes(ps)
        for _, nomeCol in ipairs({ "DiagramCollection", "DiagramWorkingSet", "ChordCollection", "ChordWorkingSet" }) do
          for _, it in ipairs(filho(ps[nomeCol], "Items") or {}) do local i = atr(it, "id"); if i then acordes[i] = atr(it, "name") end end
        end
      end
      pega_acordes(props(t))
      local pautas = filho(t, "Staves")
      if not pautas or #pautas == 0 then pautas = { t } end
      local letra = filho(t, "Lyrics")
      for si, st in ipairs(pautas) do
        local ps = props(st)
        if not ps.Tuning then ps.Tuning = props(t).Tuning end
        pega_acordes(ps)
        local cordas = {}
        local af = lista(texto(ps.Tuning, "Pitches"))
        for i = #af, 1, -1 do cordas[#cordas + 1] = tonumber(af[i]) end
        local p = { nome = nome .. (#pautas > 1 and (" (pauta " .. si .. ")") or ""), cordas = cordas, compassos = {}, percussao = perc and true or nil,
          capo = pnum(ps.CapoFret, "Fret") or 0, _artic = artic, _acordes = acordes }
        if perc then p.cordas = { 0, 0, 0, 0, 0, 0 } elseif #cordas == 0 then p.sem_tab = true end
        mus.pistas[#mus.pistas + 1] = p
        colunas[#colunas + 1] = p
        if si == 1 and letra and not mus.letra then
          local ls = {}
          for _, l in ipairs(letra) do
            if l.n == "Line" and (texto(l, "Text") or ""):find("%S") then ls[#ls + 1] = { compasso = (tonumber(texto(l, "Offset")) or 0) + 1, texto = texto(l, "Text") } end
          end
          if #ls > 0 then mus.letra = { pista = #mus.pistas, linhas = ls } end
        end
      end
    end
  end

  -- notas e tempos, com cache por id (o formato reutiliza elementos)
  local function ritmo(id)
    local r = rhythms[id]
    local val = VALOR[texto(r, "NoteValue") or "Quarter"] or 4
    local pt = tonumber(atr(filho(r, "AugmentationDot"), "count")) or 0
    local tp = filho(r, "PrimaryTuplet")
    local tn, td
    if tp then tn, td = tonumber(atr(tp, "num") or texto(tp, "Num")), tonumber(atr(tp, "den") or texto(tp, "Den")) end
    if tn == td then tn, td = nil, nil end
    return val, math.min(pt, 2), tn, td
  end
  local function nota(id, p, ordemNota)
    local x = notes[id]
    if not x then return nil end
    local ps = props(x)
    local n = {}
    if p.percussao then
      local ia = tonumber(texto(x, "InstrumentArticulation"))
      n.midi = ia and ia >= 0 and p._artic[ia + 1] or pnum(ps.Midi, "Number") or 38
      n.corda = math.min(6, ordemNota); n.casa = n.midi
    else
      local c = pnum(ps.String, "String")
      n.casa = pnum(ps.Fret, "Fret")
      if c and #p.cordas > 0 then
        n.corda = #p.cordas - c
        if n.corda < 1 or n.corda > #p.cordas then return nil end
      else n.midi = pnum(ps.Midi, "Number"); if not n.midi then return nil end end
    end
    local tie = filho(x, "Tie")
    if tie and atr(tie, "destination") == "true" then n.lig = true end
    if ps.Muted and filho(ps.Muted, "Enable") then n.morta = true end
    if ps.PalmMuted and filho(ps.PalmMuted, "Enable") then n.pm = true end
    if ps.HopoOrigin and filho(ps.HopoOrigin, "Enable") then n.hopo = true end
    if ps.Tapped and filho(ps.Tapped, "Enable") then n.tap = true end
    if ps.LeftHandTapped and filho(ps.LeftHandTapped, "Enable") then n.tap_esq = true end
    if ps.Slide then local f = pnum(ps.Slide, "Flags") or 0; if f & 63 ~= 0 then n.slide = f & 63 end end
    if ps.Bended and filho(ps.Bended, "Enable") then
      local function f(k) return pnum(ps[k], "Float") end
      n.bend = { pontos = pontos_bend(f("BendOriginValue"), f("BendMiddleValue"), f("BendDestinationValue"),
        f("BendOriginOffset"), f("BendMiddleOffset1"), f("BendMiddleOffset2"), f("BendDestinationOffset")) }
    end
    if ps.HarmonicType then n.harm = HARM[texto(ps.HarmonicType, "HType") or ""]; n.harm_casa = pnum(ps.HarmonicFret, "HFret")
    elseif ps.Harmonic and filho(ps.Harmonic, "Enable") then n.harm = "natural" end
    if filho(x, "LetRing") then n.letring = true end
    if filho(x, "Vibrato") then n.vib = true end
    if filho(x, "AntiAccent") then n.fantasma = true end
    local ac = tonumber(texto(x, "Accent")) or 0
    if ac & 1 ~= 0 then n.stac = true end
    if ac & 4 ~= 0 then n.acento = 2 elseif ac & 8 ~= 0 then n.acento = 1 end
    local tr = tonumber(texto(x, "Trill"))
    if tr and n.corda and not p.percussao then n.trinado = tr - (p.cordas[n.corda] or 0) - (p.capo or 0) end
    return n
  end
  local function tempo(id, p)
    local x = beats[id]
    if not x then return nil end
    local b = { notas = {} }
    b.val, b.pontos, b.tn, b.td = ritmo(atr(filho(x, "Rhythm"), "ref"))
    for i, nid in ipairs(lista(texto(x, "Notes"))) do b.notas[#b.notas + 1] = nota(nid, p, i) end
    if #b.notas == 0 then b.pausa = true end
    b.texto = texto(x, "FreeText")
    local ch = texto(x, "Chord"); if ch then b.acorde = p._acordes[ch] end
    local ps = props(x)
    local fd = texto(x, "Fadding"); if fd == "FadeIn" then b.fade = true end
    if ps.Slapped then b.slap = true end
    if ps.Popped then b.pop = true end
    if ps.VibratoWTremBar then b.vib = true end
    if ps.PickStroke then b.palheta = texto(ps.PickStroke, "Direction") == "Up" and "cima" or "baixo" end
    if ps.Brush then b.batida = texto(ps.Brush, "Direction") == "Up" and "cima" or "baixo" end
    if ps.Rasgueado then b.rasgueado = true end
    if texto(x, "Arpeggio") then b.batida = texto(x, "Arpeggio") == "Up" and "cima" or "baixo" end
    local wh = filho(x, "Whammy")
    if wh then
      local function f(k) return tonumber(atr(wh, k)) end
      b.alavanca = pontos_bend(f("originValue"), f("middleValue"), f("destinationValue"), f("originOffset"), f("middleOffset1"), f("middleOffset2"), f("destinationOffset"))
    elseif ps.WhammyBar and filho(ps.WhammyBar, "Enable") then
      local function f(k) return pnum(ps[k], "Float") end
      b.alavanca = pontos_bend(f("WhammyBarOriginValue"), f("WhammyBarMiddleValue"), f("WhammyBarDestinationValue"),
        f("WhammyBarOriginOffset"), f("WhammyBarMiddleOffset1"), f("WhammyBarMiddleOffset2"), f("WhammyBarDestinationOffset"))
    end
    local tm = texto(x, "Tremolo")
    if tm then for _, n in ipairs(b.notas) do n.trem = ({ ["1/2"] = 1, ["1/4"] = 2, ["1/8"] = 3 })[tm] or 2 end end
    for _, n in ipairs(b.notas) do if n.tap then b.tap = true end end
    local gr = texto(x, "GraceNotes")
    b.dur = M.dur_ticks(b.val, b.pontos, b.tn, b.td)
    if gr then b._grace = gr end
    return b
  end
  local function voz(id, p)
    local x = voices[id]
    if not x then return {} end
    local r, t, pend = {}, 0, nil
    for _, bid in ipairs(lista(texto(x, "Beats"))) do
      local b = tempo(bid, p)
      if b then
        if b._grace then pend = pend or {}; pend[#pend + 1] = b
        else
          b.ini = t; t = t + b.dur
          if pend then -- as apojaturas viram enfeite da nota seguinte na mesma corda
            for _, g in ipairs(pend) do for _, gn in ipairs(g.notas) do
              local alvo
              for _, n in ipairs(b.notas) do if n.corda == gn.corda and not n.grace then alvo = n end end
              alvo = alvo or b.notas[1]
              if alvo and gn.casa then
                local e = { casa = gn.casa, corda = gn.corda, morta = gn.morta, hopo = gn.hopo, slide = gn.slide and true or nil, bend = gn.bend and true or nil, no_tempo = g._grace == "OnBeat" or nil }
                if alvo.grace then alvo.grace.mais = alvo.grace.mais or {}; table.insert(alvo.grace.mais, e) else alvo.grace = e end
              end
            end end
            pend = nil
          end
          r[#r + 1] = b
        end
      end
    end
    return r
  end

  local mbs = filho(g, "MasterBars") or {}
  local num, den = 4, 4
  for i, mb in ipairs(mbs) do
    local c = {}
    local a, b = (texto(mb, "Time") or ""):match("(%d+)%s*/%s*(%d+)")
    if a then num, den = tonumber(a), tonumber(b) end
    if num < 1 or num > 64 or den < 1 or den > 64 then U.falha("Fórmula de compasso inválida no compasso " .. i .. ".") end
    c.num, c.den = num, den
    local k = filho(mb, "Key")
    c.tom = U.limita(tonumber(texto(k, "AccidentalCount")) or 0, -7, 7); c.menor = texto(k, "Mode") == "Minor"
    local rp = filho(mb, "Repeat")
    if rp then
      if atr(rp, "start") == "true" then c.rep_ini = true end
      if atr(rp, "end") == "true" then c.rep_fim = math.max(2, tonumber(atr(rp, "count")) or 2) end
    end
    for _, e in ipairs(lista(texto(mb, "AlternateEndings"))) do e = tonumber(e); if e and e >= 1 and e <= 16 then c.alt = (c.alt or 0) | 1 << (e - 1) end end
    local sec = filho(mb, "Section")
    if sec then
      local l, t = U.apara(texto(sec, "Letter") or ""), U.apara(texto(sec, "Text") or "")
      c.secao = l ~= "" and t ~= "" and (l .. " · " .. t) or (l ~= "" and l or t); if c.secao == "" then c.secao = nil end
    end
    if filho(mb, "DoubleBar") then c.barra_dupla = true end
    for _, d in ipairs(filho(mb, "Directions") or {}) do
      if d.t then
        local campo = d.n == "Target" and "alvos" or d.n == "Jump" and "saltos"
        if campo then c[campo] = c[campo] or {}; table.insert(c[campo], U.apara(d.t)) end
      end
    end
    local tf = texto(mb, "TripletFeel"); if tf and tf ~= "NoTripletFeel" then c.swing = tf end
    mus.compassos[i] = c
    for j, bid in ipairs(lista(texto(mb, "Bars"))) do
      local p = colunas[j]
      if p then
        local vozes = {}
        local bar = bars[bid]
        for vi, vid in ipairs(lista(texto(bar, "Voices"))) do
          local vz = vid ~= "-1" and voz(vid, p) or {}
          local som = false
          for _, b in ipairs(vz) do if not b.pausa then som = true end end
          if vi == 1 or som then
            if #vz == 1 and vz[1].pausa then vz[1].inteira = true; vz[1].dur = M.ticks_compasso(c) end
            vozes[#vozes + 1] = vz
          end
        end
        p.compassos[i] = { vozes = vozes }
      end
    end
  end
  for _, p in ipairs(mus.pistas) do p._artic, p._acordes = nil, nil end

  local FATOR = { 0.5, 1, 1.5, 2, 3 }
  for _, a in ipairs(filho(filho(g, "MasterTrack"), "Automations") or {}) do
    if texto(a, "Type") == "Tempo" then
      local v, un = (texto(a, "Value") or ""):match("([%d%.]+)%s*(%d*)")
      v = tonumber(v)
      if v and v > 0 then
        v = v * (FATOR[tonumber(un) or 2] or 1)
        local cb, pos = (tonumber(texto(a, "Bar")) or 0) + 1, tonumber(texto(a, "Position")) or 0
        if cb == 1 and pos == 0 then mus.tempo = v
        elseif mus.compassos[cb] then mus.tempos[#mus.tempos + 1] = { compasso = cb, pos = U.limita(pos, 0, 1), bpm = v, linear = texto(a, "Linear") == "true" or nil } end
      end
    end
  end
  table.sort(mus.tempos, function(a, b) if a.compasso ~= b.compasso then return a.compasso < b.compasso end return a.pos < b.pos end)
  return M.finaliza(mus)
end

function G.le_gp(s)
  local x = Z.extrai(s, "Content/score.gpif") or Z.extrai(s, "score.gpif")
  if not x then U.falha("Este .gp não tem partitura dentro (não parece ser do Guitar Pro 7/8).") end
  return G.le_xml(x, "Guitar Pro 7/8")
end
function G.le_gpx(s) return G.le_xml(Z.gpx(s), "Guitar Pro 6") end

return G
