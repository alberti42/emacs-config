;;; syntaxes/info.el --- Info-mode display settings -*- lexical-binding: t; -*-

(defvar emacs-config-syntaxes-enable-Info t
  "Whether to enable Info-mode settings from syntaxes/Info.el.")

(when emacs-config-syntaxes-enable-Info
  (add-hook 'Info-mode-hook
            (lambda ()
              (display-line-numbers-mode -1))))

(provide 'syntaxes-Info)

;;; syntaxes/info.el ends here
