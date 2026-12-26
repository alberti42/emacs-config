;;; syntaxes/re-builder.el --- RE Builder display settings -*- lexical-binding: t; -*-

(defvar emacs-config-syntaxes-enable-re-builder t
  "Whether to enable RE Builder settings from syntaxes/re-builder.el.")

(when emacs-config-syntaxes-enable-re-builder
  ;; `reb-mode' serves the `read' and `string' syntaxes, `reb-lisp-mode' the
  ;; `rx' syntax.
  (dolist (hook '(reb-mode-hook reb-lisp-mode-hook))
    (add-hook hook
              (lambda ()
                (display-line-numbers-mode -1)))))

(provide 'syntaxes-re-builder)

;;; syntaxes/re-builder.el ends here
