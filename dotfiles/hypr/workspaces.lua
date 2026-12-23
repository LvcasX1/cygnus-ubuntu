-- Workspaces 1-5 live on the external display, 6 on the laptop panel.
hl.workspace_rule({ workspace = "1", monitor = "HDMI-A-1", default = true })
for i = 2, 5 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "HDMI-A-1" })
end
hl.workspace_rule({ workspace = "6", monitor = "eDP-1", default = true })
