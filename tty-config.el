;;; tty-config.el --- Settings for terminal frames -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; Settings for the terminal that Emacs itself is displayed in.  The terminal
;; emulators that run inside Emacs are configured in terminal-config.el.

;;; Code:

;; A new tty frame waits up to `xterm-query-timeout' for the terminal to answer
;; feature queries, and shows the previous buffer until then.  The terminal that
;; Claude Code embeds in fullscreen mode makes Emacs wait the full 2 seconds.
;; `~/.local/bin/claude' sets EMACS_TTY_NO_QUERY_WAIT for the emacsclient that
;; Claude Code starts; for those frames, handle the answers when they arrive
;; instead of waiting.
(defvar xterm-query-timeout)
(with-eval-after-load 'term/xterm
  (define-advice terminal-init-xterm (:around (fn &rest args) no-query-wait)
    "Do not wait for query answers if the client set EMACS_TTY_NO_QUERY_WAIT."
    (let ((xterm-query-timeout
           (and (not (getenv "EMACS_TTY_NO_QUERY_WAIT" (selected-frame)))
                xterm-query-timeout)))
      (apply fn args))))

(provide 'tty-config)
;;; tty-config.el ends here
