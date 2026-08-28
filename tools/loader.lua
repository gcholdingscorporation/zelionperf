-- Loads the widget's modules on desktop Lua, in the same order the build
-- script amalgamates them. Tests use this; the radio uses dist/.../main.lua.
--
-- Each src module is written as a factory: it returns function(ZD) ... end.
-- That single convention is what lets the same files run under loadfile() here
-- and inline in a concatenated single-file build on the radio.

local Loader = {}

-- Order matters: a module may reference any module listed before it.
--
-- host.lua and theme.lua began life in ZelionDash, the telemetry dashboard
-- this widget was extracted from, and are carried here as copies. They are
-- this repository's now - there is no shared upstream and no submodule, so a
-- fix made here does not reach that project and vice versa. That was the
-- deliberate choice when the two were split: the coupling was not worth what
-- it cost either side.
Loader.MODULES = {
  "host",
  "theme",
  "perfstats",
  "perfprobe",
  "perfscan",
  "perfadvice",
  "perfscreen",
}

Loader.ENTRY = "perfwidget"

function Loader.load(root)
  root = root or "src"
  local ZD = { VERSION = "1.0.0" }
  local modules = {}
  for _, name in ipairs(Loader.MODULES) do modules[#modules + 1] = name end
  modules[#modules + 1] = Loader.ENTRY
  for _, name in ipairs(modules) do
    local path = root .. "/" .. name .. ".lua"
    local chunk, err = loadfile(path)
    if not chunk then error("failed to load " .. path .. ": " .. tostring(err)) end
    local factory = chunk()
    if type(factory) ~= "function" then
      error(path .. " must return a function(ZD)")
    end
    factory(ZD)
  end
  return ZD
end

-- Kept as an alias so tests carried over from the parent project still read
-- the way they did there.
Loader.loadPerf = Loader.load

return Loader
