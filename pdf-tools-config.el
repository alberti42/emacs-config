;;; pdf-tools-config.el --- In-Emacs PDF viewer (pdf-tools) -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; pdf-tools renders PDFs as images via a C helper (`epdfinfo', built
;; against poppler) and replaces DocView for `.pdf' files.  This module
;; uses `pdf-loader-install', so pdf-tools loads on the first PDF open
;; rather than at startup.  If `epdfinfo' is missing or older than the
;; Lisp files expect, `pdf-tools-install' offers to download the program
;; of the fork's release or to build it.
;;
;; On the fork's `master' branch `pdf-view-mode' scrolls continuously
;; across pages; `M-x pdf-view-single-page-mode' shows one page at a time
;; instead.  `pdf-view-roll-minor-mode' is obsolete there and only warns.
;;
;; External dependencies, only to build `epdfinfo' instead of downloading it:
;;   - poppler, automake, autoconf, pkg-config
;;   - on macOS: `brew install poppler automake'

;;; Code:

(use-package pdf-tools
  ;; Pinned to the fork.  `master' carries the fixes sent upstream as pull
  ;; requests, rendering without waiting for the server, continuous
  ;; scrolling as the default and `pdf-view-single-page-mode'.  straight
  ;; builds whatever branch the `:local-repo' checkout is on, not
  ;; `:branch', so that checkout must stay on `master'.
  ;; `:files' mirrors the MELPA recipe -- without it the `build/' tree that
  ;; `pdf-tools-install' compiles `epdfinfo' from, when it builds rather
  ;; than downloads, is missing.
  :straight (pdf-tools
             :type git
             :host github
             :repo "alberti42/pdf-tools"
             :branch "master"
             :local-repo "~/Programming/Others/pdf-tools"
             :files (:defaults "README" ("build" "Makefile") ("build" "server")))
  :init
  ;; The default location of `epdfinfo' is the build directory, which a
  ;; rebuild reconstructs from `:files', deleting the program.  In the
  ;; cache directory it survives rebuilds; `pdf-tools-install' downloads or
  ;; builds it into the directory this names, which the build requires to
  ;; exist.
  (setq pdf-info-epdfinfo-program
        (emacs-config-cache-file "pdf-tools/epdfinfo"))
  (setq pdf-annot-preview-delay 0.0)
  (setq pdf-annot-edit-contents-major-mode 'markdown-ts-mode)
  (make-directory (file-name-directory pdf-info-epdfinfo-program) t)
  ;; `pdf-loader-install' is autoloaded: it runs at startup, before pdf-tools
  ;; is loaded, and puts entries in `auto-mode-alist' and `magic-mode-alist'
  ;; that load pdf-tools when the first PDF is visited.
  (pdf-loader-install)
  ;; The horizontal wheel is bound here because the global binding
  ;; (`scroll-config-horizontal') scrolls by columns, which an image buffer has
  ;; none of.  No minor mode binds it, so the major-mode map suffices.
  ;; `mwheel-scroll' routes it to `mwheel-scroll-left-function'
  ;; (`image-scroll-left' in an image buffer) when `mouse-wheel-tilt-scroll'
  ;; is on, and does nothing otherwise.
  ;; The vertical wheel and PageDown/PageUp need nothing here:
  ;; `pdf-roll-wheel-scroll' scrolls by the pixels a trackpad reports, and
  ;; PageDown/PageUp scroll `pdf-view-page-key-lines' lines.
  :bind (:map pdf-view-mode-map
              ([wheel-left]  . mwheel-scroll)
              ([wheel-right] . mwheel-scroll)))

;; New text annotations are yellow instead of the default red.  Only the
;; `text' entry changes; the other annotation types keep their defaults.
(with-eval-after-load 'pdf-annot
  (pdf-annot-preview-mode 1)
  (setf (alist-get 'color
                   (alist-get 'text pdf-annot-default-annotation-properties))
        "#ffff00"))

(provide 'pdf-tools-config)
;;; pdf-tools-config.el ends here
