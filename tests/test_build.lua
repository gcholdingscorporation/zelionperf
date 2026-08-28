-- Exercises the amalgamated dist/ file, not the src/ modules.
--
-- A build that compiles but does not run is the failure mode that matters: on
-- the radio it surfaces as an opaque "widget script error" with no hint of
-- which module broke. So load the real artifact and drive full lifecycles
-- through it, on every screen size it claims to support.

return function(H, Mock, Loader)

local DIST = "dist/WIDGETS/ZelionPerf/main.lua"

local function loadDist()
  local chunk, err = loadfile(DIST)
  if not chunk then error("built file does not compile: " .. tostring(err)) end
  return chunk()
end

local function boot(w, h, setup)
  Mock.reset()
  Mock.state.lcdW, Mock.state.lcdH = w, h
  if setup then setup() end
  Mock.install()
  Mock.installLvgl()
  local def = loadDist()
  local widget = def.create({ x = 0, y = 0, w = w, h = h }, {})
  def.update(widget, {})
  return def, widget
end

--------------------------------------------------------------------------
H.group("build: things the radio cannot do")

-- EdgeTX registers `string` as a plain table and never calls luaopen_string,
-- so strings have no metatable and `s:gsub(...)` raises "attempt to index a
-- string value". Desktop Lua sets that metatable, so nothing here or in the
-- mock can catch it by running the code - it works everywhere except the one
-- place it matters. A scan of the shipped file is the only honest test.
--
-- Cost of learning this the other way, in the project this was extracted
-- from: a flight lost to a host function doing tostring(path):gsub("/+$", "")
-- on the first line that touched the card.

H.test("no string method syntax survives into the build", function()
  -- Mock.realIo, not io: by now the mock has swapped _G.io for its virtual
  -- filesystem and the built file is on the actual disk.
  local realIo = Mock.realIo or io
  local f = realIo.open(DIST, "r")
  H.truthy(f, "built file is readable")
  local src = f:read("*a")
  f:close()

  local methods = "gsub gmatch find sub lower upper format rep len byte match reverse"
  local offenders = {}

  -- Line by line, with comments stripped: the prose explaining why this rule
  -- exists is full of the very syntax it bans, and a checker that flags its
  -- own rationale gets switched off.
  local n = 0
  for line in string.gmatch(src, "[^\n]*") do
    n = n + 1
    local code = string.gsub(line, "%-%-.*$", "")
    local pos = 1
    while true do
      local s, e, name = string.find(code, "[%w_%)\"'%]]:(%a+)%(", pos)
      if not s then break end
      if string.find(methods, name, 1, true) then
        offenders[#offenders + 1] = string.format("line %d: :%s(", n, name)
      end
      pos = e
    end
  end
  H.eq(#offenders, 0,
       "use string." .. "fn(s, ...) instead -- " .. table.concat(offenders, ", "))
end)

--------------------------------------------------------------------------
H.group("build: the artifact")

H.test("declares the whole widget interface EdgeTX asks for", function()
  Mock.reset(); Mock.install(); Mock.installLvgl()
  local def = loadDist()
  H.eq(def.name, "ZelionPerf")
  H.eq(def.useLvgl, true)
  for _, fn in ipairs({ "create", "update", "refresh", "background",
                        "translate" }) do
    H.eq(type(def[fn]), "function", fn .. " is missing from the build")
  end
  H.truthy(#def.options > 0, "options are exported")
end)

H.test("carries every module it needs and nothing else", function()
  local realIo = Mock.realIo or io
  local f = realIo.open(DIST, "r")
  local src = f:read("*a")
  f:close()
  for _, module in ipairs({ "host", "theme", "perfstats", "perfprobe",
                            "perfscan", "perfadvice", "perfscreen",
                            "perfwidget" }) do
    H.truthy(string.find(src, "======== src/" .. module .. ".lua", 1, true),
             module .. " is missing from the build")
  end
  -- This widget has to fit in a Lua heap it also reports on. Anything from
  -- the telemetry dashboard it was extracted from would be dead weight, and a
  -- build that quietly concatenated it would still compile and still pass
  -- everything else in this file.
  for _, module in ipairs({ "flightlog", "alerts", "dashboard", "rf2",
                            "sensors", "state" }) do
    H.falsy(string.find(src, "======== src/" .. module .. ".lua", 1, true),
            module .. " should not be in this repository at all")
  end
end)

H.test("runs a full lifecycle on every screen size", function()
  for _, size in ipairs({ { 800, 480 }, { 480, 320 }, { 480, 272 } }) do
    local def, widget = boot(size[1], size[2])
    for i = 1, 120 do
      Mock.advance(3)
      def.refresh(widget, nil, nil)
    end
    def.background(widget)
    local t = Mock.lvglText()
    H.truthy(string.find(t, "ZELIONPERF", 1, true),
             string.format("%dx%d rendered nothing", size[1], size[2]))
    H.truthy(string.find(t, "fps", 1, true), "a frame rate reached the screen")
  end
end)

H.test("marks and compares a baseline", function()
  local def, widget = boot(800, 480)
  for i = 1, 200 do
    Mock.advance(4)
    def.refresh(widget, nil, nil)
  end
  def.update(widget, { Mark = 1 })
  for i = 1, 200 do
    Mock.advance(2)
    def.refresh(widget, nil, nil)
  end
  H.truthy(string.find(Mock.lvglText(), "faster", 1, true), Mock.lvglText())
end)

H.test("lists the scripts it finds", function()
  local def, widget = boot(800, 480, function()
    Mock.state.files["/SCRIPTS/MIXES/gyro.lua"] = string.rep("x", 3000)
  end)
  def.update(widget, { Scripts = 1 })
  Mock.advance(4)
  def.refresh(widget, nil, nil)
  H.truthy(string.find(Mock.lvglText(), "gyro", 1, true), Mock.lvglText())
end)

end
