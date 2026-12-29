;;; vulpea-config.el --- Note database over the org notes (vulpea) -*- lexical-binding: t; -*-

;;; Commentary:
;;
;; vulpea v2 is a database layer over org notes: it indexes every org node
;; that carries an `:ID:' and answers queries about them without blocking.  It
;; is standalone as of v2 — no org-roam involved.
;;
;; This file is the *configuration*: which packages to install, which vault to
;; resume, which keys to bind, and the one thing true only of this machine (how
;; the vaults' rollups reach gitlab.mpcdf.mpg.de and github.com).  Everything else — what a
;; vault is, what it may declare, what follows from opening one — is in
;; vulpea-vault/, written as a package that happens not to be published:
;; nothing in there names a machine or a directory, and it would work for
;; anyone's vault.
;;
;; `org-id' itself is not configured here at all: where `org-id-locations-file'
;; lives is an org-wide, per-machine choice and belongs with the rest of it in
;; `org-config.el'.  Keeping it in step with vulpea's database is vulpea's own
;; business: it registers what it indexes and drops what it forgets.
;;
;; The seam is worth keeping, and there is a one-line test for anything added
;; later: WOULD THIS BE WRONG ON ANOTHER MACHINE OR FOR ANOTHER VAULT?  Then
;; it stays here; otherwise it belongs in vulpea-vault/.
;;
;; The modules, in the order they are loaded:
;;
;;   scheme        what a vault may declare in its `.dir-locals.el'
;;   core          which vault is in use, and the settings derived from it
;;   modified-stamp, select, directories, tags, create   note-level behaviour
;;   attachments   the ID-keyed store, and cross-note `attachment:' links
;;   orphans       the dangling-link / unreferenced-file report
;;   bibdesk, zotero, pdffile, message        the vault's own link types
;;   switch, semantic, git    changing vaults, searching them, backing up
;;
;; `scheme' and `core' are loaded before the `use-package' forms rather than
;; with the rest: a `safe-local-variable' predicate must exist before any
;; `.dir-locals.el' naming it is read, and resuming the last vault reads one.

;;; Code:

;; This configuration is a database layer over *org* notes, so org is a hard
;; dependency, not an optional one.  Requiring it here — rather than leaning on
;; a submodule to pull it in transitively — makes the `:after org' + `:demand
;; t' on the `use-package vulpea' form below fire deterministically as that
;; form is reached, so the vault commands defined in vulpea-vault/ have
;; vulpea's (non-autoloaded) query API available even on a fresh Emacs where no
;; org file has been opened yet.
(require 'org)

(emacs-config-load-module
 "vulpea-vault/scheme"
 "Could not load vulpea-vault/scheme.el; vaults cannot be recognised as such.")

(emacs-config-load-module
 "vulpea-vault/core"
 "Could not load vulpea-vault/core.el; no vault can be opened.")

;; Resume the vault opened last.  No directory is named here, or anywhere in
;; this repository: a vault becomes known by being opened, `vulpea-vault-history'
;; (savehist) remembers it, and "no vault open" is an ordinary state.
;;
;; Before the `use-package' forms below, so their `:init' blocks and every
;; module loaded from here see the vault already in place.  Setting a defcustom
;; a package has not defined yet is what those blocks were doing anyway:
;; `defcustom' keeps a value that is already bound.
(vulpea-vault-resume)

(use-package vulpea
  :straight t
  ;; :straight (vulpea
  ;;            :type git
  ;;            :host github
  ;;            :local-repo "/Users/andrea/Programming/Others/fork-vulpea"
  ;;            :branch "fix/org-id-when-deleting-notes"
  ;;            :repo "d12frosted/vulpea")
  :after org
  ;; Load eagerly (org is required at the top of this file, so this fires as the
  ;; form is reached) rather than deferring to the first `:bind' command.  The
  ;; vault commands defined in vulpea-vault/ (e.g. `vulpea-vault-orphans')
  ;; call the query API in `vulpea-db-query.el' directly, and those functions are NOT autoloaded (the
  ;; build emits only `register-definition-prefixes').  A lazy vulpea would
  ;; leave them void until a `:bind' command happened to load the package.
  ;; `require'-ing vulpea pulls in `vulpea-db-query' transitively (through
  ;; `vulpea-buffer'), so demanding it here makes the whole query API present.
  :demand t
  :bind (("C-c n f" . vulpea-find)
         ("C-c n i" . vulpea-insert)
         ("C-c n v" . vulpea-vault-switch)
         ("C-c n b" . vulpea-find-backlink)
         ("C-c n o" . vulpea-vault-orphans))
  :init
  ;; `vulpea-db-sync-directories' and `vulpea-db-location' are set by
  ;; `vulpea-vault-apply', which follows the vault.  Note their exact names:
  ;; `vulpea-directory' and `vulpea-db-file' are NOT vulpea variables — the
  ;; first survives only in a commented example in vulpea.el's header, the
  ;; second never existed.  Setting those does nothing but create globals,
  ;; leaving vulpea on its defaults: the database in `user-emacs-directory'
  ;; and the watch list at `org-directory' (~/org), wider than any one vault.
  (setq ;; Parse in one reused buffer without re-running `org-mode' per file.
   ;; The default `temp-buffer' re-runs it WITH hooks, so a full scan fires
   ;; `org-mode-hook' once per note — here that means `org-appear-mode',
   ;; the latex-to-svg setup, and lsp-ltex-plus trying to attach to a
   ;; buffer that is not visiting a file, 1000 times over.
   ;;
   ;; Safe for these notes: vulpea reads `#+filetags:' from the parsed
   ;; syntax tree rather than from `org-file-tags' (which mode init would
   ;; set), no note uses per-file `#+TODO:', `#+PROPERTY:', `#+TAGS:',
   ;; `#+SETUPFILE:' or `:DIR:', and every note indexed belongs to the active
   ;; vault, whose store is the global value of `org-attach-id-dir'.
   vulpea-db-parse-method 'single-temp-buffer

   ;; Silence the routine "Vulpea: Syncing N files... / Sync complete"
   ;; echoes, which autosync fires on every save.  Only these status
   ;; reports go through `vulpea-db-sync--message'; errors and warnings
   ;; call `message' directly and are unaffected.
   vulpea-db-sync-verbose nil)
  :config
  ;; Watch the tree and index in the background.  Guarded twice over, so both
  ;; "no vault opened yet" and "a vault whose tree is not there" degrade to
  ;; "vulpea installed but idle" rather than erroring at startup.
  ;; `vulpea-vault-switch' starts the watcher when a vault is opened later.
  (cond
   ((null vulpea-vault-directory)
    (message "vulpea: no vault open; M-x vulpea-vault-switch opens one"))
   ((file-directory-p vulpea-vault-directory)
    (vulpea-db-autosync-mode +1))
   (t
    (message "vulpea: %s does not exist yet; autosync not started"
             vulpea-vault-directory))))

(defun my/org-id-complete-from-vulpea (&optional _arg)
  "Return an `id:' link to a note of the active vault, chosen by title.
Replaces `org-id-complete' as the completion of `id:' in
`org-insert-link'.  `org-id-complete' offers every heading of every file
in `org-id-locations', which spans all vaults opened in this Emacs, and
visits each of those files to read its headings."
  (vulpea-vault-or-error)
  (concat "id:" (vulpea-note-id (vulpea-select "Note" :require-match t))))

(with-eval-after-load 'org-id
  (org-link-set-parameters "id" :complete #'my/org-id-complete-from-vulpea))

;; The rest of vulpea-vault/, one concern per file, loaded the way
;; `completion.el' loads completions/.  Order matters where a module
;; `require's a sibling: `attachments' before `orphans', `switch' before
;; `semantic'.
(emacs-config-load-module
 "vulpea-vault/modified-stamp"
 "Could not load vulpea-vault/modified-stamp.el; :MODIFIED: will not refresh on save.")

(emacs-config-load-module
 "vulpea-vault/select"
 "Could not load vulpea-vault/select.el; note selection will show no dates.")

(emacs-config-load-module
 "vulpea-vault/directories"
 "Could not load vulpea-vault/directories.el; the vault's folder roles are unavailable.")

(emacs-config-load-module
 "vulpea-vault/tags"
 "Could not load vulpea-vault/tags.el; the vault's tag groups will not be in effect.")

(emacs-config-load-module
 "vulpea-vault/create"
 "Could not load vulpea-vault/create.el; new notes will use vulpea's own defaults.")

(emacs-config-load-module
 "vulpea-vault/attachments"
 "Could not load vulpea-vault/attachments.el; attachment: links will not resolve.")

(emacs-config-load-module
 "vulpea-vault/orphans"
 "Could not load vulpea-vault/orphans.el; `vulpea-vault-orphans' is unavailable.")

(emacs-config-load-module
 "vulpea-vault/bibdesk"
 "Could not load vulpea-vault/bibdesk.el; x-bdsk: links will not open.")

(emacs-config-load-module
 "vulpea-vault/zotero"
 "Could not load vulpea-vault/zotero.el; zotero: and zinc: links will not open.")

(emacs-config-load-module
 "vulpea-vault/pdffile"
 "Could not load vulpea-vault/pdffile.el; pdffile: links will not open.")

(emacs-config-load-module
 "vulpea-vault/message"
 "Could not load vulpea-vault/message.el; message: links will not open.")

(emacs-config-load-module
 "vulpea-vault/switch"
 "Could not load vulpea-vault/switch.el; `vulpea-vault-switch' is unavailable.")

;; After switch.el, whose hooks it joins (and whose feature it requires).
(emacs-config-load-module
 "vulpea-vault/semantic"
 "Could not load vulpea-vault/semantic.el; org-semantic will not follow the vault.")

(emacs-config-load-module
 "vulpea-vault/git"
 "Could not load vulpea-vault/git.el; note saves will not be recorded in git.")

;; Nothing is configured for the rollup's push.  Both vaults' remotes are SSH
;; and both keys sit on disk, so the rollup — which runs with no SSH agent in
;; its environment, see etc/goodies/notes-git-rollup.sh — authenticates from
;; the key file and asks nobody anything.  `vulpea-vault-git-rollup-environment'
;; is there for a machine where that is not true.

(provide 'vulpea-config)
;;; vulpea-config.el ends here
