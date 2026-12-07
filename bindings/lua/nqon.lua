-- SPDX-License-Identifier: Apache-2.0
local M = {}

local function is_ws(c)
  return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == '\v' or c == '\f'
end

local function is_bare_stop(c, nxt)
  local b = string.byte(c)
  if b <= 0x20 or b == 0x7f then return true end
  if c == '"' or c == '\\' or c == ',' or c == '=' or c == '{' or c == '}' or c == '[' or c == ']' then return true end
  return c == '/' and (nxt == '/' or nxt == '*')
end

function M.parse(s)
  local n = #s
  local i = 1
  local depth = 0

  local function skip()
    while i <= n do
      local c = s:sub(i, i)
      if is_ws(c) then
        i = i + 1
      elseif c == '/' and i + 1 <= n then
        local nxt = s:sub(i + 1, i + 1)
        if nxt == '/' then
          i = i + 2
          while i <= n and s:sub(i, i) ~= '\n' do i = i + 1 end
        elseif nxt == '*' then
          i = i + 2
          local closed = false
          while i + 1 <= n do
            if s:sub(i, i + 1) == '*/' then i = i + 2; closed = true; break end
            i = i + 1
          end
          if not closed then error('unterminated block comment') end
        else
          break
        end
      else
        break
      end
    end
  end

  local function parse_str()
    i = i + 1
    local out = {}
    while i <= n do
      local c = s:sub(i, i)
      i = i + 1
      if c == '"' then return table.concat(out) end
      if string.byte(c) < 0x20 then error('control char') end
      if c == '\\' then
        if i > n then error('unterminated escape') end
        local e = s:sub(i, i); i = i + 1
        local map = { ['"']='"', ['\\']='\\', ['/']='/', b='\b', f='\f', n='\n', r='\r', t='\t' }
        if map[e] then out[#out + 1] = map[e]
        elseif e == 'u' then
          local cp = tonumber(s:sub(i, i + 3), 16); i = i + 4
          out[#out + 1] = utf8.char(cp)
        else error('invalid escape') end
      else
        out[#out + 1] = c
      end
    end
    error('unterminated string')
  end

  local function parse_key()
    if s:sub(i, i) == '"' then return parse_str() end
    local start = i
    if not s:sub(i, i):match('[A-Za-z_]') then error('expected key') end
    i = i + 1
    while i <= n and s:sub(i, i):match('[A-Za-z0-9_%-]') do i = i + 1 end
    return s:sub(start, i - 1)
  end

  local parse_entries, parse_array, parse_val

  parse_entries = function(exp)
    depth = depth + 1
    if depth > 32 then error('max depth') end
    local out = {}
    while true do
      skip()
      if not exp and i > n then break end
      if exp and i <= n and s:sub(i, i) == '}' then i = i + 1; break end
      if i > n then error("expected '}'") end
      local k = parse_key()
      skip()
      if i > n then error("expected '=' or '{'") end
      local v
      local ch = s:sub(i, i)
      if ch == '=' then i = i + 1; v = parse_val()
      elseif ch == '{' then i = i + 1; v = parse_entries(true)
      else error("expected '=' or '{'") end
      if out[k] ~= nil then error('duplicate key: ' .. k) end
      out[k] = v
      local before = i
      skip()
      if i <= n and s:sub(i, i) == ',' then i = i + 1
      elseif not exp and i > n then break
      elseif exp and i <= n and s:sub(i, i) == '}' then i = i + 1; break
      elseif i > n or i == before then error('expected separator') end
    end
    depth = depth - 1
    return out
  end

  parse_array = function()
    depth = depth + 1
    if depth > 32 then error('max depth') end
    i = i + 1
    local out = {}
    while true do
      skip()
      if i <= n and s:sub(i, i) == ']' then i = i + 1; break end
      if i > n then error("expected ']'") end
      out[#out + 1] = parse_val()
      local before = i
      skip()
      if i <= n and s:sub(i, i) == ',' then i = i + 1
      elseif i <= n and s:sub(i, i) == ']' then i = i + 1; break
      elseif i > n or i == before then error('expected separator') end
    end
    depth = depth - 1
    return out
  end

  parse_val = function()
    skip()
    if i > n then error('expected value') end
    local c = s:sub(i, i)
    if c == '"' then return parse_str() end
    if c == '{' then i = i + 1; return parse_entries(true) end
    if c == '[' then return parse_array() end
    local start = i
    while i <= n do
      local nxt = (i + 1 <= n) and s:sub(i + 1, i + 1) or ''
      if is_bare_stop(s:sub(i, i), nxt) then break end
      i = i + 1
    end
    if i == start then error('expected value') end
    local tok = s:sub(start, i - 1)
    if tok == 'true' then return true end
    if tok == 'false' then return false end
    if tok == 'null' then return nil end
    if tok:match('^%-?%d+%.?%d*$') then return tonumber(tok) end
    return tok
  end

  skip()
  local res
  if i <= n and s:sub(i, i) == '{' then i = i + 1; res = parse_entries(true)
  else res = parse_entries(false) end
  skip()
  if i <= n then error('trailing input') end
  return res
end

return M
