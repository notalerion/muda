# Other terminals (`modules/terminals/`)

Colours, font, padding and opacity of the active style in foot, Alacritty, WezTerm and Ghostty.
kitty has its own module; Konsole needs no user file and is done by `modules/apps`.

- One palette per style: `modules/terminal/kitty/themes/*.conf`. Nothing is written down twice.
- Our files are in `~/.config/muda/terminals/`. The program's config gets one marked line that
  reads them, only for installed programs, after the user agreed. Your own colours win;
  in foot, Alacritty and WezTerm your other settings too.
- Not touched, with a message: an Alacritty config with an `import` of its own, a `wezterm.lua`
  that does not end with `return NAME`. The message says what to add by hand.
- `default` empties our files. Undo takes the lines away and removes files that were not there before.
- Windows that are open: foot shows the new colours in new windows only; Alacritty and WezTerm
  watch their files; Ghostty is asked with SIGUSR2 if it listens to it.
