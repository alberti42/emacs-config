;;; hi-lock-config.el --- Highlight colors for hi-lock -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; Faces for the hi-lock commands (`M-s h .', `M-s h r', ...).  Each face has
;; one background for light themes, with black text, and one for dark themes,
;; with white text.  The foreground is set because some font-lock colors are
;; hard to read on these backgrounds; bold and italic are kept.  Emacs
;; picks between them from the frame's `background-mode', so existing
;; highlights change color when the theme switches.
;;
;; `M-s h .' takes the next unused face of the list without asking;
;; `C-u M-s h .' asks for the face, and the prompt lists only these faces.

;;; Code:

(require 'cl-lib)

(defgroup hi-lock-config nil
  "Highlight faces for hi-lock."
  :group 'hi-lock)

(defconst hi-lock-config-colors
  ;; NAME     LIGHT     DARK
  '((yellow "#FFE58A" "#5C4A00")
    (green  "#BFEBB5" "#1F5132")
    (blue   "#B9DCFF" "#1D4A7A")
    (pink   "#FFC4DD" "#6E2450")
    (orange "#FFD0A1" "#6B3A12")
    (purple "#DCCBFF" "#4E3596")
    (cyan   "#ADEBE6" "#0F5257"))
  "Highlight colors as (NAME LIGHT-BACKGROUND DARK-BACKGROUND).
Each entry defines the face `my-hi-NAME'.  hi-lock uses them in this order.")

(pcase-dolist (`(,name ,light ,dark) hi-lock-config-colors)
  (custom-declare-face
   (intern (format "my-hi-%s" name))
   `((((background light)) :background ,light :foreground "black")
     (((background dark)) :background ,dark :foreground "white"))
   (format "Highlight with a %s background." name)
   :group 'hi-lock-config))

(with-eval-after-load 'hi-lock
  (setq hi-lock-face-defaults
        (mapcar (lambda (color) (format "my-hi-%s" (car color)))
                hi-lock-config-colors)))

;; `read-face-name' completes over every face Emacs knows and uses its DEFAULT
;; argument only for the default value and `M-n'.  Inside hi-lock, complete over
;; the faces defined above instead.
(defun hi-lock-config--read-face-name (prompt &optional default _multiple)
  "Read one of the `hi-lock-config-colors' faces with PROMPT.
The default is the first face of the list DEFAULT that is among them."
  (let* ((names (mapcar (lambda (color) (format "my-hi-%s" (car color)))
                        hi-lock-config-colors))
         (default (or (seq-find (lambda (name) (member name names))
                                (ensure-list default))
                      (car names))))
    (intern
     (completing-read (format-prompt prompt default)
                      (completion-table-with-metadata
                       names '((category . face)
                               (display-sort-function . identity)))
                      nil t nil 'face-name-history default))))

(defun hi-lock-config--limit-faces (orig &rest args)
  "Call ORIG with ARGS, prompting only for `hi-lock-config-colors' faces."
  (cl-letf (((symbol-function 'read-face-name)
             #'hi-lock-config--read-face-name))
    (apply orig args)))

(advice-add 'hi-lock-read-face-name :around #'hi-lock-config--limit-faces)

(provide 'hi-lock-config)
;;; hi-lock-config.el ends here
