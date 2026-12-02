;;; lsp-kotlin-config.el --- Kotlin LSP configuration -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; Kotlin via `kotlin-ts-mode' + JetBrains' official Kotlin LSP (`kotlin-lsp').
;;
;; Requires `kotlin-lsp' on PATH:
;;   brew install JetBrains/utils/kotlin-lsp
;;
;; lsp-mode ships a built-in `kotlin-ls' client backed by fwcd's
;; `kotlin-language-server', whose latest release (1.3.13) bundles the Kotlin
;; 2.1.0 compiler and therefore rejects metadata from projects built with Kotlin
;; 2.2+ (INCOMPATIBLE_CLASS on stdlib, cascading UNRESOLVED_REFERENCE).  We
;; register a client that launches `kotlin-lsp --stdio' instead, and disable the
;; built-in `kotlin-ls' client outright so lsp-mode never falls back to fwcd.

;;; Code:

(use-package kotlin-ts-mode
  :mode ("\\.kts?\\'" . kotlin-ts-mode)
  :hook (kotlin-ts-mode . lsp-deferred))

(with-eval-after-load 'lsp-mode
  (add-to-list 'lsp-disabled-clients 'kotlin-ls))

(defun lsp-kotlin-config--import-log (_workspace params)
  "Append PARAMS of an `intellij/importLog' notification to a buffer.
kotlin-lsp sends the output of its Gradle/Maven project import this way.
The buffer is `*jetbrains-kotlin-lsp::import*'."
  (with-current-buffer (get-buffer-create "*jetbrains-kotlin-lsp::import*")
    (let ((inhibit-read-only t))
      (save-excursion
        (goto-char (point-max))
        (insert (if (stringp params) params (prin1-to-string params)))
        (unless (bolp) (insert "\n"))))))

(with-eval-after-load 'lsp-kotlin
  (lsp-register-client
   (make-lsp-client
    :new-connection (lsp-stdio-connection '("kotlin-lsp" "--stdio"))
    :major-modes '(kotlin-mode kotlin-ts-mode)
    :priority 0
    :server-id 'jetbrains-kotlin-lsp
    :notification-handlers
    (lsp-ht ("intellij/importLog" #'lsp-kotlin-config--import-log))
    :initialized-fn
    (lambda (workspace)
      (with-lsp-workspace workspace
        (lsp--set-configuration (lsp-configuration-section "kotlin")))))))

(provide 'lsp-kotlin-config)

;;; lsp-kotlin-config.el ends here
