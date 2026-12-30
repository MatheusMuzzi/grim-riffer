-- util.lua: leitura binária, texto, serialização segura e caminhos. Lógica pura (não usa reaper.*).
local U = {}

-- Erro "amigável": o texto vai para a janela, sem rastreio técnico.
function U.falha(msg) error({ amigavel = msg }, 0) end
function U.texto_erro(e)
  if type(e) == "table" and e.amigavel then return e.amigavel end
  return "Erro inesperado: " .. tostring(e)
end

---------------------------------------------------------------- leitor binário (little-endian)
local L = {}
L.__index = L
function U.leitor(s, pos) return setmetatable({ s = s, p = pos or 1, n = #s }, L) end
function L:precisa(k)
  if k < 0 or self.p + k - 1 > self.n then
    U.falha("O arquivo termina antes do esperado (parece cortado ou corrompido).")
  end
end
function L:u8() self:precisa(1); local b = self.s:byte(self.p); self.p = self.p + 1; return b end
function L:i8() local b = self:u8(); return b > 127 and b - 256 or b end
function L:i16() self:precisa(2); local v = string.unpack("<i2", self.s, self.p); self.p = self.p + 2; return v end
function L:i32() self:precisa(4); local v = string.unpack("<i4", self.s, self.p); self.p = self.p + 4; return v end
function L:f64() self:precisa(8); local v = string.unpack("<d", self.s, self.p); self.p = self.p + 8; return v end
function L:pula(k) self:precisa(k); self.p = self.p + k end
function L:bytes(k) self:precisa(k); local r = self.s:sub(self.p, self.p + k - 1); self.p = self.p + k; return r end
function L:resta() return self.n - self.p + 1 end

---------------------------------------------------------------- texto
local cp1252 = { [0x80]=0x20AC,[0x82]=0x201A,[0x83]=0x0192,[0x84]=0x201E,[0x85]=0x2026,[0x86]=0x2020,[0x87]=0x2021,
  [0x88]=0x02C6,[0x89]=0x2030,[0x8A]=0x0160,[0x8B]=0x2039,[0x8C]=0x0152,[0x8E]=0x017D,[0x91]=0x2018,[0x92]=0x2019,
  [0x93]=0x201C,[0x94]=0x201D,[0x95]=0x2022,[0x96]=0x2013,[0x97]=0x2014,[0x98]=0x02DC,[0x99]=0x2122,[0x9A]=0x0161,
  [0x9B]=0x203A,[0x9C]=0x0153,[0x9E]=0x017E,[0x9F]=0x0178 }
-- Guitar Pro 3-5 grava em página de código do Windows; se já for UTF-8 válido, mantém.
function U.para_utf8(s)
  if not s:find("[\128-\255]") then return s end
  if utf8.len(s) then return s end
  return (s:gsub("[\128-\255]", function(c) local b = c:byte(); return utf8.char(cp1252[b] or b) end))
end

function U.apara(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local sem_acento = {}
for base, lista in pairs({ a="áàâãäåÁÀÂÃÄÅ", e="éèêëÉÈÊË", i="íìîïÍÌÎÏ", o="óòôõöÓÒÔÕÖ", u="úùûüÚÙÛÜ", c="çÇ", n="ñÑ" }) do
  for _, c in utf8.codes(lista) do sem_acento[utf8.char(c)] = base end
end
function U.normaliza(s)
  s = U.para_utf8(s)
  s = s:gsub(utf8.charpattern, function(c) return sem_acento[c] end)
  return s:lower()
end

function U.linhas(s)
  local r = {}
  s = s:gsub("\r\n", "\n"):gsub("\r", "\n")
  for l in (s .. "\n"):gmatch("(.-)\n") do r[#r + 1] = l end
  if r[#r] == "" then r[#r] = nil end
  return r
end

-- Remove BOM e converte UTF-16 (alguns .txt/.lrc do Windows) para UTF-8.
function U.texto_de_arquivo(s)
  if s:sub(1, 3) == "\239\187\191" then return s:sub(4) end
  local le = s:sub(1, 2) == "\255\254"
  if le or s:sub(1, 2) == "\254\255" then
    local t, i = {}, 3
    local fmt = le and "<I2" or ">I2"
    while i + 1 <= #s do
      local c = string.unpack(fmt, s, i); i = i + 2
      if c >= 0xD800 and c < 0xDC00 and i + 1 <= #s then
        local d = string.unpack(fmt, s, i); i = i + 2
        c = 0x10000 + (c - 0xD800) * 0x400 + (d - 0xDC00)
      end
      t[#t + 1] = (c < 0xD800 or c > 0xDFFF) and utf8.char(c) or "?"
    end
    return table.concat(t)
  end
  return U.para_utf8(s)
end

---------------------------------------------------------------- serialização (sem executar código ao ler)
local function ser(v, b)
  local t = type(v)
  if t == "string" then b[#b + 1] = "s" .. #v .. ":" .. v
  elseif t == "number" then b[#b + 1] = "n" .. (math.type(v) == "integer" and ("%d"):format(v) or ("%.17g"):format(v)) .. ";"
  elseif t == "boolean" then b[#b + 1] = v and "T" or "F"
  elseif t == "table" then
    b[#b + 1] = "{"
    for k, x in pairs(v) do
      local tx = type(x)
      if tx == "string" or tx == "number" or tx == "boolean" or tx == "table" then ser(k, b); ser(x, b) end
    end
    b[#b + 1] = "}"
  end
end
function U.serializa(v) local b = {}; ser(v, b); return table.concat(b) end

local function des(s, p, prof)
  if prof > 40 then error("profundo") end
  local c = s:sub(p, p)
  if c == "s" then
    local a, e, n = s:find("^(%d+):", p + 1)
    n = tonumber(n); local v = s:sub(e + 1, e + n)
    if #v ~= n then error("curto") end
    return v, e + n + 1
  elseif c == "n" then
    local a, e, n = s:find("^([^;]+);", p + 1)
    return math.tointeger(tonumber(n)) or tonumber(n), e + 1
  elseif c == "T" then return true, p + 1
  elseif c == "F" then return false, p + 1
  elseif c == "{" then
    local t = {}; p = p + 1
    while s:sub(p, p) ~= "}" do
      if p > #s then error("aberto") end
      local k, v
      k, p = des(s, p, prof + 1); v, p = des(s, p, prof + 1)
      t[k] = v
    end
    return t, p + 1
  end
  error("tipo")
end
function U.desserializa(s)
  local ok, v = pcall(des, s, 1, 0)
  if ok then return v end
end

-- O .RPP guarda ExtState em linhas: escapa tudo que não for texto simples.
function U.escapa(s) return (s:gsub("[^%w%-_%.:;{}]", function(c) return ("%%%02X"):format(c:byte()) end)) end
function U.desescapa(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end

---------------------------------------------------------------- arquivos e caminhos
function U.le_arquivo(cam, limite)
  local f, e = io.open(cam, "rb")
  if not f then U.falha("Não consegui abrir o arquivo:\n" .. cam) end
  local tam = f:seek("end"); f:seek("set")
  if not tam or tam > (limite or 64 * 1024 * 1024) then f:close(); U.falha("O arquivo é grande demais para ser uma tablatura ou letra.") end
  local s = f:read("a"); f:close()
  if not s then U.falha("Não consegui ler o arquivo:\n" .. cam) end
  return s
end
function U.existe(cam) local f = io.open(cam, "rb"); if f then f:close() return true end return false end
function U.nome_arquivo(cam) return cam:match("([^/\\]+)$") or cam end
function U.extensao(cam) return (cam:match("%.([^%./\\]+)$") or ""):lower() end

-- Caminho relativo à pasta do projeto quando o arquivo está dentro dela (ou perto dela).
-- No Windows sai com "/", para o projeto também abrir no Mac.
function U.relativo(cam, pasta)
  if not pasta or pasta == "" then return cam end
  local win = cam:match("^%a:[/\\]") or cam:match("^\\\\")
  local base = pasta:gsub("[/\\]+$", "")
  local subidas = ""
  for _ = 0, 2 do
    if base == "" then break end
    local pre = base .. "/"
    if cam:gsub("\\", "/"):sub(1, #pre) == pre:gsub("\\", "/") then
      local resto = cam:sub(#pre + 1)
      if win then resto = resto:gsub("\\", "/") end
      return subidas .. resto
    end
    base = base:match("^(.*)[/\\][^/\\]+$") or ""
    subidas = subidas .. "../"
  end
  return cam
end
function U.absoluto(cam, pasta)
  if cam:match("^[/\\]") or cam:match("^%a:[/\\]") then return cam end
  if not pasta or pasta == "" then return cam end
  local base = pasta:gsub("[/\\]+$", "")
  while cam:sub(1, 3) == "../" do base = base:match("^(.*)[/\\][^/\\]+$") or base; cam = cam:sub(4) end
  return base .. "/" .. cam
end

function U.limita(v, a, b) return v < a and a or v > b and b or v end
function U.copia(t) if type(t) ~= "table" then return t end local r = {} for k, v in pairs(t) do r[k] = U.copia(v) end return r end

return U
