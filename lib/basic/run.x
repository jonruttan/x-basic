; # x-basic -- BASIC on x-lang
;
; ## lib/basic/run.x -- the entry
;
; @description Microsoft's BASICs and the others: `x -l basic` is a prompt
;   where a numbered line is stored and any other line runs at once.
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; This file contains no path literals.  x.sh boots the dialect bundle.xon
; declares, arms this bundle's lib/ with import-path!, imports this module
; and calls its main, and appends the launcher when no -f was given.
;
; Importing this module sets BASIC up and starts nothing: the lang is
; registered.  main reads the command line and starts the prompt.

(module basic/run)
(import x/type/list)
(import x/type/str)
(import basic/version basic-version)
(import basic/cli basic-cli)
(import basic/repl basic-leads? basic-repl-register! basic-repl-start! basic-repl-settings!)

; The command line: what follows the "--" after the launcher's own options.
; x-os's launcher passes the engine's own flags ahead of them, with no "--"
; between; they are left out.
(def %basic-engine-flag?
  (fn (_ a) (List any? (fn (_ f) (str=? a f)) (list "--batch" "--quiet" "--no-color"))))
(def %basic-args
  (fn (self l) (if (and (not (null? l)) (%basic-engine-flag? (first l))) (self (rest l)) l)))

; Whether the run was given a file, so no prompt follows: the launcher sets
; %batch? to nil before main when there is none.  Nothing in the bundle
; defines it, and the linter is told so.
; lint-known: %batch?
(def %basic-file? (fn (_) (guard (_ #f) (not (null? %batch?)))))

(basic-repl-register!)

(when (basic-leads?)
  (set! %lang-name "BASIC")
  (set! %lang-version basic-version))

; Each run, when this lang leads it: the command line read, help and the
; version printed and the run ended, as it is with status 2 for an option
; it does not take; else the settings it asks made the session's, and the
; prompt this lang's, its machine started only when a prompt follows (a
; run given a file makes its own).  This is main's and not the import's
; because a state image holds what importing did, the command line of the
; run that wrote it.
(def main
  (fn (_)
    (when (basic-leads?)
      (let ((got (basic-cli (%basic-args (rest (Sys args (lit program)))) (fn (_ k) (Sys getenv k)))))
        (match
          ((eq? (first got) (lit run))
            (do (basic-repl-settings! (rest got))
                (basic-repl-register!)
                (Lang use! "basic")
                (unless (%basic-file?) (basic-repl-start!))))
          ((eq? (first got) (lit error)) (do (Sys fd-write 2 (rest got)) (Sys exit 2)))
          (#t (do (Sys fd-write 1 (rest got)) (Sys exit 0))))))
    ()))

(provide basic/run main)
