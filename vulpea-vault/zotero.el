;;; zotero.el --- Follow zotero: and zinc: links to Zinc -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; `zotero:' is the URL scheme Zotero.app registers with Launch Services;
;; `zotero://select/library/items/<KEY>' selects one item in the library, and
;; `zotero://open-pdf/library/items/<KEY>?page=N' opens an attachment.  Org has
;; no such link type, so `org-element' files every `zotero://…' link as
;; `fuzzy' — an internal search target — and following one fails.
;;
;; `zinc:' is the URL scheme of Zinc.app, a Zotero-compatible reference
;; manager.  Zinc understands only these forms:
;;
;;   zinc://select/<ITEM>
;;   zinc://open-file/<ITEM>     optionally with ?page=<N>, ?annotation=<KEY>,
;;                               or both, in any order
;;
;;   <ITEM> is one of:
;;     library/items/<KEY>
;;     groups/<NUMBER>/items/<KEY>
;;     items/<KEY>               short for library/items/<KEY>
;;
;;   @<CITEKEY> can stand in place of <KEY> in all three.
;;
;;   zinc://select/library/collections/<KEY>                shows a collection
;;   zinc://select/library/collections/<KEY>/items/<KEY>    selects the item in
;;                                                          this collection
;;   zinc://open-file/library/collections/<KEY>/items/<KEY> opens the item's file
;;   zinc://select/library/searches/<KEY>                   shows a saved search
;;
;;   each also with groups/<NUMBER>/ in place of library/, or without
;;   library/.  As above, @<CITEKEY> can stand in place of the item's key, and
;;   open-file accepts ?page= and ?annotation=.
;;
;; What each part means:
;;
;; - `open-file' is Zinc's own name, for PDFs, snapshots and all other files.
;;   `open-pdf' is Zotero's name for the same action.  Zinc accepts it only so
;;   that Zotero's links keep working.
;; - <KEY> after open-file is the key of a paper or of one file.  With the key
;;   of a paper, Zinc opens the paper's main file.
;; - `annotation' is the key of a highlight.  Zinc goes to it and ignores the
;;   page.  If the highlight is gone, Zinc uses the page.
;;
;; They are Zotero's links with another scheme, and the keys are the same in
;; both apps; those with citation keys come from Zotero's Better BibTeX
;; extension.  Org has no `zinc' link type either.
;;
;; Registering the two types hands the URL to the OS, which routes it to
;; Zinc.  A `zinc:' link is opened unchanged.  A `zotero:' link is opened with
;; the scheme `zinc:'; Zotero is not used.  Zotero's old links look like
;; `zotero://select/items/0_<KEY>', where 0 means the user's own library, and
;; the `0_' is removed from them.  Zinc reports a link it does not understand
;; (an open-pdf link to a collection without an item, open-pdf links with
;; other parameters such as `cfi' or `sel').  A `zotero:' link to a saved
;; search does not work either: saved searches are not synced, so Zinc does
;; not know Zotero's keys for them.
;;
;; The links in the notes are not rewritten.

;;; Code:

(require 'ol)

(defun vulpea-vault-zotero--url (path)
  "Return the `zinc:' URL that opens the `zotero:' link PATH.
PATH is the part after \"zotero:\".  Only the scheme changes, except
in Zotero's old form `//select/items/0_<KEY>', where the `0_' is
removed too."
  (concat "zinc:"
          (replace-regexp-in-string "\\`//select/items/\\(0_\\)" "" path
                                    t t 1)))

(defun vulpea-vault-zotero-open (path _arg)
  "Hand a `zotero:' link to the OS as a `zinc:' link, which it routes to Zinc.
PATH is the part after \"zotero:\"; `vulpea-vault-zotero--url' builds
the URL from it."
  (browse-url (vulpea-vault-zotero--url path)))

(defun vulpea-vault-zinc-open (path _arg)
  "Hand a `zinc:' link to the OS, which routes it to Zinc.
PATH is the part after \"zinc:\", so the full URL is reassembled first,
as in `zinc://open-file/library/items/<KEY>?page=3'."
  (browse-url (concat "zinc:" path)))

(org-link-set-parameters "zotero" :follow #'vulpea-vault-zotero-open)
(org-link-set-parameters "zinc" :follow #'vulpea-vault-zinc-open)

(provide 'vulpea-vault-zotero)
;;; zotero.el ends here
