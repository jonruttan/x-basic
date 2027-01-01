; # x-basic -- BASIC on x-lang
;
; ## tests/harness.x -- what the spec harness adds to the dialect
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The bundle kit's generator writes tests/lib/harness.gen.x: the dialect
; bundle.xon declares, the bundle's lib/ on the import path, then this file.
(import x/type/list)
(import x/type/str)
(import x/type/dict)
(import x/sys/file)
(import x/core/doors int+ int< int= int& str-byte-ref str-byte-len str-make)
(import x/type/vector)
(import x/type/err)
(import basic/cpu cpu-make cpu-call!)
(import basic/m6502 m6502-dialect)
(import basic/gwbasic gwbasic-dialect)
(import basic/lex basic-lex)
(import basic/mbf mbf-int mbf-div mbf-mul mbf-add mbf->str mbf-bytes)
(import basic/mbf86
  m86-read m86->str m86-add m86-sub m86-mul m86-div m86-idiv m86-mod m86->bytes m86->single m86->double
  m86-cint m86-floor m86-neg)
(import basic/exec basic-machine basic-boot basic-type basic-auto-break!)
(import basic/crt crt-rows crt-line-bytes)
(import basic/pixels pixels-at)
(import basic/cli basic-cli basic-fold-case-setting)
(import basic/term basic-term-out basic-term-zeros)

; A path in the temporary directory named for this process, ending in
; TAIL, so spec files running at once keep apart.  The pid is read at the
; call: the suite boots from a state image, which keeps the pid of the
; process that wrote it.
(def %basic-temp
  (fn (_ tail)
    (Str8 append (let ((t (Sys getenv "TMPDIR"))) (if (str? t) t "/tmp")) "/x-basic-"
      (Str8 trim (mbf->str (mbf-int (Sys getpid)))) tail)))

; The tape the machines SAVE to and LOAD from
(def %basic-tape (fn (_) (%basic-temp ".tape")))

; The tape removed, when it is there
(def %basic-tape-remove!
  (fn (_) (when (File exists? (%basic-tape)) (File unlink (%basic-tape)))))

; TEXT written as the tape
(def %basic-tape-write!
  (fn (_ text)
    (let ((fd (File open (%basic-tape) (list 'wronly 'creat 'trunc))))
      (File write fd text (str-byte-len text))
      (File close fd))))

(def %basic-tape-size 4096)

; The tape's text, its first bytes read, the SYN run before the * counted
; as "N SYN " and each EOT shown as <EOT>
(def %basic-tape-shown
  (fn (_)
    (let ((fd (File open (%basic-tape) 'rdonly)) (buf (str-make %basic-tape-size)))
      (let ((n (File read fd buf %basic-tape-size)))
        (File close fd)
        (let ((syn (let ((go (fn (self i) (if (and (int< i n) (int= (str-byte-ref buf i) 22)) (self (int+ i 1)) i))))
                     (go 0))))
          (Str8 append (Str8 trim (mbf->str (mbf-int syn))) " SYN "
            (Str8 join ""
              (List map
                (fn (_ i) (let ((b (str-byte-ref buf i))) (if (int= b 4) "<EOT>" (bytes->str (list b)))))
                (List range syn n)))))))))

; Where a program's files are, its names after this: in the temporary
; directory named for this process, as the tape is
(def %gw-file-prefix (fn (_) (%basic-temp "-")))

(def %gw-file-path (fn (_ name) (Str8 append (%gw-file-prefix) name)))

; The file NAME holding TEXT
(def %gw-file-write!
  (fn (_ name text)
    (let ((fd (File open (%gw-file-path name) (list 'wronly 'creat 'trunc))))
      (File write fd text (str-byte-len text))
      (File close fd))))

; The file NAME's bytes, each carriage return shown as <CR>, a line feed as
; <LF> and a new line, a Control-Z as <^Z>, and a run of N zero bytes as
; <0 xN>; "<none>" when it is not there
(def %gw-file-shown
  (fn (_ name)
    (if (not (File exists? (%gw-file-path name))) "<none>"
      (let ((fd (File open (%gw-file-path name) 'rdonly)) (buf (str-make %basic-tape-size)))
        (let ((n (File read fd buf %basic-tape-size)))
          (File close fd)
          (let ((zeros (fn (_ k) (if (int= k 0) () (list (Str8 append "<0 x" (Str8 trim (mbf->str (mbf-int k))) ">"))))))
            (let ((go (fn (self i k acc)
                        (if (not (int< i n)) (Str8 join "" (List reverse (List append (zeros k) acc)))
                          (let ((b (str-byte-ref buf i)))
                            (if (int= b 0) (self (int+ i 1) (int+ k 1) acc)
                              (self (int+ i 1) 0
                                (pair (match
                                        ((int= b 13) "<CR>")
                                        ((int= b 10) "<LF>\n")
                                        ((int= b 26) "<^Z>")
                                        (#t (bytes->str (list b))))
                                      (List append (zeros k) acc)))))))))
              (go 0 0 ()))))))))

; The first 256 bytes of the file NAME as numbers, a blank between each
(def %gw-file-bytes
  (fn (_ name)
    (let ((fd (File open (%gw-file-path name) 'rdonly)) (buf (str-make 256)))
      (let ((n (File read fd buf 256)))
        (File close fd)
        (Str8 join " " (List map (fn (_ i) (Str8 trim (mbf->str (mbf-int (str-byte-ref buf i))))) (List range 0 n)))))))

; The files NAMES removed, those that are there
(def %gw-files-remove!
  (fn (_ names)
    (List for-each (fn (_ name) (when (File exists? (%gw-file-path name)) (File unlink (%gw-file-path name)))) names)))

; The line of TEXT that is ctrl-c pressed in place of a line: the byte the
; key sends
(def %basic-ctrl-c (bytes->str (list 3)))

; TEXT's lines typed into a new DIALECT machine, shown as a terminal shows
; them: each typed line, then what it printed.  REPLIES are the lines typed
; in answer to INPUT, shown as they are read.  FOLD is the machine's
; fold-case; BOOT, whether the machine is started first, REPLIES then
; answering its questions.  KEYS are the keys GET reads, each shown as it
; is read.  EDIT, when given, is the machine's edit, and a second after it
; the machine's poll.  The lines after one
; that ends the session (SYSTEM) are not typed.  A line that is
; %basic-ctrl-c is not shown: the machine's break is called.
; TEXT with each escape byte shown as <ESC> and each bell as <BEL>
(def %basic-escapes-shown
  (fn (_ text)
    (Str8 join "" (List map (fn (_ i) (let ((b (str-byte-ref text i))) (match ((int= b 27) "<ESC>") ((int= b 7) "<BEL>") (#t (bytes->str (list b))))))
                    (List range 0 (str-byte-len text))))))

; The notes the last machine sent, a line each: its voice, frequency and
; duration
(def %gw-notes-shown
  (fn (_)
    (let ((num (fn (_ n) (Str8 trim (mbf->str (mbf-int n))))))
      (List for-each
        (fn (_ note) (basic-term-out (Str8 join " " (List map num note))) (basic-term-out "\n"))
        ((%basic-last get (lit machine)) get-or () (lit notes))))))

; The last machine's pixels from X0, Y0 to X1, Y1, a row each, each
; pixel's attribute a digit, and a | after each row
(def %gw-pixels-shown
  (fn (_ x0 y0 x1 y1)
    (let ((p ((%basic-last get (lit machine)) get (lit pixels))))
      (List for-each
        (fn (_ y)
          (basic-term-out (Str8 join "" (List map (fn (_ x) (Str8 str (pixels-at p x y))) (List range x0 (int+ x1 1)))))
          (basic-term-out "|\n"))
        (List range y0 (int+ y1 1))))))

; The machine the last text was typed into
(def %basic-last (Dict make))

; The last machine's screen, a line each, its blanks at the end cut, the
; blank lines at the bottom left out, and a | after each line
(def %gw-screen-shown
  (fn (_)
    (let ((crt ((%basic-last get (lit machine)) get (lit crt))))
      (let ((lines (List map (fn (_ r) (bytes->str (List reverse (List drop-while (fn (_ b) (int= b 32)) (List reverse (crt-line-bytes crt r))))))
                     (List range 0 (crt-rows crt)))))
        (let ((kept (List reverse (List drop-while (fn (_ l) (int= (Str8 length l) 0)) (List reverse lines)))))
          (basic-term-out (Str8 join "" (List map (fn (_ l) (Str8 append l "|\n")) kept))))))))

; The text each line was read after, a line each between bars, in order
(def %basic-shown-before-replies
  (fn (_)
    (List for-each (fn (_ s) (basic-term-out (Str8 append "|" s "|\n"))) (List reverse (%basic-last get (lit shown))))))

(def %basic-typed-boot
  (fn (_ dialect boot fold text replies keys . edit)
    (let ((left (Dict make)))
      (left set! (lit replies) replies)
      (left set! (lit keys) (List map (fn (_ i) (str-byte-ref keys i)) (List range 0 (Str8 length keys))))
      (%basic-last set! (lit shown) ())
      (let ((in (fn (_ shown)
                  (%basic-last set! (lit shown) (pair shown (%basic-last get (lit shown))))
                  (let ((r (left get (lit replies))))
                    (match
                      ((null? r) ())
                      ; no reply, the line left
                      ((null? (first r)) (do (left set! (lit replies) (rest r)) (basic-term-out "\n") ()))
                      (#t (do (left set! (lit replies) (rest r))
                          (basic-term-out (first r)) (basic-term-out "\n")
                              (first r)))))))
            (key (fn (_)
                   (let ((k (left get (lit keys))))
                     (if (null? k) ()
                       (do (left set! (lit keys) (rest k))
                           (basic-term-out (bytes->str (list (first k))))
                           (first k)))))))
        (let ((m (basic-machine dialect basic-term-out basic-term-zeros in key)))
          (%basic-last set! (lit machine) m)
          (m set! (lit term) (fn (_ text) (basic-term-out (%basic-escapes-shown text))))
          (m set! (lit fold-case) fold)
          (m set! (lit tape) (%basic-tape))
          (m set! (lit file-prefix) (%gw-file-prefix))
          (unless (null? edit)
            (m set! (lit edit) (first edit))
            (unless (null? (rest edit))
              (m set! (lit poll) (List second edit))
              (unless (null? (rest (rest edit))) (m set! (lit broken) (List third edit)))))
          (m set! (lit exit) (fn (_) (left set! (lit ended) #t)))
          (when boot (basic-boot m))
          (List for-each
            (fn (_ line)
              (unless (left get-or #f (lit ended))
                (if (str=? line %basic-ctrl-c) (basic-auto-break! m)
                  (do (basic-term-out line) (basic-term-out "\n") (basic-type m line)))))
            (Str8 split "\n" text)))))))

(def %basic-typed-on (fn (_ fold text replies) (%basic-typed-boot m6502-dialect #f fold text replies "")))

; TEXT typed into a new machine, KEYS pressed for its GETs
(def %basic-typed-keys (fn (_ text keys) (%basic-typed-boot m6502-dialect #f #t text () keys)))

; A machine started with ANSWERS to its start-up questions, then TEXT typed
(def %basic-started (fn (_ answers text) (%basic-typed-boot m6502-dialect #t #t text answers "")))

(def %basic-typed-input (fn (_ text replies) (%basic-typed-on #t text replies)))

(def %basic-typed (fn (_ text) (%basic-typed-on #t text ())))

; TEXT typed into a new GW-BASIC machine, REPLIES its INPUT's; started
; first, its banner printed, with %gw-started
(def %gw-typed-input (fn (_ text replies) (%basic-typed-boot gwbasic-dialect #f #t text replies "")))
(def %gw-typed (fn (_ text) (%gw-typed-input text ())))
(def %gw-started (fn (_ text) (%basic-typed-boot gwbasic-dialect #t #t text () "")))

; TEXT typed into a new GW-BASIC machine whose edit answers EDITS in turn:
; each line put back is shown, then the line it is corrected to, nil
; leaving it
(def %gw-typed-edits
  (fn (_ text edits)
    (let ((left edits))
      (%basic-typed-boot gwbasic-dialect #f #t text () ""
        (fn (_ shown)
          (basic-term-out shown) (basic-term-out "\n")
          (if (null? left) ()
            (let ((e (first left)))
              (set! left (rest left))
              (unless (null? e) (basic-term-out e) (basic-term-out "\n"))
              e)))))))

; TEXT typed into a new GW-BASIC machine, KEYS pressed while its lines run:
; what each look at the keyboard finds, a byte, a key's name, or nil for no
; key, and none after the last
(def %gw-typed-pressing
  (fn (_ text keys)
    (let ((left keys))
      (%basic-typed-boot gwbasic-dialect #f #t text () "" ()
        (fn (_)
          (if (null? left) ()
            (let ((k (first left))) (set! left (rest left)) k)))))))

; TEXT typed into a new machine for DIALECT, REPLIES given as it asks, nil
; for one left with ctrl-c, and LOOKS whether ctrl-c has been pressed at
; each look for it, #f after the last
(def %basic-typed-broken
  (fn (_ dialect text replies looks)
    (let ((left looks))
      (%basic-typed-boot dialect #f #t text replies "" () (fn (_) ())
        (fn (_)
          (if (null? left) #f
            (let ((l (first left))) (set! left (rest left)) l)))))))

; TEXT's tokens in GW-BASIC
(def %gw-tokens (fn (_ text) (basic-lex gwbasic-dialect text)))

; TEXT typed into a machine that reads it as typed, its case kept
(def %basic-typed-cased (fn (_ text) (%basic-typed-on #f text ())))

; CODE, a list of bytes, put at $0300 in a fresh 64K and called, HOOKS a
; list of (ADDRESS . FN); answers (A X Y P) after its RTS, P in binary
; NV-BDIZC order as a string
(def %basic-cpu
  (fn (_ code hooks)
    (let ((bytes (Vector make 65536 0)) (h (Dict make)))
      (List for-each (fn (_ i) (Vector set! (int+ 768 i) (List ref i code) bytes))
        (List range 0 (List length code)))
      (List for-each (fn (_ e) (h set! (first e) (rest e))) hooks)
      (let ((c (cpu-make bytes)))
        (cpu-call! c 768 h)
        (list (c get (lit a)) (c get (lit x)) (c get (lit y))
              (Str8 join ""
                (List map (fn (_ bit) (if (int= (int& (c get (lit p)) bit) 0) "0" "1"))
                  (list 128 64 32 16 8 4 2 1))))))))

; The label and payload of the error THUNK raises
(def %basic-raised
  (fn (_ thunk) (guard (e (list (Err label e) (Err text e))) (thunk))))

; TEXT's tokens in the 6502 dialect
(def %basic-tokens (fn (_ text) (basic-lex m6502-dialect text)))

; --- the 8086 BASIC's numbers --------------------------------------------

; Each of TEXTS read as GW-BASIC reads a number, then printed as it prints
; one
(def %gw-numbers
  (fn (_ texts) (List map (fn (_ t) (m86->str (first (m86-read t 0)))) texts)))

; The number TEXT reads as
(def %gw-read (fn (_ text) (first (m86-read text 0))))

; The number OP makes of the numbers A and B read, printed
(def %gw-op (fn (_ op a b) (m86->str (op (%gw-read a) (%gw-read b)))))

(import x/reader/reader)
(import x/repl/lang)
(import basic/repl basic-repl-register!)
(basic-repl-register!)

; TEXT written to a fresh file and F called with the file as the reader's
; input; the file removed
(def %basic-source
  (fn (_ text f)
    (let ((t (File temp "/tmp/x-spec-basic-")))
      (File close (first t))
      (File write-all (rest t) text)
      (let ((r (guard (e (do (File unlink (rest t)) (error e)))
                 (Reader with-file (rest t) f))))
        (File unlink (rest t))
        r))))

; TEXT's lines typed into the session's machine as a source on the
; reader's input
(def %basic-in
  (fn (_ text) (%basic-source text (fn (_) (Lang run-input "basic")))))
