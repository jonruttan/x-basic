; # x-basic -- BASIC on x-lang
;
; ## lib/basic/repl.x -- the prompt
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The line editor reads the lines and each is typed into the session's
; machine.  The prompt is empty, as on the machines these BASICs ran on: the
; dialect's ready text is what the session prints.

(module basic/repl)
(import x/type/list)
(import x/type/str)
(import x/type/dict)
(import x/repl/line)
(import x/repl/lang)
(import x/reader/reader)
(import x/repl/term)
(import basic/cli basic-cli)
(import basic/exec basic-machine basic-boot-begin! basic-boot-prompt basic-boot-answer! basic-type)
(import basic/term basic-term-out basic-term-zeros)

; The session's machine, made when the first line is typed
(def %basic-session (Dict make))

; A line read for INPUT, nil when the reader gives up
(def %basic-reply
  (fn (_)
    (let ((line (Line read "")))
      (if (or (eq? line (lit eof)) (eq? line (lit cancel))) () line))))

; A key read for GET: the terminal raw so the key comes without Enter, its
; signal keys still signalling, then put back; the key shown, as a KIM's
; terminal shows it; nil at the end of input
(def %basic-key
  (fn (_)
    (let ((saved (Term raw-with-signals! 0)))
      (let ((b (Sys fd-read 0 1)))
        (Term restore! 0 saved)
        (if (null? b) ()
          (do (basic-term-out (bytes->str (list (first b)))) (first b)))))))

; The session's settings, as basic-cli gives them: those main set from the
; run's command line, else the environment's alone, read when asked (the
; first dialect's own when it names none there is), so a state image keeps
; none of them
(def basic-repl-settings! (fn (_ s) (%basic-session set! (lit settings) s)))

(def %basic-settings
  (fn (_)
    (if (%basic-session has? (lit settings)) (%basic-session get (lit settings))
      (let ((got (basic-cli () (fn (_ k) (Sys getenv k)))))
        (rest (if (eq? (first got) (lit run)) got (basic-cli () (fn (_ k) ()))))))))

(def %basic-dialect (fn (_) ((%basic-settings) get (lit dialect))))

; A line put back to be corrected, read with it already typed and the
; cursor at its end, as GW-BASIC's screen editor leaves it; nil when the
; line is left
(def %basic-edit
  (fn (_ text)
    (let ((r (Line read-from "" text)))
      (if (str? r) r ()))))

(def %basic-machine
  (fn (_)
    (unless (%basic-session has? (lit m))
      (let ((m (basic-machine (%basic-dialect) basic-term-out basic-term-zeros %basic-reply %basic-key))
            (s (%basic-settings)))
        (m set! (lit fold-case) (s get (lit fold-case)))
        (when (Line available?) (m set! (lit edit) %basic-edit))
        (m set! (lit exit) (fn (_) (Sys exit 0)))
        (unless (null? (s get (lit tape))) (m set! (lit tape) (s get (lit tape))))
        (basic-boot-begin! m)
        (%basic-session set! (lit m) m)))
    (%basic-session get (lit m))))

; The seam the editor calls with a finished line: an answer to the start-up
; question the prompt shows, or a line typed into the started machine
(def basic-eval-line
  (fn (_ line)
    (let ((m (%basic-machine)))
      (m set! (lit col) 0)
      (if (null? (basic-boot-prompt m)) (basic-type m line)
        (do (basic-boot-answer! m line)
            (%basic-register! (basic-boot-prompt m))
            (Lang use! "basic")))
      ())))

; The seam a caller with no prompt runs a source through (Lang run,
; run-input): the lines of the source the reader's input is on, to its end
; or its closing fence, each typed into the machine as a line at the prompt
; is, and none held past its turn.  A source answers no start-up question:
; each takes what a blank answer gives.  Nothing is answered: a program
; prints.
(def basic-eval-input
  (fn (_)
    (let ((m (%basic-machine)))
      (unless (null? (basic-boot-prompt m))
        ((fn (self) (unless (null? (basic-boot-prompt m)) (basic-boot-answer! m "") (self))))
        (%basic-register! ()))
      ((fn (self)
         (let ((line (Reader line)))
           (unless (Reader eof? line)
             (m set! (lit col) 0)
             (basic-type m line)
             (self)))))
      ())))

; The lang registered with PROMPT, nil for none: the editor shows the
; start-up questions as the prompt, and nothing once the machine is ready
(def %basic-register!
  (fn (_ prompt)
    (Lang register! "basic"
      (list (pair (lit %repl-prompt) (if (null? prompt) "" prompt))
            (pair (lit %repl-prompt-more) "")
            (pair (lit %repl-paint) ())
            (pair (lit %repl-complete) ())
            (pair (lit %repl-eval-line) basic-eval-line)
            (pair (lit %repl-eval-input) basic-eval-input)))))

; The first prompt is the dialect's first start-up question, none for a
; dialect that asks nothing
(def basic-repl-register!
  (fn (_)
    (let ((d (%basic-dialect)))
      (%basic-register!
        (if (d has? (lit memory-prompt)) (Str8 append (d get (lit memory-prompt)) "? ") ())))))

; The machine made at once when its dialect asks nothing at start-up, so its
; banner is the first thing the session prints
(def basic-repl-start!
  (fn (_) (unless ((%basic-dialect) has? (lit memory-prompt)) (%basic-machine))))

; Whether this lang owns the session: the wrapper names the first -l in
; %lang-lead, and a bundle named by a later one is loaded beside it.  A
; wrapper older than the seam binds nothing, and the answer then is yes.
; The wrapper binds %lang-lead before the entry is imported; nothing in
; the bundle defines it, and the linter is told so.
; lint-known: %lang-lead
(def basic-leads?
  (fn (_) (guard (_ #t) (str=? %lang-lead "basic"))))

(provide basic/repl basic-eval-line basic-eval-input basic-repl-register! basic-repl-start! basic-repl-settings! basic-leads?)
