-- Only on the USB
for _, keys in ipairs({ "SHIFT + F10", "CTRL + ALT + T" }) do
    hl.bind(keys, hl.dsp.exec_cmd("muda-live-terminal"))
end
hl.window_rule({ match = { title = "^Install Muda$" }, fullscreen = true })
