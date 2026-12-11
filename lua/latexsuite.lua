-- latexsuite.lua
-- Lee archivos de snippets de LaTeX Suite (Obsidian) y los registra en LuaSnip.
-- Uso:  require("latexsuite").load({ "~/ruta/latex-snippets.js", "~/ruta/logic-snippets.js" })

local ls = require("luasnip")
local s, t, i, f = ls.snippet, ls.text_node, ls.insert_node, ls.function_node
local rep = require("luasnip.extras").rep

local M = {}

-- ---------------------------------------------------------------------------
-- 1. Node evalúa el .js (que es un módulo ES con `export default [...]`)
--    y lo devuelve como JSON. Los RegExp se pasan como { regex = source } y
--    las funciones se marcan (no se pueden ejecutar desde Lua).
-- ---------------------------------------------------------------------------
local NODE_SCRIPT = [[
import fs from 'node:fs';
const src = fs.readFileSync(process.argv[1], 'utf8');
const mod = await import('data:text/javascript;base64,' + Buffer.from(src).toString('base64'));
const out = mod.default.map(x => ({
  trigger: x.trigger instanceof RegExp ? { regex: x.trigger.source } : x.trigger,
  replacement: typeof x.replacement === 'function' ? { fn: true } : x.replacement,
  options: x.options || '',
  priority: x.priority,
}));
process.stdout.write(JSON.stringify(out));
]]

local function read_js(path)
  local out = vim.fn.system({ "node", "--input-type=module", "-e", NODE_SCRIPT, path })
  if vim.v.shell_error ~= 0 then
    vim.notify("latexsuite: falló node al leer " .. path .. "\n" .. out, vim.log.levels.ERROR)
    return {}
  end
  return vim.json.decode(out, { luanil = { object = true, array = true } })
end

-- ---------------------------------------------------------------------------
-- 2. Condiciones de modo (matemática / texto), usando vimtex
-- ---------------------------------------------------------------------------
local function in_math()
  return vim.fn["vimtex#syntax#in_mathzone"]() == 1
end
local function in_text()
  return not in_math()
end

-- ---------------------------------------------------------------------------
-- 3. Traducir el texto de reemplazo de LaTeX Suite a nodos de LuaSnip
--    LaTeX Suite:  $0 $1 $2 ... (se recorren en ese orden), ${1:defecto}, [[0]] = captura 1
--    LuaSnip:      i(1) i(2) ... y i(0) es la salida final -> corremos todo +1
-- ---------------------------------------------------------------------------
local function lines(str)
  return vim.split(str, "\n", { plain = true })
end

local function tokenize(str)
  local toks, buf = {}, {}
  local pos, n = 1, #str

  local function flush()
    if #buf > 0 then
      toks[#toks + 1] = { k = "text", v = table.concat(buf) }
      buf = {}
    end
  end

  while pos <= n do
    local c = str:sub(pos, pos)
    local digits = (c == "$") and str:match("^%d+", pos + 1) or nil

    if digits then
      -- $N
      flush()
      toks[#toks + 1] = { k = "ts", n = tonumber(digits) }
      pos = pos + 1 + #digits
    elseif c == "$" and str:sub(pos + 1, pos + 1) == "{" and str:match("^%d+", pos + 2) then
      -- ${N} o ${N:defecto}   (el defecto puede tener llaves anidadas)
      local d = str:match("^%d+", pos + 2)
      local p = pos + 2 + #d
      local nxt = str:sub(p, p)
      if nxt == "}" then
        flush()
        toks[#toks + 1] = { k = "ts", n = tonumber(d) }
        pos = p + 1
      elseif nxt == ":" then
        local depth, q = 1, p + 1
        while q <= n and depth > 0 do
          local ch = str:sub(q, q)
          if ch == "{" then
            depth = depth + 1
          elseif ch == "}" then
            depth = depth - 1
          end
          q = q + 1
        end
        flush()
        toks[#toks + 1] = { k = "ts", n = tonumber(d), def = str:sub(p + 1, q - 2) }
        pos = q
      else
        buf[#buf + 1] = c
        pos = pos + 1
      end
    elseif str:sub(pos, pos + 1) == "[[" and str:match("^%d+%]%]", pos + 2) then
      -- [[N]]: captura N (empieza en 0)
      local d = str:match("^%d+", pos + 2)
      flush()
      toks[#toks + 1] = { k = "cap", n = tonumber(d) }
      pos = pos + 4 + #d
    else
      buf[#buf + 1] = c
      pos = pos + 1
    end
  end
  flush()
  return toks
end

local function build_nodes(replacement)
  local toks = tokenize(replacement)

  -- cuántas veces aparece cada tabstop y cuál es el mayor
  local count, max_n = {}, -1
  for _, tk in ipairs(toks) do
    if tk.k == "ts" then
      count[tk.n] = (count[tk.n] or 0) + 1
      if tk.n > max_n then
        max_n = tk.n
      end
    end
  end

  -- Si el último elemento es el tabstop de mayor índice, vacío y único,
  -- lo usamos como salida (i(0)): evita tener que apretar Tab una vez de más.
  local exit_n
  local last = toks[#toks]
  if last and last.k == "ts" and not last.def and last.n == max_n and count[last.n] == 1 then
    exit_n = last.n
  end

  local nodes, seen = {}, {}
  for _, tk in ipairs(toks) do
    if tk.k == "text" then
      nodes[#nodes + 1] = t(lines(tk.v))
    elseif tk.k == "cap" then
      nodes[#nodes + 1] = f(function(_, snip)
        return snip.captures[tk.n + 1] or ""
      end)
    else
      if seen[tk.n] then
        -- repetido: en LaTeX Suite se espeja; en LuaSnip es rep()
        nodes[#nodes + 1] = rep(seen[tk.n])
      else
        local idx = (tk.n == exit_n) and 0 or (tk.n + 1)
        seen[tk.n] = idx
        nodes[#nodes + 1] = tk.def and i(idx, lines(tk.def)) or i(idx)
      end
    end
  end
  return nodes
end

-- ---------------------------------------------------------------------------
-- 4. Un snippet de LaTeX Suite -> un snippet de LuaSnip
-- ---------------------------------------------------------------------------
local function make_snippet(entry)
  local opts = entry.options or ""
  local function has(c)
    return opts:find(c, 1, true) ~= nil
  end

  local trig, engine = entry.trigger, "plain"
  if type(trig) == "table" then
    trig, engine = trig.regex, "ecma" -- RegExp literal de JS
  elseif has("r") then
    engine = "ecma" -- string que se interpreta como regex
  end

  local cond
  if has("t") then
    cond = in_text
  elseif has("m") or has("n") or has("M") then
    cond = in_math -- n y M se tratan igual que m (aproximación)
  end

  return s({
    trig = trig,
    trigEngine = engine,
    snippetType = has("A") and "autosnippet" or "snippet",
    wordTrig = has("w"), -- sin 'w', LaTeX Suite expande aunque haya letras antes
    priority = 1000 + (entry.priority or 0),
    condition = cond,
    show_condition = cond,
  }, build_nodes(entry.replacement))
end

-- ---------------------------------------------------------------------------
-- 5. API pública
-- ---------------------------------------------------------------------------
-- opts.overrides: tabla  trigger -> cambio, para adaptar snippets a LaTeX sin tocar los .js
--   ["dm"]  = "\\[\n$0\n\\]"            -> reemplaza el texto (misma sintaxis de LaTeX Suite)
--   ["xx"]  = { options = "mA", replacement = "..." } -> cambia varios campos a la vez
--   ["yy"]  = false                       -> descarta el snippet
-- Ojo: si un trigger aparece repetido (ej. "qed"), el cambio se aplica a todas sus copias.
function M.load(paths, opts)
  opts = opts or {}
  local ft = opts.filetype or "tex"
  local overrides = opts.overrides or {}
  if type(paths) == "string" then
    paths = { paths }
  end

  local all, skipped = {}, {}
  for _, p in ipairs(paths) do
    for _, entry in ipairs(read_js(vim.fn.expand(p))) do
      local ov = type(entry.trigger) == "string" and overrides[entry.trigger] or nil
      local drop = false
      if type(entry.trigger) == "string" and overrides[entry.trigger] == false then
        drop = true
      elseif type(ov) == "string" then
        entry.replacement = ov
      elseif type(ov) == "table" then
        entry = vim.tbl_extend("force", entry, ov)
      end

      if drop then
        -- descartado a propósito: no se avisa
      elseif type(entry.replacement) ~= "string" then
        skipped[#skipped + 1] = type(entry.trigger) == "table" and ("/" .. entry.trigger.regex .. "/") or entry.trigger
      else
        local ok, snip = pcall(make_snippet, entry)
        if ok then
          all[#all + 1] = snip
        else
          skipped[#skipped + 1] = tostring(entry.trigger)
        end
      end
    end
  end

  ls.add_snippets(ft, all, { key = "latexsuite" })

  if #skipped > 0 then
    vim.notify(
      "latexsuite: " .. #all .. " snippets cargados, " .. #skipped .. " omitidos (funciones JS): "
        .. table.concat(skipped, ", "),
      vim.log.levels.WARN
    )
  end
  return #all, skipped
end

return M
