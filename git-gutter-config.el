;;; git-gutter-config.el --- Git gutter in Emacs -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; This module enables a "source control gutter" for terminal Emacs.
;;
;; Notes on UI constraints:
;; - In GUI Emacs, packages can draw indicators in the fringe (a bitmap area
;;   outside the text). Terminal frames have no fringe; indicators must be
;;   rendered as ordinary characters.
;; - The goal here is a clean, low-noise Git gutter: one thin glyph, colored by
;;   face, with stable layout (reserve the column in Git buffers).
;;
;; `git-gutter` is used instead of fringe-only variants like git-gutter-fringe.

;;; Code:

(use-package git-gutter
  :straight (git-gutter
             :host github
             :repo "alberti42/fork-git-gutter"
             :local-repo "~/Programming/Others/git-gutter"
             :branch "master"
             :files ("git-gutter.el"))
  ;; git-gutter does not define `git-gutter-mode-map' (its `define-minor-mode'
  ;; form has no :keymap argument), so we bind globally.  The commands are
  ;; well-namespaced and no-op when there are no hunks.
  :bind (("C-c v P" . git-gutter:popup-hunk)
         ("C-c v r" . git-gutter:reveal-hunk) ; manually reveal a hunk
         ("C-c v R" . git-gutter-reveal-mode) ; toggle automatic reveal mode
         ("C-c v i" . git-gutter:pin-hunk)
         ("C-c v I" . git-gutter:unpin-hunk)
         ("C-c v n" . git-gutter:next-hunk)
         ("C-c v p" . git-gutter:previous-hunk)
         ("C-c v s" . git-gutter:stage-hunk)
         ("C-c v K" . git-gutter:revert-hunk) ; kill the hunk
         ("C-c v SPC" . git-gutter:mark-hunk) ; select the hunk as the region
         ("C-c v g" . git-gutter)) ; update the signs now
  ;; `:bind' implies `:defer t', which would delay `global-git-gutter-mode'
  ;; until the first `C-c v ...' call.  Force eager load so the gutter shows
  ;; up immediately in all buffers.
  :demand t
  :config
  ;; Live-ish updates (idle timer).
  (setq git-gutter:update-interval 0.25)

  ;; `C-c v a' (`git-gutter-reveal-mode') shows the hunk at point at once.
  (setq git-gutter:reveal-delay 0)

  ;; One glyph, colored by face.  Appearance is handled by theme-harmonize.
  (setq git-gutter:modified-sign "▐")
  (setq git-gutter:added-sign "▐")
  (setq git-gutter:deleted-sign "▐")
  (setq git-gutter:visual-line t)

  ;; Use exactly 1 column for git-gutter indicators.
  (setq git-gutter:window-width 1)
  ;; Separator sign following the change sign; it is appended, but will be
  ;; clipped unless window-width >= 2; thus it is effectively only displayed if
  ;; we reserved a larger window-width than 1; it can be used to separate the
  ;; change signs from the rest.
  (setq git-gutter:separator-sign nil)
  ;; Determines whether to show the separator-sign and the unchanged-sign for
  ;; buffers with no modifications yet (no 'diffinfos).
  (setq git-gutter:always-show-separator nil)
  (setq git-gutter:unchanged-sign nil)
  
  (global-git-gutter-mode 1)

  ;; Show the hunk popup in a window below the source window, as `C-x 2'
  ;; would split it.  While the window is shown, the popup buffer shows the
  ;; hunk at point; a second `C-c v P' reuses the window.
  (add-to-list 'display-buffer-alist
               '("\\*git-gutter:diff\\*"
                 (display-buffer-reuse-window display-buffer-below-selected)
                 (window-height . 0.3)))

  ;; Keep gutter in sync after Magit refreshes.
  (with-eval-after-load 'magit
    (add-hook 'magit-post-refresh-hook #'git-gutter:update-all-windows)))


(provide 'git-gutter-config)

;;; git-gutter-config.el ends here
