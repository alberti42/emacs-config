# Emacs Config: Agent Guide (AGENTS.md)

This directory is an Emacs configuration intended to be symlinked into
`~/.config/emacs/` (or wherever `user-emacs-directory` points). The canonical
source lives in this dotfiles repo; `init.el` is a thin entrypoint that locates
the *real* directory and loads the rest.

Use this document as the operating manual when making changes with an automated
agent (LLM) or when you want to understand the configuration structure.

## Filesystem Layout (canonical source vs. symlink)

- The **canonical source** of every Emacs config file lives in this dotfiles
  repo: `/Users/andrea/google-drive/dotfiles/.config/emacs/`. Edit files here.
- `~/.config/emacs/init.el` is a **symlink** to
  `/Users/andrea/google-drive/dotfiles/.config/emacs/init.el` (via the
  `~/.config/dotfiles` → repo symlink). All the other config files
  (`early-init.el`, `*-config.el`, `local/`, `syntaxes/`, `completions/`,
  `docs/`, …) live alongside it in this repo directory.
- **`straight.el` still installs into `~/.config/emacs/straight/`** (its
  clones under `straight/repos/` and byte-compiled builds under
  `straight/build/`) — that tree is *not* in the dotfiles repo and is not
  symlinked back. Look there for third-party package sources.

## Probing the live Emacs for paths / values

When you need to locate a library, resolve a variable, or check runtime state,
probe the running Emacs directly with `emacsclient` instead of guessing. This
is the fastest way to find the real on-disk path of an installed package:

```sh
# Where is a feature/library actually loaded from?
emacsclient -e '(find-library-name "magit")'
emacsclient -e '(locate-library "consult")'

# Resolve a variable / evaluate arbitrary Elisp
emacsclient -e 'straight-base-dir'
emacsclient -e '(expand-file-name "straight/build" user-emacs-directory)'
emacsclient -e 'emacs-config-dir'
```

If no daemon/server is running, fall back to a batch eval:

```sh
emacs --batch --quick -l init.el --eval '(princ (find-library-name "magit"))'
```

## The daemon process and its logs

The daemon is a launchd user agent, label `io.alberti42.emacs-daemon`, installed
at `~/Library/LaunchAgents/io.alberti42.emacs-daemon.plist` (kept in the
dotfiles repo under `Library/LaunchAgents/`). It runs
`Emacs.app/Contents/MacOS/Emacs --fg-daemon --debug-init` directly, with
`EMACS_IMPORT_SHELL_ENV` set, so `env-config.el` imports the login shell's
environment at startup. launchd reads the plist only when the job is loaded:
after editing it, run `launchctl bootout` and `launchctl bootstrap`, because
`launchctl kickstart -k`, or killing the daemon, restarts the job launchd
already holds.

Its stdout and stderr go to `~/Library/Logs/emacs-daemon.log`. That file is
where a fatal signal leaves Emacs's own C backtrace (`Fatal error 11:
Segmentation fault` followed by `Backtrace:` and one address per frame), which
is more complete than the macOS crash report in `~/Library/Logs/DiagnosticReports/`
(that report loses the frames between `_sigtramp` and the caller once Emacs's
signal handler has run). Symbolicate the addresses with `atos` against the
running binary, using the `__TEXT` start of the Emacs image as the load address:

```sh
atos -o ~/Applications/Emacs.app/Contents/MacOS/Emacs -arch arm64 \
     -l 0x100a88000 0x100ae1308 0x100aa8f10
```

The self-built app's DWARF is in `Emacs.dSYM` next to the binary
(`Contents/MacOS/Emacs.dSYM/Contents/Resources/DWARF/Emacs`). `atos`, `sample`
and `lldb` find it there and match it to the binary by UUID (`dwarfdump --uuid`
prints both), so `atos` resolves to file:line.

## Goals and Non-Goals

Goals:

- Keep `init.el` small, readable, and stable.
- Put behavior into small, single-purpose modules.
- Be robust when `init.el` is symlinked (load modules from the real path).
- Prefer explicit, predictable defaults over heavy abstractions.
- Support both GUI Emacs and terminal Emacs (TTY), with a strong TTY baseline.

Non-goals:

- This is not a full distribution (Doom/Spacemacs). Avoid introducing a large
  framework unless explicitly requested.
- `custom.el` is not treated as a source-of-truth. Prefer code changes.

## Repository Layout

Key files:

- `early-init.el`
  - Loaded by Emacs before the package system and GUI init.
  - Sets `load-prefer-newer t` so Emacs always uses source files newer than their byte-compiled counterparts, and `package-enable-at-startup nil`, since straight.el, not package.el, manages packages.
  - Raises `gc-cons-threshold` to 100 MB and sets `LSP_USE_PLISTS=true` (read when lsp-mode is compiled; paired with `lsp-use-plists` in `lsp-core.el`), both for LSP throughput.
  - Loads `env-config.el` so PATH and other env vars are set before `straight.el` runs, then removes `EDITOR`, `GIT_EDITOR` and `VISUAL` from `process-environment` so git subprocesses (Magit) never try to re-enter Emacs.

- `init.el`
  - User entrypoint.
  - Opens with the font setup: the `default` face is `JetBrainsMonoNL Nerd Font Mono` (Light), its `:height` chosen per monitor from `emacs-config-font-height-by-monitor`; `emacs-config-apply-frame-font` applies it to each GUI frame (on `after-make-frame-functions`, re-run on `enable-theme-functions` because enabling a theme resets the per-frame height; `<f12>` re-runs it by hand). The same function maps emoji and the pictograph blocks to `emacs-config-emoji-font-family` (Apple Color Emoji on macOS, Noto Color Emoji elsewhere, with Symbola appended), and both Private Use Areas to the `default` family so Nerd Font icons in terminal output stay one cell wide. TTY frames ignore all of this.
  - Makes `fixed-pitch` take the `default` family so any package that routes code/tables through `fixed-pitch` (mu4e body, `mixed-pitch-mode`, certain theme "mixed-fonts" modes) stays in the same mono font as the rest of the editor. Contains a prominent warning: if `default` is ever switched to a proportional font, this line must be replaced with an explicit mono `:family` / `:height` or tables and src blocks will lose fixed-width rendering.
  - Sets basic, early globals (no backups/autosaves, menu bar off, etc.).
  - Loads `emacs-config-core.el`.
  - Loads optional local modules via `emacs-config-load-module`.

- `emacs-config-core.el`
  - Bootstrapping and wiring.
  - Computes `emacs-config-dir` (real directory even when symlinked).
  - Defines the two places this config's machine-local files go — never the git worktree `user-emacs-directory` points at — and the distinction between them is the thing to get right when adding a setting: `emacs-config-cache-dir` / `emacs-config-cache-file` (`$XDG_CACHE_HOME/emacs/`) for **derived** data, where something else is the source of truth and deleting the tree costs only rebuild time (`org-id-locations-file` rescanned from the org files, `latex-to-svg`'s rendered SVGs recompiled from their LaTeX); `emacs-config-state-dir` / `emacs-config-state-file` (`$XDG_STATE_HOME/emacs/`) for **state**, i.e. what the user's own past actions produced with nothing to rebuild it from (`recentf-save-file`, `project-list-file`, `treemacs-persist-file`, `safe-locals-file`, `osx-dictionary-last-dictionary-file`) — losing it is no drama and not worth git, but no recomputation brings it back. Both helpers create their directory. `emacs-config-state-file` also takes an optional LEGACY path (or list of them) and renames an existing file into place the first time, since a state file that moves must travel with its setting or the user silently loses it.
  - Defines `emacs-config-load-module` (safe local module loader).
  - Redirects Customize writes to `custom.el` (but does not auto-load it).
  - Bootstraps `straight.el` and installs/enables `use-package`.

- `custom.el`
  - Written by Emacs Customize UI.
  - Not auto-loaded.

Local modules loaded from `init.el` (via `emacs-config-load-module`):

> **How to read this list**: each entry describes the module's purpose, the
> external packages it installs, and any cross-module dependencies — enough
> to route work to the right file. When an entry ends with **→
> `docs/modules/<name>.md`**, that file holds invariants, gotchas, and
> workarounds you must read before modifying the module. Entries without a
> pointer are simple enough that the source comments are sufficient. These
> docs are read on demand (no auto-load) so most conversations pay no
> context cost for them.

- `env-config.el`: shell environment import, loaded from `early-init.el` so PATH is correct before `straight.el` and any package lookups run. When `EMACS_IMPORT_SHELL_ENV` is set, runs `$SHELL -lic 'command env -0'` once and copies every variable into this Emacs with `setenv` (updating `exec-path` for PATH), except those in `env-config-shell-session-variables` (`PWD`, `OLDPWD`, `SHLVL`, `_`, `STARSHIP_SESSION_KEY`), then unsets the flag so child processes do not inherit it. The daemon's LaunchAgent (`Library/LaunchAgents/io.alberti42.emacs-daemon.plist`) sets the flag, because launchd starts Emacs with a barren environment; an Emacs started from a shell already has that shell's environment and leaves it unset. A marker printed before `env -0` separates the environment from anything the shell's start-up files print to stdout. In both cases reads `export KEY='VALUE'` lines from `$XDG_CONFIG_HOME/envs/LanguageTools.sh` (the LanguageTool credentials `lsp-ltex-plus-config.el` reads), since no shell sources that file. Keeps its own `export KEY='VALUE'` parser rather than `utils.el`'s: it runs from `early-init.el`, long before utils.el is loaded, and requiring utils.el there would drag `use-package`, keybindings and advice into the pre-package phase — and its job is to `setenv` into this Emacs, not to return a value.
- `ui-config.el`: visual presentation layer — UI chrome (menu/tool/scroll bars off, no GUI dialogs), bottom-only window dividers, platform-specific frame chrome (macOS rounded undecorated, others undecorated + internal border), display-table glyphs (FULL BLOCK vertical-border, `…`/`↲` for truncation/wrap), TTY mode-line tweak, per-frame centering hooked on both `emacs-startup-hook` and `after-make-frame-functions` so emacsclient GUI frames also get it. macOS: right Option goes to system character composition, left Option stays Meta. TTY emoji opt-in via `icons-tty-emoji` (provided by an emacs-plus patch). → `docs/modules/ui-config.md`
- `mode-line-config.el`: global content policy for the stock mode line. Hides uninformative minor-mode lighters (`ARev`, `LTeX+`, `GitGutter`, `WK`, `ElDoc`, and visual-line's plain `Wrap`) without disabling their modes; keeps informative lighters such as `SMerge`, `Ref`, soft-wrap's width, active LSP clients, Flycheck counts, and `yas`. Reapplies the lighter policy through `after-load-functions`, so packages loaded lazily receive it too.
- `welcome-config.el`: GUI-only startup splash with a centered logo (from `goodies/`) and "Welcome to Emacs!" title. Activated from both `emacs-startup-hook` (direct launches) and `server-after-make-frame-hook` (emacsclient against daemon); shown only when nothing has been opened. `M-x show-welcome-buffer` resurfaces it. Sets `inhibit-startup-screen t`. → `docs/modules/welcome-config.md`
- `jit-lock-config.el`: replaces `jit-lock-function` (`:override` advice, `jit-lock-config--function`) with a copy that has one change: it stops a chunk at invisible text only when that text reaches the end of the chunk, as an outline fold does. Since Emacs 29 (commit `91a79eedf6c`, bug#57447) a chunk ends at every change of `invisible`, so with markup hidden by `markdown-ts-mode` a line was fontified once per hidden backtick, and scrolling a list of lines with many code spans hung for seconds (300 lines: 3.01 s and 854 calls of `font-lock-fontify-region`, 0.098 s and 21 calls with this module). Loaded from `init.el` before any module that visits a file. The copy follows `jit-lock-function` of Emacs 32.0.50: compare the two after an Emacs upgrade, and remove the module once Emacs has a fix. The bug is not filed yet; its notes and patch are in the Org note "2026-11-28 Emacs fix for slow scrolling due to jit-lock misbehaving".
- `warning-toast.el`: surfaces `display-warning` messages (level `warning-toast-min-level` and above; default `:warning`) as a transient auto-dismissing corner popup instead of the easily-missed `*Warnings*` buffer. Built on `popon` (TTY+GUI, fetched from Codeberg) rather than `posframe` (GUI-only). Installs a global minor mode `warning-toast-mode` that adds an `:around` advice on `display-warning`. With `warning-toast-suppress-window` (default t) the redundant `*Warnings*` window auto-pop is suppressed for sub-`:emergency` warnings by let-binding `warning-minimum-level` to `:emergency` during the original call — the entry is still logged to the buffer (logging is gated separately by `warning-minimum-log-level`). Corner/duration/width/face are defcustoms. Motivating case: flycheck's `flycheck-disable-excessive-checker` discards all diagnostics and disables a checker past `flycheck-checker-error-threshold`, announcing it only via a one-shot `lwarn`.
- `auto-revert-config.el`: file-system watcher that silently reverts clean buffers on external change and prompts when there are unsaved edits. Watches the parent **directory** (not the file itself) so that atomic writes via `rename(2)` are detected. Handles `renamed` events by updating `buffer-file-name` and re-attaching the watcher to the new path; handles `deleted` events by emitting a warning and tearing down the watcher.
- `buffers-config.el`: hub for buffer interaction (lifecycle, listing, navigation). New buffer-related behaviours should land here rather than as standalone modules. Currently: `ibuffer` setup with `project.el`-based grouping (`ibuffer-project`) and `nerd-icons-ibuffer` decoration, replacing `list-buffers` via `[remap list-buffers]`; an `:around` advice on `ibuffer-mark-region-or-n-with-char` that makes `m`/`u`/`d` over a region mark each buffer line in it, since with filter groups ibuffer marks only the first group when the region starts above it, and one extra buffer per group header in the region; smart kill-buffer that suppresses the "modified; kill anyway?" prompt when buffer content matches disk. → `docs/modules/buffers-config.md`
- `mac-clipboard.el`: macOS TTY clipboard sync — wires kill-ring writes to `pbcopy`; deliberately omits the paste direction to avoid spawning a `pbpaste` subprocess on every `C-y`.
- `mac-pseudo-daemon-config.el`: keeps a hidden GUI frame alive on macOS so the Dock icon and menu bar stay functional after closing the last visible frame. (Currently **commented out** in `init.el`; kept but not loaded.)
- `recentf-config.el`: recently visited files list, persisted under `emacs-config-state-dir`.
- `safe-locals-config.el`: the list of directories whose `.dir-locals.el` is trusted wholesale (`safe-local-variable-directories`), kept in `safe-directories.eld` under `emacs-config-state-dir` rather than in this repo — it is accumulated one approval at a time on one machine. Loaded from `init.el` immediately after the bootstrap (it needs `emacs-config-state-file`) and before anything visits a file. The file exists because Emacs's own way of growing that list is a dead end here: the `+` answer at the unsafe-local-variables prompt calls `customize-push-and-save`, which writes to the `custom-file` `emacs-config-core.el` deliberately never loads, so every `+` is forgotten at the next restart — `M-x safe-locals-add-directory` is the replacement, and `M-x safe-locals-add-current-project` calls it on the directory holding the `.dir-locals.el` that applies to the current buffer (found by `dir-locals-find-file`; a nested `.dir-locals.el` takes precedence over the project root's, and that directory is what Emacs compares with `safe-local-variable-directories`). Both ask y/n when called interactively. Entries may use `~`; they are expanded and given a trailing slash on load, matching the documented contract of `safe-local-variable-directories` (Emacs currently compares with `file-equal-p`, which would accept an abbreviated name anyway). A malformed file warns and is treated as empty rather than aborting startup.
- `bookmark-aux-config.el`: thin consumer/wiring layer for the `bookmark-aux-file` library (`local/bookmark-aux-file.el`). Loads the library, enables `bookmark-aux-file-mode`, and sets `bookmark-aux-file-resolver` so that a **relative** `bookmark-aux-file` set from a project's `.dir-locals.el` resolves against the **project.el root** (one auxiliary file for the whole project, regardless of which subdirectory is open), falling back to `default-directory` outside a project. All project.el coupling lives here, never in the library. Per-project setup is otherwise automatic — the library marks `bookmark-aux-file` a safe local variable, so `.dir-locals.el` (e.g. `((nil . ((bookmark-aux-file . "._aux/bookmarks.eld"))))`) sets it with no further wiring. → `docs/modules/bookmark-aux-file.md`
- `treesitter-config.el`: tree-sitter grammar bootstrap and major-mode remapping for Emacs 29+. Auto-installs missing grammars from `treesit-language-source-alist` at load time (JSON, YAML, TOML, TypeScript/TSX, Bash, zsh, Python, Kotlin, Markdown). Promotes `-ts-mode` variants via `major-mode-remap-alist`. Kotlin grammar is pinned (`57170e50`) due to a font-lock-breaking upstream change. Markdown grammar uses the `split_parser` branch (block + inline). `M-x treesitter-config-reinstall-grammars` for manual updates. → `docs/modules/treesitter-config.md`
- `completion.el`: completion orchestration (styles + minibuffer UI + in-buffer completion).
- `eldoc-config.el`: ElDoc text (lsp-mode hover, Emacs Lisp signatures, Flymake diagnostics) in a child frame at point instead of the echo area, via `eldoc-box`. `eldoc-box-hover-at-point-mode` is buffer-local, so `eldoc-mode-hook` turns it on and off with `eldoc-mode`. `C-g` hides the child frame. How much of an LSP hover reaches ElDoc is set by `lsp-eldoc-render-all` in `lsp-core.el`.
- `embark-config.el`: contextual actions via `embark` (`C-\` = `embark-act`, `C-M-\` = `embark-dwim`), plus `embark-consult`. In the minibuffer, `C-c C-o` runs `embark-export` (which `wgrep-config.el` relies on to turn `consult-ripgrep` results into a `grep-mode` buffer) and `C-c C-c` runs `embark-collect`. Binds `O` in `embark-region-map` to `my/markdown-region-to-org` from `utils.el`, which init.el loads first.
- `nerd-icons-config.el`: core Nerd Fonts setup — installs the `nerd-icons` library and configures the icon font ("Symbols Nerd Font Mono", a standalone icon-only font with correct monospace metrics, recommended by the package author). The fontset mapping for raw icon codepoints (terminal output in ghostel) is not here: `emacs-config-setup-pua-fontset` in `init.el` maps both Private Use Areas to the `default` font family, a patched Nerd Font Mono whose icons are one cell wide, so ghostel leaves them unchanged. Per-consumer integrations (`nerd-icons-ibuffer`, `nerd-icons-dired`, Corfu kind-icon, Treemacs, etc.) live in their respective modules (`buffers-config.el`, `dired-config.el`, …), not here.
- `soft-wrap.el`: `soft-wrap-mode` (buffer-local minor mode), `global-soft-wrap-mode`, and `soft-wrap-set-width` for visual-only soft wrapping. Used by text/Markdown configs. Optional diagnostics live in `soft-wrap-diagnostic.el` (debug routines kept separate to minimize load), loaded when `soft-wrap-load-diagnostics` is non-nil.
- `syntaxes.el`: loads per-major-mode settings from `syntaxes/`.
- `csi-u-keys.el`: terminal key decoding for CSI-u sequences. Adds explicit decoders for Backspace variants (`S-backspace`, `C-backspace`, `C-S-backspace`), Ctrl+Tab (`\e[9;5u`), and Shift+Enter (`\e[13;2u`). Requires the application to opt in to CSI-u mode via `printf '\e[>4;1m'` (sent from zsh on startup); without this, tmux and terminals correctly fall back to legacy encoding.
- `dired-config.el`: Dired with Yazi-style keybindings, OS file-manager integration, and `diredfl` + `nerd-icons-dired` decoration. Installs `dired-narrow` (`/`), `diredfl`, `nerd-icons-dired`. `diredfl` is built from the fork `alberti42/fork-diredfl`, branch `fix-symlink-face`, through a `:local-repo` pointing at the checkout `~/Programming/Others/fork-diredfl`; the branch carries the fix for symlink names containing spaces, sent upstream as a pull request. Single-buffer navigation, trash-on-delete, `dired-omit-mode` on by default. `O` opens via OS default / reveals in file manager; `,` followed by `a/A/m/M/b/B/e/E` for sorting. Requires `gls` on macOS for GNU ls features. → `docs/modules/dired-config.md`
- `terminal-config.el`: terminal emulator settings for `term` and `eshell`. Installs `ghostel` (libghostty-vt-backed; Kitty keyboard protocol, OSC 8 hyperlinks, mouse passthrough, auto shell integration). Implements `eb` ("emacs blocking") `$EDITOR` integration. Exposes `C-b` so `windows-config.el`'s `tmux-map` works in terminal buffers. → `docs/modules/terminal-config.md`
- `magit-config.el`: Magit Git porcelain + Forge (GitHub/GitLab) integration. Includes `vdiff` and a local patched copy of `vdiff-magit` for side-by-side diffs; `e`/`E` in Magit buffers open vdiff instead of Ediff. Disables line numbers in `git-commit-mode` and `git-rebase-mode` buffers. `m` in `project-prefix-map` and in the `project-switch-project` (`C-x p p`) menu runs `magit-project-status`. `magit-config-same-window-mode` (global, off by default, toggled by `\` in any Magit buffer) shows every Magit buffer in the selected window, diffs and commits included; off, diff, revision, stash and process buffers go to another window as with `magit-display-buffer-same-window-except-diff-v1`. `magit-commit-diff-inhibit-same-window` is t, so with the mode on the staged diff shown while writing a commit message does not replace the message buffer.
- `diff-review-config.el`: pull-request style review of a git diff via `diff-review` (xiaoxinghu/diff-review, not on MELPA; straight builds it from GitHub). `M-x diff-review-branch` reviews a branch against its base, `M-x diff-review-find-file` visits a review file; a review is a JSON file under the common `.git` directory (`review/<branch>.json`), holding viewed marks, comment threads and the verdict. In a reviewed file the commands sit under `C-c _`. `diff-review-magit-mode` is turned on once Magit loads: it adds the worktree branches to magit-status and `d v` ("Review") to magit's diff menu, which runs `diff-review-magit-commits` on the selected commits.
- `project-config.el`: project.el settings — sets `project-vc-merge-submodules nil` so git submodules are treated as independent project roots rather than merged into the parent repo, and moves `project-list-file` (which defaults into `user-emacs-directory`, a symlink into the dotfiles worktree here) to `emacs-config-state-dir`. Replaces `project-find-dir` (`C-x p d`) with `project-config-find-dir` through an `:override` advice: upstream offers only the directories that directly contain a file of `project-files`, so empty directories and directories holding only subdirectories are missing (a FIXME in `project.el`). In a project without version control (`(vc nil ROOT)`, made by a `.dir-locals.el` marker) the candidates are listed with `find -type d`, using `project-ignores` and leaving out the directories named in `vc-directory-exclusion-list`; a git project keeps the upstream list.
- `tramp-config.el`: remote file editing via the built-in TRAMP (`/ssh:host:/path`). Moves `tramp-persistency-file-name` to `emacs-config-cache-dir` (the connection cache is derived data that TRAMP rebuilds by probing each host again), and adds `tramp-own-remote-path` to `tramp-remote-path` so programs on the remote login shell's `PATH` (git, rg, uv) are found.
- `search-config.el`: prefer ripgrep for project/xref search.
- `wgrep-config.el`: editable `grep-mode` buffers via `wgrep`, for project-wide find-and-replace driven by `embark-export` from `consult-ripgrep`. Sets `wgrep-auto-save-buffer t`: in `wgrep-mode` `C-x C-s` is rebound to `wgrep-finish-edit` (not `save-buffer`), and that only applies the edits to the visiting buffers — without the auto-save they stay modified-but-unsaved until an explicit `save-some-buffers`, which reads as "wgrep did nothing".
- `avy-config.el`: label-based jumping to any visible text (tmux-thumbs / Vimium gesture) via `avy`. Bound inside the built-in **goto-map** alongside `M-g g`/`M-g c`/`M-g n`: `M-g a` = `avy-goto-char-timer` (type as many chars as you like, end with `RET`, labels appear on what is left) as the primary gesture, `M-g A` = `avy-goto-word-0` (labels every word in every visible window at once, no search step — the literal tmux-thumbs gesture, but it exhausts the one-character labels on a dense screen), `M-g l` = `avy-goto-line`. **`avy-timeout-seconds` is nil**, which removes the inter-keystroke deadline rather than tuning it: the variable is used in exactly one place, as the `SECONDS` argument of `read-char` in `avy--read-candidates`, and `read-char` with `SECONDS` nil just waits — so the pattern is ended by `RET` (`avy-enter-times-out`, default t) at the user's pace, and `avy-single-candidate-jump` then fires immediately instead of after a pause. No advice, nothing patched; an earlier `:around` on `read-char` that injected `RET` when the prompt reported one candidate was dropped once this was found. A single chord such as `M-j` was deliberately *not* used — `M-j` (`default-indent-new-line`) is in daily use here as a `C-j` substitute — and `M-g` survives a TTY frame just as well, unlike Super, `C-;` or `C-.`. Labels are home-row only (`avy-keys`), drawn `at-full` over the target rather than inserted, so alignment-sensitive buffers (org/markdown tables) do not reflow. avy's dispatch keys (`n` copy, `y` yank, `t` teleport, `x`/`X` kill, `m` mark, …) are left at their defaults: pressing one *before* a label acts on the target without moving point, which is the "hint it into the clipboard" half of tmux-thumbs. Considered and rejected: `flash` (Prgebish/flash) — it is search-first (type a pattern, *then* labels appear) rather than label-first, which is a different gesture from the one this binding is for.
- `navigation-config.el`: smart Home/End keys (first press goes to line start/end, repeated press toggles to first/last non-whitespace character). xref back/forward navigation is provided by the built-in `xref-go-back` (`M-,`) and `xref-go-forward` (`C-M-,`).
- `electric-config.el`: `electric-pair-mode` policy plus a generic region-wrap command. Keeps electric-pair's code-editing value (balance-aware auto-close, type-over, string/comment context) but sets `electric-pair-inhibit-predicate` to suppress the auto-inserted closing partner for quote chars (`"` `'` `` ` ``) on a bare keypress — region-wrap survives because it is a separate branch of `electric-pair-post-self-insert-function` that ignores the predicate. Defines `my/wrap-region-or-self-insert` (wrap the active region with the typed char, else self-insert) for delimiters electric-pair does not treat as pairs; `syntaxes/markdown.el` binds it to `` ` `` and `*`. The optional `max-level` arg (default nil = wrap once, no cycle) enables repeat-cycling: pressing the key again right after a wrap adds one delimiter per side, up to `max-level`. It is passed at the binding site, not a global, since each repeat is a fresh command invocation — `syntaxes/markdown.el` binds `*` via a lambda supplying `3` (cycling `*x*` → `**x**` → `***x***`, i.e. emphasis/strong/both) while `` ` `` keeps the default (no cycle). The wrapped span is tracked across presses via markers in `my/wrap--state`. Not routed through `electric-pair-pairs` on purpose — its entries return `unconditional`, forcing an auto-paired second delimiter no predicate can stop.
- `treemacs-config.el`: project file tree (Treemacs), TTY-friendly.
- `yasnippet-config.el`: snippet expansion engine. Originally pulled in for lsp-mode (LSP servers return placeholder snippets like `my_function(${1:arg1}, ${2:arg2})` that yasnippet expands into interactive tab-stops); also drives the snippet libraries under `yasnippets/`. Sets `yas-snippet-dirs` to `yasnippets/` in this repo, disables the legacy `yas/*` command aliases via `yas-alias-to-yas/prefix-p`, binds `C-c y` to `yas-insert-snippet` for on-demand snippet picking (snippets are deliberately *not* surfaced via auto-popup completion — see the doc for the rationale), and bridges AUCTeX's `LaTeX-mode` to the `latex-mode` snippet folder via `yas-activate-extra-mode`. Loaded before `lsp-core.el` because lsp-mode consumes it at completion time. → `docs/modules/yasnippet-config.md`
- `lsp-core.el`: shared LSP infrastructure used by every `lsp-*-config.el`. Installs `lsp-mode`, `flycheck` (left-fringe indicators and current-buffer mode-line counts; lsp-mode's duplicate workspace diagnostic counter is disabled here), and force-requires `lsp-diagnostics` so its faces are defined before any server uses them. Sideline rendering via the `sideline` framework — `sideline-flycheck` for diagnostics, `sideline-lsp` for code actions (replaces `lsp-ui-sideline`; `lsp-ui` is no longer used). Hands completion off to corfu+cape (`lsp-completion-provider :none`). Depends on `yasnippet-config.el` being loaded first. `C-c l` keymap prefix. → `docs/modules/lsp-core.md`
- `apheleia-config.el`: Formatter configuration via `apheleia`. Automatically formats buffers on save without moving point. Configures `ruff` (isort + format) for Python and `ktlint` for Kotlin (`kotlin-mode`, `kotlin-ts-mode`).
- `compile-config.el`: build workflow on top of built-in `compile`. No external package. Sets `compilation-scroll-output 'first-error` and `compilation-ask-about-save nil`, and binds `C-c M-c` to `my/compile-dwim` — runs the buffer's `compile-command` in `default-directory` with no minibuffer prompt (prefix arg prompts, to append one-off flags). Per-project builds are declared entirely by a `.dir-locals.el` setting `compile-command`; nothing project-specific belongs in this module. Makefile projects instead get an AUCTeX-style target prompt (`my/compile-make`): `compile-config--make-targets` parses the makefile found by `locate-dominating-file` and offers its rules via `completing-read`, annotated with the `target: ## description` convention, defaulting to the last target built in that directory (else the default goal) and running in the makefile's own directory. `compile-config-make-command` (default `"make"`) carries per-project flags; it is not a safe local variable, so Emacs asks before applying a project's value unless the directory is in `safe-local-variable-directories`. Which of the two `my/compile-dwim` picks is decided by `(local-variable-p 'compile-command)`: a dir-local `compile-command` is an explicit "just run this" and wins over the target prompt. With neither a local `compile-command` nor a makefile, it says so in the echo area and runs nothing. Parsing gotchas: `:=`/`::=`/`:::=` are assignments and must not be read as rules, which needs a `(looking-at ":*=")` check after the colon rather than a single regexp (backtracking over `:+` re-reads `::=` as a double-colon rule); the prompt string deliberately avoids the words in `marginalia-prompt-categories`, since a classified category would let marginalia's `affixation-function` displace the `:annotation-function` carrying the `##` docs. `compilation-read-command` is deliberately left at t globally, because `compile-command`'s `safe-local-variable` predicate only accepts a directory-local string while it is non-nil. `my/compile-dwim` therefore runs a local `compile-command` without the prompt only when Lisp code set it or a `.dir-locals.el` in `safe-local-variable-directories` set it (`compile-config--command-trusted-p`); a value from any other `.dir-locals.el`, or from the file's own local variables, is shown in the minibuffer first. Builds are silent while `compile-config-quiet` is non-nil (default): a `display-buffer-alist` entry using `display-buffer-no-window` keeps the running compilation off screen (`compilation-start` passes `allow-no-window`, which is what makes that action effective), and a `compilation-finish-functions` hook pops the buffer up on a non-zero exit and closes a leftover window once a build succeeds. Both paths match `compilation-mode` **exactly**, not derived modes — `grep-mode`/`project-find-regexp` output is the requested result and must keep its window.
- `uv-config.el`: per-buffer activation of uv-managed virtual environments (the pyenv→uv migration replacement, 2026-06-21). No external package. Named envs live under `uv-virtualenvs-dir` (default `$XDG_DATA_HOME/virtualenvs/<name>`). Unlike pyenv there is no CWD-walking shim, so there is no "default layer" — activation is always explicit: dir-local `uv-venv` for per-project auto-activation, and `M-x uv-activate-buffer` for ad-hoc picks. Both perform a buffer-local `source <venv>/bin/activate` equivalent (sets `VIRTUAL_ENV`, prepends `bin/` to PATH/`exec-path`, clears `PYTHONHOME`). Accepts a bare name or an absolute venv path. → `docs/modules/uv-config.md`
- `pyenv-config.el`: per-buffer pyenv version selection. **Superseded by `uv-config.el` and commented out in `init.el`** after the pyenv→uv migration; file kept for reference. → `docs/modules/pyenv-config.md`
- `lsp-python-config.el`: Python LSP via `lsp-pyright` (configured for **basedpyright**, not pyright). Activates in `python-mode` / `python-ts-mode` and inside org-babel Python src blocks opened with `C-c '`. Disables `ruff-lsp` and `ruff` lsp clients to prevent overlap. Depends on `lsp-core.el`, `org-config.el`'s `org-src-*` settings, and `my/unique-file-path` from `utils.el`. → `docs/modules/lsp-python-config.md`
- `lsp-elisp-config.el`: Experimental Elisp LSP configuration (currently disabled/irrelevant).
- `lsp-c-config.el`: C/C++ LSP configuration via `lsp-clangd`.
- `lsp-web-config.el`: JS/TS LSP (`typescript-mode`, built-in `js`).
- `lsp-json-config.el`: JSON LSP via `vscode-json-language-server` with SchemaStore auto-detection.
- `lsp-ltex-plus-config.el`: User configuration and activation for the `lsp-ltex-plus` package — a minimal `lsp-mode` client for `ltex-ls-plus` (Markdown, LaTeX, Org, HTML, etc.) that replaces the heavy `lsp-ltex` with a transparent implementation using proactive configuration pushing. Managed via a local repository for development.
- `harper-config.el`: Grammar checker configuration via `harper-ls` and Eglot. Currently commented out; used for comparing with LTEX+.
- `latex-config.el`: LaTeX specific editing configuration and PDF viewer integration. SyncTeX forward/inverse search and viewer selection (`latex-config-pdf-viewer`: `skim`/`pdf-tools`/`auto`) live here since they are AUCTeX-specific; the Skim revert step reuses `pdf-preview-skim-revert` from `pdf-preview.el` rather than inlining its own `osascript`. Also turns on `latex-to-svg-for-latex-mode` (the LaTeX adaptor of `latex-to-svg-frontend`) from `LaTeX-mode-hook` and `latex-mode-hook`, which is why init.el loads `latex-to-svg-config.el` before this module.
- `pdf-preview.el`: shared, viewer-agnostic "open this PDF" helpers used by `latex-config.el` and `typst-config.el`, so the macOS Skim launch/revert logic and the Skim-vs-pdf-tools-vs-OS-default choice are written once. `pdf-preview-viewer` (defcustom, default `skim`) picks the viewer; `pdf-preview-open` (a `user-error` on a missing file, otherwise dispatches on that choice) is suitable as a `*-preview-function`. `pdf-preview-skim-revert`/`pdf-preview-skim-open` drive Skim via `osascript`/`open` (revert an already-open copy first so a recompiled PDF refreshes even with Skim's file-change watching off; fall back to `browse-url` off macOS). `pdf-preview-skim-open` brings Skim to the foreground (explicit "show me the PDF"), whereas `pdf-preview-skim-revert` stays silent/background so it can be reused mid-edit by LaTeX SyncTeX forward search; `auto` resolves per call to pdf-tools in GUI frames, Skim in TTY frames, OS default elsewhere. Owns *plain* preview only — SyncTeX stays in `latex-config.el`.
- `lsp-tex-config.el`: LaTeX LSP configuration via `texlab`.
- `org-config.el`: Org mode plus inline LaTeX previewing and Python babel, on **Org from its own repository**, not the copy bundled with Emacs — that one moves only when the Org maintainer commits a released tree into emacs.git as `Update to Org 9.8.N`, so it trails the 9.8.x line by weeks. The recipe is straight's own for Org, pointed at Savannah itself (`:host nil`, `:repo "https://git.savannah.gnu.org/git/emacs/org-mode.git"`) rather than at the `emacs-straight/org-mode` GitHub mirror, which can lag it by days, with `:branch "main"`, the 10.0 development line where features land — the `bugfix` branch carries fixes for the released 9.8.x line only, so a change merged into main reaches it no earlier than the 10.0 release, and main is pre-release in exchange. It is written out in full because a use-package recipe is literal data: `:local-repo "org"` because `straight-recipes-org-elpa--build` looks for the tree at `straight/repos/org/lisp`, `:depth full` because that step runs `git describe --match release*` to write `org-version.el`, and `:build (:not autoloads)` because it writes `org-loaddefs.el` itself. Registering the recipe here is also what pins `org-appear`, which declares `(org "9.3")` and would otherwise make straight rebuild whatever checkout sits in `straight/repos/org`; and nothing may load `org` before this module runs, or the bundled copy wins. Migrated off **tecosaur's (now unmaintained) fork**. In-buffer math is rendered by the homegrown **`org-latex-to-svg`** package (a front-end over the standalone **`latex-to-svg`** engine, both in `~/Programming/Emacs/`; `org-mode-hook` enables `org-latex-to-svg-mode`). The shared `latex-to-svg` engine is registered and configured centrally in **`latex-to-svg-config.el`** (loaded first in init.el), not here — this file only registers the `org-latex-to-svg` front-end and turns the mode on. The engine compiles each equation once (content-addressed), color- and size-independent, so previews **recolour on OS theme switch and rescale on text zoom straight from cache with no LaTeX recompile** — the fork's ergonomics without the fork. Built-in Org's classic `org-latex-preview` (dvisvgm) stays as a fallback when the mode is off. The earlier stopgap (classic preview + `org-format-latex-options` recolour/rescale hooks) and `org-startup-with-latex-preview` were removed. The full fork-based config is preserved but unloaded in `org-karthink-config.el`. Also sets `org-id-locations-file` (via `emacs-config-cache-file`, so `org-id`'s ID→file map stays out of the worktree): it spans every org file this Emacs knows, so it belongs with org rather than with any one vulpea vault — keeping it in step with vulpea's db is vulpea's own doing — it registers what it indexes, drops what it forgets, and registers a whole tree when autosync starts. Installs `org-appear` for emphasis-marker auto-toggling. Gives the `http` and `https` link types a `:preview` function (`my/org-link-preview-url`, an asynchronous download with no cache), since `org-display-remote-inline-images` applies to TRAMP files only; `my/org-attach-remote-images` downloads such images into the note's attachment directory with `org-attach-url` and replaces each link with an `attachment:` link — the link at point, the links in the region, or with `C-u C-u` every link in the buffer. Enables `pretty-tables-for-org-mode` from `org-mode-hook` (see `pretty-tables-config.el`). Enables `org-num-mode` from `org-mode-hook`, so section numbers are drawn as overlays instead of living in the heading text — the notes imported from Obsidian carried them literally (`5.4.2. TensorFlow with TensorRT support`), which put the number inside every `[[*Heading]]` link target and broke every link below an inserted section. `M-x my/org-export-tex` writes the buffer as a .tex file into a temporary directory, one per file (named from a hash of its path) or per buffer object, and visits it, to be compiled from there by hand; in the copy Org exports, each multi-line `\[` … `\]` becomes `equation*`, because Org splits the text into elements before it looks for math delimiters, so a line starting with `|`, `- ` or `*` inside the equation starts a table, a list or a heading, and `\graphicspath` is given the note's directory so relative image links still resolve. Tunes `C-c '` (`org-edit-special`) with `org-src-*` settings that `lsp-python-config.el` depends on. Python babel defaults are minimal (`:results output :exports both`) — matplotlib setup belongs in per-file blocks or yasnippets. → `docs/modules/org-config.md`
- `org-karthink-config.el`: **preserved, not loaded.** The previous `org-config.el` that pulled Org from tecosaur's fork (custom straight recipe with synthesized `org-version.el`, stale-`.fmt` purge) for karthink's live preview. Kept for reference / as a basis for a homegrown math-rendering package. Not wired into `init.el`.
- `vulpea-config.el`: note database over the org notes migrated from the Obsidian work vault — **vulpea v2** (standalone; v2 dropped org-roam and owns its own SQLite db). Also the single owner of the settings that key off `:ID:`, since three systems share that one property: `org-id` (`id:` links), `org-attach` (attachment directory) and vulpea (database primary key). **No vault directory is named anywhere in this repository** — a vault becomes known by being opened, `vulpea-vault-history` (savehist) remembers it, and startup resumes its most recent reachable entry; "no vault open" is a supported state. A directory counts as a vault only because its `.dir-locals.el` declares `(vulpea-vault-version . N)`, and everything else a vault can say about itself — attachment store, cache location, folder roles, tag vocabulary, per-folder note templates — is declared there too. The code side of that contract is `vulpea-vault/scheme.el`, the single place holding every variable a vault may set (default, docstring, `safe-local-variable` predicate) and nothing else's business: `vulpea-vault-schema-version` versions exactly that list, so adding a declaration and weighing a bump are adjacent lines; a predicate must be attached before any `.dir-locals.el` naming it is read, which the startup resume does before the other modules load; and one unsafe variable makes Emacs discard a whole dir-locals file (silently, non-interactively), so partial declaration is not a degraded state but a broken one. The consumers (`directories`, `tags`, `create`, and `core` for the two global ones) only read the values. `vulpea-vault/core.el` owns which vault is in use: `vulpea-vault-directory`, `vulpea-vault-apply` (derives the five vault-dependent settings from a root), `vulpea-vault-or-error`, `vulpea-vault-resume` (startup); `M-x vulpea-vault-switch` re-points them live and leaves the old vault's buffers open; `org-attach-id-dir` is also set per note, from the note's own vault (`attachments.el`), so a note from a vault other than the active one finds its attachments and opening it neither prompts nor switches. `C-c C-l id:` completes from vulpea (`my/org-id-complete-from-vulpea`), the notes of the active vault by title, instead of `org-id-complete`, which visits every file in `org-id-locations` across all vaults. **`vulpea-vault/` is written as a package that happens not to be published** — generic mechanism, nothing in it naming a machine or a directory — while `vulpea-config.el` is only this machine's configuration of it (straight recipes, bindings, the module list; `org-id` is not configured here at all — `org-id-locations-file` sits with the rest of org in `org-config.el`); the test for anything added later is *would this be wrong on another machine or for another vault?* Host facts cross through a declared socket, never a hostname inside a module: `git.el` defines `vulpea-vault-git-rollup-environment` for a rollup that has to be handed a credential, and nothing supplies one here — the rollup runs with no SSH agent in its environment (`unset SSH_AUTH_SOCK` in the script), so it signs from a key file and authenticates from an SSH key on disk, and no dialog is reachable from it. One concern per file (`scheme`, `core`, `directories`, `tags`, `create`, `attachments` — the ID-keyed store and the cross-note `attachment:<uuid>/file` syntax — `orphans` — the dangling-link / unreferenced-file / out-of-date tangled file / undeclared-tag report — `select`, `switch`, `semantic` — ties the vault's org-semantic index to the switch, see `org-semantic-config.el` — `modified-stamp`, `git` — every save recorded on a Magit work-in-progress ref, folded into one commit every 6 h by `etc/goodies/notes-git-rollup.sh`, driven by an Emacs timer that backs up every vault opened in this Emacs (`vulpea-vault-history` + the active one), each its own git repo — backup is not scoped to the single active vault, since that limit is vulpea's database, not git (a launchd agent would have to name one); the interval is judged from the age of `HEAD`, not measured by the timer, so it survives restarts; `C-c n l` reads both — and the `x-bdsk:` / `zotero:` / `pdffile:` / `message:` link types), loaded from here the way `completion.el` loads `completions/`. The tree is produced by `etc/goodies/obsidian-to-org.py`. `C-c n f`/`i`/`b` for find/insert/backlink, `C-c n v` to switch vault, `C-c n t` to find notes by tag with the vault's tag groups expanded (`vulpea-vault-find-by-tag`, in `tags.el`), `C-c n d` for Dired on the vault root (`vulpea-vault-dired`, in `directories.el` — the root is the one folder a vault never declares, so it is a command there rather than a role). `vulpea-vault-switch` runs two abnormal hooks — `vulpea-vault-leave-functions` (root being left, before anything is re-pointed) and `vulpea-vault-enter-functions` (new root, once everything is in place) — neither of which runs at startup, since resuming a vault leaves none and a fresh Emacs starts no process it need not. → `docs/modules/vulpea-config.md`
- `org-semantic-config.el`: semantic (embedding) + lexical (BM25) search over a tree of org notes via the user-authored **`org-semantic`** package — one Rust binary driven over a pipe (`org-semantic serve`, JSON-RPC on stdio through `jsonrpc.el`), no database server and no Python. Straight is pointed at the local checkout `~/Programming/Emacs/org-semantic` (`:local-repo` + `:repo`, with `:files ("lisp/*.el")` since the Lisp is under `lisp/`); the recipe path is written out literally because a use-package recipe is literal data, not an expression. `org-semantic-executable` and `org-semantic-install-directory` are left at their defaults on purpose, so the binary is found the way it is for anyone with no configuration (`~/.config/emacs/org-semantic/`, then PATH); the development build is put in that first place by a symlink, not by a setting, which keeps the real lookup exercised here. Deferred — the process starts on the first search. `C-c n s` find, `C-c n S` find scoped to `default-directory` and below (`org-semantic-find-in-directory`, which prefills the prompt with a `dir:` predicate naming it — editable text, not a hidden argument), `C-c n .` find-at-point, `C-c n R` reindex; `org-semantic-index-mode` is `"both"` and `org-semantic-require-fresh-index` is t (the indexes are kept current automatically, so a stale answer would be the wrong one rather than merely an old one). `org-semantic-config` (the indexing policy) is stated **whole** — it is compared whole, so a setting left out takes its default and a policy disagreeing with the one an index was built under fails the search; everything in it is org-semantic's own default except `:languages`, which names the three the vaults are written in. Which tree is searched is not decided here: a vault declares `(org-semantic-vault-root . t)` in its `.dir-locals.el`, and that is the only thing that finds one — nothing searches the filesystem, and the `.org-semantic` directory is derived data that is never consulted, since a vault may keep its index elsewhere entirely. The vulpea vaults are wired to it in `vulpea-vault/semantic.el`: `close` is sent for the vault being left (one process holds every vault until told otherwise — a ceiling, not a refund), the enter hook only says (when the server already runs) that a vault has no index yet, and `org-semantic-vault-root` is set to the function `vulpea-vault-semantic-vault` (not advice — org-semantic asks the setting for it), so a buffer belonging to no org-semantic vault falls back to the active vulpea vault and `C-c n s` searches the notes from anywhere. That module never loads org-semantic — it acts only when something else already has.
- `jupyter-config.el`: emacs-jupyter for remote kernels via the Jupyter Server protocol (HTTP/WebSockets). Registers `jupyter-python` as an Org-babel language with optimized defaults (e.g., `:results output` to capture stdout). Includes an automated workaround to fetch prebuilt `zmq` dynamic modules on macOS (Apple Silicon) and Linux, bypassing local build/link failures.
- `code-cells-config.el`: Spyder/VSCode-style `# %%` code cells in plain `.py`/`.jl`/`.R` files via the `code-cells` package. Provides cell-aware navigation (`M-n`/`M-p`) and evaluation (`C-c C-c`); `code-cells-mode-maybe` auto-activates only in buffers that contain cell markers, so plain files without `# %%` lines are unaffected. When `emacs-jupyter` is loaded too, redirects `jupyter-eval-line-or-region` to `code-cells-eval` via `[remap]` — operates at the command-symbol level (not the key level), so it catches whatever key jupyter binds to its line-region eval (present or future) without enumerating keys or fighting keymap-priority order. The remap is wrapped in `with-eval-after-load 'jupyter`, so disabling jupyter-config doesn't break code-cells.
- `pretty-tables-config.el`: registers the straight recipe of the user-authored **`pretty-tables`** package (local checkout at `~/Programming/Emacs/pretty-tables`), the drawing shared by its two adaptors: `pretty-tables-for-markdown`, configured in `markdown-config.el`, and `pretty-tables-for-org`, configured in `org-config.el`. Each adaptor is a buffer-local minor mode that draws the tables of a buffer with aligned, wrapped columns and never modifies the buffer text. The three packages share one checkout, one recipe each, and init.el loads this module before `markdown-config.el` and `org-config.el`.
- `markdown-config.el`: Markdown reading and authoring. Configures `markdown-ts-mode` (tree-sitter backed, bundled with Emacs 31) directly via `:mode` on `\\.md\\'` and `\\.markdown\\'`; the legacy `markdown-mode` package was removed once ts-mode reached parity for note-taking workflows. Everything in the file is CommonMark, and it carries only what the bundled mode still does not do — the mode now hides inline-link markup itself and makes every inline link, reference link, autolink and bare URL a real text button (`markdown-ts--fontify-link-node`), so `RET`/`mouse-1` follow links with nothing added here and no follow-link chord is bound. What remains: an `:around` advice rerouting `markdown-ts--make-link-button`'s stock `find-file` action for schemeless URLs through `markdown-config--follow-local-link`, so a Markdown target opens with `find-file`, a non-Markdown local file opens `dired` with the cursor on it, a missing file signals `user-error` with the resolved path, and full URLs go to the browser. An `:around` advice on `markdown-ts--fill-paragraph` fills the paragraph at point when it is in a list item outside a block quote; the bundled `markdown-ts--fill-list-item` narrows to the item's first paragraph, so a paragraph after a code block in the same item was never filled. An `:around` advice on `fill-region` fills each paragraph node of the region with `fill-paragraph` in `markdown-ts-mode` buffers, because `markdown-ts--fill-forward-paragraph` treats a whole list item as one paragraph: `fill-region` merged a code block inside an item into the item's text when the item ends with a paragraph, and skipped the item when it ends with a code block. An `:around` advice on `markdown-ts--fontify-non-ts-collect-faces` (`markdown-config--collect-org-faces`) fontifies an `org` code block in a temp buffer holding only the block's text: the bundled function runs the block's mode in an indirect buffer of the whole document, and Org, which keeps its element cache in the base buffer, then parsed the whole Markdown document as Org with the Markdown buffer current, warned "Tab width in Org files must be 8" and set that buffer's `tab-width` to 8. `pretty-tables-for-markdown` (user-authored, the Markdown adaptor of `pretty-tables` — see `pretty-tables-config.el` — enabled from `markdown-ts-mode-hook`) draws each row as an overlay `display` string with aligned columns, narrows the widest columns to fit `fill-column` and word-wraps their cells (`<br>` breaks a line), and shows the row point is on as raw text; the buffer text is never changed. It also adds a `treesit-range-settings` rule that runs `markdown-inline` on `pipe_table_cell` nodes, which the bundled range rule (`(inline)` nodes only) leaves out, so the mode's own rules fontify, hide and follow links in a table and nothing in this file handles tables. Links that an optional module adds carry `markdown-config--link-keymap`, giving them the same `RET`/`mouse-1`/`mouse-2` gestures as an upstream button via `markdown-config-follow-link-at-point`; non-CommonMark syntaxes plug into that dispatcher through the `markdown-config-follow-link-functions` abnormal hook rather than by adding a branch. Code fences are drawn by `markdown-ts-appear` (`markdown-ts-appear-config.el`). Obsidian's `[[wiki]]` links and `![[embeds]]` are not CommonMark and are not here — see `markdown-obsidian.el`. No in-Emacs preview package is configured: `markdown-preview-mode` (and classic `markdown-live-preview-mode`, and before them `grip-mode`) all dragged in `markdown-mode` plus a `web-server` recipe workaround and a major-mode-stubbing advice, just to shell out to pandoc — so all of it was removed. Preview is done from a terminal instead (`pandoc --from=gfm --to=html5 file.md -o file.html`, optionally with a watcher like `entr`/`watchexec`). Classic `markdown-mode` is no longer configured or used here at all; it is only installed if another package pulls it in as a dependency (e.g. `rustic`). Visual line wrapping is handled by `syntaxes/markdown.el` via `soft-wrap-mode`. → `docs/modules/markdown-config.md`
- `markdown-obsidian.el`: Obsidian's two non-CommonMark link forms — `[[name]]`/`[[name|alias]]` wiki links and `![[file]]`/`![[file|alias]]` embeds — rendered and followed in `markdown-ts-mode`. Loaded from the bottom of `markdown-config.el` only when `markdown-config-enable-obsidian` is non-nil (off by default, read at load time), and the dependency runs one way: it borrows `markdown-config--link-keymap` and registers on `markdown-config-follow-link-functions`, while `markdown-config.el` names nothing from here, so the option being off leaves no trace. The grammar has no `wiki_link` node, so detection is text-level: one bounded single-line regex per visible window as a font-lock keyword layered on the treesit rules, applying `markdown-obsidian-wiki-link-face` to the visible label, clickability to the whole span (brackets and an embed's `!` included, so a click lands whether or not markup is hidden), and `invisible` against the bundled `markdown-ts--markup` spec so `markdown-ts-toggle-hide-markup` toggles wiki markup with everything else. Path resolution is Obsidian's: a name containing a `/` is vault-relative and resolves from the nearest ancestor holding a `.obsidian` directory (falling back to the visited file's directory outside a vault), a bare name resolves from the visited file's directory; `.md` is appended only when the name has no extension, and nothing is ever created — a missing target signals `user-error`. Embeds render as an image under `markdown-obsidian-inline-embed-images` (and the bundled `markdown-ts-inline-images`) via **two** overlays, a one-character `display` of the image plus an `invisible` tail over the rest of the markup: an `after-string` or a wide `display` span lets `window-start` park where `pixel-scroll-precision-mode` cannot anchor it, which is the bug#64252 one-image scroll jump. An embed's alias becomes the image's `help-echo` rather than a caption line, for the same reason. → `docs/modules/markdown-obsidian.md`
- `markdown-ts-appear-config.el`: `markdown-ts-appear` (Thysrael), a minor mode over `markdown-ts-mode` that shows the Markdown source of the element at point and the rendered appearance everywhere else, enabled from `markdown-ts-mode-hook`. The package is on MELPA; straight is pointed instead at the local checkout of the fork `~/Programming/Others/fork-markdown-ts-appear`, which carries the `experiment/latex-to-svg-integration` branch that hands math previews to `latex-to-svg-for-markdown`. straight builds whatever branch that checkout is on, not `:branch`. Loaded after `markdown-config.el`, which enables that adaptor; the package attaches its reveal policy to an adaptor enabled that way, so `markdown-ts-appear-enable-math-preview` stays nil. `markdown-ts-appear-table-style` is `raw`, leaving tables to `pretty-tables-for-markdown`.
- `typst-config.el`: Typst authoring via `typst-ts-mode` (meow_king's tree-sitter mode, `https://codeberg.org/meow_king/typst-ts-mode.git`, Emacs 29+). Registered with `:mode` on `\.typ\'`. The uben0 typst grammar is **not** installed here — it is bootstrapped centrally in `treesitter-config.el` via `treesit-language-source-alist` alongside the other grammars. Sets `typst-ts-enable-raw-blocks-highlight` (fenced code blocks highlighted with the embedded language's grammar; must be set before the first typst buffer opens, which `:custom` guarantees since it runs at load time) and `typst-ts-compile-hide-compilation-buffer-if-success`. Compile/watch/PDF-preview (`C-c C-c`, `C-c C-S-c`, `C-c C-p`, `C-c C-w`) shell out to the `typst` CLI (`brew install typst`); editing/navigation/highlighting work without it. Compiled-PDF preview is delegated to `pdf-preview.el` by setting `typst-ts-preview-function` to `pdf-preview-open`, so it honours `pdf-preview-viewer` (Skim on macOS by default) instead of upstream's `browse-url`. Separately, **live preview** with source↔preview jumping (the SyncTeX-like feature the compiled PDF can't provide) is wired via `typst-preview.el` (havarddj, `github:havarddj/typst-preview.el`) + `websocket`, backed by the `tinymist` server over a websocket: `C-c C-l` toggles `typst-preview-mode` (autostart + open browser), `C-c C-j` runs `typst-preview-send-position`; colours follow OS appearance (`typst-preview-invert-colors "auto"`), browser is `"xwidget"` (in-Emacs webkit; requires an `--with-xwidgets` build — fall back to `"default"` for the system browser otherwise). The `tinymist` binary is needed for live preview only — install via `M-x typst-ts-lsp-download-binary` or `cargo install --git https://github.com/Myriad-Dreamin/tinymist --locked tinymist-cli`. The `*typst-compilation*` buffer is kept out of the window tree via a `display-buffer-no-window` rule on `typst-ts-compilation-mode` (effective because `compilation-start` passes `allow-no-window`), popped up again only on failure by a `compilation-finish-functions` hook — this neutralizes typst-ts-mode's `delete-windows-on` call in its success finish-function, which would otherwise collapse a multi-window layout (source + live preview) down to a single window. Same quiet-build technique as `compile-config.el`, replicated locally because that module matches `compilation-mode` exactly and `typst-ts-compilation-mode` is a derived mode.
- `pdf-tools-config.el`: in-Emacs PDF viewing via `pdf-tools`, pinned to the fork `alberti42/pdf-tools`, branch `merged`, through a `:local-repo` pointing at the checkout `~/Programming/Others/pdf-tools`. `merged` carries the fixes sent upstream as pull requests, rendering without waiting for the server, continuous scrolling as the default and `pdf-view-single-page-mode`; `pdf-view-roll-minor-mode` is obsolete there and only warns. straight builds whatever branch the `:local-repo` checkout is on, not `:branch`, so that checkout must stay on `merged`: a checkout of another branch is what the next rebuild compiles, and a config written for one branch then runs against another. `pdf-info-epdfinfo-program` is set to `pdf-tools/epdfinfo` under `emacs-config-cache-dir`, because a rebuild reconstructs the build directory, the default location, and deletes the program; when it is missing or older than the Lisp files expect, `pdf-tools-install` offers to download the program of the fork's release or to build it. `pdf-loader-install` runs from `:init` and puts entries in `auto-mode-alist` and `magic-mode-alist` that load pdf-tools when the first PDF is visited. The horizontal wheel is bound to `mwheel-scroll` in `pdf-view-mode-map`; the vertical wheel and PageDown/PageUp need nothing in the config. Line numbers in PDF buffers are turned off in `syntaxes/pdf-tools.el`. Building `epdfinfo` instead of downloading it requires `poppler` + `automake` (`brew install poppler automake` on macOS).
- `lsp-swift-config.el`: Swift LSP via `lsp-sourcekit` (SourceKit-LSP). Locates the server via `PATH` or `xcrun -f sourcekit-lsp` on macOS.
- `lsp-rust-config.el`: Rust LSP via `rustic-mode` + `rust-analyzer` (lsp-mode built-in `lsp-rust`). Enables `rustfmt` on save.
- `lsp-kotlin-config.el`: Kotlin LSP via `kotlin-ts-mode` + JetBrains' official `kotlin-lsp` (priority 0), the only server that can attach — lsp-mode's built-in fwcd client (`kotlin-ls`) is disabled via `lsp-disabled-clients` rather than kept as a fallback. JetBrains is required for Kotlin 2.2+ — fwcd bundles Kotlin 2.1.0 and chokes on newer metadata. Tree-sitter grammar is pinned in `treesitter-config.el` to avoid an upstream font-lock regression. → `docs/modules/lsp-kotlin-config.md`
- `git-gutter-config.el`: VCS gutter indicators in both TTY and GUI frames. Loads a local copy of `git-gutter.el` (patched fork, kept in-repo until changes land upstream) via `:straight nil` + `:load-path emacs-config-dir`.
- `scroll-config.el`: scroll parameters, pixel-precise vertical scrolling via the built-in `pixel-scroll-precision-mode` (on a locally patched Emacs that suspends `scroll-margin` during a wheel gesture and fixes the tall-inline-image scroll jumps, bug#64252; tuned via `pixel-scroll-precision-reposition-point`/`-settle-delay`/`-hide-cursor-while-scrolling`), and a smart horizontal-scroll handler (`scroll-config-horizontal`, bound to `wheel-left`/`wheel-right` at all speed tiers) that suppresses no-op scrolls in wrapped buffers via `scroll-config-suppress-hscroll` (a buffer-local opt-out set by terminal/shell mode hooks in `init.el`, decoupled from `truncate-lines` so terminal emulators keep their full reported width). Also rebinds `C-v`/`M-v`/`PgUp`/`PgDn` to 10-line steps and disables ctrl+scroll zoom. (`ultra-scroll` was removed — it only existed to work around the now-fixed image jumps.) → `docs/modules/scroll-config.md`
- `windows-config.el`: window navigation, splitting, resizing, joining, unjoining, swapping, send-buffer (optionally deleting the source window), deletion, and zoom — parallels tmux pane operations. Each directional operation also has a numbered form (`C-b w`, `M-w`, `C-M-w`, `C-M-S-w`, `W` then a digit) that draws a number in every window and acts on the one typed. Defines `tmux-map` on `C-b` (shadowing `backward-char`) as the pane prefix; `C-b <arrow>` falls through to `tmux select-pane` at the frame edge when running inside tmux. Built on `windmove`, `winner-mode`, and `repeat-mode`; no external packages. `C-b h` opens a page of what each window key does, with the keys looked up from the global map when it opens. Also rebinds `C-x 1` / `C-x 2` / `C-x 3` / `C-x m`. → `docs/modules/windows-config.md`
- `themes-config.el`: theme orchestration. Installs `doom-themes` (light `doom-opera-light`, dark `doom-challenger-deep`) with `doom-themes-org-config`. Wires `theme-harmonize` (face-sync library, this repo) and `zac-theme-autodetection` (OS-appearance watcher, in `local/`). Theme is selected by `zac-load-theme-callback` based on the OS appearance state file; the callback disables every other enabled theme before `load-theme`, since `load-theme` layers themes and a face the new theme leaves undefined would otherwise keep the old theme's value. Also carries five face fixes, each re-applied from `enable-theme-functions` because the switch wipes them: no background on `markdown-ts-html-block`, `markdown-ts-heading-N` inheriting `org-level-N`, and, in `doom-opera-light` only, readable `completions-annotations`/`marginalia-documentation` and `magit-header-line` foregrounds, and, in `doom-challenger-deep` only, a `#12111E` background for Org source blocks and a `#858FA5` foreground for comments and the block delimiter lines. Load order is intentional: doom-themes → theme-harmonize → zac-theme-autodetection. → `docs/modules/themes-config.md`
- `theme-harmonize.el`: face-synchronization library hooked on `enable-theme-functions` and `after-make-frame-functions`. Spreads the `line-number` background to `margin`, `fringe`, `header-line`, `flycheck-fringe-*`, and `git-gutter:*` so the gutter column blends uniformly in both TTY and GUI; that background is the theme's own unless `theme-harmonize-line-number-bg` overrides it. Also overrides the 16 `ansi-color-*` faces (vector palette) so ghostel, eshell, term, and compilation buffers all share one palette — `term-color-*` and `ghostel-color-*` inherit from `ansi-color-*`, so a single set of overrides covers all the terminal stacks. Turns `pdf-view-midnight-minor-mode` on in dark appearance and off in light (`theme-harmonize-pdf-midnight`), both when a PDF opens (`pdf-view-mode-hook`) and in every open PDF buffer on a theme change; `pdf-view-themed-minor-mode` is not used. Configured via `theme-harmonize-line-number-bg`, `theme-harmonize-git-gutter-colors`, and `theme-harmonize-ansi-color-palette` (all `:light`/`:dark` plists, each ignored while nil); `themes-config.el` currently sets only the ANSI palette (Catppuccin Latte / Frappe), and keeps the other two commented out so the theme's own gutter and git-gutter colors show. → `docs/modules/themes-config.md` (combined with themes-config)
- `agent-shell-setup.el`: `agent-shell` (interactive AI coding agents over ACP). Configures the OpenCode adapter — default model, `--attach <url>` against a long-running `opencode serve` (depends on a personal fork at `~/Programming/Others/fork-opencode.nosync` whose `acp-attach` branch carries the upstream-rejected feature), `M-RET`/`C-c a` bindings, `a` in `project-prefix-map` and in the `project-switch-project` (`C-x p p`) menu for `agent-shell` — plus an `agent-shell-cwd-function` that feeds the agent the launching buffer's `default-directory` as its working directory (no dired special-casing — dired buffers use agent-shell's stock file-picking workflow), and an override on `agent-shell-project-buffers` that matches session reuse on the `project.el` root (decoupled from cwd, since the two no longer coincide) so any buffer in a project reuses that project's shell regardless of subdirectory. Also enables the `agent-shell-math-renderer` front-end (SVG math in agent responses); the underlying `latex-to-svg` engine and its global settings live in `latex-to-svg-config.el`, not here. → `docs/modules/agent-shell-setup.md`
- `latex-to-svg-config.el`: single owner of the **`latex-to-svg`** rendering engine (LaTeX→SVG library, content-addressed cache, color/size-independent SVGs tinted+scaled at display). Registers the local-checkout straight recipe and sets the engine's **global** defcustoms (`latex-to-svg-font-scale` — equation size vs the buffer font, `latex-to-svg-render-on-non-graphic`, and `latex-to-svg-appended-preamble` — the shared LaTeX packages: physics/stmaryrd/siunitx/mathtools). These are library-wide, shared by every front-end (`agent-shell-math-renderer`, `org-latex-to-svg`), so they live here rather than inside any one front-end. init.el loads this **before** those front-ends so straight can resolve their `latex-to-svg` `Package-Requires` dependency from the checkout.
- `gnus-config.el`: Gnus settings and the places Gnus writes. Every path is set by name — `gnus-home-directory`, `gnus-directory`, `gnus-cache-directory`, `gnus-agent-directory`, `gnus-kill-files-directory`, `gnus-article-save-directory` and `gnus-startup-file`, all under `gnus/` inside `emacs-config-state-dir`. Setting only the first two would be enough if gnus.el were still unloaded, since it computes the others from them at each defcustom; it is not, because the default `org-modules` includes `ol-gnus`, `ol-gnus` requires `gnus-sum`, and org-config.el is loaded well before this module. Derived, `newsrc.eld` therefore lands in `~` while the agent directory (defined in a file loaded later) lands correctly. `gnus-startup-file` names the base and Gnus writes `newsrc.eld` beside it, so the `.eld` is the name handed to `emacs-config-state-file`, whose LEGACY argument moves a copy left in `~` by an earlier run. `gnus-read-active-file` is t, because the default `some` asks a server only about groups already named in `newsrc.eld`, which leaves a server nothing is subscribed to yet invisible and `U` with nothing to complete — that default is for Usenet servers carrying tens of thousands of groups, and news.yhetil.org carries 20. `gnus-newsgroup-maximum-articles` and `gnus-large-newsgroup` are both 5000, which shows the newest 5000 articles of any group with no prompt: the first drops anything older when the unread list is built (`gnus-list-of-unread-articles` starts at `last - maximum + 1`), the second is the count above which Gnus asks how many to fetch, and equal values mean the question never arises — at the price of articles below that window being unreachable from the summary. Global rather than per-group, so no group name appears in this file. `gnus-agent-auto-agentize-methods` is `(nntp)`, which hands NNTP servers to the Agent so headers and articles are kept on disk rather than refetched on every group entry; Gnus reads that variable only while the agent's `lib/servers` file is absent, after which the covered servers are edited in the server buffer with `J a` and `J r`. The plain-text `.newsrc` is neither read nor written (`gnus-read-newsrc-file` / `gnus-save-newsrc-file` nil), so `newsrc.eld` alone holds the subscriptions; those are state, not configuration, which is why no module lists them and they stay out of this repo. A group newly appearing on a server is killed rather than parked as a zombie (`gnus-subscribe-newsgroup-method`), so the group buffer lists what `U` subscribed to and nothing else, and `gnus-use-full-window` is nil. Turns on `latex-to-svg-for-gnus-mode` (the Gnus adaptor of `latex-to-svg-frontend`, from the local `latex-to-svg` checkout) from `gnus-article-mode-hook`, so the math of an article — such as an arXiv abstract on gwene.org — is shown as SVG; init.el loads `latex-to-svg-config.el` before this module. No server is named here — see `gnus-servers.el`.
- `gnus-servers.el`: which servers Gnus contacts, and nothing else. `gnus-select-method` is `(nnnil "")` — no primary server — so every server is one entry in `gnus-secondary-select-methods` and adding an account later is an addition rather than a rearrangement. Currently two, both over plain NNTP on port 119 (neither host opens a TLS port) with no account and no password. `news.yhetil.org` mirrors the GNU mailing lists as newsgroups — `yhetil.emacs.orgmode` for emacs-orgmode@gnu.org, `yhetil.emacs.bugs` for the debbugs traffic. The server refuses posting ("post via email"), so a reply leaves as mail through `smtpmail` with `S W` rather than as a followup with `F`. `news.gwene.org` serves RSS and Atom feeds as newsgroups, among them the arXiv listings (`gwene.org.arxiv.rss.quant-ph`).
- `debbugs-config.el`: client for the GNU bug tracker at debbugs.gnu.org over its SOAP interface (package `debbugs`, which pulls `soap-client`) — a different thing from the bug mail in `yhetil.emacs.bugs`, since a report here carries a package, a severity, tags and an open/closed state, can be queried on any of them, and can be changed, with the control message to control@debbugs.gnu.org composed by the package. Entry points are `debbugs-gnu` (severities and packages), `debbugs-gnu-bugs` (given numbers), `debbugs-gnu-my-open-bugs`, `debbugs-gnu-search` and `debbugs-gnu-patches`; a report's thread opens in a Gnus ephemeral group, which is `debbugs-gnu-mail-backend`'s default. The one setting is `debbugs-gnu-persistency-file`, moved to `emacs-config-state-dir`: it holds `debbugs-gnu-local-tags` and `debbugs-gnu-local-marks`, which nothing rebuilds, and the package's default is a defvar naming `user-emacs-directory` — a symlink into this worktree. Without the package, `M-x gnus-read-ephemeral-emacs-bug-group` still fetches a report's messages by number; it is the state that needs this module.
- `elfeed-config.el`: the `elfeed` feed reader, which fetches RSS and Atom feeds over HTTP itself, with no server in between — the same arXiv listing that `gnus-servers.el` reads through news.gwene.org is fetched here from `https://rss.arxiv.org/rss/quant-ph`. `elfeed-db-directory` is moved to `emacs-config-state-dir`: the database holds the read marks and tags, which nothing rebuilds, and the package's default is `~/.elfeed`, passed as LEGACY so an earlier run's database moves with it. Turns on `latex-to-svg-for-elfeed-mode` (the Elfeed adaptor of `latex-to-svg-frontend`, from the local `latex-to-svg` checkout) from `elfeed-show-mode-hook`, so the math of an entry is shown as SVG; init.el loads `latex-to-svg-config.el` before this module. `elfeed-config--tag-arxiv-announce-type`, on `elfeed-new-entry-hook`, tags each new entry of a feed served by rss.arxiv.org with its arXiv announcement type (`new`, `cross`, `replace`, `replace-cross`), read from the "Announce Type:" at the start of its description, since one arXiv RSS listing mixes all four; entries of other feeds are left alone.
- `matrix-config.el`: the `elneo` Matrix client (aard-fi/elneo, not on MELPA; straight builds `lisp/*.el` from GitHub). The Matrix protocol work and end-to-end encryption run in one `elneo-server` daemon per account, which the first `M-x elneo-start` or `M-x elneo-add-account` offers to download into elneo's data directory (`~/Library/Application Support/fi.aard.elneo/` on macOS); that directory holds each account's access token and encryption keys, unencrypted. `elneo-account-file` and `elneo-server-logfile` are moved to `emacs-config-state-dir`, since both defaults name `user-emacs-directory`; setting the log file makes every profile's daemon write to that one file. `elneo-alert.el` is excluded from the build, because it requires `alert.el`, which this configuration does not install.
- `straight-overview-config.el`: thin wiring layer for the user-authored `straight-overview` package — a read-only overview and dired-style selective-upgrade UI for straight.el-managed packages (`M-x straight-overview` lists which packages are behind upstream with `(commits; time)` behind, then pull/optionally rebuild only the marked ones). The package lives in its own standalone repo at `~/Programming/Emacs/straight-overview` (MPL-2.0); straight is pointed at the local checkout via the canonical local-development recipe (`:local-repo` + `:repo "alberti42/straight-overview"`). Not yet pushed to GitHub.
- `utils.el`: Generic Emacs Lisp utility functions for the configuration. Among them `my/parse-env-file` / `my/env-file-value`, which read the plain `KEY=VALUE` files the shell sources (`~/.config/envs/*.sh`, secrets kept outside this repo) without running a shell: literal assignments only — `export` optional, one surrounding quote pair stripped, a repeated name keeping the last value as a shell would, nil for an unreadable file — and by design no `$VAR` interpolation, command substitution or continuations. `my/env-file-value` also spares the caller the string-key trap (`alist-get` needs `#'equal`). No caller at present — kept because reading one of those files without a shell is a thing the configuration keeps needing. Also `my/markdown-to-org`, which pipes a Markdown string through `pandoc -f markdown+tex_math_single_backslash+autolink_bare_uris+lists_without_preceding_blankline-auto_identifiers -t org --wrap=preserve` and returns the result, and the two commands built on it: `my/yank-markdown-as-org` converts the top of the kill ring and yanks the result, the converted text taking the Markdown's place on the kill ring (unbound); `my/markdown-region-to-org` converts the region in place, and is bound to `O` in `embark-region-map` (`embark-config.el`). It uses pandoc's own `markdown` reader, not gfm, because only that reader takes `tex_math_single_backslash`: gfm reads `\[` as an escaped `[`, and a line holding `=` in the equation then makes a setext heading. `autolink_bare_uris` turns bare URLs into links and `lists_without_preceding_blankline` reads a list that directly follows a paragraph line, as gfm does (a heading still needs a blank line before it), and `auto_identifiers` is off because with it every pasted heading gets a `:CUSTOM_ID:` drawer. `my/org-shift-headings` moves every converted heading by the same number of levels so the shallowest becomes a child of the heading point is in, so it does not close the section it was pasted into, and a top-level `*` above the first heading or outside Org; in both commands a prefix argument skips this pass, and each heading keeps the level of its Markdown heading. `my/org-strip-heading-numbering` then drops section numbers from the converted headings (`2.`, `2)`, `2.1`, `2.1.3)`; a bare number with no separator, as in `1990 in review`, is kept) — run on the Org rather than on the Markdown because pandoc writes a block-internal leading `*` as `,*`, so `^\*+ ` cannot hit anything but a heading, whereas a `#` inside a fenced block is indistinguishable from one. `my/org-blank-line-after-headings` then restores the blank line after each heading that org writes and pandoc omits (a heading at end of buffer is left alone; two headings in a row get separated like anything else). Both passes are on by default and switch off through `my/markdown-to-org-strip-numbering` and `my/markdown-to-org-blank-lines`.

Local package overrides (`local/`):

- `local/vdiff-magit.el`: local patched copy of the unmaintained `vdiff-magit` package. Fixes two Magit API breakages: `magit-get-revision-buffer` removed (replaced by `magit--get-blob-buffer`); `magit-find-file-index-noselect` dropped its second argument. Loaded via `:straight nil` with `:load-path`. TODO: file a PR upstream if the project shows signs of life.
- `local/zac-theme-autodetection.el`: watches the OS appearance state file written by `zsh-appearance-control`; invokes `zac-load-theme-callback` (user-supplied callback). Contains no theme or color choices itself. Loaded via `use-package` (`:straight nil`) with `zac-load-theme-callback` set in `:init` so the watcher picks it up on first application.
- `local/bookmark-aux-file.el`: standalone library (not a patched copy) adding per-context **auxiliary bookmark files** to stock `bookmark.el` via advice only — no fork. A buffer-local `bookmark-aux-file` names an extra bookmark file; while set, its bookmarks merge with the global ones (auxiliary entries first, so a bare-name `bookmark-get-bookmark` resolves to them; both are always shown — duplicate names are never silently removed, matching stock `bookmark.el`), a set from such a buffer always targets the aux file and never overwrites a same-named *global* bookmark (overwrites an aux entry of that name if present, else creates a new aux one), and saves partition each group back to its own file in plain stock format (the in-memory `baf-file` routing tag is stripped on write). Project-agnostic *mechanism*; all lifecycle/location *policy* lives in the consumer (`bookmark-aux-config.el`). Loaded from there via `emacs-config-load-module`. Candidate for an eventual upstream `bookmark.el` proposal. → `docs/modules/bookmark-aux-file.md`


Packages configured directly in `init.el` (not extracted into modules):

- `cl-lib` (built-in): Common Lisp compatibility helpers.
- `which-key` (built-in, Emacs 30+): display available keybindings in popup.
- `vim-file-locals`: parse Vim modelines/file-local settings.
- `mac-clipboard.el` (macOS TTY only): sync kill ring write direction with system clipboard (local module, no external package). Loaded conditionally in `init.el`.
- `xclip` (Linux TTY only): sync kill ring with system clipboard.
- `inheritenv`: provides tools (`inheritenv` macro, `inheritenv-add-advice`) to allow temp buffers to inherit buffer-local `process-environment` and `exec-path`. Loaded before LSP so packages that wrap it (e.g. rustic) work correctly.
- `multiple-cursors`: Sublime Text-style multiple cursors (`C->` / `C-<`).
- `tmux-tandem`: tmux open-file bridge — opens files in Emacs from tmux via IPC (Emacs 29+).
- `mouse` (built-in, TTY only): `xterm-mouse-mode` + mouse wheel bindings for terminal frames.
- `lua-mode`: major mode for Lua.
- `ssh-config-mode`: major mode for `~/.ssh/config`.
- `applescript-mode`: major mode for AppleScript (font-locking + indentation); auto-registers `.applescript`.

Per-major-mode settings (`syntaxes/`):

- `syntaxes.el` loads every `*.el` file in the `syntaxes/` directory.
- Each file should be small and self-contained (typically one hook form).
- Each file may be toggled by setting a single variable at the top of the file,
  e.g. `emacs-config-syntaxes-enable-markdown`.
- Syntax toggles default to enabled (`t`). To disable a syntax module, set its
  `emacs-config-syntaxes-enable-...` variable to `nil` in that syntax file.

Current syntax modules:

- `syntaxes/js.el`: JS/TS indentation settings.
- `syntaxes/json.el`: JSON indentation (supports `js-json-mode`, `json-mode`, `json-ts-mode`).
- `syntaxes/latex.el`: LaTeX syntax enhancements. Defines custom faces for braces (`{ }`) and brackets (`[ ]`), and implements high-speed, context-aware number highlighting that only activates within AUCTeX math environments (detected via text properties). Sets `fill-column` to 100.
- `syntaxes/markdown.el`: Sets `fill-column` to 100 and enables `soft-wrap-mode` in `markdown-ts-mode` buffers. (Soft-wrap is opt-in per derived mode — see `syntaxes/text.el`.) Package-level configuration lives in `markdown-config.el`.
- `syntaxes/python.el`: Python indentation settings.
- `syntaxes/sh.el`: Shell script indentation (`sh-basic-offset 2`).
- `syntaxes/text.el`: visual soft wrap at 72 columns for plain `text-mode` only (guarded with `(eq major-mode 'text-mode)` so derived modes like `markdown-ts-mode`, `yaml-ts-mode`, `org-mode` are unaffected — they opt in from their own syntax files). Skips Git commit buffers (`COMMIT_EDITMSG`/`MERGE_MSG` or `git-commit-mode` minor mode), which use auto-fill at 72.
- `syntaxes/yaml.el`: YAML indentation settings.
- `syntaxes/swift.el`: Swift indentation (`swift-mode:basic-offset 4`).
- `syntaxes/dired.el`: disables line numbers in Dired mode.
- `syntaxes/elisp.el`: Elisp settings, sets `fill-column` to 80.
- `syntaxes/magit.el`: Magit display settings, enables `visual-line-mode` and disables line numbers in Magit buffers.
- `syntaxes/agent-shell.el`: disables line numbers in `agent-shell-mode`.
- `syntaxes/gnus.el`: disables line numbers in every Gnus buffer. One `gnus-mode-hook` reaches them all — `gnus-group-mode`, `gnus-summary-mode`, `gnus-article-mode`, `gnus-server-mode`, `gnus-browse-mode`, `gnus-category-mode` and `gnus-tree-mode` are each derived from `gnus-mode`, and a derived mode runs its parent's hook. `message-mode` is hooked separately, since writing a message (and `gnus-article-edit-mode`) derives from `text-mode` instead.
- `syntaxes/pdf-tools.el`: disables the line numbers that `global-display-line-numbers-mode` turns on in every pdf-tools buffer, from the hooks of `pdf-view-mode` (which also runs in `pdf-virtual-view-mode`, derived from it), `pdf-annot-list-mode`, `pdf-outline-buffer-mode`, `pdf-occur-buffer-mode`, `pdf-metadata-buffer-mode` and `pdf-annot-edit-contents-minor-mode`. The annotation edit buffer (`*Edit Annotation …*`) runs plain `org-mode` or `latex-mode`; the minor mode is what marks it, and its hook runs after theirs. Also sets `auto-save-default` to t buffer-locally in `pdf-view-mode`, because `pdf-annot--auto-save` writes unsaved annotations to their auto-save file only while that variable is non-nil, and `init.el` sets it to nil globally.
- `syntaxes/elfeed.el`: disables line numbers in `elfeed-search-mode` and `elfeed-show-mode`.
- `syntaxes/help.el`: disables line numbers in `help-mode`.
- `syntaxes/image.el`: disables line numbers and `git-gutter-mode` in `image-mode`. `git-gutter-mode` is turned off from the major-mode hook, which marks it as set explicitly, so `global-git-gutter-mode` leaves it off.
- `syntaxes/xwidget.el`: disables line numbers in `xwidget-webkit-mode` (the embedded webkit view used by typst-preview).

Wrapping:

- `soft-wrap.el` provides `soft-wrap-mode` (buffer-local), `global-soft-wrap-mode`, and `soft-wrap-set-width` for visual-only wrapping. The target column is controlled via `soft-wrap-default-width` (defcustom) or `fill-column` (read dynamically when nil).
- Wrap-at-column is implemented with a window right margin (no newlines inserted). The left margin is always preserved so TTY gutters (e.g. git-gutter) keep working.
- Continuation indentation uses built-in `visual-wrap-prefix-mode` (Emacs 30+). No external packages required.
- `soft-wrap-diagnostic.el` provides debugging tools (`soft-wrap-debug-dump`, `soft-wrap-diagnose`, `soft-wrap-trace-start/stop`). Loaded only when `soft-wrap-load-diagnostics` is non-nil.

Completion submodules (loaded by `completion.el`):

- `completions/styles.el`: baseline completion styles and category overrides. Also installs an advice on `completion--styles` so per-category override styles fully **replace** the global `completion-styles` instead of being prepended (stock Emacs appends, silently re-introducing orderless as a fallback). → `docs/modules/completions.md`
- `completions/orderless.el`: Orderless matching (command-palette style). Per-category overrides: `file` → `(basic partial-completion)`, `emacs-config-dict` → `(basic)`. → `docs/modules/completions.md`
- `completions/minibuffer-vertico.el`: Vertico minibuffer UI (preferred).
- `completions/minibuffer-icomplete.el`: Icomplete/Fido minibuffer UI (fallback).
- `completions/corfu.el`: Corfu in-buffer completion UI (with TTY support).
- `completions/cape.el`: extra CAPF sources via Cape. Defines `emacs-config-cape-dict-prefix`, an in-memory word-list CAPF for prose buffers (Markdown, Org, plain text, LaTeX) that fires after 3 chars, completes in the buffer's `lsp-ltex-plus-language` (read at every call, so no hook on `lsp-ltex-plus-change-language-functions` is needed; en-US when the variable is unbound; for `auto`, every language in `emacs-config-dict-sources`), builds each language's list once from a shell command in `emacs-config-dict-sources` into `emacs-config-cache-dir`, reads every list when `cape.el` loads, tags with `:category 'emacs-config-dict`, and replaces upstream `cape-dict` (which shells out to `grep -F -m100` per cache miss and surfaces substring-matched noise like `apron` for `pro`). Also defines `emacs-config-cape-prose`, a `cape-capf-super` of dabbrev (≥3 chars) + the dict CAPF, hooked from each prose syntax file — merged because dict's near-universal hit rate would otherwise leave dabbrev dormant in a flat chain. Snippet keys are *not* in any CAPF chain — see `yasnippet-config.el` for the manual `C-c y` insertion path. → `docs/modules/completions.md`
- `completions/marginalia.el`: minibuffer annotations.
- `completions/consult.el`: Consult commands + xref UI.

Notes:

- `completion.el` exposes toggles you can set before it loads:
  - `emacs-config-completions-enable-marginalia`
  - `emacs-config-completions-enable-consult`

## Boot Sequence (Mental Model)

1. Emacs loads `init.el` from `user-emacs-directory`.
2. `init.el` resolves its *true* location (works through symlinks).
3. `init.el` loads `emacs-config-core.el`.
4. `emacs-config-core.el`:
   - sets `emacs-config-dir`
   - defines `emacs-config-load-module`
   - configures `custom-file` to `custom.el`
   - bootstraps `straight.el` and enables `use-package`
5. Back in `init.el`, packages and modules are configured.
6. Optional modules are loaded with warnings on failure (no hard crash unless
   the failure is in core wiring).

## Package Management

This config uses:

- `straight.el` as the package manager.
- `use-package` as the configuration macro.

Conventions:

- Prefer `use-package` for third-party packages.
- Use `:straight nil` for built-in packages.
- Modules should be loadable on their own once `emacs-config-core.el` has run.
- Keep package pinning/versioning decisions explicit if introduced.

Notes:

- Bootstrapping downloads `straight.el` from GitHub the first time.
- If you are modifying this config in an offline environment, avoid adding new
  packages that require immediate downloads, unless you also provide an
  offline-friendly path.

### Local-checkout packages: rebuild after editing (gotcha)

Several packages are developed from **local checkouts** under
`~/Programming/Emacs/` and pointed at via a straight `:local-repo`
recipe: `latex-to-svg`, `org-latex-to-svg`, `agent-shell-math-renderer`,
`straight-overview`, and `pretty-tables` (with its adaptors `pretty-tables-for-markdown` and `pretty-tables-for-org`).

**straight does not pick up edits to a local-repo package automatically.** It
builds (byte-compiles into `straight/build/<pkg>/`) once and then loads that
build; editing the source `.el` in the checkout does **not** change what a new
Emacs session loads. So after committing (or even just saving) a change to one
of these packages you must rebuild it, or the running session and the next
restart keep running the stale byte-compiled version:

- `M-x straight-rebuild-package RET <pkg>` — recompile that package from the
  current checkout, then `(load "<pkg>")` (or restart) to pick it up.
- Or use the `straight-overview` UI (`M-x straight-overview`) to pull/rebuild.
- For a quick *session-only* test you can `(load "/abs/path/to/<pkg>.el")`, but
  that is ephemeral — the persistent `straight/build` copy is unchanged, so a
  restart reverts. Always `straight-rebuild-package` to make an edit stick.

Hot-reloading a change into a **running daemon** (when you can't restart) is
the same two steps via `emacsclient -e`: `straight-rebuild-package` then
`load`. (This bit us once: a fix `load`ed as source into the daemon looked
applied, but the stale `.elc` in `straight/build` still shipped the bug.)

## Customize (`custom.el`)

`emacs-config-core.el` sets:

- `custom-file` => `custom.el` (in this directory)

and intentionally does **not** load it automatically.

Implications:

- Do not add hand-edits to `custom.el` as part of a feature. Prefer editing
  `init.el` or a module.
- If you need a Customize setting to take effect, either:
  - implement it in code, or
  - explicitly load `custom-file` (but that is a design change; do it only when
    requested).

## Local Module Pattern

When adding or editing modules, match the existing style:

- File header uses lexical binding:

  ```elisp
  ;;; my-module.el --- One-line description -*- lexical-binding: t; -*-
  ```

- End with:

  ```elisp
  (provide 'my-module)
  ;;; my-module.el ends here
  ```

- Keep a module narrowly focused.
- Prefer `emacs-config-load-module` from `init.el` for optional behavior.
  It emits a warning instead of aborting startup.

`emacs-config-load-module` expects a file named after the module symbol, e.g.:

- `(emacs-config-load-module 'completion "...")` loads `completion.el`.

It also accepts a string path relative to `emacs-config-dir`, which allows
subdirectories:

- `(emacs-config-load-module "completions/minibuffer-vertico" "...")` loads
  `completions/minibuffer-vertico.el`.

## Platform / Frame-Type Specific Behavior

TTY vs GUI:

- Clipboard helpers are conditional:
  - macOS terminal Emacs uses `mac-clipboard.el` (local module wrapping `pbcopy`) to sync clipboard writes.
  - Linux terminal Emacs uses `xclip` package.
- `git-gutter-config.el` loads a local patched `git-gutter.el` and runs in both TTY and GUI frames.
- Mouse wheel support in TTY is enabled via built-in `mouse` / `xterm-mouse-mode`.

macOS / Linux:

- Theme auto-detection (`zac-theme-autodetection.el`) reads a state file written
  by an external tool and uses file notification APIs when available.
- `mac-pseudo-daemon-config.el` (macOS only): keeps a hidden GUI frame alive so
  the Dock icon and menu bar stay functional when no visible frame exists.

## External Dependencies (Non-ELisp)

These modules expect external programs on `PATH`:

- Python LSP (`lsp-python-config.el`):
  - `basedpyright` (configured via `lsp-pyright-langserver-command`)

- JS/TS LSP (`lsp-web-config.el`):
  - `typescript-language-server`
  - `tsserver` (typically from `typescript` npm package)

- JSON LSP (`lsp-json-config.el`):
  - `vscode-json-language-server` (from `vscode-langservers-extracted` npm package)

- LTEX+ (`lsp-ltex-plus.el`):
  - `ltex-ls-plus` (Java-based server)

- Swift LSP (`lsp-swift-config.el`):
  - `sourcekit-lsp` (ships with the Swift toolchain; on macOS located via `xcrun`)

- Rust LSP (`lsp-rust-config.el`):
  - `rust-analyzer` (via `rustup component add rust-analyzer`)

- Kotlin LSP (`lsp-kotlin-config.el`):
  - `kotlin-lsp` (via `brew install JetBrains/utils/kotlin-lsp`) — JetBrains' official server; required for projects targeting Kotlin 2.2+. The only Kotlin server used; the fwcd `kotlin-language-server` client is disabled in `lsp-kotlin-config.el`, so there is no fallback.

- emacs-jupyter (`jupyter-config.el`): Requires a reachable Jupyter Server (local or remote via SSH tunnel). The `zmq` dynamic module is automatically downloaded from upstream releases on first use to bypass build issues.

If any of these are missing, Emacs may still start but language features will
not work; the intent is graceful degradation.

## Theme Auto-Detection

`zac-theme-autodetection.el` integrates with:

- `zsh-appearance-control` (external)

It watches an `appearance` file that contains:

- `"1"` => dark
- `"0"` => light

Paths:

- `$ZAC_CACHE_DIR/appearance` if `ZAC_CACHE_DIR` is set
- else `$XDG_CACHE_HOME/zac/appearance`
- else `~/.cache/zac/appearance`

Current theme setup (via `themes-config.el`):

- `doom-themes` is installed (bold and italic on, `doom-themes-org-config`).
- Theme selection: `doom-opera-light` (light) / `doom-challenger-deep` (dark), set via
  `zac-load-theme-callback` in `themes-config.el`.
- The line-number, fringe and git-gutter colors are the theme's own;
  `theme-harmonize-line-number-bg` and `theme-harmonize-git-gutter-colors` are commented out.
- The 16 ANSI colors are overridden with Catppuccin Latte / Frappe
  (`theme-harmonize-ansi-color-palette`), so terminal buffers match WezTerm.

Design choice:

- `zac-theme-autodetection.el` is a generic module: no color or theme choices live inside it.
- Theme selection (`zac-load-theme-callback`) is set in the `:init` block of `use-package zac-theme-autodetection` in `themes-config.el`, so it is always set before the package activates.
- Line-number colors, when overridden at all, are set via `theme-harmonize-line-number-bg` in `themes-config.el`.
- `theme-harmonize-theme` fires automatically via `enable-theme-functions` inside `load-theme`,
  spreading the line-number background to the margin, fringe, header line, flycheck and
  git-gutter faces without an explicit call.

## LTEX+ Module Notes

`lsp-ltex-plus.el` provides a streamlined `lsp-mode` client with these key characteristics:

- **Add-on Design**: Registered with `:add-on? t` and `:priority -1` to run alongside primary servers (e.g., `texlab`).
- **Proactive Configuration**: Pushes the full `ltex.*` settings namespace on server initialization and after any dictionary updates, ensuring the server is always in sync with Emacs variables.
- **Kind-First Routing**: Relies on the kind-first JSON-RPC dispatch in `lsp-mode` (merged upstream) to handle bi-directional traffic — like `workspace/configuration` requests — without deadlocks.
- **Simplified Actions**: Uses standard `lsp-mode` `:action-handlers` for `_ltex.*` commands, bypassing complex manual dispatch logic.

### Dictionary and Action Invariants

- **No diagnostics guard**: Do NOT add a guard like `(when (seq-empty-p diagnostics) ...)` to code actions. LTEX+ generates actions from its own cache; diagnostics may be transiently empty while the server re-checks the document.
- **Persistence**: Words added via code actions are persisted to `lsp-ltex-plus-dictionary-file` in a plist format compatible with the original `lsp-ltex-plus` package.

## Common Tasks

Add a new optional module:

1. Create `my-feature.el` following the module pattern.
2. In `init.el`, add:

   ```elisp
   (emacs-config-load-module
    'my-feature
    "Could not load my-feature.el; <feature> is disabled.")
   ```

3. Prefer to keep the module self-contained with its `use-package` declarations.

Add a new package:

- Use `use-package` in the relevant module.
- Avoid adding packages directly in `init.el` unless it is truly core.

Move configuration from `init.el` into a module:

- Keep `init.el` as a readable table-of-contents.
- Put the logic behind an `emacs-config-load-module` call.

## Validation / Smoke Tests

The most useful checks after changes:

- Interactive startup with debug:
  - `emacs --debug-init`

- Batch load (useful for CI-like smoke checks):
  - `emacs --batch --quick -l init.el --eval "(message \"init loaded\")"`

Notes:

- First-time runs may download packages via straight.
- Some features only activate in terminal frames or in specific major modes.

## Agent Rules (How to Work in This Repo)

When acting as an automated agent editing this configuration:

- Preserve the symlink-aware loading design. Do not introduce hard-coded
  absolute paths outside of `emacs-config-dir` unless there is a strong reason.
- Keep `init.el` compact. Prefer adding/changing local modules.
- Avoid editing `custom.el` unless the user explicitly asks.
- Prefer graceful degradation: optional modules should fail with warnings, not
  break startup.
- Keep Elisp style consistent:
  - `lexical-binding: t`
  - minimal, purposeful comments
  - `provide` at the end of each module
