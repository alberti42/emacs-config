;;; bibdesk.el --- Follow x-bdsk: links to Zinc -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; `x-bdsk:' is a URL scheme BibDesk.app registers with Launch Services
;; ("BibDesk publication URL"), used to address one publication in the library.
;; Org has no such link type, so `org-element' files every `x-bdsk://…' link as
;; `fuzzy' — an internal search target — and following one fails.  The notes
;; migrated from the Obsidian vault contain several hundred of them.
;;
;; The part after `x-bdsk://' is the publication's citation key, and Zinc.app
;; understands `zinc://select/items/@<CITEKEY>' and
;; `zinc://open-file/items/@<CITEKEY>?page=<N>' (see zotero.el).  So following
;; an `x-bdsk:' link opens one of these `zinc:' links: with `page=N' in the
;; link, Zinc opens the main file of the item with this citation key at that
;; page, and without it Zinc selects the item.  BibDesk is not used.  The links
;; in the notes are not rewritten.
;;
;; The links also carry query parameters that are not BibDesk's: `doc=N' chose
;; which of a publication's attached files to open, and `page', `rect',
;; `color', `selection' and `annotation' came from PDF++ and located a passage
;; inside it.  The `zinc:' link
;; takes only `page' from them, so the other fields are inert: Zinc opens the
;; item's main file also when `doc' names another one.  They are kept in
;; the link rather than discarded, so a richer `:follow' (resolve the citekey in
;; the .bib, open its Nth file in Skim at that page) can be added later without
;; the information having been thrown away.

;;; Code:

(require 'ol)

(defun vulpea-vault-bibdesk--url (path)
  "Return the `zinc:' URL that opens the `x-bdsk:' link PATH.
PATH is the part after \"x-bdsk:\".  The URL is
`zinc://open-file/items/@<CITEKEY>?page=<N>' when PATH has the query
parameter `page=<N>', and `zinc://select/items/@<CITEKEY>' when it
has not.  <CITEKEY> is PATH without the leading slashes and without
the query parameters, percent-encoded as in PATH."
  (string-match "\\`//\\([^/?#]*\\)" path)
  (let ((citekey (match-string 1 path)))
    (if (string-match "[?&]page=\\([0-9]+\\)\\(?:&\\|\\'\\)" path)
        (format "zinc://open-file/items/@%s?page=%s"
                citekey (match-string 1 path))
      (concat "zinc://select/items/@" citekey))))

(defun vulpea-vault-bibdesk-open (path _arg)
  "Hand an `x-bdsk:' link to the OS as a `zinc:' link, which it routes to Zinc.
PATH is the part after \"x-bdsk:\"; `vulpea-vault-bibdesk--url' builds
the URL from it."
  (browse-url (vulpea-vault-bibdesk--url path)))

(org-link-set-parameters "x-bdsk" :follow #'vulpea-vault-bibdesk-open)

(provide 'vulpea-vault-bibdesk)
;;; bibdesk.el ends here
