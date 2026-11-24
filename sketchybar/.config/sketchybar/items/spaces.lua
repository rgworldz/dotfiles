local sbar = require("sketchybar")

local focused_style = {
  background = {
    drawing = true,
    color = 0x35ffffff,
    border_color = 0x70ffffff,
    border_width = 1,
    corner_radius = 9,
    height = 22,
  },
  icon = {
    color = 0xffffffff,
    padding_left = 8,
    padding_right = 8,
  },
}

local unfocused_style = {
  background = { drawing = false },
  icon = {
    color = 0x60ffffff,
    padding_left = 4,
    padding_right = 4,
  },
}

local function trim(value)
  return tostring(value or ""):match("^%s*(.-)%s*$") or ""
end

sbar.add("event", "aerospace_workspace_change")

local spaces = {}

local function apply_focus(focused)
  focused = trim(focused)
  for id, space in pairs(spaces) do
    space:set(id == focused and focused_style or unfocused_style)
  end
end

for sid = 1, 4 do
  local id = tostring(sid)
  local space = sbar.add("item", "space." .. id, {
    position = "left",
    icon = {
      string = id,
      color = unfocused_style.icon.color,
      padding_left = unfocused_style.icon.padding_left,
      padding_right = unfocused_style.icon.padding_right,
    },
    label = { drawing = false },
    background = { drawing = false },
  })

  space:subscribe("mouse.clicked", function(env)
    if env.BUTTON == "left" then
      sbar.exec("aerospace workspace " .. id)
    end
  end)

  spaces[id] = space
end

spaces["1"]:subscribe("aerospace_workspace_change", function(env)
  apply_focus(env.FOCUSED_WORKSPACE)
end)

sbar.exec("aerospace list-workspaces --focused", function(focused)
  apply_focus(focused)
end)
