-- Signalflare colorscheme: plugin-free and safe to source from any Neovim config.
vim.cmd('highlight clear')
if vim.fn.exists('syntax_on') == 1 then vim.cmd('syntax reset') end
vim.g.colors_name = 'signalflare'
vim.o.termguicolors = true

local c = {
  bg='#111418', bg_alt='#1d232c', panel='#252d38', cream='#e8d8c9',
  slate='#4b607f', orange='#f3701e', muted='#9aa4b2', red='#d75f5f',
  green='#7f9f7f', blue='#8ca0bf', cream_dim='#c7b8aa'
}
local hi = vim.api.nvim_set_hl
local groups = {
  Normal={fg=c.cream,bg=c.bg}, NormalFloat={fg=c.cream,bg=c.panel}, FloatBorder={fg=c.slate,bg=c.panel},
  Cursor={fg=c.bg,bg=c.orange}, CursorLine={bg=c.bg_alt}, CursorLineNr={fg=c.orange,bold=true},
  LineNr={fg=c.muted}, SignColumn={bg=c.bg}, ColorColumn={bg=c.panel}, Visual={bg=c.slate},
  Search={fg=c.bg,bg=c.orange}, IncSearch={fg=c.bg,bg=c.cream}, MatchParen={fg=c.orange,bold=true},
  StatusLine={fg=c.cream,bg=c.panel}, StatusLineNC={fg=c.muted,bg=c.bg_alt}, WinSeparator={fg=c.slate},
  Pmenu={fg=c.cream,bg=c.panel}, PmenuSel={fg=c.bg,bg=c.orange,bold=true}, PmenuSbar={bg=c.bg_alt}, PmenuThumb={bg=c.slate},
  Directory={fg=c.orange,bold=true}, Title={fg=c.orange,bold=true}, ErrorMsg={fg=c.red}, WarningMsg={fg=c.orange},
  Comment={fg=c.muted,italic=true}, Constant={fg=c.orange}, String={fg=c.green}, Character={fg=c.green}, Number={fg=c.orange},
  Boolean={fg=c.orange,bold=true}, Identifier={fg=c.cream_dim}, Function={fg=c.cream,bold=true}, Statement={fg=c.orange},
  Conditional={fg=c.orange}, Repeat={fg=c.orange}, Label={fg=c.orange}, Operator={fg=c.blue}, Keyword={fg=c.orange,bold=true},
  Exception={fg=c.red}, PreProc={fg=c.blue}, Include={fg=c.orange}, Define={fg=c.blue}, Macro={fg=c.orange},
  Type={fg=c.blue,bold=true}, StorageClass={fg=c.orange}, Structure={fg=c.blue}, Typedef={fg=c.blue},
  Special={fg=c.orange}, Underlined={fg=c.orange,underline=true}, Todo={fg=c.bg,bg=c.orange,bold=true},
  DiagnosticError={fg=c.red}, DiagnosticWarn={fg=c.orange}, DiagnosticInfo={fg=c.blue}, DiagnosticHint={fg=c.muted},
  DiffAdd={bg='#26352d'}, DiffChange={bg='#34302a'}, DiffDelete={bg='#3a272b'}, DiffText={bg=c.slate},
}
for group, spec in pairs(groups) do hi(0, group, spec) end
