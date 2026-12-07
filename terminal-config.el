;;; terminal-config.el --- Terminal emulator configuration -*- lexical-binding: t; -*-

;;;; -- Generic settings -------------------------------------------------------

;; Use xterm-256color instead of default 8-color-based `eterm-color`
;; terminfo for better terminal UX
(setq term-term-name "xterm-256color")
(setq eshell-term-name "xterm-256color")

;; Initialize ESHELL to shell-file-name (which in turn is initialized to $SHELL)
(setenv "ESHELL" shell-file-name)

;; Close the window (and kill the buffer) when the terminal process exits
(with-eval-after-load 'term
  (advice-add 'term-handle-exit :after
              (lambda (&rest _) (quit-window t))))

;;;; -- Blocking editor from Emacs ---------------------------------------------

;; eb ("emacs blocking"): blocking "open in Emacs" for use as $EDITOR from ghostel.
;;
;; The `eb` script lives in etc/bin, a directory that is on PATH *only* inside a
;; ghostel shell: `ghostel-environment' below exports EMACS_GHOSTEL_BIN, and
;; .zshrc prepends it when INSIDE_EMACS=ghostel.  Since eb works nowhere else,
;; nothing else can reach it — the earlier ~/.local/bin symlink put it on every
;; shell's PATH, where every invocation was a hang waiting to happen.
;;
;; It emits ghostel's OSC 52;e escape to dispatch
;; `eb-open-file FILE SEMAPHORE ACK`, waits for ACK to confirm a ghostel handler
;; actually received it, then polls until SEMAPHORE exists.  The escape is
;; written blind to /dev/tty, so without ACK a tty with no ghostel on the other
;; end (backgrounded session, tmux, ssh) blocks forever.
;;
;; `eb-open-file` opens the file and binds C-c C-q to
;; `eb-done`, which saves and closes the buffer.  The shell is released by
;; `eb--release` (writes SEMAPHORE) — run from BOTH `eb-done` and a buffer-local
;; `kill-buffer-hook`, so killing the buffer (C-x k) instead of C-c C-q still
;; unblocks the caller rather than hanging it forever.  No Emacs server is
;; involved.  `eb-open-file` is whitelisted in `ghostel-eval-cmds` in the :config
;; of `use-package ghostel' below.  For a non-blocking "just open it", use
;; `ghostel_cmd find-file'.
;;
;; `eb-open-file` also records the buffer that triggered the edit (the terminal
;; the $EDITOR call came from, current when the OSC handler runs), and on release
;; re-points the windows showing the editing buffer back to it — so finishing
;; returns you to the triggering terminal instead of whatever `kill-buffer' would
;; otherwise surface via its default previous-buffer pick.  While the edit is in
;; flight the triggering buffer is a blocked, near-empty terminal, so it also
;; carries a display-only overlay banner (never touching the process buffer's
;; text) with a button back to the editing buffer; `eb--release' removes it.
(defvar-local eb--semaphore nil
  "Semaphore path used by `eb--release' to signal editing is complete.")

(defvar-local eb--origin-buffer nil
  "Buffer that triggered this `eb' edit; restored to the fore by `eb--release'.")

(defvar-local eb--banner-overlay nil
  "Overlay in the origin buffer showing the `eb' waiting banner.")

(defun eb--release ()
  "Signal the waiting shell (write the `eb' semaphore) if still pending.
Also restore `eb--origin-buffer' in any window showing the editing buffer, so
finishing returns to the triggering terminal.  Idempotent: safe to call from
both `eb-done' and `kill-buffer-hook'."
  (when eb--semaphore
    (write-region "" nil eb--semaphore nil 'no-message)
    (setq eb--semaphore nil))
  ;; Runs from `kill-buffer-hook' before `kill-buffer' reassigns the windows, so
  ;; re-pointing them here wins: `kill-buffer' then sees no window on the dying
  ;; buffer and leaves the origin in place.
  (when (buffer-live-p eb--origin-buffer)
    (with-current-buffer eb--origin-buffer
      (when (overlayp eb--banner-overlay)
        (delete-overlay eb--banner-overlay)
        (setq eb--banner-overlay nil)))
    (dolist (win (get-buffer-window-list (current-buffer) nil t))
      (set-window-buffer win eb--origin-buffer))
    (setq eb--origin-buffer nil)))

(defun eb--waiting-banner (composer)
  "Return the banner string shown in a blocked origin buffer.
The button switches to COMPOSER, the buffer being edited."
  (concat
   "\n"
   (propertize " Waiting for the editor to finish… " 'face 'warning)
   "\n "
   (buttonize (format "[ Switch to %s ]" (buffer-name composer))
              #'pop-to-buffer composer)
   "\n"))

(defun eb--add-banner (origin composer)
  "Overlay ORIGIN with a banner linking to COMPOSER while the edit blocks.
The overlay only affects display, never the buffer's text, so it is safe on a
live terminal buffer; `eb--release' deletes it when editing finishes."
  (when (buffer-live-p origin)
    (with-current-buffer origin
      (when (overlayp eb--banner-overlay)
        (delete-overlay eb--banner-overlay))
      (let ((ov (make-overlay (point-max) (point-max))))
        (overlay-put ov 'after-string (eb--waiting-banner composer))
        (setq eb--banner-overlay ov)))))

(defun eb-open-file (file semaphore &optional ack)
  "Open FILE as a blocking $EDITOR buffer; SEMAPHORE unblocks the waiting shell.
C-c C-q saves and finishes; killing the buffer also unblocks the shell.

ACK, when given, is written immediately: it is the caller's proof that a ghostel
OSC handler is listening on its tty, so that `eb' can fail fast instead of
polling forever when the escape reaches a PTY nobody is reading (a backgrounded
session, tmux, ssh).  It answers \"was I heard?\", never \"is the buffer ready?\",
hence it is written before anything that can fail or prompt."
  (when ack
    (write-region "" nil ack nil 'no-message))
  ;; With the ack written the caller is committed to waiting for SEMAPHORE, so a
  ;; failure anywhere below must release it or the shell hangs forever.
  (condition-case err
      (progn
        (let ((origin (current-buffer)))
          (find-file file)
          (setq eb--semaphore semaphore)
          (setq eb--origin-buffer origin)
          (eb--add-banner origin (current-buffer)))
        ;; A private, buffer-local keymap inheriting the major mode's map.  NOT
        ;; `local-set-key', which mutates the *shared* major-mode keymap (e.g.
        ;; `markdown-ts-mode-map') and would leak C-c C-q into every buffer of
        ;; that mode.
        (let ((map (make-sparse-keymap)))
          (set-keymap-parent map (current-local-map))
          (define-key map (kbd "C-c C-q") #'eb-done)
          (use-local-map map))
        ;; Safety net: any buffer death releases the shell, not just C-c C-q.
        (add-hook 'kill-buffer-hook #'eb--release nil t)
        (message "eb: edit, then C-c C-q (or kill the buffer) when done"))
    (error
     (write-region "" nil semaphore nil 'no-message)
     (signal (car err) (cdr err)))))

(defun eb-done ()
  "Finish editing (eb $EDITOR integration): save, then kill the buffer.
Killing runs `eb--release' via `kill-buffer-hook', unblocking the shell."
  (interactive)
  (when (and buffer-file-name (buffer-modified-p))
    (save-buffer))
  (kill-buffer))

;;;; -- Ghostel setup ----------------------------------------------------------

;; ghostel: fast terminal emulator backed by libghostty-vt (the Ghostty VT engine).
;; Adds Kitty keyboard protocol, mouse
;; passthrough, OSC 8 hyperlinks, 5 underline styles, and auto shell integration.
;; The native module is downloaded automatically on first use.
;; To open a new session use M-x ghostel.

(defvar my/ghostel-title-prefix-regexp "\\`[✳◐◓◑◒] +"
  "Regexp matching the status glyph Claude Code puts before its title.")

(defun my/ghostel-claude-running-p ()
  "Return non-nil when Claude Code is the foreground process of this terminal.
The process name of Claude Code is its version (e.g. \"2.1.332\"), so the
test reads the program in the process's command line instead."
  (when-let* ((pid (ghostel-foreground-pid))
              (args (alist-get 'args (process-attributes pid))))
    (equal (file-name-nondirectory (car (split-string args))) "claude")))

(defun my/ghostel-buffer-name-by-title (title &optional regexp)
  "Name the buffer *claude: TITLE* or *ghostel: TITLE*.
The prefix is `claude' while `my/ghostel-claude-running-p' is non-nil.
The match of REGEXP is removed from TITLE; REGEXP defaults to
`my/ghostel-title-prefix-regexp'.  Claude Code's glyph changes while it
works; removing it keeps the name stable for `consult-buffer'."
  (and title
       (format (if (my/ghostel-claude-running-p) "*claude: %s*" "*ghostel: %s*")
               (replace-regexp-in-string
                (or regexp my/ghostel-title-prefix-regexp) "" title))))

(defun my/ghostel-rename-on-foreground-change (buffer _pgid _comm)
  "Rename BUFFER when its foreground process changes.
`ghostel-buffer-name-function' runs only when the title changes, so
without this the prefix would follow Claude Code's start and exit late."
  (with-current-buffer buffer
    (ghostel-update-buffer-name)))

(defun my/ghostel-char-mode-catch-all (_binding)
  "Return `ghostel--send-event' when the key just typed belongs to the terminal.
Used as the :filter of the default binding in `ghostel-char-mode-map'.
A character event belongs to the terminal unless it carries the super or
hyper modifier: Cmd chords on macOS are the terminal emulator's own, as in
Ghostty.  Every other event (function keys, mouse events, the `mode-line'
and `menu-bar' prefixes, `select-window') returns nil, so Emacs looks it up
in the next keymap as if this binding did not exist."
  (let ((event last-input-event))
    (when (and (integerp event)
               (not (memq 'super (event-modifiers event)))
               (not (memq 'hyper (event-modifiers event))))
      #'ghostel--send-event)))

(use-package ghostel
  ;; Use ghostel's canonical MELPA recipe — do NOT hand-roll a :straight recipe
  ;; with a custom :files.  The MELPA recipe is `(:defaults "etc" "src"
  ;; "vendor" ...)', which ships the bundled `etc/' tree ghostel needs at
  ;; runtime: `etc/terminfo/' (else TERM falls back to xterm-256color) and
  ;; `etc/shell/' (the auto shell integration; without it ghostel never sets
  ;; ZDOTDIR, so `ghostel_cmd', directory tracking, and OSC 133 prompt
  ;; navigation silently no-op).  A hand-written :files that omits any of these
  ;; re-breaks them.  `straight-use-package-by-default' resolves this to the
  ;; recipe repositories (MELPA), so just `:straight t'.
  :straight t
  :commands (ghostel)
  ;; The project commands live in ghostel-project.el, which ships inside the
  ;; ghostel package; ghostel's autoloads already define them.
  :bind (:map project-prefix-map
              ("t" . ghostel-project)
              ("T" . ghostel-project-list-buffers))
  :init
  ;; Add both commands to the menu of `project-switch-project' (C-x p p).  In
  ;; :init, not :config: :config runs only once ghostel is loaded, so the menu
  ;; would lack them until the first terminal is opened.
  (with-eval-after-load 'project
    (add-to-list 'project-switch-commands '(ghostel-project "Ghostel") t)
    (add-to-list 'project-switch-commands '(ghostel-project-list-buffers "Ghostel buffers") t))
  :custom
  (ghostel-shell shell-file-name)
  (ghostel-term "xterm-ghostty")
  ;; Rename the buffer after the terminal title (OSC 0/2), so `consult-buffer'
  ;; finds a Claude Code session by its name.
  (ghostel-buffer-name-function #'my/ghostel-buffer-name-by-title)
  ;; Export the location of etc/bin, which holds `eb' (see the eb section above).
  ;; .zshrc checks for it: when INSIDE_EMACS is `ghostel' and EMACS_GHOSTEL_BIN
  ;; is not empty, it prepends the directory to PATH and sets EDITOR and VISUAL
  ;; to `eb'.  Only the directory is exported, never PATH itself: PATH is the
  ;; shell's to build, and a value copied here would go stale as soon as Emacs's
  ;; own PATH changed.
  (ghostel-environment
   (list (concat "EMACS_GHOSTEL_BIN=" (expand-file-name "etc/bin" emacs-config-dir))))
  :config
  ;; Full key passthrough for TUIs needing an exotic chord: `C-c M-d'
  ;; (ghostel-char-mode) captures *every* key — including C-c, C-b, C-g —
  ;; and forwards it to the terminal.  `M-RET' (or C-M-m / C-c C-j) is the
  ;; only way back to semi-char mode.
  ;;
  ;; ghostel's default input mode is the minor mode `ghostel-semi-char-mode',
  ;; and *its* keymap (`ghostel-semi-char-mode-map') shadows the major-mode map.
  ;; That minor-mode map is built at load time by
  ;; `ghostel--define-terminal-keys', which binds every C-<letter> not listed in
  ;; `ghostel-keymap-exceptions' to a lambda that forwards the ASCII control
  ;; code to the terminal.  `add-to-list' here is too late to affect the
  ;; already-built map, so we rebind C-b directly in both maps to the global
  ;; tmux-map prefix (windows-config.el) so C-b <arrow> etc. work.  The
  ;; add-to-list call is kept for any future rebuild of the map.
  (add-to-list 'ghostel-keymap-exceptions "C-b")
  (define-key ghostel-mode-map           (kbd "C-b") (lookup-key global-map (kbd "C-b")))
  (define-key ghostel-semi-char-mode-map (kbd "C-b") (lookup-key global-map (kbd "C-b")))
  ;; ghostel's char mode binds a fixed list of keys, and a character chord
  ;; missing from it (C-_, C-^, C-., C-0 …) runs its global Emacs command.
  ;; This default binding sends every such chord to the terminal instead; the
  ;; key encoder sends what a terminal would send for it, which for some
  ;; chords is nothing.
  (define-key ghostel-char-mode-map [t]
              '(menu-item "" nil :filter my/ghostel-char-mode-catch-all))
  (add-to-list 'ghostel-eval-cmds '("eb-open-file" eb-open-file))
  (add-hook 'ghostel-foreground-change-functions
            #'my/ghostel-rename-on-foreground-change))

(provide 'terminal-config)
;;; terminal-config.el ends here
