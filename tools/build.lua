-- Amalgamates src/*.lua into the deployable single-file widget.
--
--   lua5.4 tools/build.lua    ->  dist/WIDGETS/ZelionPerf/main.lua
--
-- EdgeTX can load additional Lua files at runtime, but doing so is fiddly
-- (path handling, .luac compilation, error reporting) and widgets of this size
-- conventionally ship as one file. So: modular source for development and
-- testing, one file for the radio.
--
-- Each module is written as `return function(ZD) ... end`, which lets the same
-- text run under loadfile() in tests and inline here with no edits.

package.path = "./?.lua;./tools/?.lua;" .. package.path

local Loader = require("loader")

local VERSION = "1.0.0"
local OUT_DIR = "dist/WIDGETS/ZelionPerf"
local OUT_FILE = OUT_DIR .. "/main.lua"

local function readFile(path)
  local f = assert(io.open(path, "r"), "cannot read " .. path)
  local content = f:read("*a")
  f:close()
  return content
end

local modules = {}
for _, name in ipairs(Loader.MODULES) do modules[#modules + 1] = name end
modules[#modules + 1] = Loader.ENTRY

local parts = {}
local function emit(s) parts[#parts + 1] = s end

emit(string.format([[
-- ZelionPerf - frame rate analyser for the EdgeTX UI
-- Version %s
--
-- GENERATED FILE - do not edit.
-- Built from src/*.lua by tools/build.lua. Edit the sources and rebuild.

local ZD = { VERSION = %q }
]], VERSION, VERSION))

for _, name in ipairs(modules) do
  local path = "src/" .. name .. ".lua"
  emit(string.format(
    "\n-- ======== src/%s.lua ========\ndo\n  local factory = (function()\n%s\n  end)()\n  factory(ZD)\nend\n",
    name, readFile(path)))
end

emit([[

return {
  name       = "ZelionPerf",
  options    = ZD.PerfWidget.options,
  create     = ZD.PerfWidget.create,
  update     = ZD.PerfWidget.update,
  refresh    = ZD.PerfWidget.refresh,
  background = ZD.PerfWidget.background,
  translate  = ZD.PerfWidget.translate,
  useLvgl    = true,
}
]])

os.execute('mkdir -p "' .. OUT_DIR .. '"')
local out = assert(io.open(OUT_FILE, "w"))
local body = table.concat(parts)
out:write(body)
out:close()

-- Compile-check the result. A build that produces a syntactically invalid file
-- is worse than no build: on the radio it fails as an opaque widget error with
-- no line number worth reading.
local chunk, err = loadfile(OUT_FILE)
if not chunk then
  io.stderr:write("BUILD FAILED: " .. tostring(err) .. "\n")
  os.exit(1)
end

print(string.format("built %s (%d modules, %.1f KB)",
                    OUT_FILE, #modules, #body / 1024))
