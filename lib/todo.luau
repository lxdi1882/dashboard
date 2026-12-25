--!nonstrict
-- Shared to-do logic for the nightwatch75/todo file format:
--   { version, sort = "priority" | "manual", categories = [string],
--     tasks = [ { id, text, description?, priority, done, category? } ] }
-- Bare task arrays remain supported and are promoted when categories are created.

local M = {}

function M.weight(p)
  if type(p) == "number" then
    return p
  end
  if type(p) == "string" then
    local s = string.lower(p)
    if s == "high" or s == "urgent" or s == "3" then
      return 3
    elseif s == "medium" or s == "med" or s == "normal" or s == "2" then
      return 2
    elseif s == "low" or s == "1" then
      return 1
    end
  end
  return 0
end

function M.path()
  return noctalia.expandPath(noctalia.getConfig("todo_file") or "~/Documents/Todo/todo.json")
end

local function empty(path)
  return { ok = false, path = path, items = {}, categories = {}, open = 0, done = 0 }
end

local function cleanCategory(value)
  if type(value) ~= "string" then
    return nil
  end
  local name = string.gsub(value, "^%s*(.-)%s*$", "%1")
  return name ~= "" and name or nil
end

local function addCategory(categories, byKey, value)
  local name = cleanCategory(value)
  if name == nil then
    return nil
  end
  local key = string.lower(name)
  if byKey[key] ~= nil then
    return byKey[key]
  end
  byKey[key] = name
  table.insert(categories, name)
  return name
end

function M.load(path)
  local raw = noctalia.readFile(path)
  if raw == nil then
    return empty(path)
  end
  local data = noctalia.json.decode(raw)
  if type(data) ~= "table" then
    return empty(path)
  end
  local tasks = data.tasks
  if tasks == nil and data[1] ~= nil then
    tasks = data
  end
  tasks = type(tasks) == "table" and tasks or {}

  local categories, categoryByKey = {}, {}
  if type(data.categories) == "table" then
    for _, name in ipairs(data.categories) do
      addCategory(categories, categoryByKey, name)
    end
  end

  -- Finished tasks stay checked in place; only delete removes them.
  local all, open, finished = {}, 0, 0
  local nextTask
  for i, t in ipairs(tasks) do
    if type(t) == "table" then
      local isDone = t.done == true
      if isDone then
        finished = finished + 1
      else
        open = open + 1
      end
      local item = {
        id = t.id ~= nil and tostring(t.id) or "",
        text = tostring(t.text or ""),
        description = tostring(t.description or ""),
        pr = M.weight(t.priority),
        idx = i,
        done = isDone,
        category = addCategory(categories, categoryByKey, t.category),
      }
      table.insert(all, item)
      if not isDone and string.find(item.text, "%S") and (nextTask == nil or item.pr > nextTask.pr) then
        nextTask = item
      end
    end
  end
  if data.sort ~= "manual" then
    table.sort(all, function(a, b)
      if a.pr ~= b.pr then
        return a.pr > b.pr
      end
      return a.idx < b.idx
    end)
  end

  local shown = {}
  for i = 1, math.min(#all, 80) do
    table.insert(shown, all[i])
  end
  return { ok = true, path = path, items = shown, categories = categories, open = open, done = finished, nextTask = nextTask }
end

function M.find(tasks, ref)
  if ref.id ~= nil and ref.id ~= "" then
    for i, t in ipairs(tasks) do
      if tostring(t.id) == ref.id then
        return i
      end
    end
  end
  if tasks[ref.idx] ~= nil and tostring(tasks[ref.idx].text) == ref.text then
    return ref.idx
  end
  return nil
end

-- A priority value written the same way the plugin already writes them.
function M.priorityValue(tasks, w)
  local anyNumber = false
  for _, t in ipairs(tasks) do
    if t.priority ~= nil and M.weight(t.priority) == w then
      return t.priority
    end
    if type(t.priority) == "number" then
      anyNumber = true
    end
  end
  if anyNumber then
    return w
  end
  return ({ "low", "medium", "high" })[w]
end

-- Read -> let fn edit the tasks array and optional document metadata -> write back.
function M.mutate(path, fn, promoteArray)
  local data = nil
  local raw = noctalia.readFile(path)
  if raw ~= nil then
    data = noctalia.json.decode(raw)
  end
  if type(data) ~= "table" then
    data = { version = 2, sort = "priority", tasks = {} }
    local dir = string.match(path, "^(.*)/[^/]+$")
    if dir ~= nil then
      noctalia.mkdirAll(dir)
    end
  end

  local rawArray = raw ~= nil and string.match(raw, "^%s*%[") ~= nil
  local bareArray = data.tasks == nil and (data[1] ~= nil or rawArray)
  local tasks
  if bareArray then
    tasks = data
    if promoteArray then
      data = { version = 2, sort = "priority", tasks = tasks }
      bareArray = false
    end
  else
    tasks = type(data.tasks) == "table" and data.tasks or {}
    data.tasks = tasks
  end

  fn(tasks, data)
  local out = noctalia.json.encode(data, true)
  if out == nil then
    return false
  end
  out = (string.gsub(out, '"tasks"%s*:%s*{%s*}', '"tasks": []'))
  local temp = path .. ".tmp"
  local wrote, writeErr = noctalia.writeFile(temp, out)
  if not wrote then
    noctalia.notifyError("Dashboard", "Could not save to-do file: " .. tostring(writeErr))
    return false
  end
  local ok, err = noctalia.renameFile(temp, path)
  if not ok then
    noctalia.notifyError("Dashboard", "Could not save to-do file: " .. tostring(err))
    return false
  end
  return true
end

return M
