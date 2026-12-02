; # x-basic -- BASIC on x-lang
;
; ## lib/basic/cli.x -- the command line
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The options, declared once to the platform's Opts, which parses them and
; prints the help.  Each has an environment variable that does the same,
; and an option wins over its variable.  The dialects the help lists are
; the dialect modules' own names and titles.

(module basic/cli)
(import x/type/list)
(import x/type/str)
(import x/type/dict)
(import x/sys/opts)
(import x/core/doors int+ int- int< int=)
(import basic/version basic-version)
(import basic/m6502 m6502-dialect)
(import basic/gwbasic gwbasic-dialect)
(import basic/exec basic-tape-file)

; The dialects; a session runs the first when it names none
(def basic-dialects (list m6502-dialect gwbasic-dialect))

; The help's line for each dialect: its name, padded to the widest, and
; its title
(def %basic-dialect-rows
  (fn (_)
    (let ((width (List fold (fn (_ w d) (let ((n (Str8 length (d get (lit name))))) (if (int< w n) n w)))
                   0 basic-dialects)))
      (List map
        (fn (_ d)
          (let ((name (d get (lit name))))
            (Opts text (Str8 append "  " name (Str8 repeat (int- (int+ width 2) (Str8 length name)) " ")
                         (d get (lit title))))))
        basic-dialects))))

(def basic-options
  (Opts declare "x -l basic --" "[OPTIONS]"
    "A BASIC's prompt: a numbered line is stored, and any other line runs at once."
    (List append
      (list (Opts arg "-d" "--dialect" "NAME"
              (Str8 append "The BASIC to run, one of the dialects below (" ((first basic-dialects) get (lit name)) ")"))
            (Opts arg "-t" "--tape" "FILE" (Str8 append "The file SAVE and LOAD use (" basic-tape-file ")"))
            (Opts flag "--no-fold-case" "Keep lower case as typed, not read as capitals")
            (Opts flag "-V" "--version" "Print the version and exit")
            (Opts flag "-h" "--help" "Print this help and exit")
            (Opts text "")
            (Opts text "Dialects:"))
      (List append (%basic-dialect-rows)
        (list (Opts text "")
              (Opts text "X_BASIC_DIALECT, X_BASIC_TAPE and X_BASIC_FOLD_CASE=0 do the same; an option wins."))))
    (pair (lit help) #f)))

; Whether a session folds case, given X_BASIC_FOLD_CASE's VALUE: DEFAULT
; when it is unset or empty, no for 0, no, off or false in any case, and
; yes for anything else
(def basic-fold-case-setting
  (fn (_ value default)
    (if (or (not (str? value)) (int= (Str8 length value) 0)) default
      (not (List includes? (Str8 downcase value) (list "0" "no" "off" "false"))))))

; What the command line ARGS asks, (GETENV NAME) reading the environment:
; (help . TEXT) and (version . TEXT) for standard output, (error . TEXT)
; for standard error, or (run . SETTINGS), a Dict of the dialect, the tape
; file (nil for the machine's own) and whether case is folded.  A dialect
; is named in any case.
(def basic-cli
  (fn (_ args getenv)
    (let ((o (Opts parse basic-options args))
          (env (fn (_ k) (let ((v (getenv k))) (if (and (str? v) (int< 0 (Str8 length v))) v ()))))
          (bad (fn (_ text) (pair (lit error) (Str8 append "x-basic: " text "\n" (Opts usage basic-options))))))
      (let ((name (if (null? (Opts value o "-d")) (env "X_BASIC_DIALECT") (Opts value o "-d")))
            (tape (if (null? (Opts value o "-t")) (env "X_BASIC_TAPE") (Opts value o "-t"))))
        (let ((dialect (if (null? name) (first basic-dialects)
                         (List find (fn (_ d) (str=? (d get (lit name)) (Str8 downcase name))) basic-dialects))))
          (match
            ((not (null? (Opts unknown o))) (bad (Str8 append "no such option: " (Opts unknown o))))
            ((Opts on? o "-h") (pair (lit help) (Opts usage basic-options)))
            ((Opts on? o "-V") (pair (lit version) (Str8 append "x-basic " basic-version "\n")))
            ((not (null? (Opts operands o))) (bad (Str8 append "takes no operands: " (first (Opts operands o)))))
            ((null? dialect) (bad (Str8 append "no such dialect: " name)))
            (#t
              (pair (lit run)
                (Dict from-plist
                  (list (lit dialect) dialect
                        (lit tape) tape
                        (lit fold-case)
                          (if (Opts on? o "--no-fold-case") #f
                            (basic-fold-case-setting (env "X_BASIC_FOLD_CASE") (dialect get (lit fold-case))))))))))))))

(provide basic/cli basic-cli basic-options basic-dialects basic-fold-case-setting)
