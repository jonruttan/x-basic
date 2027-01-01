; # x-basic -- BASIC on x-lang
;
; ## lib/basic/exec.x -- the machine: the program, its variables, and running it
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A machine is a Dict: the dialect, the program's lines, the variables and
; arrays, the stack FOR and GOSUB share, the DATA not yet read, the output
; column, and the line running.  A line typed with a number is stored; one
; without is run at once and followed by the dialect's ready prompt.
;
; One machine runs every dialect.  What differs is the dialect's: its
; numbers are a kit of operations (zero, int, add, cmp, fit, ->bytes ...),
; its variables lie in memory as its layout says, and it names the texts
; it prints.  A value is a number when it is a pair (each kit's numbers
; are), else a string.
;
; A position is (INDEX . STATEMENTS): the line's place in the program, -1
; for the line typed, and the statements still to run on it.  A statement
; answers nil to go on, a position to go to, next-line to skip the rest of
; its line, or end or stop.
;
; An error is (Err raise 'basic CODE), CODE the 6502's two letters, which
; the dialect prints its way.  A statement this bundle does not run yet
; raises 'basic-todo with its word.  A kit may raise 'basic-overflow or
; 'basic-div0 where its BASIC prints the error and goes on, the number it
; goes on with the raise's value.

(module basic/exec)
(import x/type/list)
(import x/type/str)
(import x/type/dict)
(import x/type/vector)
(import x/type/err)
(import x/type/assoc)
(import x/core/doors int+ int- int* int/ int% int< int= int<< int>> int& int| str-byte-ref)
(import basic/mbf mbf-zero mbf-int mbf-sgn mbf-cmp mbf-floor mbf->int mbf-exponent mbf-mantissa mbf-fac)
(import basic/lex basic-lex basic-fold basic-crunch basic-detokenize)
(import basic/tape tape-save tape-load)
(import basic/files
  files-sector files-open files-mode files-col files-col! files-width files-width! files-write! files-byte files-back! files-end?
  files-size files-loc files-length files-block files-block! files-get files-put! files-close!
  files-wild? files-matching files-named files-shown files-file? files-there? files-kill! files-rename!
  files-write-bytes! files-binary-byte files-record!)
(import basic/cpu cpu-make cpu-call!)
(import basic/crt crt-make crt-line-bytes crt-clear! crt-locate! crt-attr crt-attr! crt-rows crt-cols crt-row crt-col crt-at crt-attr-at
  crt-write! crt-window crt-window!)
(import basic/pixels pixels-make pixels-cols pixels-rows pixels-clear! pixels-in? pixels-at pixels-set!)
(import basic/parse basic-parse-line basic-parse-expr basic-parse-value basic-items basic-parse-common)
(import basic/mml mml-run mml-fetch mml-fetchz mml-back! mml-number mml-execute! mml-scan)
(import basic/mem
  mem-peek mem-poke! mem-word mem-word! mem-write! mem-read mem-make mem-at mem-clear! mem-string!
  mem-free mem-program! mem-var mem-var! mem-array-new! mem-array-erase! mem-element mem-falloc!
  mem-ffree! mem-string-space!)

(def %bx-fail (fn (_ code) (Err raise (lit basic) code)))
(def %bx-todo (fn (_ word) (Err raise (lit basic-todo) word)))

; --- the machine ----------------------------------------------------------

; The file SAVE writes a cassette record to and LOAD reads one from, in the
; current directory, when the session names none
(def basic-tape-file "basic.tape")

; A machine for DIALECT, writing text with OUT and N zero bytes with
; (ZEROS N), reading lines with IN (given the text on the terminal's line
; before the cursor, which the line is typed after; the next line, or
; nil at the end) and keys with KEY (one answering the next key's byte,
; waited for, or nil at the end; the terminal shows the key, as a KIM's
; does, and the machine's column does not count it)
(def basic-machine
  (fn (_ dialect out zeros in key)
    (let ((m (Dict make)))
      (m set! (lit dialect) dialect)
      (m set! (lit numbers) (dialect get (lit numbers)))
      (m set! (lit layout) (dialect get (lit layout)))
      ; the terminal, and for a dialect with a screen its cells, which
      ; what is written to the screen goes to as well
      ; each function key's text, and whether the key line is on (KEYSW)
      (when (dialect has? (lit keys))
        (m set! (lit keys) (Vector from-list (List map (fn (_ s) (List map (fn (_ i) (str-byte-ref s i)) (List range 0 (str-byte-len s)))) (dialect get (lit keys))))))
      (m set! (lit key-line) #f)
      (%bx-keys-forget! m)
      (m set! (lit term) out)
      (let ((crt (if (dialect get-or #f (lit screen))
                   (crt-make (dialect get (lit screen-rows)) (dialect get (lit width)) (dialect get (lit screen-attr)))
                   ())))
        (m set! (lit crt) crt)
        (m set! (lit line-before) ())
        (m set! (lit out)
          (if (null? crt) (fn (_ text) (%bx-line-before! m text) (out text))
            (fn (_ text) (crt-write! crt text) (out text)))))
      ; the screen's mode, 0 for text, its pixels in a graphics mode, and
      ; the last point drawn (GRPACX, GRPACY)
      (m set! (lit mode) 0)
      (m set! (lit burst) 0)
      (m set! (lit pixels) ())
      (m set! (lit gx) 0)
      (m set! (lit gy) 0)
      (m set! (lit zeros) zeros)
      (m set! (lit in) in)
      (m set! (lit key) key)
      (m set! (lit col) 0)
      ; the column TEXT leaves the output at from COL, and what a new line
      ; writes; a file's are its own while it is printed to
      (m set! (lit advance) (fn (_ col text) (int+ col (Str8 length text))))
      (m set! (lit eol) "\n")
      ; NULL's count, the zero bytes after each new line; NEW and CLEAR
      ; leave it
      (m set! (lit nulls) 0)
      ; the files open, by number, each (PATH . FILE); a file's name is
      ; the path from FILE-PREFIX
      (m set! (lit files) (Dict make))
      (m set! (lit file-prefix) "")
      ; the printer, LPT1
      (m set! (lit printer) (%bx-printer))
      ; whether a typed line is upper-cased outside its strings, REM and DATA
      (m set! (lit fold-case) (dialect get-or #t (lit fold-case)))
      ; the line's width and the column past which a comma starts a new
      ; line (LINWID, NCMWID)
      (%bx-width! m (dialect get (lit width))
        (let ((zone (dialect get (lit zone))))
          (int* (int- (int/ (dialect get (lit width)) zone) 1) zone)))
      ; whether output breaks its lines at the width: the screen's does, a
      ; file's does not (DSKSOT)
      (m set! (lit wrap) #t)
      ; memory up to the dialect's top of RAM, as a blank MEMORY SIZE? finds
      (m set! (lit mem) (mem-make (m get (lit layout)) (dialect get (lit txttab)) (dialect get (lit ram-top))))
      (m set! (lit lines) ())
      ; RND's last value; CLEAR and RUN leave it unless the kit says they
      ; put the seed back
      (m set! (lit rnd) ((m get (lit numbers)) get-or () (lit rnd-seed)))
      ; the file SAVE writes a cassette record to and LOAD reads one from
      (m set! (lit tape) basic-tape-file)
      ; ERR, the last error's number (ERRFLG)
      (m set! (lit err) 0)
      ; the current line EDIT . names (DOT): the last line typed, listed,
      ; edited or stopped by an error
      (m set! (lit dot) 0)
      ; AUTO (AUTFLG), the line it numbers next (AUTLIN), its step
      ; (AUTINC), none until an AUTO sets one, and whether the line it
      ; numbered is in the program, its number printed with a *; the
      ; number printed for a machine with no edit, the next line typed
      ; after it
      (m set! (lit auto) #f)
      (m set! (lit auto-line) 0)
      (m set! (lit auto-inc) 0)
      (m set! (lit auto-star) #f)
      (m set! (lit auto-shown) ())
      (%bx-index! m ())
      (%bx-clear! m)
      (when (dialect has? (lit fac)) (%bx-page-zero! m))
      m)))

; The kit's operation KEY
(def %bx-kit (fn (_ m key) ((m get (lit numbers)) get key)))

; The layout's door KEY
(def %bx-layout (fn (_ m key) ((m get (lit layout)) get key)))

(def %bx-dialect (fn (_ m key) ((m get (lit dialect)) get key)))

; What INIT leaves in page zero for USR: ADRAYI and ADRGAY, and USRPOK a
; JMP to FCERR
(def %bx-page-zero!
  (fn (_ m)
    (let ((mem (%bx-mem m)) (d (m get (lit dialect))))
      (mem-word! mem (d get (lit adrayi)) (d get (lit ayint)))
      (mem-word! mem (d get (lit adrgay)) (d get (lit givayf)))
      (mem-poke! mem (d get (lit usrpok)) 76)
      (mem-word! mem (int+ (d get (lit usrpok)) 1) (d get (lit fcerr))))))

(def %bx-width!
  (fn (_ m width last-comma)
    (m set! (lit width) width)
    (m set! (lit last-comma) last-comma)))

; The last comma column of a line WIDTH wide, nil for none (PTRWDC): a
; zone and what is left over short of WIDTH, a byte
(def %bx-last-comma
  (fn (_ m width)
    (unless (null? width)
      (let ((zone (%bx-dialect m (lit zone))))
        (int& 255 (int- (int- width (int% width zone)) zone))))))

(def %bx-mem (fn (_ m) (m get (lit mem))))

; Variables, arrays and the stack emptied, every file closed (CLEARC's
; CLSALL), and DATA read from the start
(def %bx-clear!
  (fn (_ m)
    (%bx-close-all! m)
    (mem-clear! (%bx-mem m))
    ; where each simple variable's value is in memory, by name and type;
    ; the value itself is only in memory, so a POKE into it is read back
    (m set! (lit var-at) (Dict make))
    ; each array by name and type: (BOUNDS OFFSET), OFFSET its header's
    ; from ARYTAB
    (m set! (lit arrays) (Dict make))
    ; DEF's functions, by name: (ARG FORMULA INDEX), INDEX the DEF's line,
    ; ARG the list of parameters where the dialect keeps a block of them
    (m set! (lit fns) (Dict make))
    ; the running function's parameters, (KEY . VALUE) each (PARM1)
    (m set! (lit frame) ())
    (m set! (lit stack) ())
    (m set! (lit cont) ())
    ; each letter's type for a name with no sign (DEFTBL), and the lowest
    ; subscript (OPTVAL), with whether OPTION BASE has set it (OPTFLG)
    (m set! (lit deftbl) (Vector make 26 (%bx-dialect m (lit default-type))))
    (m set! (lit base) 0)
    (m set! (lit option) #f)
    (%bx-sound-init! m)
    (%bx-graphics-reset! m)
    (%bx-events-init! m)
    (when ((m get (lit numbers)) get-or #f (lit rnd-clear))
      (m set! (lit rnd) (%bx-kit m (lit rnd-seed))))
    ; ON ERROR's line (ONELIN), whether its routine is running (ONEFLG),
    ; and the last error's line (ERRLIN); ERR's number is kept
    (m set! (lit on-error) ())
    (m set! (lit in-error) #f)
    (m set! (lit erl) 0)
    (%bx-restore! m)))

; The program as a vector, each line number's place in it, and each line's
; address in memory, ADDRS
(def %bx-index!
  (fn (_ m addrs)
    (let ((v (Vector from-list (m get (lit lines)))) (at (Dict make)))
      (Vector for-each (fn (_ i) (at set! (first (Vector ref i v)) i))
        (Vector from-list (List range 0 (Vector length v))))
      (m set! (lit prog) v)
      (m set! (lit at) at)
      (m set! (lit addrs) (Vector from-list addrs)))))

(def %bx-line-ref (fn (_ m i) (Vector ref i (m get (lit prog)))))

; Where the text of line INDEX starts in memory, past its link and number
(def %bx-line-text (fn (_ m i) (int+ (Vector ref i (m get (lit addrs))) 4)))

; The place of line number N
(def %bx-find
  (fn (_ m n)
    (let ((i ((m get (lit at)) get n)))
      (if (null? i) (%bx-fail "US") i))))

; The program LINES laid out in memory, then made the machine's: ?OM leaves
; the program as it was
(def %bx-program!
  (fn (_ m lines)
    (let ((addrs (mem-program! (%bx-mem m)
                   (List map (fn (_ l) (pair (first l) (first (List ref 3 l)))) lines))))
      (m set! (lit lines) lines)
      (%bx-index! m addrs)
      (%bx-clear! m))))

; Line N of TEXT in DIALECT: (NUMBER TEXT STATEMENTS CRUNCHED), CRUNCHED as
; basic-crunch gives it
(def %bx-line
  (fn (_ dialect n text)
    (list n text (basic-parse-line dialect (basic-lex dialect text)) (basic-crunch dialect text))))

; ?FC for a protected program (PROCHK): it is not listed, saved but
; protected, or changed.  LOAD of a protected file makes one; NEW and
; LOAD of another file end it (SCRTCH).
(def %bx-prochk
  (fn (_ m) (when (m get-or #f (lit protected)) (%bx-fail "FC"))))

; ?FC for the line typed while the program is protected (PRODIR)
(def %bx-prodir
  (fn (_ m) (when (null? (m get (lit line))) (%bx-prochk m))))

; Line N's text stored, or the line removed when TEXT is blank; ?FC when
; the program is protected
(def %bx-store!
  (fn (_ m n text)
    (%bx-prochk m)
    ; the error trap cleared first, so ?OM is not trapped
    (m set! (lit on-error) ())
    (let ((kept (List filter (fn (_ l) (not (int= (first l) n))) (m get (lit lines))))
          (dialect (m get (lit dialect))))
      (%bx-program! m
        (if (= (Str8 length (Str8 trim text)) 0) kept
          (let ((line (%bx-line dialect n text)))
            (%bx-crunch-told m (List ref 3 line))
            (List append (List filter (fn (_ l) (int< (first l) n)) kept)
                         (pair line (List filter (fn (_ l) (int< n (first l))) kept)))))))))

; --- output ---------------------------------------------------------------

; TEXT written, a new line begun wherever the line is full; a width of nil
; is a line with no end
(def %bx-out
  (fn (_ m text)
    (let ((width (m get (lit width))) (n (Str8 length text)))
      (if (or (null? width) (not (m get (lit wrap))) (not (int< (int- width (m get (lit col))) n)))
        (do ((m get (lit out)) text)
            (m set! (lit col) ((m get (lit advance)) (m get (lit col)) text)))
        (let ((room (int- width (m get (lit col)))))
          ((m get (lit out)) (Str8 sub 0 room text))
          (%bx-newline m)
          (%bx-out m (Str8 sub room (int- n room) text)))))))

; The zero bytes CRDO prints after a new line, NULL's count of them
(def %bx-nulls
  (fn (_ m)
    (when (int< 0 (m get (lit nulls))) ((m get (lit zeros)) (m get (lit nulls))))
    (m set! (lit col) 0)))

(def %bx-newline
  (fn (_ m)
    ((m get (lit out)) (m get (lit eol)))
    (%bx-nulls m)))

; The new line the dialect begins before an error and its ready prompt:
; always, or only when the column is not 0 (CRDONZ)
(def %bx-fresh
  (fn (_ m)
    (when (or (eq? (%bx-dialect m (lit fresh-line)) (lit always)) (int< 0 (m get (lit col))))
      (%bx-newline m))))

(def %bx-spaces
  (fn (_ m n) (when (int< 0 n) (%bx-out m (Str8 repeat n " ")))))

; Line number N as LINPRT prints it: with the blank its sign leaves, or
; without it (the 8086's STROUI starts past it)
(def %bx-linprt
  (fn (_ m n)
    (Str8 append (if (eq? (%bx-dialect m (lit linprt)) (lit sign)) " " "") (Str8 str n))))

; --- values ---------------------------------------------------------------

; A string is #(BYTES ADDRESS VAR?): BYTES its bytes, a list, so a zero
; byte is one like any other (an x string ends at its first); ADDRESS
; where it is in memory, in the program's text or in string space, or nil
; when it has no place yet (a function's answer, a constant typed at the
; prompt, a reply to INPUT); VAR? when it was read from a variable.
(def %bx-number
  (fn (_ v) (if (pair? v) v (%bx-fail "TM"))))

(def %bx-placed (fn (_ bytes a var?) (Vector from-list (list bytes a var?))))

; A string of BYTES with no place yet
(def %bx-text (fn (_ bytes) (%bx-placed bytes () #f)))

; The x string S as a string with no place yet
(def %bx-text-of (fn (_ s) (%bx-text (%bx-bytes s))))

; V's bytes, ?TM for a number
(def %bx-string
  (fn (_ v) (if (pair? v) (%bx-fail "TM") (Vector ref 0 v))))

; BYTES up to the first zero, as an x string: what FIN reads, which a zero
; ends
(def %bx-x-string
  (fn (_ bytes)
    (let ((go (fn (self bs acc)
                (if (or (null? bs) (int= (first bs) 0)) (bytes->str (List reverse acc))
                  (self (rest bs) (pair (first bs) acc))))))
      (go bytes ()))))

; BYTES as the x string the terminal is given: a zero byte is not sent
(def %bx-shown
  (fn (_ bytes) (bytes->str (List filter (fn (_ b) (not (int= b 0))) bytes))))

; V checked to be a string, its place kept
(def %bx-string-value
  (fn (_ v) (do (%bx-string v) v)))

; The string at the descriptor D in memory, read from it
(def %bx-string-at
  (fn (_ m d)
    (let ((mem (%bx-mem m)))
      (let ((n (mem-peek mem d)) (a (mem-word mem (int+ d 1))))
        (%bx-placed (if (int= n 0) () (mem-read mem a n)) a #t)))))

; The string V put at the descriptor D (GETSPT and COPY): text with no
; place is given space; a string read from a variable is copied when it is
; in string space; one in the program's text is pointed at where it is
(def %bx-string-to!
  (fn (_ m d v)
    (let ((mem (%bx-mem m)) (bytes (%bx-string v)))
      (let ((n (List length bytes)))
        (let ((a (if (or (null? (Vector ref 1 v))
                         (and (Vector ref 2 v) (not (int< (Vector ref 1 v) (mem-at mem (lit fretop))))))
                   (if (int= n 0) 0 (mem-string! mem bytes))
                   (Vector ref 1 v))))
          (mem-word! mem (int+ d 1) a)
          (%bx-poke-byte! m d n))))))

(def %bx-poke-byte! (fn (_ m a b) (mem-write! (%bx-mem m) a (list b))))

; TEXT's bytes, as a list
(def %bx-bytes
  (fn (_ text)
    (let ((go (fn (self i acc) (if (int< i 0) acc (self (int- i 1) (pair (str-byte-ref text i) acc))))))
      (go (int- (Str8 length text) 1) ()))))

; A number as an integer from LO to HI, as the kit makes one (the 6502's
; INT, the 8086's CINT); ?FC outside
(def %bx-int-in
  (fn (_ m v lo hi)
    (let ((n ((%bx-kit m (lit integer)) (%bx-number v))))
      (if (or (int< n lo) (int< hi n)) (%bx-fail "FC") n))))

(def %bx-byte (fn (_ m v) (%bx-int-in m v 0 255)))
; An address, as GETADR takes one: ?FC below 0 or past 65535
(def %bx-address (fn (_ m v) (%bx-int-in m v 0 65535)))
(def %bx-word (fn (_ m v) (%bx-int-in m v -32768 32767)))

(def %bx-int (fn (_ m n) ((%bx-kit m (lit int)) n)))

(def %bx-truth (fn (_ m b) (%bx-int m (if b -1 0))))

; A string of BYTES no longer than 255
(def %bx-checked
  (fn (_ bytes) (if (int< 255 (List length bytes)) (%bx-fail "LS") (%bx-text bytes))))

; --- names and types ------------------------------------------------------

; NAME without its type sign
(def %bx-base
  (fn (_ name)
    (let ((n (Str8 length name)))
      (if (Str8 includes? (Str8 sub (int- n 1) 1 name) "$%!#") (Str8 sub 0 (int- n 1) name) name))))

; NAME's VALTYP: 3 a string, 2 an integer, 4 a single (the 6502's real), 8
; a double; with no sign, its first letter's in DEFTBL
(def %bx-type
  (fn (_ m name)
    (let ((c (Str8 sub (int- (Str8 length name) 1) 1 name)))
      (match
        ((str=? c "$") 3)
        ((str=? c "%") 2)
        ((str=? c "!") 4)
        ((str=? c "#") 8)
        (#t (Vector ref (int- (str-byte-ref name 0) 65) (m get (lit deftbl))))))))

(def %bx-string-name? (fn (_ m name) (int= (%bx-type m name) 3)))

; NAME's key among the variables: its base and its type, so A and A! are
; one variable where A's letter is single, and A% another
(def %bx-key
  (fn (_ m name) (Str8 append (%bx-base name) (bytes->str (list (int+ 48 (%bx-type m name)))))))

; NAME's header in memory, as the layout writes it
(def %bx-header
  (fn (_ m name) ((%bx-layout m (lit var-header)) (%bx-base name) (%bx-type m name))))

(def %bx-element-size
  (fn (_ m name) ((%bx-layout m (lit element-size)) (%bx-type m name))))

; A number V made fit to be stored in NAME; a string is checked and keeps
; its place.  A double too big for a single goes on as the kit raises it,
; as $CSD's rounding does.
(def %bx-fit
  (fn (_ m name v)
    (if (%bx-string-name? m name) (%bx-string-value v)
      (%bx-soft m (fn (_) ((%bx-kit m (lit fit)) (%bx-type m name) (%bx-number v)))))))

(def %bx-default
  (fn (_ m name)
    (if (%bx-string-name? m name) (%bx-text ()) ((%bx-kit m (lit fit)) (%bx-type m name) (%bx-kit m (lit zero))))))

; --- variables and arrays -------------------------------------------------

; The value bytes of the number V for NAME
(def %bx-number-bytes
  (fn (_ m name v) ((%bx-kit m (lit ->bytes)) (%bx-type m name) v)))

; Where NAME's value is in memory, or nil when it has no entry
(def %bx-var-at
  (fn (_ m name)
    (let ((at (m get (lit var-at))) (key (%bx-key m name)))
      (if (at has? key) (at get key)
        (let ((h (%bx-header m name)))
          (let ((e (mem-var (%bx-mem m) h)))
            (if (null? e) ()
              (let ((a (int+ e (List length h)))) (do (at set! key a) a)))))))))

; Where NAME's value is, its entry made when it has none
(def %bx-var-at!
  (fn (_ m name)
    (let ((a (%bx-var-at m name)))
      (if (not (null? a)) a
        (let ((h (%bx-header m name)))
          (let ((a (int+ (mem-var! (%bx-mem m) h ((%bx-layout m (lit value-size)) (%bx-type m name)))
                         (List length h))))
            ((m get (lit var-at)) set! (%bx-key m name) a)
            a))))))

; The number V stored in the simple variable NAME, its bytes written
(def %bx-number-set!
  (fn (_ m name v)
    (mem-write! (%bx-mem m) (%bx-var-at! m name) (%bx-number-bytes m name v))))

; The number for NAME in the bytes at A
(def %bx-number-at
  (fn (_ m name a)
    ((%bx-kit m (lit from-bytes)) (%bx-type m name) (mem-read (%bx-mem m) a (%bx-element-size m name)))))

; The simple variable NAME's number, zero when it has no entry (ISVAR
; makes none)
(def %bx-number-of
  (fn (_ m name)
    (let ((a (%bx-var-at m name))) (if (null? a) (%bx-default m name) (%bx-number-at m name a)))))

; An array of NAME, each subscript to BOUNDS: (BOUNDS OFFSET), OFFSET its
; header's from ARYTAB, which a new simple variable moves but not that
(def %bx-array-make
  (fn (_ m name bounds)
    (let ((sizes (List map (fn (_ b) (int+ b 1)) bounds)))
      (let ((a (mem-array-new! (%bx-mem m) (%bx-header m name) sizes (%bx-element-size m name))))
        (list bounds (int- a (mem-at (%bx-mem m) (lit arytab))))))))

; Where the element K of NAME's array A is
(def %bx-element-at
  (fn (_ m name a k)
    (let ((mem (%bx-mem m)))
      (mem-element mem (int+ (mem-at mem (lit arytab)) (List second a)) k (%bx-element-size m name)))))

; NAME's array, made with COUNT subscripts of the dialect's size when it
; has not been
(def %bx-array
  (fn (_ m name count)
    (let ((arrays (m get (lit arrays))) (key (%bx-key m name)))
      (unless (arrays has? key)
        (arrays set! key
          (%bx-array-make m name
            (List map (fn (_ i) (int- (int- (%bx-dialect m (lit array-size)) 1) (m get (lit base))))
                      (List range 0 count)))))
      (arrays get key))))

; The subscript V less the lowest, ?BS for one below it (LNGNAM)
(def %bx-subscript
  (fn (_ m v)
    (let ((i (%bx-int-in m v 0 32767)) (base (m get (lit base))))
      (if (int< i base) (%bx-fail "BS") (int- i base)))))

; The element of SUBSCRIPTS in the array A, counted with the first
; subscript fastest (GETDEF)
(def %bx-slot
  (fn (_ m a subscripts)
    (unless (int= (List length subscripts) (List length (first a))) (%bx-fail "BS"))
    (List fold
      (fn (_ at pr)
        (let ((i (%bx-subscript m (rest pr))))
          (when (int< (first pr) i) (%bx-fail "BS"))
          (int+ (int* at (int+ (first pr) 1)) i)))
      0 (List reverse (List zip (first a) subscripts)))))

(def %bx-get
  (fn (_ m target)
    (let ((name (List second target)))
      (if (eq? (first target) (lit var))
        (let ((p (%bx-param m name)))
          (match
            ((not (null? p)) (rest p))
            ((%bx-string-name? m name)
              (let ((a (%bx-var-at m name))) (if (null? a) (%bx-text ()) (%bx-string-at m a))))
            (#t (%bx-number-of m name))))
        (let ((args (List map (fn (_ e) (%bx-eval m e)) (List third target))))
          (let ((a (%bx-array m name (List length args))))
            (let ((at (%bx-element-at m name a (%bx-slot m a args))))
              (if (%bx-string-name? m name) (%bx-string-at m at) (%bx-number-at m name at)))))))))

(def %bx-set!
  (fn (_ m target v)
    (let ((name (List second target)))
      (if (eq? (first target) (lit var))
        (if (%bx-string-name? m name)
          (%bx-string-to! m (%bx-var-at! m name) (%bx-fit m name v))
          (%bx-number-set! m name (%bx-fit m name v)))
        (let ((args (List map (fn (_ e) (%bx-eval m e)) (List third target))))
          (let ((a (%bx-array m name (List length args))) (fit (%bx-fit m name v)))
            (let ((at (%bx-element-at m name a (%bx-slot m a args))))
              (if (%bx-string-name? m name) (%bx-string-to! m at fit)
                (mem-write! (%bx-mem m) at (%bx-number-bytes m name fit))))))))))

; Where the string variable TARGET's descriptor is, its entry made when it
; has none (PTRGET and FRCSTR): ?TM for a number
(def %bx-descriptor!
  (fn (_ m target)
    (let ((name (List second target)))
      (unless (%bx-string-name? m name) (%bx-fail "TM"))
      (if (eq? (first target) (lit var)) (%bx-var-at! m name)
        (let ((args (List map (fn (_ e) (%bx-eval m e)) (List third target))))
          (let ((a (%bx-array m name (List length args))))
            (%bx-element-at m name a (%bx-slot m a args))))))))

; MID$(TARGET, N, M) = E (LHSMID): the string's bytes from position N
; replaced by E's, no more than M of them, nor past its end; its length
; kept.  A string in the program's text is copied to string space first.
; N is 1 to 255 and no more than the length, M 0 to 255 (255 when not
; given, nothing done for 0); ?FC else.
(def %bx-mid!
  (fn (_ m target n-e m-e e)
    (let ((mem (%bx-mem m)))
      (let ((d (%bx-descriptor! m target)))
        (let ((len (mem-peek mem d)) (at (mem-word mem (int+ d 1))))
          (when (and (int< 0 len) (int< at (mem-at mem (lit fretop))))
            (mem-word! mem (int+ d 1) (mem-string! mem (mem-read mem at len))))
          (let ((n (%bx-byte m (%bx-eval m n-e))))
            (when (int= n 0) (%bx-fail "FC"))
            (let ((most (if (null? m-e) 255 (%bx-byte m (%bx-eval m m-e))))
                  (bytes (%bx-string (%bx-eval m e))))
              (unless (int= most 0)
                (when (int< len n) (%bx-fail "FC"))
                (let ((room (int+ (int- len n) 1)))
                  (let ((k (List fold (fn (_ a b) (if (int< b a) b a)) room
                             (list most (List length bytes)))))
                    (unless (int= k 0)
                      (mem-write! mem (int+ (mem-word mem (int+ d 1)) (int- n 1))
                                  (List take k bytes)))))))))))))

; --- expressions ----------------------------------------------------------

; A 16-bit two's complement word as a signed integer
(def %bx-signed
  (fn (_ w) (if (int< w 32768) w (int- w 65536))))

; What THUNK answers.  Where the kit raises the overflow or the division
; by zero its BASIC goes on from, the error is printed where the cursor
; is, a new line begun, and the answer is the number the raise carries;
; while ON ERROR is set it is an error, which the trap takes (TRAPER).
(def %bx-soft
  (fn (_ m thunk)
    (guard (e (if (%bx-soft? e) (%bx-told m e) (error e)))
      (thunk))))

(def %bx-soft?
  (fn (_ e) (or (eq? (Err label e) (lit basic-overflow)) (eq? (Err label e) (lit basic-div0)))))

; The overflow or the division by zero E trapped when ON ERROR is set, else
; its message printed and the value it goes on with answered
(def %bx-told
  (fn (_ m e)
    (let ((code (if (eq? (Err label e) (lit basic-div0)) "/0" "OV")))
      (if (not (null? (m get-or () (lit on-error)))) (%bx-fail code)
        (do (%bx-say m code) (Assoc get (lit value) (e data)))))))

; The message for CODE on a line of its own
(def %bx-say
  (fn (_ m code) (do (%bx-out m ((%bx-dialect m (lit error-text)) code)) (%bx-newline m))))

; A line entered: an "Overflow" for each of its constants that overflowed,
; as CRUNCH's FIN tells of them
(def %bx-crunch-told
  (fn (_ m crunched)
    (let ((go (fn (self k) (when (int< 0 k) (do (%bx-say m "OV") (self (int- k 1)))))))
      (go (List ref 3 crunched)))))

; The kit's operation KEY on A and B
(def %bx-arith
  (fn (_ m key a b)
    (let ((op (%bx-kit m key)))
      (when (null? op) (%bx-todo (if (eq? key (lit power)) "^" (Str8 str key))))
      (%bx-soft m (fn (_) (op a b))))))

; A and B as 16-bit words, joined by F, the answer an integer
(def %bx-logic
  (fn (_ m f a b)
    (%bx-int m (%bx-signed (int& (f (int& (%bx-word m a) 65535) (int& (%bx-word m b) 65535)) 65535)))))

(def %bx-op
  (fn (_ m word a b)
    (match
      ((str=? word "+")
        (if (and (not (pair? a)) (not (pair? b))) (%bx-checked (List append (%bx-string a) (%bx-string b)))
          (%bx-arith m (lit add) (%bx-number a) (%bx-number b))))
      ((str=? word "-") (%bx-arith m (lit sub) (%bx-number a) (%bx-number b)))
      ((str=? word "*") (%bx-arith m (lit mul) (%bx-number a) (%bx-number b)))
      ((str=? word "/") (%bx-arith m (lit div) (%bx-number a) (%bx-number b)))
      ((str=? word "^") (%bx-arith m (lit power) (%bx-number a) (%bx-number b)))
      ((str=? word "\\") (%bx-arith m (lit idiv) (%bx-number a) (%bx-number b)))
      ((str=? word "MOD") (%bx-arith m (lit mod) (%bx-number a) (%bx-number b)))
      ((str=? word "AND") (%bx-logic m (fn (_ x y) (int& x y)) a b))
      ((str=? word "OR") (%bx-logic m (fn (_ x y) (int| x y)) a b))
      ((str=? word "XOR") (%bx-logic m (fn (_ x y) (int- (int| x y) (int& x y))) a b))
      ((str=? word "EQV") (%bx-logic m (fn (_ x y) (int- 65535 (int- (int| x y) (int& x y)))) a b))
      (#t (%bx-logic m (fn (_ x y) (int| (int- 65535 x) y)) a b)))))

; -1, 0 or 1 comparing two strings' bytes A and B one by one
(def %bx-str-cmp
  (fn (_ a b)
    (match
      ((null? a) (if (null? b) 0 -1))
      ((null? b) 1)
      ((int< (first a) (first b)) -1)
      ((int< (first b) (first a)) 1)
      (#t (%bx-str-cmp (rest a) (rest b))))))

(def %bx-rel
  (fn (_ m mask a b)
    (let ((c (match
               ((and (pair? a) (pair? b)) ((%bx-kit m (lit cmp)) a b))
               ((or (pair? a) (pair? b)) (%bx-fail "TM"))
               (#t (%bx-str-cmp (%bx-string a) (%bx-string b))))))
      (%bx-truth m (not (int= 0 (int& mask (match ((int< c 0) 1) ((int= c 0) 2) (#t 4)))))))))

; The number at the start of TEXT, as VAL, READ and INPUT read it, or nil.
; An overflow is told and goes on; with REDO it is told and answers nil, as
; INPUT asks again.
(def %bx-value
  (fn (_ m text . redo)
    (let ((d (m get (lit dialect))))
      (let ((got (guard (e (if (%bx-soft? e)
                             (let ((v (%bx-told m e))) (if (null? redo) v ()))
                             (error e)))
                   (basic-parse-value d (basic-lex d text)))))
        (if (null? got) () (pair (%bx-eval m (first got)) (rest got)))))))

; --- USR ------------------------------------------------------------------

; Number V put in the FAC as the 6502 holds it unpacked: FACEXP, the four
; mantissa bytes, FACSGN 0 or $FF, and FACOV the guard byte
(def %bx-fac!
  (fn (_ m v)
    (let ((mem (%bx-mem m)) (fac (%bx-dialect m (lit fac))) (mag (mbf-mantissa v)))
      (mem-poke! mem fac (mbf-exponent v))
      (mem-write! mem (int+ fac 1)
        (list (int& (int>> mag 32) 255) (int& (int>> mag 24) 255) (int& (int>> mag 16) 255)
              (int& (int>> mag 8) 255) (if (int< (mbf-sgn v) 0) 255 0)))
      (mem-poke! mem (%bx-dialect m (lit facov)) (int& mag 255)))))

; The number in the FAC, normalised as FADD would leave it
(def %bx-fac
  (fn (_ m)
    (let ((mem (%bx-mem m)) (fac (%bx-dialect m (lit fac))))
      (let ((ex (mem-peek mem fac)) (b (mem-read mem (int+ fac 1) 5)))
        (if (int= ex 0) mbf-zero
          (mbf-fac (not (int< (List ref 4 b) 128))
            (int+ (int<< (int+ (int<< (int+ (int<< (int+ (int<< (first b) 8) (List second b)) 8) (List third b)) 8)
                                  (List ref 3 b)) 8)
                  (mem-peek mem (%bx-dialect m (lit facov))))
            (int- ex 168)))))))

; The ROM routines a USR routine reaches, run here when the 6502 reaches
; their addresses: FCERR; AYINT, the FAC floored to a signed 32-bit integer
; in FACHO..FACLO, ?FC outside -32768..32767; GIVAYF, the signed integer in
; A (high) and Y (low) made the FAC
(def %bx-usr-hooks
  (fn (_ m)
    (let ((d (m get (lit dialect))) (mem (%bx-mem m)) (h (Dict make)))
      (h set! (d get (lit fcerr)) (fn (_ c) (%bx-fail "FC")))
      (h set! (d get (lit ayint))
        (fn (_ c)
          (let ((v (%bx-fac m)))
            (when (and (not (int< (mbf-exponent v) 144)) (not (int= (mbf-cmp v (mbf-int -32768)) 0)))
              (%bx-fail "FC"))
            (let ((n (mbf->int (mbf-floor v) 65536)))
              (mem-write! mem (int+ (d get (lit fac)) 1)
                (list (int& (int>> n 24) 255) (int& (int>> n 16) 255) (int& (int>> n 8) 255) (int& n 255)))))))
      (h set! (d get (lit givayf))
        (fn (_ c)
          (mem-poke! mem (d get (lit valtyp)) 0)
          (%bx-fac! m (mbf-int (%bx-signed (int+ (int<< (c get (lit a)) 8) (c get (lit y))))))))
      h)))

; USR(A): A in the FAC, VALTYP set by its type, the routine USRPOK jumps to
; called, and the FAC its value once VALTYP says it is a number (CHKNUM).
; A dialect with no FAC here has no USR yet.
(def %bx-usr
  (fn (_ m a)
    (let ((d (m get (lit dialect))) (mem (%bx-mem m)))
      (unless (d has? (lit fac)) (%bx-todo "USR"))
      (if (pair? a)
        (do (%bx-fac! m a) (mem-poke! mem (d get (lit valtyp)) 0))
        (mem-poke! mem (d get (lit valtyp)) 255))
      (guard (e (if (eq? (Err label e) (lit cpu)) (Err raise (lit basic-todo) (Err text e)) (error e)))
        (cpu-call! (cpu-make (mem-at mem (lit bytes))) (d get (lit usrpok)) (%bx-usr-hooks m) (fn (_) (%bx-look! m))))
      (if (int= (mem-peek mem (d get (lit valtyp))) 0) (%bx-fac m) (%bx-fail "TM")))))

; The word W's digits, BITS to a digit and the top one taking what is
; left of its 16, the zeros before the first other digit dropped ($FOUTH,
; $FOUTO)
(def %bx-radix
  (fn (_ w bits)
    (let ((go (fn (self w acc)
                (let ((acc (pair (str-byte-ref "0123456789ABCDEF" (int& w (int- (int<< 1 bits) 1))) acc))
                      (left (int>> w bits)))
                  (if (int= left 0) acc (self left acc))))))
      (%bx-text (go w ())))))

; N bytes of B (SPACE2)
(def %bx-repeat
  (fn (_ n b) (%bx-text (List map (fn (_ i) b) (List range 0 n)))))

; Whether the bytes S start with the bytes P
(def %bx-starts?
  (fn (_ p s)
    (match
      ((null? p) #t)
      ((or (null? s) (not (int= (first p) (first s)))) #f)
      (#t (%bx-starts? (rest p) (rest s))))))

; INSTR([I,] S1, S2): where S2 is first found in S1 from position I (1
; when not given); 0 when it is not, or I is past S1's end; I when S2 is
; null.  I is 1 to 255, ?FC else.
(def %bx-instr
  (fn (_ m args)
    (let ((a (first args)))
      (let ((i (if (pair? a) (let ((i (%bx-byte m a))) (if (int= i 0) (%bx-fail "FC") i)) 1))
            (more (if (pair? a) (rest args) args)))
        (unless (int= (List length more) 2) (%bx-fail "SN"))
        (let ((s1 (%bx-string (first more))) (s2 (%bx-string (List second more))))
          (let ((n1 (List length s1)) (n2 (List length s2)))
            (%bx-int m
              (match
                ((not (int< (int- i 1) n1)) 0)
                ((int= n2 0) i)
                (#t
                  (let ((go (fn (self at left)
                              (match
                                ((int< (int- n1 at) n2) 0)
                                ((%bx-starts? s2 left) (int+ at 1))
                                (#t (self (int+ at 1) (rest left)))))))
                    (go (int- i 1) (List drop (int- i 1) s1))))))))))))

; MKI$, MKS$ and MKD$, CVI, CVS and CVD, by the type each makes or reads
(def %bx-packs (list (pair "MKI$" 2) (pair "MKS$" 4) (pair "MKD$" 8)))
(def %bx-unpacks (list (pair "CVI" 2) (pair "CVS" 4) (pair "CVD" 8)))

(def %bx-call
  (fn (_ m word args)
    (let ((a (if (null? args) () (first args))))
      (match
        ((str=? word "SGN") (%bx-int m ((%bx-kit m (lit sign)) (%bx-number a))))
        ((str=? word "INT") ((%bx-kit m (lit floor)) (%bx-number a)))
        ((str=? word "ABS") ((%bx-kit m (lit abs)) (%bx-number a)))
        ((str=? word "LEN") (%bx-int m (List length (%bx-string a))))
        ((str=? word "STR$") (%bx-text-of ((%bx-kit m (lit ->str)) (%bx-number a))))
        ; FIN reads the text to its first zero byte
        ((str=? word "VAL")
          (let ((got (%bx-value m (%bx-x-string (%bx-string a)))))
            (if (null? got) (%bx-kit m (lit zero)) (first got))))
        ((str=? word "ASC")
          (let ((s (%bx-string a))) (if (null? s) (%bx-fail "FC") (%bx-int m (first s)))))
        ((str=? word "CHR$") (%bx-text (list (%bx-byte m a))))
        ((str=? word "LEFT$")
          (let ((s (%bx-string a)) (n (%bx-byte m (List second args))))
            (%bx-text (List take n s))))
        ((str=? word "RIGHT$")
          (let ((s (%bx-string a)) (n (%bx-byte m (List second args))))
            (%bx-text (if (int< (List length s) n) s (List drop (int- (List length s) n) s)))))
        ((str=? word "MID$")
          (let ((s (%bx-string a)) (i (%bx-byte m (List second args)))
                (n (if (null? (rest (rest args))) 255 (%bx-byte m (List third args)))))
            (when (int= i 0) (%bx-fail "FC"))
            (%bx-text (List sub (int- i 1) n s))))
        ((str=? word "POS") (if (null? (m get (lit crt))) (%bx-int m (m get (lit col))) (%bx-pos m)))
        ((str=? word "CSRLIN") (%bx-csrlin m))
        ((str=? word "INKEY$") (%bx-inkey m))
        ((str=? word "SCREEN") (%bx-screen-at m args))
        ((str=? word "POINT") (%bx-point m args))
        ((str=? word "LPOS") (do (%bx-byte m a) (%bx-int m (int+ ((m get (lit printer)) get (lit col)) 1))))
        ((str=? word "EOF") (%bx-eof m a))
        ((str=? word "LOC") (%bx-loc m a))
        ((str=? word "LOF") (%bx-lof m a))
        ; the strings collected, then FRETOP - STREND as the kit gives it
        ((str=? word "FRE")
          (do (unless (pair? a) (%bx-string a))
              ((%bx-kit m (lit fre)) (mem-free (%bx-mem m)))))
        ((str=? word "PEEK")
          (let ((at (%bx-address m a))) (%bx-prodir m) (%bx-int m (mem-peek (%bx-mem m) at))))
        ((str=? word "USR") (do (%bx-prodir m) (%bx-usr m a)))
        ((str=? word "HEX$") (%bx-radix ((%bx-kit m (lit word-bits)) (%bx-number a)) 4))
        ((str=? word "OCT$") (%bx-radix ((%bx-kit m (lit word-bits)) (%bx-number a)) 3))
        ((str=? word "SPACE$") (%bx-repeat (%bx-byte m a) 32))
        ; STRING$'s character, a string's first or a number's (ASC2, CONINT)
        ((str=? word "STRING$")
          (let ((n (%bx-byte m a)) (c (List second args)))
            (%bx-repeat n
              (if (pair? c) (%bx-byte m c)
                (let ((s (%bx-string c))) (if (null? s) (%bx-fail "FC") (first s)))))))
        ((str=? word "INSTR") (%bx-instr m args))
        ; a number made a string of its bytes as a variable holds them,
        ; forced to the type first (DOCNVF); and back, from the string's
        ; first bytes, ?FC when it is shorter
        ((List find (fn (_ p) (str=? (first p) word)) %bx-packs)
          (let ((k (rest (List find (fn (_ p) (str=? (first p) word)) %bx-packs))))
            (%bx-text ((%bx-kit m (lit ->bytes)) k ((%bx-kit m (lit fit)) k (%bx-number a))))))
        ((List find (fn (_ p) (str=? (first p) word)) %bx-unpacks)
          (let ((k (rest (List find (fn (_ p) (str=? (first p) word)) %bx-unpacks))) (s (%bx-string a)))
            (if (int< (List length s) k) (%bx-fail "FC")
              ((%bx-kit m (lit from-bytes)) k (List take k s)))))
        ((str=? word "ERR") (%bx-int m (m get-or 0 (lit err))))
        ((str=? word "ERL") ((%bx-kit m (lit line-value)) (m get-or 0 (lit erl))))
        ; RND with no argument is RND(1) (RNDMON)
        ((str=? word "RND")
          (let ((rnd (%bx-kit m (lit rnd))))
            (when (null? rnd) (%bx-todo word))
            (let ((got (rnd (if (null? args) (%bx-int m 1) (%bx-number a)) (m get (lit rnd)))))
              (do (m set! (lit rnd) (rest got)) (first got)))))
        (#t
          (let ((f ((%bx-kit m (lit math)) get-or () word)))
            (if (null? f) (%bx-todo word) (%bx-soft m (fn (_) (f (%bx-number a)))))))))))

; FN NAME of the argument E (FNDOER): the argument taken, ?UF when NAME has
; no DEF, then the formula read with its argument's variable set to it,
; and the variable's value put back
; The size of the dialect's parameter block, or nil where FN sets the
; argument's variable
(def %bx-fn-block-size
  (fn (_ m) ((m get (lit dialect)) get-or () (lit fn-block))))

(def %bx-fn
  (fn (_ m name e)
    (if (null? (%bx-fn-block-size m)) (%bx-fn-var m name e) (%bx-fn-block m name e))))

; FN as the 6502's FNDOER runs it: the argument's variable set to the
; argument for the call, then put back
(def %bx-fn-var
  (fn (_ m name e)
    (when (%bx-string-name? m name) (%bx-fail "TM"))
    ; GETFNM finds the function's entry, or makes one, before the argument
    (%bx-fn-at! m name)
    (let ((x (%bx-number (%bx-eval m e))) (d ((m get (lit fns)) get-or () name)))
      (when (null? d) (%bx-fail "UF"))
      (let ((var (first d)))
        (let ((old (%bx-number-of m var)))
          (%bx-set! m (list (lit var) var) x)
          (let ((v (if (eq? (first (List second d)) (lit bad)) (%bx-fail (List second (List second d)))
                     (let ((here (m get (lit index))))
                       ; the formula's string constants are in the DEF's line
                       (m set! (lit index) (List third d))
                       (let ((v (%bx-number (%bx-eval m (List second d)))))
                         (m set! (lit index) here)
                         v)))))
            (%bx-number-set! m var old)
            v))))))

; The formula of the function D, (PARAMS FORMULA INDEX), read where its DEF
; is, so its string constants are the DEF line's
(def %bx-formula
  (fn (_ m d)
    (if (eq? (first (List second d)) (lit bad)) (%bx-fail (List second (List second d)))
      (let ((here (m get (lit index))))
        (m set! (lit index) (List third d))
        (let ((v (%bx-eval m (List second d))))
          (m set! (lit index) here)
          v)))))

; FN as the 8086's FNDOER runs it.  Its entry found or made, ?UF with no
; DEF; then each parameter's variable found or made and its argument read
; and made the parameter's type, ?SN when the arguments and the parameters
; do not end together.  The parameters, VALTYP, name and value each, go in
; a block (PARM2) no bigger than the dialect's fn-block, ?FC else, which
; is the one the formula's names are looked for in first (PARM1) while it
; runs; the answer is made the function's type.
(def %bx-fn-block
  (fn (_ m name args)
    (%bx-fn-at! m name)
    (let ((d ((m get (lit fns)) get-or () name)))
      (when (null? d) (%bx-fail "UF"))
      (let ((params (first d)))
        (when (and (null? params) (not (null? args))) (%bx-fail "SN"))
        (when (and (not (null? params)) (null? args)) (%bx-fail "SN"))
        (let ((go (fn (self ps as acc)
                    (if (or (null? ps) (null? as)) (pair (List reverse acc) (pair ps as))
                      (let ((p (first ps)))
                        (when (null? (%bx-param m p)) (%bx-var-at! m p))
                        (self (rest ps) (rest as) (pair (pair p (%bx-fit m p (%bx-eval m (first as)))) acc)))))))
          (let ((got (go params args ())))
            (unless (null? (rest (rest got))) (%bx-fail "SN"))
            (let ((size (List fold
                          (fn (_ n pv)
                            (int+ n (int+ (List length (%bx-header m (first pv)))
                                          ((%bx-layout m (lit value-size)) (%bx-type m (first pv))))))
                          0 (first got))))
              (unless (int< size (%bx-fn-block-size m)) (%bx-fail "FC")))
            (unless (null? (first (rest got))) (%bx-fail "SN"))
            (let ((outer (m get (lit frame))))
              (m set! (lit frame)
                (List map (fn (_ pv) (pair (%bx-key m (first pv)) (rest pv))) (first got)))
              (let ((v (%bx-formula m d)))
                (m set! (lit frame) outer)
                (%bx-fit m name v)))))))))

; The parameter NAME's (KEY . VALUE) in the running function's block, or nil
(def %bx-param
  (fn (_ m name)
    (let ((frame (m get (lit frame))))
      (if (null? frame) ()
        (let ((key (%bx-key m name))) (List find (fn (_ p) (str=? (first p) key)) frame))))))

; Where the function NAME's entry is, made when it has none (GETFNM), or
; nil where the layout keeps no entry for a function
(def %bx-fn-at!
  (fn (_ m name)
    (let ((header (%bx-fn-header m name)))
      (if (null? header) ()
        (mem-var! (%bx-mem m) header ((%bx-layout m (lit value-size)) (%bx-type m name)))))))

; The function NAME's header, as the layout writes it, or nil
(def %bx-fn-header
  (fn (_ m name)
    (let ((header (%bx-layout m (lit fn-header))))
      (if (null? header) () (header (%bx-base name) (%bx-type m name))))))

; A string constant: in a line of the program, where it is in the line's
; text; typed at the prompt, text that STRLIT copies when it is used
(def %bx-constant
  (fn (_ m e)
    (let ((index (m get (lit index))) (ord (List third e)))
      (if (or (null? index) (int< index 0) (null? ord)) (%bx-text-of (List second e))
        (let ((strs (List second (List ref 3 (%bx-line-ref m index)))))
          (%bx-placed (%bx-bytes (List second e)) (int+ (%bx-line-text m index) (List ref ord strs)) #f))))))

(def %bx-eval
  (fn (_ m e)
    (let ((tag (first e)))
      (match
        ((eq? tag (lit num)) (List second e))
        ((eq? tag (lit str)) (%bx-constant m e))
        ((eq? tag (lit var)) (%bx-get m e))
        ((eq? tag (lit elem)) (%bx-get m e))
        ((eq? tag (lit op))
          (%bx-op m (List second e) (%bx-eval m (List third e)) (%bx-eval m (List ref 3 e))))
        ((eq? tag (lit rel))
          (%bx-rel m (List second e) (%bx-eval m (List third e)) (%bx-eval m (List ref 3 e))))
        ((eq? tag (lit neg)) ((%bx-kit m (lit neg)) (%bx-number (%bx-eval m (List second e)))))
        ((eq? tag (lit not)) (%bx-int m (int- -1 (%bx-word m (%bx-eval m (List second e))))))
        ((eq? tag (lit call))
          (%bx-call m (List second e) (List map (fn (_ a) (%bx-eval m a)) (List third e))))
        ((eq? tag (lit fn)) (%bx-fn m (List second e) (List third e)))
        (#t (%bx-fail "SN"))))))

; --- PRINT ----------------------------------------------------------------

(def %bx-print
  (fn (_ m items)
    (List for-each
      (fn (_ pr)
        (let ((item (first pr)) (tag (first (first pr))))
          (match
            ((eq? tag (lit semi)) ())
            ((eq? tag (lit comma))
              (let ((zone (%bx-dialect m (lit zone)))
                    (col (m get (lit col))) (last (m get (lit last-comma))))
                (if (and (not (null? last)) (not (int< col last))) (%bx-newline m)
                  (%bx-spaces m (int- zone (int% col zone))))))
            ((eq? tag (lit tab))
              (%bx-spaces m (int- (%bx-byte m (%bx-eval m (List second item))) (m get (lit col)))))
            ((eq? tag (lit spc)) (%bx-spaces m (%bx-byte m (%bx-eval m (List second item)))))
            ((eq? tag (lit using)) (%bx-using m item))
            (#t (%bx-print-value m (%bx-eval m (List second item)) (rest pr))))))
      (if (null? items) () (List zip items (List append (List map first (rest items)) (list ())))))
    (when (or (null? items)
              (not (List includes? (first (List last items)) (list (lit semi) (lit comma) (lit using)))))
      (%bx-newline m))))

; The value V printed, a number with a blank after it; NEXT is the tag of
; the item after.  Where the dialect fits each item to its line (GIO86's
; PRINT), a number before a comma that would end one short of a comma
; column has no blank (MODCOM), and an item that would pass the line's
; end, not at its start, begins a new line (LINCHK).
(def %bx-print-value
  (fn (_ m v next)
    (let ((fit ((m get (lit dialect)) get-or #f (lit print-fit)))
          (width (m get (lit width))) (col (m get (lit col))))
      (let ((text (if (not (pair? v)) (%bx-shown (%bx-string v))
                    (let ((s ((%bx-kit m (lit ->str)) v)))
                      (if (and fit (eq? next (lit comma))
                               (let ((at (int+ col (Str8 length s))) (last (m get (lit last-comma))))
                                 (and (or (null? width) (int< at last))
                                      (int= (int% (int+ at 1) (%bx-dialect m (lit zone))) 0))))
                        s (Str8 append s " "))))))
        (when (and fit (not (null? width)) (not (int= col 0))
                   (let ((at (int+ col (Str8 length text))))
                     (or (int< 255 at) (not (int< (int- at 1) width)))))
          (%bx-newline m))
        (%bx-out m text)))))

; PRINT USING (BIPRTU's PRINUS): the format string scanned, its fields
; given the values in turn and its other bytes printed, again from its
; start while values are left.  The steps are the source's labels and the
; registers its: I the place in the format (BX), CH the bytes left, DL the
; places before the point, CL those after it and the point, DH the flags.
(def %bx-using
  (fn (_ m item)
    (let ((f (%bx-string (%bx-eval m (List second item)))))
      (when (null? f) (%bx-fail "FC"))
      (let ((fv (Vector from-list f)) (n (List length f))
            (r (Vector from-list (list 0 (List length f) 0 0 0 (List third item) #f #f #f))))
        (let ((reg (fn (_ k) (Vector ref k r)))
              (at (fn (_ i) (if (int< i (Vector length fv)) (Vector ref i fv) 0))))
          (let ((reg! (fn (_ k v) (Vector set! k v r)))
                (out (fn (_ b) (%bx-out m (%bx-shown (list b)))))
                (plus (fn (_) (unless (int= (reg 3) 0) (%bx-out m "+"))))
                (value (fn (_)
                         (let ((vs (reg 5)))
                           (if (null? vs) (%bx-fail "SN")
                             (do (Vector set! 5 (rest vs) r) (%bx-eval m (first vs))))))))
            (let ((next (fn (_) (let ((b (at (reg 0)))) (reg! 0 (int+ (reg 0) 1)) b)))
                  (dec (fn (_ k) (do (reg! k (int- (reg k) 1)) (reg k))))
                  ; FNSTRF: what follows the value; then the scan goes on from
                  ; the bytes left
                  (after (fn (_)
                           (do (if (not (null? (reg 5))) (reg! 7 #t)
                                 (let ((end (List ref 3 item)))
                                   (when (eq? end (lit sn)) (%bx-fail "SN"))
                                   (reg! 6 #t)
                                   (reg! 8 (eq? end (lit crlf)))))
                               (reg! 0 (int- n (reg 1)))))))
              (let ((go (fn (self step b)
                          (match
                            ((eq? step (lit prcchr)) (do (reg! 2 0) (reg! 3 0) (self (lit plsfin) 0)))
                            ((eq? step (lit plsfin))
                              (do (plus) (reg! 3 b)
                                  (let ((c (next)))
                                    (match
                                      ((int= c 33) (self (lit isstr) 1))
                                      ((int= c 35) (self (lit numnum) ()))
                                      ((int= c 38) (self (lit isstr) 0))
                                      ((int= (dec 1) 0) (do (plus) (out c) (self (lit finusi) ())))
                                      ((int= c 43) (self (lit plsfin) 8))
                                      ((int= c 46)
                                        (if (int= (at (reg 0)) 35)
                                          (do (reg! 4 1) (reg! 0 (int+ (reg 0) 1)) (self (lit aftdot) ()))
                                          (self (lit newuch) 46)))
                                      ((int= c 95)
                                        (do (plus) (dec 1) (out (next)) (self (lit chkusi) ())))
                                      ((int= c 92) (self (lit bgstrf) ()))
                                      ((not (int= c (at (reg 0)))) (self (lit newuch) c))
                                      ((int= c 36) (do (reg! 0 (int+ (reg 0) 1)) (self (lit spcnum) 16)))
                                      ((not (int= c 42)) (self (lit newuch) c))
                                      ; **, and **$ when a $ follows
                                      (#t
                                        (do (reg! 0 (int+ (reg 0) 1))
                                            (if (and (not (int< (reg 1) 2)) (int= (at (reg 0)) 36))
                                              (do (dec 1) (reg! 2 (int+ (reg 2) 1)) (reg! 0 (int+ (reg 0) 1))
                                                  (self (lit spcnum) 48))
                                              (self (lit spcnum) 32))))))))
                            ((eq? step (lit newuch)) (do (plus) (out b) (self (lit prcchr) ())))
                            ((eq? step (lit chkusi)) (self (if (int= (reg 1) 0) (lit finusi) (lit prcchr)) ()))
                            ((eq? step (lit finusi))
                              (match
                                ((reg 6) (self (lit fldfin) ()))
                                ; REUSST: the format again, if a value was printed
                                ((not (reg 7)) (%bx-fail "FC"))
                                (#t (do (reg! 7 #f) (reg! 0 0) (reg! 1 n) (self (lit prcchr) ())))))
                            ((eq? step (lit fldfin)) (when (reg 8) (%bx-newline m)))
                            ; \ and blanks and \: a field of their count
                            ((eq? step (lit bgstrf))
                              (let ((i (reg 0)) (ch (reg 1)))
                                (let ((scan (fn (self w)
                                              (let ((c (next)))
                                                (match
                                                  ((int= c 92) w)
                                                  ((and (int= c 32) (not (int= (dec 1) 0))) (self (int+ w 1)))
                                                  (#t ()))))))
                                  (let ((w (scan 2)))
                                    (if (null? w) (do (reg! 0 i) (reg! 1 ch) (self (lit newuch) 92))
                                      (self (lit isstr) w))))))
                            ; ! (1), & (0, all of it) or \...\: the string cut
                            ; to the field and blanks after it
                            ((eq? step (lit isstr))
                              (do (dec 1) (plus)
                                  (if (reg 6) (self (lit fldfin) ())
                                    (let ((s (%bx-string (value))))
                                      (let ((s (if (int= b 0) s (List take b s))))
                                        (%bx-out m (%bx-shown s))
                                        (unless (int= b 0) (%bx-spaces m (int- b (List length s))))
                                        (after)
                                        (self (lit chkusi) ()))))))
                            ((eq? step (lit spcnum))
                              (do (reg! 2 (int+ (reg 2) 1)) (reg! 3 (int+ (reg 3) b)) (self (lit numnum) ())))
                            ((eq? step (lit numnum))
                              (do (reg! 2 (int+ (reg 2) 1)) (reg! 4 0)
                                  (if (int= (dec 1) 0) (self (lit endnus) ())
                                    (let ((c (next)))
                                      (match
                                        ((int= c 46) (self (lit aftdot) ()))
                                        ((int= c 35) (self (lit numnum) ()))
                                        ((int= c 44) (do (reg! 3 (int| (reg 3) 64)) (self (lit numnum) ())))
                                        (#t (self (lit finnum) c)))))))
                            ((eq? step (lit aftdot))
                              (do (reg! 4 (int+ (reg 4) 1))
                                  (if (int= (dec 1) 0) (self (lit endnus) ())
                                    (let ((c (next)))
                                      (if (int= c 35) (self (lit aftdot) ()) (self (lit finnum) c))))))
                            ; ^^^^ after the digits: E notation
                            ((eq? step (lit finnum))
                              (let ((i (reg 0)))
                                (when (and (int= b 94) (int= (at i) 94) (int= (at (int+ i 1)) 94)
                                           (int= (at (int+ i 2)) 94) (not (int< (reg 1) 4)))
                                  (reg! 1 (int- (reg 1) 4)) (reg! 3 (int+ (reg 3) 1)) (reg! 0 (int+ i 4)))
                                (self (lit endnus) ())))
                            ; ENDNUS: a leading + takes a place; else a - or +
                            ; after the field is its sign
                            ((eq? step (lit endnus))
                              (do (reg! 0 (int- (reg 0) 1))
                                  (match
                                    ((not (int= (int& (reg 3) 8) 0)) (reg! 2 (int+ (reg 2) 1)))
                                    ((int= (reg 1) 0) ())
                                    ((int= (at (reg 0)) 45) (do (reg! 3 (int+ (reg 3) 4)) (dec 1)))
                                    ((int= (at (reg 0)) 43) (do (reg! 3 (int+ (reg 3) 12)) (dec 1)))
                                    (#t ()))
                                  (if (reg 6) (self (lit fldfin) ())
                                    (let ((v (value)))
                                      (unless (int< (int+ (reg 2) (reg 4)) 25) (%bx-fail "FC"))
                                      (%bx-out m (%bx-shown ((%bx-kit m (lit using)) (%bx-number v) (reg 3) (reg 2) (reg 4))))
                                      (after)
                                      (self (lit chkusi) ())))))
                            (#t (%bx-fail "SN"))))))
                (go (lit prcchr) ())))))))))

; --- DATA, READ and INPUT -------------------------------------------------

; Every DATA item of the program, in order: (LINE-NUMBER ITEM . ADDRESS),
; ADDRESS where READ finds the item in the line's text
(def %bx-restore!
  (fn (_ m)
    (m set! (lit data)
      (List flat-map
        (fn (_ i)
          (let ((line (%bx-line-ref m i)))
            (let ((items (List flat-map
                           (fn (_ st) (if (eq? (first st) (lit data)) (List second st) ()))
                           (List third line)))
                  (at (%bx-line-text m i)))
              (List map
                (fn (_ pr) (pair (first line) (pair (first pr) (int+ at (rest pr)))))
                (List zip items (List third (List ref 3 line)))))))
        (List range 0 (Vector length (m get (lit prog))))))))

; ITEM as a value for NAME: answers nil when a number was wanted and ITEM
; is not one.  A string read from the program's DATA at AT is pointed at
; there; one typed in answer, AT nil, has no place yet.
(def %bx-item
  (fn (_ m name item at)
    (if (%bx-string-name? m name)
      (if (null? at) (%bx-text-of (List second item)) (%bx-placed (%bx-bytes (List second item)) at #f))
      (if (eq? (first item) (lit quoted)) ()
        (let ((text (Str8 trim (List second item))))
          (if (= (Str8 length text) 0) (%bx-kit m (lit zero))
            (let ((got (if (null? at) (%bx-value m text #t) (%bx-value m text))))
              (if (or (null? got) (not (null? (rest got)))) () (first got)))))))))

(def %bx-read
  (fn (_ m targets)
    (List for-each
      (fn (_ target)
        (let ((left (m get (lit data))))
          (when (null? left) (%bx-fail "OD"))
          (m set! (lit data) (rest left))
          (let ((v (%bx-item m (List second target) (List second (first left)) (rest (rest (first left))))))
            (when (null? v)
              (m set! (lit line) (first (first left)))
              (%bx-fail "SN"))
            (%bx-set! m target v))))
      targets)))

; The text on the terminal's line before the cursor, which a line read
; there is drawn after: the screen's cells, or with no screen the texts
; written since the last new line, m 'line-before, the last first
(def %bx-line-before
  (fn (_ m)
    (let ((crt (m get (lit crt))))
      (if (null? crt) (Str8 join "" (List reverse (m get (lit line-before))))
        (bytes->str (List take (crt-col crt) (crt-line-bytes crt (crt-row crt))))))))

; TEXT written to a terminal with no screen's cells, what follows its last
; new line or return kept
(def %bx-line-before!
  (fn (_ m text)
    (let ((n (str-byte-len text)))
      (let ((go (fn (self i)
                  (match
                    ((int= i 0) (m set! (lit line-before) (pair text (m get (lit line-before)))))
                    ((or (int= (str-byte-ref text (int- i 1)) 10) (int= (str-byte-ref text (int- i 1)) 13))
                      (m set! (lit line-before) (if (int= i n) () (list (bytes->str (List map (fn (_ k) (str-byte-ref text k)) (List range i n)))))))
                    (#t (self (int- i 1)))))))
        (go n)))))

; LINE, a line typed, as the terminal showed it with its newline: written
; to the screen's cells too, the terminal having shown it already, or with
; no screen the next text begins a line
(def %bx-echoed
  (fn (_ m line)
    (let ((crt (m get (lit crt))))
      (match
        ((null? crt) (m set! (lit line-before) ()))
        ((null? line) (crt-write! crt "\n"))
        (#t (do (crt-write! crt line) (crt-write! crt "\n")))))
    line))

; A line typed in answer, which the terminal shows with its newline
(def %bx-reply
  (fn (_ m prompt)
    (%bx-out m prompt)
    (let ((line (%bx-echoed m ((m get (lit in)) (%bx-line-before m)))))
      (%bx-nulls m)
      line)))

; INPUT: answers end when the reply is empty, so the program stops.  Items
; past the variables are ignored with the dialect's text, or are a reason
; to ask again where it has none.
(def %bx-input
  (fn (_ m prompt targets)
    (let ((first-reply (%bx-reply m (Str8 append (if (null? prompt) "" prompt) "? ")))
          (extra (%bx-dialect m (lit extra-text))))
      (let ((go (fn (self targets items)
                  (match
                    ((null? targets)
                      (match
                        ((null? items) ())
                        ((null? extra) (lit redo))
                        (#t (do (%bx-out m extra) (%bx-newline m) ()))))
                    ((null? items)
                      (let ((more (%bx-reply m "?? ")))
                        (if (or (null? more) (= (Str8 length more) 0)) (if (null? more) (%bx-unanswered m) (lit end))
                          (self targets (basic-items more)))))
                    (#t
                      (let ((v (%bx-item m (List second (first targets)) (first items) ())))
                        (if (null? v) (lit redo)
                          (do (%bx-set! m (first targets) v)
                              (self (rest targets) (rest items))))))))))
        (if (or (null? first-reply) (= (Str8 length first-reply) 0)) (if (null? first-reply) (%bx-unanswered m) (lit end))
          (let ((r (go targets (basic-items first-reply))))
            (if (eq? r (lit redo))
              (do (%bx-out m (%bx-dialect m (lit redo-text))) (%bx-newline m)
                  (%bx-input m prompt targets))
              r)))))))

; LINE INPUT: the prompt, then the line typed, all of it, put in the
; string TARGET (SINLIN, STRLT3); ?TM for a number's; no line at all ends
; the program
(def %bx-line-input
  (fn (_ m prompt target)
    (%bx-out m (if (null? prompt) "" prompt))
    (unless (%bx-string-name? m (List second target)) (%bx-fail "TM"))
    (let ((line (%bx-reply m "")))
      (if (null? line) (%bx-unanswered m)
        (do (%bx-set! m target (%bx-text-of line)) ())))))

; WRITE: each value, a string in quotes and a number as FOUT makes it
; without the blank for its sign, commas between, then a new line
(def %bx-write
  (fn (_ m es)
    (let ((go (fn (self es sep)
                (unless (null? es)
                  (%bx-out m sep)
                  (let ((v (%bx-eval m (first es))))
                    (%bx-out m
                      (if (pair? v)
                        (let ((s ((%bx-kit m (lit ->str)) v)))
                          (if (Str8 starts? " " s) (Str8 sub 1 (int- (Str8 length s) 1) s) s))
                        (Str8 append "\"" (%bx-shown (%bx-string v)) "\""))))
                  (self (rest es) ",")))))
      (go es "")
      (%bx-newline m))))

; --- files ----------------------------------------------------------------

; The file number formula E gives (POFNUM's GETNZB): ?BN for 0
(def %bx-file-number
  (fn (_ m e)
    (let ((n (%bx-byte m (%bx-eval m e))))
      (if (int= n 0) (%bx-fail "BN") n))))

; File N's (PATH . FILE), or nil when it is not open
(def %bx-open-file (fn (_ m n) ((m get (lit files)) get-or () n)))

; File N, or ?BM when it is not open, as ERRFNO maps File not open to Bad
; file mode
(def %bx-open-file!
  (fn (_ m n)
    (let ((entry (%bx-open-file m n)))
      (if (null? entry) (%bx-fail "BM") (rest entry)))))

; The file formula E numbers, open for MODE (FILGET, FILSCN): ?BM when it
; is open for another, or not open.  A random file is open for any: PRINT
; #, WRITE # and INPUT # go through its record.
(def %bx-file
  (fn (_ m e mode)
    (let ((f (%bx-open-file! m (%bx-file-number m e))))
      (unless (or (eq? (files-mode f) mode) (eq? (files-mode f) (lit random))) (%bx-fail "BM"))
      f)))

; FD_DAT, the bytes of a file's data block before a random file's record
; (MSDOSU.ASM's FDB)
(def %bx-block-head 194)

; The bytes of file F's data block, which DSKOPN asks for: a random file's
; record after the head
(def %bx-block-size (fn (_ f) (int+ %bx-block-head (files-length f))))

; Where random file F's record is in memory (FD_DAT)
(def %bx-record-at (fn (_ f) (int+ (files-block f) %bx-block-head)))

; File N closed and its data block given back (CLSFIL's FFREE): the blocks
; below it move up with the strings
(def %bx-close-file!
  (fn (_ m n)
    (let ((entry (%bx-open-file m n)) (files (m get (lit files))))
      (unless (null? entry)
        (let ((f (rest entry)))
          (let ((a (files-block f)) (k (%bx-block-size f)))
            (files-close! f)
            (files del! n)
            (mem-ffree! (%bx-mem m) a k)
            (List for-each
              (fn (_ i)
                (let ((g (rest (files get i))))
                  (when (int< (files-block g) a) (files-block! g (int+ (files-block g) k)))))
              (files keys))))))))

; Every file closed (CLSALL), none while a LOAD with ,R keeps them open
; (NLONLY)
(def %bx-close-all!
  (fn (_ m)
    (unless (m get-or #f (lit keep-files))
      (List for-each (fn (_ n) (%bx-close-file! m n)) ((m get (lit files)) keys)))))

; CLOSE: the files NS number, every file when NS is nil; one not open is
; passed over (CLSFIL)
(def %bx-close
  (fn (_ m ns)
    (if (null? ns) (%bx-close-all! m)
      (List for-each (fn (_ e) (%bx-close-file! m (%bx-byte m (%bx-eval m e)))) ns))))

; The bytes of a name KILL, NAME or FILES is given in V: ?NM for none
; (NAMFIL)
(def %bx-name-arg
  (fn (_ v)
    (let ((s (%bx-string v)))
      (if (null? s) (%bx-fail "NM") s))))

; The host path of the name BYTES
(def %bx-path
  (fn (_ m bytes) (Str8 append (m get (lit file-prefix)) (%bx-x-string bytes))))

; ?AO when PATH is that of an open file (CHKFOP)
(def %bx-not-open!
  (fn (_ m path)
    (let ((files (m get (lit files))))
      (when (List find (fn (_ k) (str=? (first (files get k)) path)) (files keys)) (%bx-fail "AO")))))

; KILL NAME-E: the file it names deleted, or every one a name with
; wildcards matches (C_DELE); ?FF for none, ?AO when the name as given is
; that of an open file
(def %bx-kill
  (fn (_ m e)
    (let ((bytes (%bx-name-arg (%bx-eval m e))))
      (let ((path (%bx-path m bytes)))
        (let ((paths (match ((files-wild? bytes) (List map rest (files-matching (m get (lit file-prefix)) bytes)))
                            ((files-file? path) (list path))
                            (#t ()))))
          (when (null? paths) (%bx-fail "FF"))
          (%bx-not-open! m path)
          (List for-each (fn (_ p) (files-kill! p)) paths))))))

; NAME OLD-E AS NEW-E: the file OLD-E names renamed; ?FF when there is
; none, ?AO when it is open, ?FE when NEW-E names a file already (C_RENA)
(def %bx-name
  (fn (_ m old-e new-e)
    (let ((old (%bx-name-arg (%bx-eval m old-e))))
      (when (files-wild? old) (%bx-todo "NAME with a wildcard"))
      (let ((path (%bx-path m old)))
        (unless (files-file? path) (%bx-fail "FF"))
        (%bx-not-open! m path)
        (let ((new (%bx-name-arg (%bx-eval m new-e))))
          (when (files-wild? new) (%bx-todo "NAME with a wildcard"))
          (let ((to (%bx-path m new)))
            (when (files-there? to) (%bx-fail "FE"))
            (files-rename! path to)))))))

; FILES [NAME-E]: the names of the files NAME-E names, *.* when it is nil,
; each followed by a blank or, when the next would pass the line's end, a
; new line, and a new line after the last unless at a line's start
; (CRDONZ); ?FF for none
(def %bx-files
  (fn (_ m e)
    (let ((pat (if (null? e) (list 42 46 42) (%bx-name-arg (%bx-eval m e)))))
      (let ((found (files-named (m get (lit file-prefix)) pat)))
        (when (null? found) (%bx-fail "FF"))
        (List for-each
          (fn (_ x)
            (%bx-look! m)
            (%bx-out m (bytes->str (files-shown (first x))))
            (let ((width (m get (lit width))))
              (if (and (not (null? width)) (not (int< (int+ (m get (lit col)) 14) width)))
                (%bx-newline m)
                (%bx-out m " "))))
          found)
        (when (int< 0 (m get (lit col))) (%bx-newline m))))))

; OPEN's mode from the first letter of the string V, any case: O, I, A or
; R; ?BM for another or none
(def %bx-open-mode
  (fn (_ v)
    (let ((s (%bx-string v)))
      (let ((c (if (null? s) 0 (int& (first s) 223))))
        (match
          ((int= c 79) (lit output))
          ((int= c 73) (lit input))
          ((int= c 65) (lit append))
          ((int= c 82) (lit random))
          (#t (%bx-fail "BM")))))))

; A file's name from the string V: ?NM for a control byte, * or ? in it
; (NAMSCN)
(def %bx-file-name
  (fn (_ v)
    (let ((s (%bx-string v)))
      (when (List find (fn (_ b) (or (int< b 32) (int= b 42) (int= b 63))) s) (%bx-fail "NM"))
      (%bx-x-string s))))

; A random file's record length from the formula E (VARECS's INTID2): ?FC
; for 0 or less
(def %bx-record-length
  (fn (_ m e)
    (let ((k ((%bx-kit m (lit integer)) (%bx-number (%bx-eval m e)))))
      (if (int< 0 k) k (%bx-fail "FC")))))

; OPEN, its mode MODE-E a formula in the first form and a word in the
; second, read in each form's order; then the file opened (OPNFIL): ?AO
; when its number is open, or for output or append when its name is open
; on another number (CHKFOP).  The first form takes a record length only
; for random, ?SN else (OPEN1); a random file's is DATPSC when none is
; given.  The file's data block is made first (INIFDB's FALLOC), and given
; back when the file cannot be opened.
(def %bx-open
  (fn (_ m mode-e name-e n-e len-e)
    (let ((form-1 (pair? mode-e)))
      (let ((mode (if form-1 (%bx-open-mode (%bx-eval m mode-e)) mode-e)))
        (let ((name (if form-1 () (%bx-file-name (%bx-eval m name-e)))))
          (let ((n (%bx-file-number m n-e)))
            (let ((name (if form-1 (%bx-file-name (%bx-eval m name-e)) name))
                  (files (m get (lit files))))
              (when (and form-1 (not (null? len-e)) (not (eq? mode (lit random)))) (%bx-fail "SN"))
              (let ((length (match ((not (eq? mode (lit random))) 0)
                                   ((null? len-e) files-sector)
                                   (#t (%bx-record-length m len-e)))))
                (when (files has? n) (%bx-fail "AO"))
                (let ((path (Str8 append (m get (lit file-prefix)) name)) (mem (%bx-mem m)))
                  (when (or (eq? mode (lit output)) (eq? mode (lit append)))
                    (when (List find (fn (_ k) (str=? (first (files get k)) path)) (files keys)) (%bx-fail "AO")))
                  (let ((a (mem-falloc! mem (int+ %bx-block-head length))))
                    (let ((f (files-open path mode length)))
                      (when (str? f)
                        (mem-ffree! mem a (int+ %bx-block-head length))
                        (%bx-fail f))
                      (files-block! f a)
                      (files-record! f
                        (fn (_ i) (mem-peek mem (int+ (%bx-record-at f) i)))
                        (fn (_ i b) (mem-poke! mem (int+ (%bx-record-at f) i) b)))
                      (files set! n (pair path f))
                      ())))))))))))

; FIELD [#]N, W AS TARGET, ...: each string variable made to point at the
; next W bytes of random file N's record (FIELD), ?FO past its length
(def %bx-field
  (fn (_ m e items)
    (let ((f (%bx-file m e (lit random))) (mem (%bx-mem m)))
      (List fold
        (fn (_ off item)
          (let ((w (%bx-byte m (%bx-eval m (first item)))))
            (let ((d (%bx-descriptor! m (rest item))))
              (when (int< (files-length f) (int+ off w)) (%bx-fail "FO"))
              (%bx-poke-byte! m d w)
              (mem-word! mem (int+ d 1) (int+ (%bx-record-at f) off))
              (int+ off w))))
        0 items)
      ())))

; LSET or RSET TARGET = E (LSET, RSET): E's bytes put in TARGET's place, as
; many as its length holds, blanks after them for LSET and before them for
; RSET; its length kept, nothing done for an empty one.  A string in the
; program's text is given new space first.
(def %bx-set-in-place!
  (fn (_ m target e left)
    (let ((d (%bx-descriptor! m target)) (mem (%bx-mem m)))
      (let ((bytes (%bx-string (%bx-eval m e))) (n (mem-peek mem d)))
        (unless (int= n 0)
          (let ((a (mem-word mem (int+ d 1))))
            (when (and (int< (mem-at mem (lit txttab)) a) (not (int< (mem-at mem (lit vartab)) a)))
              (mem-word! mem (int+ d 1) (mem-string-space! mem n))))
          (let ((k (if (int< n (List length bytes)) n (List length bytes))))
            (let ((text (List take k bytes)) (blanks (List map (fn (_ i) 32) (List range 0 (int- n k)))))
              (mem-write! mem (mem-word mem (int+ d 1))
                (if left (List append text blanks) (List append blanks text))))))))))

; A record number from the formula E, as ADRGET reads one, its 16 bits
; then taken with their sign (DSKRND): ?RN for 0 or less
(def %bx-record-number
  (fn (_ m e)
    (let ((r ((%bx-kit m (lit word-bits)) (%bx-number (%bx-eval m e)))))
      (if (and (int< 0 r) (int< r 32768)) r (%bx-fail "RN")))))

; GET or PUT [#]N [, R]: random file N's record R read into its buffer or
; written from it; the record after the last when R is not given (DPUTG,
; DSKRND)
(def %bx-get-put
  (fn (_ m e r-e put)
    (let ((f (%bx-file m e (lit random))) (mem (%bx-mem m)))
      (let ((r (if (null? r-e) (int+ (files-loc f) 1) (%bx-record-number m r-e))))
        (if put
          (files-put! f r (mem-read mem (%bx-record-at f) (files-length f)))
          (mem-write! mem (%bx-record-at f) (files-get f r)))
        ()))))

; A file's column after TEXT from COL (SOUTPS): a carriage return makes it
; 0 and a byte from a blank up counts one, in a byte
(def %bx-file-advance
  (fn (_ col text)
    (List fold
      (fn (_ c b) (match ((int= b 13) 0) ((int< b 32) c) (#t (int& (int+ c 1) 255))))
      col (%bx-bytes text))))

; THUNK's output sent to OUT, a device's, from column COL on lines WIDTH
; wide, broken at the width when WRAP: each new line a carriage return
; and a line feed (CRDO) with no NULL bytes after it.  DONE is given the
; column it ends at, and the screen's are put back after, and after an
; error.
(def %bx-output-through
  (fn (_ m out col width wrap done thunk)
    (let ((keys (list (lit out) (lit col) (lit width) (lit last-comma) (lit nulls) (lit eol) (lit advance) (lit wrap))))
      (let ((saved (List map (fn (_ k) (m get k)) keys)))
        (let ((back (fn (_)
                      (done (m get (lit col)))
                      (List for-each (fn (_ kv) (m set! (first kv) (rest kv))) (List zip keys saved)))))
          (List for-each (fn (_ kv) (m set! (first kv) (rest kv)))
            (List zip keys (list out col width (%bx-last-comma m width) 0 "\r\n" %bx-file-advance wrap)))
          (let ((got (guard (e (do (back) (error e))) (thunk))))
            (back)
            got))))))

; THUNK's output written to file F, at its column and width, its lines
; not broken (DSKSOT)
(def %bx-to-file
  (fn (_ m f thunk)
    (%bx-output-through m (fn (_ text) (files-write! f text)) (files-col f) (files-width f) #f
      (fn (_ col) (files-col! f col)) thunk)))

; The printer, LPT1, as LPTINI sets it up (LP1DCB): its column, its
; width, and whether the last byte sent it was a carriage return
(def %bx-printer
  (fn (_)
    (let ((p (Dict make)))
      (p set! (lit col) 0)
      (p set! (lit width) 80)
      (p set! (lit cr) #f)
      p)))

; The host file the printer's bytes are added to: LPT1 from FILE-PREFIX
(def %bx-printer-path (fn (_ m) (Str8 append (m get (lit file-prefix)) "LPT1")))

; TEXT's bytes as printer P is sent them (LPOUT1): a line feed after each
; carriage return, and a line feed that follows one passed over
(def %bx-printer-bytes
  (fn (_ p text)
    (List reverse
      (List fold
        (fn (_ acc b)
          (let ((cr (p get (lit cr))))
            (p set! (lit cr) (int= b 13))
            (match
              ((int= b 13) (pair 10 (pair 13 acc)))
              ((and (int= b 10) cr) acc)
              (#t (pair b acc)))))
        () (%bx-bytes text)))))

; THUNK's output sent to the printer (LPTSOT): at its column and width,
; its lines broken at the width (CRIFEL), its bytes added to the host
; file.  ?Device Unavailable when that cannot be written (LPERRT).
(def %bx-to-printer
  (fn (_ m thunk)
    (let ((p (m get (lit printer))) (fd (File open (%bx-printer-path m) (list 'wronly 'creat 'append))))
      (when (int< fd 0) (%bx-fail "68"))
      (let ((got (guard (e (do (File close fd) (error e)))
                   (%bx-output-through m
                     (fn (_ text)
                       (let ((s (bytes->str (%bx-printer-bytes p text)))) (File write fd s (str-byte-len s))))
                     (p get (lit col)) (p get (lit width)) #t (fn (_ col) (p set! (lit col) col)) thunk))))
        (File close fd)
        got))))

; The printer's width set to N, 255 a line with no end (LPTSWD)
(def %bx-printer-width!
  (fn (_ m n) ((m get (lit printer)) set! (lit width) (if (int= n 255) () n))))

; --- the screen -----------------------------------------------------------

; LINLEN, the screen's line width as WIDTH sets it, no more than its cells
(def %bx-linlen
  (fn (_ m)
    (let ((w (m get (lit width))) (cols (crt-cols (m get (lit crt)))))
      (if (or (null? w) (int< cols w)) cols w))))

; The escape that puts the terminal's cursor at ROW and COL, each from 0
(def %bx-cup
  (fn (_ row col)
    (Str8 append "\x1b[" (%bx-decimal (int+ row 1)) ";" (%bx-decimal (int+ col 1)) "H")))

; N's digits
(def %bx-decimal
  (fn (self n)
    (let ((d (bytes->str (list (int+ 48 (int% n 10))))))
      (if (int< n 10) d (Str8 append (self (int/ n 10)) d)))))

; The screen's cursor at ROW and COL, the terminal's with it
(def %bx-cursor!
  (fn (_ m row col)
    (crt-locate! (m get (lit crt)) row col)
    (m set! (lit col) col)
    ((m get (lit term)) (%bx-cup row col))))

; Parameter I of PARAMS, a byte (GETBYT), nil when not given; ?FC when it
; is the one BAD names as ending badly (SCNINT)
(def %bx-scnint
  (fn (_ m params bad i)
    (let ((e (List ref i params)))
      (let ((n (if (null? e) () (%bx-byte m (%bx-eval m e)))))
        (when (and (not (null? bad)) (int= bad i)) (%bx-fail "FC"))
        n))))

; CLS [N]: every cell blank and the cursor at the top left, the terminal
; cleared (CLRSCN), and in a graphics mode every pixel 0.  N is read and
; has no effect here.
(def %bx-cls
  (fn (_ m params bad)
    (%bx-scnint m params bad 0)
    (%bx-pixels-clear! m)
    (crt-clear! (m get (lit crt)))
    (m set! (lit col) 0)
    ((m get (lit term)) "\x1b[2J\x1b[H")
    (when (%bx-key-line? m) (%bx-key-line! m))
    ()))

; CSRLIN, the line the next character goes on, from 1 (GTLINE): the next
; line when the cursor is past the line's end, unless that scrolls
(def %bx-csrlin
  (fn (_ m)
    (let ((crt (m get (lit crt))))
      (let ((row (int+ (crt-row crt) 1)))
        (%bx-int m
          (if (and (not (int< (crt-col crt) (%bx-linlen m))) (int< row (crt-window crt))) (int+ row 1) row))))))

; POS, the column the next character goes in, from 1: 1 when the cursor
; is past the line's end (GIOSCN.ASM's POS)
(def %bx-pos
  (fn (_ m)
    (let ((col (crt-col (m get (lit crt)))))
      (%bx-int m (if (int< col (%bx-linlen m)) (int+ col 1) 1)))))

; LOCATE Y, X, CURSOR, START, STOP: the cursor at line Y and column X, each
; from 1 and the current one when not given, ?FC past the screen (GWSTS.ASM's
; LOCATE).  The cursor's look, CURSOR, START and STOP, is the OEM's CSRATR:
; each is read and has no effect here.
(def %bx-locate
  (fn (_ m params bad)
    (let ((crt (m get (lit crt))))
      (let ((y (let ((y (%bx-scnint m params bad 0))) (if (null? y) (int+ (crt-row crt) 1) y))))
        (when (or (int= y 0) (int< (crt-window crt) y)) (%bx-fail "FC"))
        (let ((x (let ((x (%bx-scnint m params bad 1))) (if (null? x) (int+ (crt-col crt) 1) x))))
          (when (or (int= x 0) (int< (%bx-linlen m) x)) (%bx-fail "FC"))
          (List for-each (fn (_ i) (%bx-scnint m params bad i)) (list 2 3 4))
          (%bx-cursor! m (int- y 1) (int- x 1))
          ())))))

; The ANSI colour of each of the screen's colours 0 to 7: black, blue,
; green, cyan, red, magenta, brown, white
(def %bx-ansi-colours (list 0 4 2 6 1 5 3 7))

; The escape that sets the terminal's colours to attribute ATTR's: its
; foreground, bright from 8, its background, and blinking at bit 7
(def %bx-sgr
  (fn (_ attr)
    (let ((fg (int& attr 15)) (bg (int& (int>> attr 4) 7)))
      (Str8 append "\x1b[0;"
        (%bx-decimal (int+ (if (int< fg 8) 30 90) (List ref (int& fg 7) %bx-ansi-colours)))
        ";" (%bx-decimal (int+ 40 (List ref bg %bx-ansi-colours)))
        (if (int= (int& attr 128) 0) "" ";5")
        "m"))))

; COLOR FORE, BACK, BORDER in text mode, as the OEM's SETCLR is documented
; for it (PC-BASIC's COLOR): FORE 0 to 31, 16 to 31 blinking; BACK 0 to 15,
; taken mod 8; BORDER 0 to 15, kept, with no border on a terminal.  One
; not given keeps what it was, and one at least must be.  ?FC else.  The
; attribute after is BACK times 16 plus FORE's colour, bit 7 for blinking,
; and the terminal is sent its colours.
(def %bx-color
  (fn (_ m params bad)
    (match
      ((int= (m get (lit mode)) 0) (%bx-color-text m params bad))
      ((int= (m get (lit mode)) 1) (%bx-color-palette m params bad))
      (#t (%bx-fail "FC")))))

; COLOR BACK, PALETTE in SCREEN 1, as PC-BASIC documents it: each 0 to
; 255, ?FC else, one at least, kept; BACK attribute 0's colour and
; PALETTE's evenness the colours of 1 to 3.  No pixel changes here.
(def %bx-color-palette
  (fn (_ m params bad)
    (let ((back (%bx-scnint m params bad 0)) (palette (%bx-scnint m params bad 1)))
      (%bx-scnint m params bad 2)
      (when (and (null? back) (null? palette)) (%bx-fail "FC"))
      (unless (null? back) (m set! (lit background) back))
      (unless (null? palette) (m set! (lit palette) palette))
      ())))

(def %bx-color-text
  (fn (_ m params bad)
    (let ((crt (m get (lit crt))))
      (let ((attr (crt-attr crt)))
        (let ((fore (%bx-scnint m params bad 0)) (back (%bx-scnint m params bad 1))
              (border (%bx-scnint m params bad 2)))
          (when (and (null? fore) (null? back) (null? border)) (%bx-fail "FC"))
          (when (and (not (null? fore)) (int< 31 fore)) (%bx-fail "FC"))
          (when (and (not (null? back)) (int< 15 back)) (%bx-fail "FC"))
          (when (and (not (null? border)) (int< 15 border)) (%bx-fail "FC"))
          (let ((fore (if (null? fore) (int+ (int& attr 15) (int>> (int& attr 128) 3)) fore))
                (back (if (null? back) (int& (int>> attr 4) 7) (int& back 7))))
            (unless (null? border) (m set! (lit border) border))
            (crt-attr! crt (int+ (int+ (int* (int>> fore 4) 128) (int* back 16)) (int& fore 15)))
            ((m get (lit term)) (%bx-sgr (crt-attr crt)))
            ()))))))

; --- the function keys ----------------------------------------------------

; The keys' texts (STRTAB), each a list of bytes, are the dialect's until
; KEY N, TEXT sets one.  The key line (KEYSW) is the screen's last, and
; with it on, text stays on the lines above.  The terminal is held to that
; by its scroll region, set only while a line typed runs: the session may
; end at the prompt with nothing to undo it, so the region is let go there
; and the terminal drawn again from the cells at the next line.

; The byte a key's text shows for B (KEYDCH): < for a return or a line
; feed; another control character has no glyph here and shows as a blank
(def %bx-key-glyph
  (fn (_ b) (match ((or (int= b 13) (int= b 10)) 60) ((or (int< b 32) (int= b 127)) 32) (#t b))))

; TEXT written at COL of the key line, in the cells in attribute ATTR
(def %bx-key-put!
  (fn (_ crt col attr text)
    (crt-locate! crt (int- (crt-rows crt) 1) col)
    (crt-attr! crt attr)
    (crt-write! crt text)))

; The key line drawn when it is on, blank when off (KEYDSP), the cursor
; left where it was.  A key takes 8 columns, as PC-BASIC has the OEM's
; FKYFMT: its number's last digit, 6 bytes of its text in reverse, and a
; blank, as many keys as the line's width has room for.
(def %bx-key-line!
  (fn (_ m)
    (let ((crt (m get (lit crt))) (term (m get (lit term))) (keys (m get (lit keys))))
      (let ((row (crt-row crt)) (col (crt-col crt)) (attr (crt-attr crt)))
        (let ((reverse (int+ (int* (int& attr 7) 16) (int& (int>> attr 4) 7)))
              (room (int/ (%bx-linlen m) 8)))
          (%bx-key-put! crt 0 attr (Str8 repeat (crt-cols crt) " "))
          (term (Str8 append (%bx-cup (int- (crt-rows crt) 1) 0) "\x1b[K"))
          (when (m get (lit key-line))
            (List for-each
              (fn (_ i)
                (let ((digit (%bx-decimal (int% (int+ i 1) 10)))
                      (text (bytes->str
                              (List take 6 (List append (List map %bx-key-glyph (Vector ref i keys)) (List map (fn (_ j) 32) (List range 0 6)))))))
                  (%bx-key-put! crt (int* i 8) attr digit)
                  (%bx-key-put! crt (int+ (int* i 8) 1) reverse text)
                  (term (Str8 append digit "\x1b[7m" text "\x1b[27m "))))
              (List range 0 (if (int< room (Vector length keys)) room (Vector length keys)))))
          (crt-attr! crt attr)
          (crt-locate! crt row col)
          (term (%bx-cup row col)))))))

; Row ROW of the screen's cells as the terminal is sent it, from its start
; to its last cell that shows on ATTR's background, ATTR the terminal's
; attribute before and after
(def %bx-row-shown
  (fn (_ crt row attr)
    (let ((end (fn (self n)
                 (if (or (int= n 0) (not (int= (crt-at crt row (int- n 1)) 32))
                         (not (int= (int& (crt-attr-at crt row (int- n 1)) 112) (int& attr 112))))
                   n (self (int- n 1))))))
      (let ((n (end (crt-cols crt))))
        (let ((go (fn (self i was acc)
                    (if (int= i n) (List reverse (if (int= was attr) acc (pair (%bx-sgr attr) acc)))
                      (let ((a (crt-attr-at crt row i)))
                        (self (int+ i 1) a
                          (pair (bytes->str (list (crt-at crt row i))) (if (int= a was) acc (pair (%bx-sgr a) acc)))))))))
          (if (int= n 0) "" (Str8 append (%bx-cup row 0) (Str8 join "" (go 0 attr ())))))))))

; The terminal cleared and drawn from the screen's cells, held to the lines
; above the key line, and the key line drawn
(def %bx-screen-hold!
  (fn (_ m)
    (let ((crt (m get (lit crt))))
      ((m get (lit term))
        (Str8 append "\x1b[r\x1b[2J"
          (Str8 join "" (List map (fn (_ row) (%bx-row-shown crt row (crt-attr crt))) (List range 0 (crt-window crt))))
          "\x1b[1;" (%bx-decimal (crt-window crt)) "r"))
      (%bx-key-line! m))))

; The terminal's scroll region let go, which moves its cursor, and that
; put back
(def %bx-screen-free!
  (fn (_ m)
    (let ((crt (m get (lit crt))))
      ((m get (lit term)) (Str8 append "\x1b[r" (%bx-cup (crt-row crt) (crt-col crt)))))))

(def %bx-key-line? (fn (_ m) (m get-or #f (lit key-line))))

; KEY ON and KEY OFF (KEYON, KEYOF), nothing when it is so already.  Text
; on the last line moves up with the rest to make room for the keys.
(def %bx-key-line-set!
  (fn (_ m on)
    (let ((crt (m get (lit crt))))
      (match
        ((eq? on (%bx-key-line? m)) ())
        (on
          (let ((col (crt-col crt)) (last (int- (crt-rows crt) 1)))
            (when (int= (crt-row crt) last)
              (crt-write! crt "\n")
              (crt-locate! crt (int- last 1) col))
            (crt-window! crt last)
            (m set! (lit key-line) #t)
            (%bx-screen-hold! m)))
        (#t
          (do (m set! (lit key-line) #f)
              (crt-window! crt (crt-rows crt))
              ((m get (lit term)) "\x1b[r")
              (%bx-key-line! m))))
      ())))

; KEY N, TEXT (KEYS): key N's text, 15 bytes at most and none from a zero
; byte on, which ends it in STRTAB; ?FC for a key there is not
(def %bx-key-text
  (fn (_ m n text)
    (let ((n (%bx-byte m (%bx-eval m n))) (keys (m get (lit keys))))
      (when (or (int= n 0) (int< (Vector length keys) n)) (%bx-fail "FC"))
      (let ((go (fn (self bs left)
                  (if (or (null? bs) (int= left 0) (int= (first bs) 0)) ()
                    (pair (first bs) (self (rest bs) (int- left 1)))))))
        (Vector set! (int- n 1) (go (%bx-string (%bx-eval m text)) 15) keys))
      (when (%bx-key-line? m) (%bx-key-line! m))
      ())))

; KEY LIST (KEYLST): F, the key's number, a blank and its text, a line
; each.  A return shows as the key line's <: GW-BASIC writes byte 27, an
; arrow on its screen and the start of an escape on a terminal.
(def %bx-key-list
  (fn (_ m)
    (let ((keys (m get (lit keys))))
      (List for-each
        (fn (_ i)
          (%bx-out m (Str8 append "F" (%bx-decimal (int+ i 1)) " "
                       (bytes->str (List map (fn (_ b) (if (int= b 13) 60 b)) (Vector ref i keys)))))
          (%bx-newline m))
        (List range 0 (Vector length keys)))
      ())))

; --- ctrl-c ---------------------------------------------------------------

; A machine's broken, when it has one, answers whether ctrl-c was pressed
; since it was last asked.  It is asked before each statement (CHKINT), and
; inside those that may run long, so a statement is left only where it may
; be run again; the run ends there as at a STOP (CNTCCN, STPEND).
(def %bx-look!
  (fn (_ m)
    (let ((broken (m get-or () (lit broken))))
      (when (and (not (null? broken)) (broken)) (Err raise (lit basic-break) "")))))

; The run left at ctrl-c: the keys waiting and the sound dropped (ITSCTC),
; no function running, and CONT to start the statement again.  The line
; typed has nothing to continue, and some dialects say nothing of it.
(def %bx-broken
  (fn (_ m)
    (%bx-keys-forget! m)
    (%bx-sound-reset! m)
    (m set! (lit frame) ())
    (match
      ((not (null? (m get (lit line)))) (do (m set! (lit cont) (m get (lit running))) (lit stop)))
      (((m get (lit dialect)) get-or #t (lit direct-break)) (lit stop))
      (#t (lit end)))))

; %bx-look! between the lines of a LIST, which is left as the line typed is
; where a break there is not told (LIST4)
(def %bx-look-listing!
  (fn (_ m)
    (let ((line (m get (lit line))))
      (unless ((m get (lit dialect)) get-or #t (lit direct-break)) (m set! (lit line) ()))
      (%bx-look! m)
      (m set! (lit line) line))))

; What a statement answers that had no reply: it ends the run, as a break
; when ctrl-c was why
(def %bx-unanswered (fn (_ m) (%bx-look! m) (lit end)))

; --- the keyboard while a program runs -------------------------------------

; A machine's poll, when it has one, answers the next key pressed without
; waiting for it: a byte, the name of a key that sends none (up, f1), or nil
; when there is none.  The dialect's key-codes name those keys, each (NAME
; TRAP CODE): TRAP its number in KEY(N), nil for one that is not trapped,
; and CODE the byte INKEY$ gives after a zero byte.
;
; A key read is a byte or its key-codes entry.  Those the traps let by wait
; in m 'key-queue; m 'key-text is what is left of a function key's text.

; The queue emptied, and a function key's text left off (KYBINI)
(def %bx-keys-forget!
  (fn (_ m)
    (m set! (lit key-queue) ())
    (m set! (lit key-text) ())))

; What a key's trap is, in bits (BIMISC.ASM): on, stopped, and requested,
; the key pressed and its routine not yet run
(def %bx-event-on 1)
(def %bx-event-stop 2)
(def %bx-event-request 4)

; Every trap off and with no line (INITRP).  m 'events is whether a KEY(N)
; has run since: until one has there is nothing to look for.  m 'event-asked
; is whether a trap may be due, so the traps are not gone through at every
; statement (ONGSBF).
(def %bx-events-init!
  (fn (_ m)
    (let ((n ((m get (lit dialect)) get-or 0 (lit key-traps))))
      (m set! (lit events) #f)
      (m set! (lit event-asked) #f)
      (m set! (lit event-flags) (Vector make n 0))
      (m set! (lit event-lines) (Vector make n ())))))

(def %bx-event-flags (fn (_ m i) (Vector ref i (m get (lit event-flags)))))
(def %bx-event-flags!
  (fn (_ m i flags)
    (m set! (lit event-asked) #t)
    (Vector set! i flags (m get (lit event-flags)))))
(def %bx-event-on? (fn (_ m i) (int= (int& (%bx-event-flags m i) %bx-event-on) %bx-event-on)))

; KEY(N) ON, OFF or STOP (SEVSTT), N 0 for every key; ?FC past the last.
; ON keeps a request made while stopped (ONTRP), and OFF drops one (OFFTRP).
(def %bx-key-trap
  (fn (_ m n how)
    (let ((n (%bx-byte m (%bx-eval m n))) (count (Vector length (m get (lit event-flags)))))
      (when (int< count n) (%bx-fail "FC"))
      (let ((mark (fn (_ i)
                    (let ((flags (%bx-event-flags m i)))
                      (%bx-event-flags! m i
                        (match
                          ((eq? how (lit on)) (int| (int& flags %bx-event-request) %bx-event-on))
                          ((eq? how (lit off)) 0)
                          (#t (int| flags %bx-event-stop))))))))
        (if (int= n 0) (List for-each mark (List range 0 count)) (mark (int- n 1))))
      (m set! (lit events) #t)
      ())))

; ON KEY(N) GOSUB LINE (ONGOTP, SETGSB): ?FC for no such key, ?US for no
; such line, and line 0 is none
(def %bx-on-key
  (fn (_ m n line)
    (let ((n (%bx-byte m (%bx-eval m n))) (lines (m get (lit event-lines))))
      (when (or (int= n 0) (int< (Vector length lines) n)) (%bx-fail "FC"))
      (unless (int= line 0) (%bx-find m line))
      (Vector set! (int- n 1) (if (int= line 0) () line) lines)
      (m set! (lit event-asked) #t)
      ())))

; The first key whose trap is on, not stopped and requested, and has a line
; (GOTRP); nil for none, in an error's routine and for the line typed.  None
; is due after that until a trap or its line is changed.
(def %bx-event-due
  (fn (_ m)
    (if (or (not (m get (lit event-asked))) (m get-or #f (lit in-error)) (null? (m get (lit line)))) ()
      (let ((lines (m get (lit event-lines))) (flags (m get (lit event-flags)))
            (ready (int| %bx-event-on %bx-event-request)))
        (let ((go (fn (self i)
                    (match
                      ((int= i (Vector length lines)) (do (m set! (lit event-asked) #f) ()))
                      ((and (int= (Vector ref i flags) ready) (not (null? (Vector ref i lines)))) i)
                      (#t (self (int+ i 1)))))))
          (go 0))))))

; The trap of key I, which is due, taken: stopped until its routine's
; RETURN, which goes back to POS (GOTRP).  Answers the routine's position.
(def %bx-event-take!
  (fn (_ m i pos)
    (let ((to (%bx-goto m (Vector ref i (m get (lit event-lines))))))
      (%bx-event-flags! m i (int| %bx-event-on %bx-event-stop))
      (%bx-push-gosub! m pos i)
      to)))

; Key I's trap no longer stopped, its routine done, if it is still on
; (RSTTRP); I is nil for a GOSUB statement's RETURN
(def %bx-event-again!
  (fn (_ m i)
    (unless (or (null? i) (not (%bx-event-on? m i)))
      (%bx-event-flags! m i (int& (%bx-event-flags m i) (int| %bx-event-on %bx-event-request))))))

; The next key pressed that is not trapped, nil when there is none.  A key
; whose trap is on, or stopped, requests it and is not read (KEYTRP), in a
; program only; one with no key-codes entry is passed over (INKMAP).
(def %bx-key-next
  (fn (self m)
    (let ((poll (m get-or () (lit poll))))
      (let ((k (if (null? poll) () (poll))))
        (if (or (null? k) (number? k)) k
          (let ((key (List find (fn (_ e) (eq? (first e) k)) (%bx-dialect m (lit key-codes)))))
            (let ((trap (if (null? key) () (List second key))))
              (match
                ((null? key) (self m))
                ((and (not (null? trap)) (not (null? (m get (lit line)))) (%bx-event-on? m (int- trap 1)))
                  (do (%bx-event-flags! m (int- trap 1)
                        (int| (%bx-event-flags m (int- trap 1)) %bx-event-request))
                      (self m)))
                (#t key)))))))))

; The bytes the queue takes, one less than its size (KYBQSZ, PUTQ)
(def %bx-key-room 31)

; Once a KEY(N) has run, the keys pressed looked at before each statement
; (CHKINT).  A key takes two bytes of the queue when it sends none, and is
; dropped when fewer than three are free (LFTQ).
(def %bx-event-poll!
  (fn (_ m)
    (when (m get (lit events))
      (let ((go (fn (self)
                  (let ((k (%bx-key-next m)))
                    (unless (null? k)
                      (let ((free (List fold (fn (_ n k) (int- n (if (number? k) 1 2))) %bx-key-room (m get (lit key-queue)))))
                        (unless (int< free (if (number? k) 1 3))
                          (m set! (lit key-queue) (List append (m get (lit key-queue)) (list k)))))
                      (self))))))
        (go)))))

; INKEY$ (INKEY): the next key's character, nothing when none is waiting.
; A function key gives its text a character a time; one with no text, and
; any other key that sends no byte, gives a zero byte and its code.
(def %bx-inkey
  (fn (_ m)
    (let ((text (m get (lit key-text))) (queue (m get (lit key-queue))))
      (if (not (null? text))
        (do (m set! (lit key-text) (rest text)) (%bx-text (list (first text))))
        (let ((k (if (null? queue) (%bx-key-next m)
                   (do (m set! (lit key-queue) (rest queue)) (first queue)))))
          (match
            ((null? k) (%bx-text ()))
            ((number? k) (%bx-text (list k)))
            (#t
              (let ((trap (List second k)) (keys (m get (lit keys))))
                (let ((text (if (or (null? trap) (int< (Vector length keys) trap)) () (Vector ref (int- trap 1) keys))))
                  (if (null? text) (%bx-text (list 0 (List third k)))
                    (do (m set! (lit key-text) (rest text)) (%bx-text (list (first text))))))))))))))

; --- graphics -------------------------------------------------------------

; The screen's graphics modes are the OEM's (SCRSTT, PIXSIZ, MAPXYC, SETC,
; READC), not in the source: the dialect's, each (MODE COLS ROWS TOP
; WIDTH), TOP its highest attribute and WIDTH its text's.  The machine
; keeps the pixels, and a machine's draw, when it has one, is called with
; each change: (mode MODE COLS ROWS), (clear) and (pixel X Y ATTR).

; The current mode's (MODE COLS ROWS TOP WIDTH), nil in text mode
(def %bx-graphics-mode
  (fn (_ m)
    (let ((mode (m get-or 0 (lit mode))))
      (List find (fn (_ g) (int= (first g) mode)) ((m get (lit dialect)) get-or () (lit graphics))))))

(def %bx-drawn
  (fn (_ m . event)
    (let ((draw (m get-or () (lit draw)))) (unless (null? draw) (apply draw event)))))

(def %bx-pixels-clear!
  (fn (_ m)
    (let ((p (m get (lit pixels))))
      (unless (null? p) (pixels-clear! p) (%bx-drawn m (lit clear))))))

; SCREEN MODE, BURST, APAGE, VPAGE (SCRSTT), as PC-BASIC documents the
; IBM's: one at least, ?MO else; each 0 to 255 and the current one when
; not given; MODE 0 or one of the dialect's, BURST any, and the pages 0,
; the one page kept here; ?FC else.  A new mode, or BURST from 0 to not
; or back, clears the screen; a graphics mode sets the text's width and
; puts the last point at the screen's middle.
(def %bx-screen-mode
  (fn (_ m params bad)
    (when (List all? (fn (_ e) (null? e)) params) (%bx-fail "MO"))
    (let ((mode (%bx-scnint m params bad 0)) (burst (%bx-scnint m params bad 1)))
      (List for-each (fn (_ i) (let ((n (%bx-scnint m params bad i))) (unless (or (null? n) (int= n 0)) (%bx-fail "FC"))))
        (list 2 3))
      (let ((mode (if (null? mode) (m get (lit mode)) mode)) (burst (if (null? burst) (m get (lit burst)) burst)))
        (let ((g (List find (fn (_ g) (int= (first g) mode)) ((m get (lit dialect)) get-or () (lit graphics)))))
          (when (and (null? g) (not (int= mode 0))) (%bx-fail "FC"))
          (let ((changed (or (not (int= mode (m get (lit mode))))
                             (not (eq? (int= burst 0) (int= (m get (lit burst)) 0))))))
            (m set! (lit mode) mode)
            (m set! (lit burst) burst)
            (when changed
              (if (null? g) (m set! (lit pixels) ())
                (let ((cols (List second g)) (rows (List third g)))
                  (m set! (lit pixels) (pixels-make cols rows))
                  (%bx-graphics-home! m)
                  (m set! (lit attr) (List ref 3 g))
                  (%bx-screen-width! m (List ref 4 g))))
              (%bx-drawn m (lit mode) mode (if (null? g) 0 (List second g)) (if (null? g) 0 (List third g)))
              (crt-clear! (m get (lit crt)))
              (m set! (lit col) 0)
              ((m get (lit term)) "\x1b[2J\x1b[H")
              (when (%bx-key-line? m) (%bx-key-line! m)))
            ()))))))

; The last point at the screen's middle in a graphics mode, at CLEAR
; (GRPRST) and a new mode (GRPINI)
(def %bx-graphics-home!
  (fn (_ m)
    (let ((g (%bx-graphics-mode m)))
      (unless (null? g)
        (m set! (lit gx) (int/ (List second g) 2))
        (m set! (lit gy) (int/ (List third g) 2))))))

; CLEAR's graphics (GRPRST): DRAW's scale and angle 0, the last point at
; the middle and the attribute the mode's highest
(def %bx-graphics-reset!
  (fn (_ m)
    (m set! (lit draw-scale) 0)
    (m set! (lit draw-angle) 0)
    (%bx-graphics-home! m)
    (let ((g (%bx-graphics-mode m))) (m set! (lit attr) (if (null? g) 0 (List ref 3 g))))))

; The mode G's aspect as a single, 4 * ROWS / (3 * COLS) as PC-BASIC
; computes it, GTASPC being the OEM's
(def %bx-screen-aspect
  (fn (_ m g)
    (let ((whole (fn (_ n) ((%bx-kit m (lit fit)) 4 ((%bx-kit m (lit int)) n)))))
      ((%bx-kit m (lit div)) (whole (int* 4 (List third g))) (whole (int* 3 (List second g)))))))

; N as 16 bits with a sign, as ADD leaves a coordinate
(def %bx-word-wrap
  (fn (_ n) (let ((w (int& n 65535))) (if (int< w 32768) w (int- w 65536)))))

; The point [STEP] (X, Y) as (X . Y), each an integer (GETIN2), STEP's
; from the last point; the last point after it (SCAND)
(def %bx-point-at
  (fn (_ m step x y)
    (let ((x ((%bx-kit m (lit integer)) (%bx-number (%bx-eval m x))))
          (y ((%bx-kit m (lit integer)) (%bx-number (%bx-eval m y)))))
      (let ((x (if step (%bx-word-wrap (int+ (m get (lit gx)) x)) x))
            (y (if step (%bx-word-wrap (int+ (m get (lit gy)) y)) y)))
        (m set! (lit gx) x)
        (m set! (lit gy) y)
        (pair x y)))))

; PSET and PRESET [STEP] (X, Y) [, ATTR] (PSETC, ATRENT): ATTR 0 to 255,
; ?FC else, PSET's the mode's highest when not given and PRESET's 0; past
; the highest the highest, as PC-BASIC documents it (SETATR).  ?FC in
; text mode (PIXSIZ); a point off the screen is not drawn (SCALXY).
(def %bx-pset
  (fn (_ m step x y attr preset)
    (let ((p (%bx-point-at m step x y)))
      (let ((a (%bx-attr! m attr preset)) (pixels (m get (lit pixels))))
        (when (pixels-in? pixels (first p) (rest p)) (%bx-plot! m (first p) (rest p) a))
        ()))))

; The attribute ATTR names, as ATRENT reads it: 0 to 255, ?FC else, the
; mode's highest when not given or PRESET's 0; past the highest the
; highest, as PC-BASIC documents it (SETATR).  ?FC in text mode (PIXSIZ).
(def %bx-attr
  (fn (_ m attr preset)
    (let ((a (if (null? attr) () (%bx-byte m (%bx-eval m attr)))) (g (%bx-graphics-mode m)))
      (when (null? g) (%bx-fail "FC"))
      (let ((top (List ref 3 g)))
        (match ((null? a) (if preset 0 top)) ((int< top a) top) (#t a))))))

; The attribute as %bx-attr reads it, made the current one (SETATR's
; ATRBYT), the one DRAW draws in
(def %bx-attr!
  (fn (_ m attr preset)
    (let ((a (%bx-attr m attr preset))) (m set! (lit attr) a) a)))

(def %bx-plot!
  (fn (_ m x y a)
    (pixels-set! (m get (lit pixels)) x y a)
    (%bx-drawn m (lit pixel) x y a)))

; The point P on the screen, each coordinate past an edge taken to it
; (SCALXY, "JUST TRUNCATE")
(def %bx-clip
  (fn (_ m p)
    (let ((pixels (m get (lit pixels)))
          (in (fn (_ n hi) (match ((int< n 0) 0) ((int< n hi) n) (#t (int- hi 1))))))
      (pair (in (first p) (pixels-cols pixels)) (in (rest p) (pixels-rows pixels))))))

; The line from A to B in attribute ATTR, each clipped, as DOGRPH and LINLP3
; draw it: from the end with the smaller Y, a step along the axis that
; changes more each point and along the other when the sum of its change,
; begun at half the larger, reaches the larger
(def %bx-draw-line
  (fn (_ m a b attr)
    (let ((a (%bx-clip m a)) (b (%bx-clip m b)))
      (let ((a (if (int< (rest b) (rest a)) b a)) (b (if (int< (rest b) (rest a)) a b)))
        (let ((dx (let ((d (int- (first b) (first a)))) (if (int< d 0) (int- 0 d) d)))
              (dy (int- (rest b) (rest a)))
              (sx (if (int< (first b) (first a)) -1 1)))
          (let ((major (if (int< dy dx) dx dy)) (minor (if (int< dy dx) dy dx)) (x-major (int< dy dx)))
            (let ((go (fn (self x y sum n)
                        (unless (int= n 0)
                          (%bx-plot! m x y attr)
                          (let ((sum (int+ sum minor)))
                            (let ((step (not (int< sum major))))
                              (let ((sum (if step (int- sum major) sum))
                                    (x (if (if x-major #t step) (int+ x sx) x))
                                    (y (if (if x-major step #t) (int+ y 1) y)))
                                (self x y sum (int- n 1)))))))))
              (go (first a) (rest a) (int>> major 1) (int+ major 1)))))))))

; LINE [[STEP] (X1, Y1)] - [STEP] (X2, Y2) [, [ATTR] [, B[F]]] (GLINE):
; from the last point when the first is not given; a line, or with B the
; box with those corners, its sides as BOXLIN draws them, or with BF the
; box filled (DOBOXF), each clipped.  The last point is the second.
(def %bx-gline
  (fn (_ m from to attr box)
    (let ((a (if (null? from) (pair (m get (lit gx)) (m get (lit gy))) (%bx-point-at m (first from) (List second from) (List third from)))))
      (let ((b (%bx-point-at m (first to) (List second to) (List third to))))
        (let ((c (%bx-attr! m attr #f)))
          (match
            ((null? box) (%bx-draw-line m a b c))
            ((eq? box (lit b))
              (do (%bx-draw-line m (pair (first a) (rest b)) b c)
                  (%bx-draw-line m a (pair (first b) (rest a)) c)
                  (%bx-draw-line m (pair (first b) (rest a)) b c)
                  (%bx-draw-line m a (pair (first a) (rest b)) c)))
            (#t
              (let ((a (%bx-clip m a)) (b (%bx-clip m b)))
                (let ((x0 (if (int< (first b) (first a)) (first b) (first a)))
                      (x1 (if (int< (first b) (first a)) (first a) (first b)))
                      (y0 (if (int< (rest b) (rest a)) (rest b) (rest a)))
                      (y1 (if (int< (rest b) (rest a)) (rest a) (rest b))))
                  (List for-each
                    (fn (_ y) (List for-each (fn (_ x) (%bx-plot! m x y c)) (List range x0 (int+ x1 1))))
                    (List range y0 (int+ y1 1)))))))
          ())))))

; CIRCLE [STEP] (X, Y), R [, [ATTR] [, [START] [, [END] [, ASPECT]]]]
; (CIRCLE, CIRCLP, CPLOT8, CGTCNT), in 16-bit words as the 8086 does it.
; R is CINT'd; N, the points in an eighth, is R * SQR(2)/2 CINT'd, and an
; angle is a count of points from the right, 8N the whole way round: its
; size over 2 * PI times 8N, ?FC past the whole; a negative one draws a
; line to the centre from its end.  START 0 and END the last word when not
; given; with END below START the arc outside them is drawn.  ASPECT
; scales Y, or past 1 its inverse scales X, as a fraction of 256 (SCALE).
; Not given, it is the mode's 4 * ROWS / (3 * COLS) as PC-BASIC computes
; it, GTASPC being the OEM's.  The last point is the centre.
(def %bx-circle
  (fn (_ m at r attr start end aspect)
    (let ((c (%bx-point-at m (first at) (List second at) (List third at)))
          (k (fn (_ key) (%bx-kit m key)))
          (word (fn (_ n) (int& n 65535))))
      (let ((single (fn (_ v) ((k (lit fit)) 4 v)))
            (integer (k (lit integer)))
            (mul (k (lit mul)))
            (from (fn (_ bytes) ((k (lit from-bytes)) 4 bytes))))
        (let ((whole (fn (_ n) (single ((k (lit int)) n))))
              (past-one (fn (_ v) (int< 0 ((k (lit cmp)) v (single ((k (lit int)) 1)))))))
          (let ((r (integer (%bx-number (%bx-eval m r)))))
            ; SQR(2)/2 and 1/(2*PI) as MOVRI loads them, the exponent last
            (let ((n (word (integer (mul (whole r) (from (list 243 4 53 128))))))
                  (a (%bx-attr! m attr #f)))
              (let ((count (fn (_ e default)
                             (if (null? e) (pair default #f)
                               (let ((v (single (%bx-number (%bx-eval m e)))))
                                 (let ((neg (int< ((k (lit cmp)) v (k (lit zero))) 0)))
                                   (let ((f (mul (if neg ((k (lit abs)) v) v) (from (list 131 249 34 126)))))
                                     (when (past-one f) (%bx-fail "FC"))
                                     (pair (word (integer (mul f (whole (%bx-word-wrap (int* n 8)))))) neg))))))))
                (let ((s (count start 0)))
                  (let ((e (count end 65535)) (g (%bx-graphics-mode m)))
                    (let ((v (if (null? aspect)
                               (%bx-screen-aspect m g)
                               (single (%bx-number (%bx-eval m aspect))))))
                      (let ((scale-x (past-one v)))
                        (let ((w (word (integer (mul (if scale-x ((k (lit div)) (whole 1) v) v) (whole 256))))))
                          (%bx-circle-draw m c (word (int* 2 r)) n a s e scale-x (int& w 255) (int>> w 8)))))))))))))))

; CIRCLE's points from the centre C, X the radius doubled, N the points in
; an eighth, START and END (COUNT . LINE?) and the aspect's bytes LO and HI
(def %bx-circle-draw
  (fn (_ m c x n a start end scale-x lo hi)
    (let ((word (fn (_ v) (int& v 65535)))
          (swap (int< (first end) (first start)))
          (pixels (m get (lit pixels))))
      (let ((s (if swap (first end) (first start))) (e (if swap (first start) (first end)))
            (ls (if swap (rest end) (rest start))) (le (if swap (rest start) (rest end)))
            (scale (fn (_ v) (match ((not (int= lo 0)) (int& (int>> (int+ (int* v lo) 128) 8) 65535)) ((int= hi 0) 0) (#t v)))))
        (let ((point (fn (_ dx dy pc)
                       (let ((p (pair (%bx-word-wrap (int+ (first c) dx)) (%bx-word-wrap (int+ (rest c) dy))))
                             (pc (word pc)))
                         (let ((how (match
                                      ((int= s pc) (if ls (lit line) (lit plot)))
                                      ((int< pc s) (if swap (lit plot) ()))
                                      ((int= e pc) (if le (lit line) (lit plot)))
                                      ((int< pc e) (if swap () (lit plot)))
                                      (#t (if swap (lit plot) ())))))
                           (match
                             ((eq? how (lit line)) (%bx-draw-line m p c a))
                             ((and (eq? how (lit plot)) (pixels-in? pixels (first p) (rest p))) (%bx-plot! m (first p) (rest p) a))
                             (#t ())))))))
          (let ((eight (fn (_ hx hy)
                         (let ((p (if scale-x (scale hx) hx)) (q (if scale-x hy (scale hy)))
                               (cc (if scale-x (scale hy) hy)) (d (if scale-x hx (scale hx))))
                           (point p (int- 0 q) hy)
                           (point (int- 0 cc) (int- 0 d) (int+ hy (int* 2 n)))
                           (point (int- 0 p) q (int+ hy (int* 4 n)))
                           (point cc d (int+ hy (int* 6 n)))
                           (point cc (int- 0 d) (int- (int* 2 n) hy))
                           (point (int- 0 p) (int- 0 q) (int- (int* 4 n) hy))
                           (point (int- 0 cc) d (int- (int* 6 n) hy))
                           (point p q (int- (int* 8 n) hy))))))
            ; Y and X doubled, a bit for rounding; the sum of 2Y + 1 each
            ; step, X down one and the sum down 2X - 1 when it is not
            ; negative; the eight points at each even Y, until Y reaches X
            (let ((go (fn (self x y sum)
                        (let ((even (int= (int& y 1) 0)))
                          (when even (eight (int>> (word (int+ x 1)) 1) (int>> (int+ y 1) 1)))
                          (unless (and even (not (int< y x)))
                            (let ((sum (word (int+ sum (int+ (int* 2 y) 1)))))
                              (let ((down (int< sum 32768)))
                                (self (if down (word (int- x 1)) x) (word (int+ y 1))
                                      (if down (word (int- sum (int- (int* 2 x) 1))) sum)))))))))
              (go x 0 0)
              ())))))))

; PAINT [STEP] (X, Y) [, [ATTR] [, BORDER]] (PAINT): ATTR as PSET's,
; BORDER ATTR when not given, else read as ATTR is, as PC-BASIC documents
; it (PNTINI being the OEM's); ?FC with the point off the screen (CHKRNG).
; The last point is the point.
(def %bx-paint
  (fn (_ m at attr border)
    (let ((p (%bx-point-at m (first at) (List second at) (List third at))))
      (let ((a (%bx-attr! m attr #f)))
        (let ((b (if (null? border) a (%bx-attr m border #f))) (pixels (m get (lit pixels))))
          (unless (pixels-in? pixels (first p) (rest p)) (%bx-fail "FC"))
          (%bx-fill m pixels a b (first p) (rest p))
          ())))))

; The fill from X, Y in A up to B, as PAINT's loop runs it: a queue of
; entries (X Y COUNT UP?), each the left end of a run painted on the row
; beside it and the run's length.  A row is scanned right from X, passing
; over up to COUNT - 1 of B, then painted right to B or the edge, then left
; from where it began (SCANR, SCANL, the OEM's, as the loop reads them).
; A run with a pixel changed queues the row beyond it; the row it came
; from gets an entry for a run past its ends by 2 or more (the overhangs),
; and the rest of the COUNT is scanned on to the right.
(def %bx-fill
  (fn (_ m pixels a b x0 y0)
    (let ((cols (pixels-cols pixels)) (rows (pixels-rows pixels)))
      (let ((border? (fn (_ x y) (int= (pixels-at pixels x y) b)))
            (paint! (fn (_ x y) (if (int= (pixels-at pixels x y) a) #f (do (%bx-plot! m x y a) #t)))))
        ; to the right: (END SKIP MOVED CHANGED? START)
        (let ((scan-right
                (fn (_ x y skip)
                  (let ((run (fn (self x n changed start skip)
                               (if (and (int< x cols) (not (border? x y)))
                                 (let ((c (paint! x y))) (self (int+ x 1) (int+ n 1) (or c changed) start skip))
                                 (list x skip n changed start)))))
                    (let ((pass (fn (self x skip)
                                  (match
                                    ((not (int< x cols)) (list x skip 0 #f x))
                                    ((border? x y)
                                      (let ((skip (int- skip 1))) (if (int= skip 0) (list x 0 0 #f x) (self (int+ x 1) skip))))
                                    (#t (run x 0 #f x skip))))))
                      (pass x skip)))))
              ; to the left of START: (LEFTMOST MOVED CHANGED?)
              (scan-left
                (fn (_ start y)
                  (let ((go (fn (self x changed)
                              (if (and (not (int< x 0)) (not (border? x y)))
                                (let ((c (paint! x y))) (self (int- x 1) (or c changed)))
                                (list (int+ x 1) (int- (int- start 1) x) changed)))))
                    (go (int- start 1) #f)))))
          ; the row Y from X: the entries it queues
          (let ((row (fn (_ x y count up)
                       (let ((r (scan-right x y count)))
                         (if (int= (List third r) 0) ()
                           (let ((l (scan-left (List ref 4 r) y)))
                             (let ((left (first l)) (lm (List second l)))
                               (let ((acc (List append
                                            (if (and (List third l) (int< 1 lm)) (list (list left y lm (not up))) ())
                                            (if (or (List third l) (List ref 3 r)) (list (list left y (int+ (List third r) lm) up)) ())))
                                     (on (fn (self cur skip moved acc)
                                           (let ((rem (int- skip moved)))
                                             (match
                                               ((int= rem 0) acc)
                                               ((int< rem 0)
                                                 (let ((o (int- (int- 0 rem) 1)))
                                                   (if (int< o 1) acc (List append acc (list (list (int- cur o) y o (not up)))))))
                                               (#t
                                                 (let ((r (scan-right cur y rem)))
                                                   (if (int= (List third r) 0) acc
                                                     (self (first r) (List second r) (List third r)
                                                       (if (List ref 3 r) (List append acc (list (list (List ref 4 r) y (List third r) up))) acc))))))))))
                                 (on (first r) (List second r) (List third r) acc)))))))))
            (let ((entry (fn (_ e)
                           (let ((y (if (List ref 3 e) (int- (List second e) 1) (int+ (List second e) 1))))
                             (if (and (not (int< y 0)) (int< y rows)) (row (first e) y (List third e) (List ref 3 e)) ())))))
              (let ((r (scan-right x0 y0 1)))
                (unless (int= (List third r) 0)
                  (let ((l (scan-left (List ref 4 r) y0)))
                    (let ((first-entry (list (first l) y0 (int+ (List third r) (List second l)))))
                      (let ((go (fn (self front back)
                                  (match
                                    ((not (null? front))
                                      (do (%bx-look! m)
                                          (self (rest front) (List append (List reverse (entry (first front))) back))))
                                    ((not (null? back)) (self (List reverse back) ()))
                                    (#t ())))))
                        (go (pair (List append first-entry (list #f)) (entry (List append first-entry (list #t)))) ())))))))))))))

; --- the graphics GET and PUT ---------------------------------------------

; The point P, or the last point for nil (SCAN1), ?FC off the screen
; (CHKRNG)
(def %bx-point-in
  (fn (_ m p)
    (let ((at (if (null? p) (pair (m get (lit gx)) (m get (lit gy)))
                (%bx-point-at m (first p) (List second p) (List third p)))))
      (unless (pixels-in? (m get (lit pixels)) (first at) (rest at)) (%bx-fail "FC"))
      at)))

; The bits a pixel takes in the mode G (PIXSIZ)
(def %bx-pixel-bits
  (fn (_ g)
    (let ((go (fn (self top) (if (int= top 0) 0 (int+ 1 (self (int>> top 1)))))))
      (go (List ref 3 g)))))

; The array NAME's elements as (ADDRESS . BYTES): ?FC when there is none
; (GTARRY).  A string array is ?TM, as PC-BASIC has it; the 8086 writes
; over its descriptors.
(def %bx-pixel-array
  (fn (_ m name)
    (let ((arrays (m get (lit arrays))) (key (%bx-key m name)))
      (unless (arrays has? key) (%bx-fail "FC"))
      (when (%bx-string-name? m name) (%bx-fail "TM"))
      (let ((a (arrays get key)))
        (pair (%bx-element-at m name a 0)
              (List fold (fn (_ n b) (int* n (int+ b 1))) (%bx-element-size m name) (first a)))))))

; GET FROM - TO, NAME (GPUTG): the box with those corners into the array's
; bytes: its width in bits, its rows, a word each, then each row from the
; top, its pixels from a byte's high bits down and the row filled with 0
; to a byte (NREAD, the OEM's, as PC-BASIC packs them).  ?FC when the array
; is too small.  The last point is TO.
(def %bx-get-pixels
  (fn (_ m from to name)
    (let ((g (%bx-graphics-mode m)))
      (when (null? g) (%bx-fail "FC"))
      (let ((a (%bx-point-in m from)))
        (let ((b (%bx-point-in m to)))
          (let ((low (fn (_ p q) (if (int< q p) q p)))
                (count (fn (_ p q) (int+ 1 (if (int< q p) (int- p q) (int- q p)))))
                (bpp (%bx-pixel-bits g)) (array (%bx-pixel-array m name))
                (pixels (m get (lit pixels))) (mem (%bx-mem m)))
            (let ((x0 (low (first a) (first b))) (y0 (low (rest a) (rest b)))
                  (cols (count (first a) (first b))) (rows (count (rest a) (rest b)))
                  (per (int/ 8 bpp)))
              (let ((stride (int/ (int+ (int* cols bpp) 7) 8)))
                (when (int< (rest array) (int+ 4 (int* stride rows))) (%bx-fail "FC"))
                (mem-word! mem (first array) (int* cols bpp))
                (mem-word! mem (int+ (first array) 2) rows)
                (List for-each
                  (fn (_ y)
                    (List for-each
                      (fn (_ i)
                        (mem-poke! mem (int+ (first array) (int+ 4 (int+ (int* y stride) i)))
                          (List fold
                            (fn (_ byte j)
                              (let ((x (int+ (int* i per) j)))
                                (int+ (int<< byte bpp)
                                      (if (int< x cols) (pixels-at pixels (int+ x0 x) (int+ y0 y)) 0))))
                            0 (List range 0 per))))
                      (List range 0 stride)))
                  (List range 0 rows))
                ()))))))))

; PUT P, NAME, ACTION (PUT1): the pixels GET kept, from P right and down,
; each put with the one there by ACTION, PRESET's its opposite (NWRITE, the
; OEM's, as PC-BASIC documents them).  ?FC when any would be off the
; screen, or the array holds no pixels.  The last point is P.
(def %bx-put-pixels
  (fn (_ m p name action)
    (let ((g (%bx-graphics-mode m)))
      (when (null? g) (%bx-fail "FC"))
      (let ((at (%bx-point-in m p)))
        (let ((bpp (%bx-pixel-bits g)) (a (first (%bx-pixel-array m name)))
              (pixels (m get (lit pixels))) (mem (%bx-mem m)) (top (List ref 3 g)))
          (let ((bits (mem-word mem a)) (rows (mem-word mem (int+ a 2))) (per (int/ 8 bpp)))
            (let ((cols (int/ bits bpp)) (stride (int/ (int+ bits 7) 8))
                  (put (match
                         ((str=? action "OR") (fn (_ old new) (int| old new)))
                         ((str=? action "AND") (fn (_ old new) (int& old new)))
                         ((str=? action "PRESET") (fn (_ old new) (int- top new)))
                         ((str=? action "PSET") (fn (_ old new) new))
                         (#t (fn (_ old new) (int- (int| old new) (int& old new)))))))
              (when (or (int= cols 0) (int= rows 0)
                        (not (pixels-in? pixels (int+ (first at) (int- cols 1)) (int+ (rest at) (int- rows 1)))))
                (%bx-fail "FC"))
              (List for-each
                (fn (_ j)
                  (List for-each
                    (fn (_ i)
                      (let ((byte (mem-peek mem (int& (int+ a (int+ 4 (int+ (int* j stride) (int/ i per)))) 65535)))
                            (x (int+ (first at) i)) (y (int+ (rest at) j)))
                        (let ((new (int& (int>> byte (int- 8 (int* bpp (int+ 1 (int% i per))))) top))
                              (old (pixels-at pixels x y)))
                          (let ((v (put old new)))
                            (unless (int= v old) (%bx-plot! m x y v))))))
                    (List range 0 cols)))
                (List range 0 rows))
              ())))))))

; POINT(X, Y): the pixel's attribute, -1 off the screen; ?FC in text mode,
; as PC-BASIC documents it.  The last point is kept (POINT).
(def %bx-point
  (fn (_ m args)
    (let ((x ((%bx-kit m (lit integer)) (%bx-number (first args))))
          (y ((%bx-kit m (lit integer)) (%bx-number (List second args)))))
      (when (null? (%bx-graphics-mode m)) (%bx-fail "FC"))
      (let ((pixels (m get (lit pixels))))
        (%bx-int m (if (pixels-in? pixels x y) (pixels-at pixels x y) -1))))))

; --- sound ----------------------------------------------------------------

; A note sent to the speaker as DONOTE is sent one, the OEM's and not in
; the source: VOICE 0 for the foreground, 255 to stop the sound and empty
; the queue; FREQ in hertz; DUR in 22nds of a clock tick, 1/400 s.  The
; machine keeps the notes sent, and a machine's sound, when it has one,
; is called with each.
(def %bx-note!
  (fn (_ m voice freq dur)
    (m set! (lit notes) (if (int= voice 255) () (List append (m get-or () (lit notes)) (list (list voice freq dur)))))
    (let ((sound (m get-or () (lit sound))))
      (unless (null? sound) (sound voice freq dur)))))

; The sound stopped and its queue emptied (SNDRST), as CLEAR does it
; (SNDINI)
(def %bx-sound-reset! (fn (_ m) (%bx-note! m 255 0 0)))

; BEEP: 800 hertz for 1/4 second (BEEPS); a machine with no sound sends
; the terminal a bell
(def %bx-beep
  (fn (_ m)
    (%bx-note! m 0 800 100)
    (when (null? (m get-or () (lit sound))) ((m get (lit term)) "\x07"))
    ()))

; SOUND F, D (SOUNDS): F an integer (GETIN2), ?OV outside -32768 to
; 32767, at least 37 taken as 16 bits without a sign; D in clock ticks,
; 0 to stop the sound, ?FC from 65536, made a duration of 22 a tick,
; 65535 at most, an integer as FRQINT makes one
(def %bx-sound
  (fn (_ m f d)
    (let ((freq (let ((i ((%bx-kit m (lit integer)) (%bx-number (%bx-eval m f)))))
                  (when (or (int< i -32768) (int< 32767 i)) (%bx-fail "OV"))
                  (int& i 65535))))
      (when (int< freq 37) (%bx-fail "FC"))
      (let ((ticks ((%bx-kit m (lit fit)) 4 (%bx-number (%bx-eval m d)))))
        (if ((%bx-kit m (lit zero?)) ticks) (%bx-sound-reset! m)
          (let ((cmp (%bx-kit m (lit cmp))) (single (fn (_ n) ((%bx-kit m (lit fit)) 4 (%bx-int m n)))))
            (let ((top (%bx-arith m (lit mul) (single 256) (single 256))))
              ; whether V's size is 65536 or more, as its exponent shows
              (let ((big? (fn (_ v) (or (not (int< (cmp v top) 0))
                                        (not (int< 0 (cmp v (%bx-arith m (lit sub) (single 0) top))))))))
                (when (big? ticks) (%bx-fail "FC"))
                (let ((n (%bx-arith m (lit mul) ticks (single 22))))
                  (%bx-note! m ((m get (lit music)) get (lit mode)) freq
                    (match
                      ((big? n) 65535)
                      ; from 32768 an integer less 65536 (FRQINT)
                      ((not (int< (cmp n (%bx-arith m (lit add) (single 32767) (single 1))) 0))
                        (int& ((%bx-kit m (lit integer)) (%bx-arith m (lit sub) n top)) 65535))
                      (#t (int& ((%bx-kit m (lit integer)) n) 65535)))))))))
        ()))))

; PLAY's settings as SNDINI makes them, at CLEAR: the tempo in beats a
; minute (BEATS), a note's length, 4 a quarter note (NOTELN), the octave,
; how much of a note sounds, 1 all, 2 3/4, 3 7/8 (MSCALE), and the voice,
; 0 the foreground, 1 the background (MMODE); and the sound stopped
(def %bx-sound-init!
  (fn (_ m)
    (let ((music (Dict make)))
      (music set! (lit beats) 120)
      (music set! (lit length) 4)
      (music set! (lit octave) 4)
      (music set! (lit scale) 3)
      (music set! (lit mode) 0)
      (m set! (lit music) music))
    (%bx-sound-reset! m)))

; The frequencies of the top octave, 6, C to B (NOTTAB); a lower octave's
; are these halved for each octave below, rounded up from a half
(def %bx-octave-6 (list 4186 4435 4699 4978 5274 5588 5920 6272 6645 7040 7459 7902))

; A note's index into NOTTAB, by its letter A to G doubled less one, a
; sharp one more and a flat one less: 255 for none (NOTXLT)
(def %bx-note-index (list 18 20 22 24 255 2 4 6 8 10 255 12 14 16 18))

; A command's number as a byte, as DL holds it
(def %bx-dl (fn (_ n) (int& n 255)))

; A note of FREQ, 0 a pause, LEN long (4 a quarter note), as PPAUS2 plays
; it: 96000 / (tempo x LEN) 400ths of a second, each dot after it half as
; long again, ?FC past 16 bits.  A pause, and all of a note played legato,
; is sent as it is; else 7/8 or 3/4 of it sounds, 1 at least, and the rest
; is a pause.
(def %bx-play-length
  (fn (_ m st freq len)
    (let ((music (m get (lit music))))
      (let ((dur (int/ 96000 (int* (music get (lit beats)) len))))
        (unless (int= dur 0)
          (let ((dots (fn (self dur)
                        (let ((b (mml-fetch st)))
                          (match
                            ((null? b) dur)
                            ((int= b 46)
                              (let ((p (int* dur 3)))
                                (unless (int= (int>> (int>> p 16) 1) 0) (%bx-fail "FC"))
                                (self (int>> (int& p 65535) 1))))
                            (#t (do (mml-back! st) dur)))))))
            (let ((dur (dots dur)) (scale (music get (lit scale))) (voice (music get (lit mode))))
              (if (or (int= freq 0) (int= scale 1)) (%bx-note! m voice freq dur)
                (let ((on (int>> (int& (int* dur (if (int= scale 2) 3 7)) 65535) scale)))
                  (%bx-note! m voice freq (if (int= on 0) 1 on))
                  (let ((off (int>> dur scale)))
                    (unless (int= off 0) (%bx-note! m voice 0 off))))))))))))

; Note INDEX, 0 a pause, in OCTAVE, its length the number after it when
; one follows, 1 to 64, else the current length (PLYNU3)
(def %bx-play-tone
  (fn (_ m st index octave)
    (let ((len (let ((b (mml-fetch st)))
                 (if (null? b) ((m get (lit music)) get (lit length))
                   (let ((n (%bx-dl (mml-number st b))))
                     (when (int< 64 n) (%bx-fail "FC"))
                     (if (int= n 0) ((m get (lit music)) get (lit length)) n))))))
      (%bx-play-length m st
        (if (int= index 0) 0
          (let ((f (List ref (int- (int/ index 2) 1) %bx-octave-6)) (shift (int- 6 octave)))
            (if (int= shift 0) f (int+ (int>> f shift) (int& (int>> f (int- shift 1)) 1)))))
        len))))

; PLAY's commands (PLYTAB): each (BYTE ARG? . RUN), RUN given the reader,
; the byte, its number and whether one was given
(def %bx-play-table
  (fn (_ m)
    (let ((music (m get (lit music)))
          (need (fn (_ given) (unless given (%bx-fail "FC")))))
      (let ((note (fn (_ st c n given)
                    (let ((k (int* (int- c 64) 2)) (b (mml-fetch st)))
                      (let ((i (List ref (match
                                           ((null? b) (int- k 1))
                                           ((or (int= b 35) (int= b 43)) k)
                                           ((int= b 45) (int- k 2))
                                           (#t (do (mml-back! st) (int- k 1))))
                                 %bx-note-index)))
                        (when (int= i 255) (%bx-fail "FC"))
                        (%bx-play-tone m st i (music get (lit octave))))))))
        (List append
          (List map (fn (_ c) (pair c (pair #f note))) (list 65 66 67 68 69 70 71))
          (list
            ; M L, S, N: how much of each note sounds; F, B: the voice
            (pair 77 (pair #f (fn (_ st c n given)
                                (let ((b (mml-fetchz st)))
                                  (match
                                    ((int= b 76) (music set! (lit scale) 1))
                                    ((int= b 83) (music set! (lit scale) 2))
                                    ((int= b 78) (music set! (lit scale) 3))
                                    ((int= b 70) (music set! (lit mode) 0))
                                    ((int= b 66) (music set! (lit mode) 1))
                                    (#t (%bx-fail "FC")))))))
            ; N 0 to 84: a note by its number, 0 a pause
            (pair 78 (pair #t (fn (_ st c n given)
                                (need given)
                                (let ((n (%bx-dl n)))
                                  (match
                                    ((int= n 0) (%bx-play-tone m st 0 (music get (lit octave))))
                                    ((int< 84 n) (%bx-fail "FC"))
                                    (#t (%bx-play-tone m st (int* (int+ (int% (int- n 1) 12) 1) 2)
                                          (int/ (int- n 1) 12))))))))
            ; O 0 to 6: the octave
            (pair 79 (pair #t (fn (_ st c n given)
                                (need given)
                                (when (int< 6 (%bx-dl n)) (%bx-fail "FC"))
                                (music set! (lit octave) (%bx-dl n)))))
            ; P 1 to 64: a pause that long, none for 0
            (pair 80 (pair #t (fn (_ st c n given)
                                (need given)
                                (let ((n (%bx-dl n)))
                                  (when (int< 64 n) (%bx-fail "FC"))
                                  (unless (int= n 0) (%bx-play-length m st 0 n))))))
            ; T 32 to 255: the tempo
            (pair 84 (pair #t (fn (_ st c n given)
                                (when (int< (%bx-dl n) 32) (%bx-fail "FC"))
                                (music set! (lit beats) (%bx-dl n)))))
            ; L 1 to 64: the notes' length
            (pair 76 (pair #t (fn (_ st c n given)
                                (need given)
                                (let ((n (%bx-dl n)))
                                  (when (or (int= n 0) (int< 64 n)) (%bx-fail "FC"))
                                  (music set! (lit length) n)))))
            (pair 88 (pair #f mml-execute!))))))))

; The variable whose name is BYTES, its value
(def %bx-named-value
  (fn (_ m bytes)
    (let ((d (m get (lit dialect))))
      (%bx-eval m (first (basic-parse-expr d (basic-lex d (bytes->str bytes))))))))

; PLAY E: the string E run as PLAY's commands (PLAYS, MACLNG), =NAME; an
; integer (FRCINT) and X NAME; a string (FRESTR)
(def %bx-play
  (fn (_ m e) (%bx-mml-run m e (%bx-play-table m))))

; The string E run as TABLE's commands (MACLNG), =NAME; an integer
; (FRCINT) and X NAME; a string (FRESTR)
(def %bx-mml-run
  (fn (_ m e table)
    (let ((v (%bx-eval m e)))
      (when (pair? v) (%bx-fail "TM"))
      (mml-run (%bx-string v) table
        (fn (_ name) ((%bx-kit m (lit integer)) (%bx-number (%bx-named-value m name))))
        (fn (_ name) (let ((s (%bx-named-value m name))) (when (pair? s) (%bx-fail "TM")) (%bx-string s))))
      ())))

; DRAW E: the string E run as DRAW's commands (DRAW, DRWTAB, MACLNG);
; ?FC in text mode
(def %bx-draw
  (fn (_ m e)
    (when (null? (%bx-graphics-mode m)) (%bx-fail "FC"))
    (%bx-mml-run m e (%bx-draw-table m))))

; DRAW's commands, each move from the last point in the current attribute,
; B before it not drawing and N not moving the last point (DRWFLG).
; U D L R E F G H N: N along an axis or both, 1 when not given, times
; the scale over 4 truncated (DSCLDE), turned by the angle: A 1 and 3 a
; quarter turn with X times the mode's aspect and Y over it as fractions
; of 256 (GOSCAL, the modes' aspects below 1), A 2 and 3 both negated.
; M X,Y moves to X,Y, or by it with a sign before X, the scale and angle
; not applied to the first.  A 0 to 3, S 0 to 255 (0 as 4) and C the
; attribute each need a number, ?FC else; A and C read its low byte.
(def %bx-draw-table
  (fn (_ m)
    (let ((flags (Dict make))
          (need (fn (_ given) (unless given (%bx-fail "FC"))))
          (g (%bx-graphics-mode m)))
      (flags set! (lit b) #f)
      (flags set! (lit n) #f)
      (let ((go! (fn (_ x y)
                   (unless (flags get (lit b))
                     (%bx-draw-line m (pair x y) (pair (m get (lit gx)) (m get (lit gy))) (m get (lit attr))))
                   (unless (flags get (lit n))
                     (m set! (lit gx) x)
                     (m set! (lit gy) y))
                   (flags set! (lit b) #f)
                   (flags set! (lit n) #f)))
            (scaled (fn (_ v)
                      (let ((s (m get (lit draw-scale))))
                        (if (int= s 0) v
                          (let ((p (%bx-word-wrap (int* v s))))
                            (if (int< p 0) (int- 0 (int/ (int- 0 p) 4)) (int/ p 4)))))))
            (by (fn (_ v f)
                  (let ((s (fn (_ v) (if (int= f 0) 0 (int& (int>> (int+ (int* v f) 128) 8) 65535)))))
                    (if (int< v 0) (int- 0 (s (int- 0 v))) (s v))))))
        (let ((move (fn (_ dx dy)
                      (let ((dx (scaled dx)) (dy (scaled dy)) (angle (m get (lit draw-angle))))
                        (let ((turned
                                (if (int= (int& angle 1) 0) (pair dx dy)
                                  (let ((v (%bx-screen-aspect m g)) (k (fn (_ key) (%bx-kit m key))))
                                    (let ((a (int& ((k (lit integer)) ((k (lit mul)) v ((k (lit fit)) 4 ((k (lit int)) 256)))) 65535))
                                          (inv (int& ((k (lit integer)) ((k (lit div)) ((k (lit fit)) 4 ((k (lit int)) 256)) v)) 65535)))
                                      (let ((hi (int>> inv 8)))
                                        (pair (%bx-word-wrap (int+ (int* dy (if (int= hi 0) 256 hi)) (by dy (int& inv 255))))
                                              (int- 0 (by dx (int& a 255))))))))))
                          (let ((x (if (int= (int& angle 2) 0) (first turned) (int- 0 (first turned))))
                                (y (if (int= (int& angle 2) 0) (rest turned) (int- 0 (rest turned)))))
                            (go! (%bx-word-wrap (int+ (m get (lit gx)) x)) (%bx-word-wrap (int+ (m get (lit gy)) y))))))))
              (signed (fn (_ n) (%bx-word-wrap n))))
          (let ((step (fn (_ c fx fy)
                        (pair c (pair #t (fn (_ st c n given) (let ((n (signed n))) (move (int* fx n) (int* fy n)))))))))
            (list
              (step 85 0 -1) (step 68 0 1) (step 76 -1 0) (step 82 1 0)
              (step 69 1 -1) (step 70 1 1) (step 71 -1 1) (step 72 -1 -1)
              (pair 77 (pair #f (fn (_ st c n given)
                                  (let ((b (mml-fetchz st)))
                                    (mml-back! st)
                                    (let ((x (signed (mml-scan st))))
                                      (unless (int= (mml-fetchz st) 44) (%bx-fail "FC"))
                                      (let ((y (signed (mml-scan st))))
                                        (if (or (int= b 43) (int= b 45)) (move x y) (go! x y))))))))
              (pair 65 (pair #t (fn (_ st c n given)
                                  (need given)
                                  (when (int< 3 (int& n 255)) (%bx-fail "FC"))
                                  (m set! (lit draw-angle) (int& n 255)))))
              (pair 66 (pair #f (fn (_ st c n given) (flags set! (lit b) #t))))
              (pair 78 (pair #f (fn (_ st c n given) (flags set! (lit n) #t))))
              (pair 88 (pair #f mml-execute!))
              (pair 67 (pair #t (fn (_ st c n given)
                                  (need given)
                                  (let ((a (int& n 255)) (top (List ref 3 g)))
                                    (m set! (lit attr) (if (int< top a) top a))))))
              (pair 83 (pair #t (fn (_ st c n given)
                                  (need given)
                                  (when (int< 255 n) (%bx-fail "FC"))
                                  (m set! (lit draw-scale) n))))))))))))

; SCREEN(Y, X [, Z]): the character at line Y and column X, each from 1,
; ?FC past the screen; with Z not 0 its attribute
; (SCRENF)
(def %bx-screen-at
  (fn (_ m args)
    (let ((crt (m get (lit crt))) (y (%bx-byte m (first args))) (x (%bx-byte m (List second args))))
      (when (or (int= y 0) (int< (crt-rows crt) y)) (%bx-fail "FC"))
      (when (or (int= x 0) (int< (%bx-linlen m) x)) (%bx-fail "FC"))
      (if (and (not (null? (rest (rest args)))) (not (int= (%bx-byte m (List third args)) 0)))
        (%bx-int m (crt-attr-at crt (int- y 1) (int- x 1)))
        (%bx-int m (crt-at crt (int- y 1) (int- x 1)))))))

; The printer's line ended when it is not at its start (FINLPT), as a
; program or a line typed ends
(def %bx-printer-end!
  (fn (_ m)
    (unless (int= ((m get (lit printer)) get (lit col)) 0)
      (%bx-to-printer m (fn (_) (%bx-newline m))))))

; THUNK's output to the file formula E numbers, or to the screen when E is
; nil
(def %bx-output-to
  (fn (_ m e thunk)
    (if (null? e) (thunk) (%bx-to-file m (%bx-file m e (lit output)) thunk))))

; One item read from file F as INPDOR reads it, for KIND, number, string or
; line, the steps the source's labels.  T1 and T2 are the bytes that end
; it: a comma and a blank for a number, a comma for a string, none for a
; line, a quote for a string in quotes.  Blanks before it are passed over
; but for a line's; a carriage return ends it, the line feed after one
; taken with it; a line feed is kept but in a string, and ends nothing.
; Past a blank or a quote, blanks and then a comma or a carriage return
; and line feed are taken.  A zero byte is never kept, and the item ends
; at 255 bytes.  ?EF at the end before it starts.  Answers (BYTES . T1).
(def %bx-file-item
  (fn (_ f kind)
    (let ((t (match ((eq? kind (lit number)) (pair 44 32)) ((eq? kind (lit string)) (pair 44 44)) (#t (pair 0 0)))))
      (let ((r (Vector from-list (list () 0 (first t) (rest t)))))
        (let ((reg (fn (_ k) (Vector ref k r)))
              (inchr (fn (_) (let ((c (files-byte f))) (if (int< c 0) (%bx-fail "EF") c))))
              (next (fn (_) (files-byte f))))
          ; STRCHR: C kept, but a zero; whether the item is full
          (let ((full? (fn (_ c)
                         (if (int= c 0) #f
                           (do (Vector set! 0 (pair c (reg 0)) r)
                               (Vector set! 1 (int+ (reg 1) 1) r)
                               (int= (reg 1) 255))))))
            (let ((go (fn (self step c)
                        (match
                          ((eq? step (lit notnwt))
                            (if (and (int= c 32) (not (int= (reg 2) 0))) (self (lit notnwt) (inchr))
                              (if (and (int= c 34) (int= (reg 3) 44))
                                (do (Vector set! 2 34 r) (Vector set! 3 34 r)
                                    (let ((c (next))) (self (if (int< c 0) (lit quitsi) (lit lopcrs)) c)))
                                (self (lit lopcrs) c))))
                          ((eq? step (lit lopcrs))
                            (match
                              ((int= (reg 2) 34) (self (lit notqtl) c))
                              ((int= c 13) (self (lit icaslf) ()))
                              ((int= c 10) (self (lit lpislf) c))
                              (#t (self (lit notqtl) c))))
                          ((eq? step (lit lpislf))
                            (if (and (not (int= (reg 3) 44)) (full? c)) (self (lit quit2b) ())
                              (let ((c (next)))
                                (match
                                  ((int< c 0) (self (lit quitsi) c))
                                  ((int= c 10) (self (lit lpislf) c))
                                  ((not (int= c 13)) (self (lit notqtl) c))
                                  ((or (int= (reg 3) 32) (int= (reg 3) 44)) (self (lit lpcrgt) ()))
                                  (#t (self (lit notqtl) 13))))))
                          ((eq? step (lit notqtl))
                            (match
                              ((int= c 0) (self (lit lpcrgt) ()))
                              ((or (int= c (reg 2)) (int= c (reg 3))) (self (lit quitsi) c))
                              ((full? c) (self (lit quit2b) ()))
                              (#t (self (lit lpcrgt) ()))))
                          ((eq? step (lit lpcrgt))
                            (let ((c (next))) (self (if (int< c 0) (lit quitsi) (lit lopcrs)) c)))
                          ((eq? step (lit quitsi))
                            (self (if (or (int= c 34) (int= c 32)) (lit morspc) (lit quit2b)) ()))
                          ((eq? step (lit morspc))
                            (let ((c (next)))
                              (match
                                ((int= c 32) (self (lit morspc) ()))
                                ((int= c 13) (self (lit icaslf) ()))
                                ((not (or (int< c 0) (int= c 44))) (do (files-back! f c) (self (lit quit2b) ())))
                                (#t (self (lit quit2b) ())))))
                          ((eq? step (lit icaslf))
                            (let ((c (next)))
                              (unless (or (int< c 0) (int= c 10)) (files-back! f c))
                              (self (lit quit2b) ())))
                          (#t (pair (List reverse (reg 0)) (reg 2)))))))
              (go (lit notnwt) (inchr)))))))))

; BYTES with the blanks at their end taken off (STRLT2, for a string not
; in quotes)
(def %bx-trim-end
  (fn (_ bytes)
    (List reverse
      (let ((go (fn (self bs) (if (and (not (null? bs)) (int= (first bs) 32)) (self (rest bs)) bs))))
        (go (List reverse bytes))))))

; INPUT #N: each target given the next item of the file, a string's not in
; quotes with its end's blanks taken off, a number's read by FIN, 0 for
; none
(def %bx-input-file
  (fn (_ m e targets)
    (let ((f (%bx-file m e (lit input))))
      (List for-each
        (fn (_ target)
          (if (%bx-string-name? m (List second target))
            (let ((got (%bx-file-item f (lit string))))
              (%bx-set! m target (%bx-text (if (int= (rest got) 44) (%bx-trim-end (first got)) (first got)))))
            (let ((got (%bx-value m (%bx-x-string (first (%bx-file-item f (lit number)))))))
              (%bx-set! m target (if (null? got) (%bx-kit m (lit zero)) (first got))))))
        targets))))

; LINE INPUT #N: the file's next line put in the string TARGET (DLINE); ?TM
; for a number's
(def %bx-line-input-file
  (fn (_ m e target)
    (let ((f (%bx-file m e (lit input))))
      (unless (%bx-string-name? m (List second target)) (%bx-fail "TM"))
      (%bx-set! m target (%bx-text (first (%bx-file-item f (lit line))))))))

; EOF(N): -1 at the file's end, else 0; ?BM for a file not open or open for
; output (DSKEOF)
(def %bx-eof
  (fn (_ m v)
    (let ((f (%bx-open-file! m (%bx-byte m v))))
      (when (eq? (files-mode f) (lit output)) (%bx-fail "BM"))
      (%bx-int m (if (files-end? f) -1 0)))))

; LOC(N), an integer (DSKLOC), and LOF(N), the file's bytes as a double
; (DSKLOF): ?BM for a file not open
(def %bx-loc (fn (_ m v) (%bx-int m (files-loc (%bx-open-file! m (%bx-byte m v))))))

(def %bx-lof
  (fn (_ m v) ((%bx-kit m (lit fit)) 8 (%bx-int m (files-size (%bx-open-file! m (%bx-byte m v)))))))

; RANDOMIZE: the seed from the formula E, or asked for until a number alone
; is typed, made an integer and given to the kit (RANDOM, STRNDS).  An
; empty reply is 0; none at all ends the program.
(def %bx-randomize
  (fn (_ m e)
    (let ((f (%bx-kit m (lit randomize))))
      (when (null? f) (%bx-todo "RANDOMIZE"))
      (let ((ask (fn (self)
                   (let ((reply (%bx-reply m (Str8 append (%bx-dialect m (lit seed-text)) "? "))))
                     (if (null? reply) ()
                       (let ((text (Str8 trim reply)))
                         (if (= (Str8 length text) 0) (%bx-kit m (lit zero))
                           (let ((got (%bx-value m text)))
                             (if (or (null? got) (not (null? (rest got)))) (self) (first got))))))))))
        (let ((n (if (null? e) (ask) (%bx-number (%bx-eval m e)))))
          (if (null? n) (%bx-unanswered m)
            (do (m set! (lit rnd) (f ((%bx-kit m (lit integer)) n) (m get (lit rnd))))
                ())))))))

; --- LIST -----------------------------------------------------------------

; LINE as LIST prints it: its number, a blank, and its text, or for a
; dialect with a list-text its crunched bytes spelled out, the blank left
; out before a tab
(def %bx-listed
  (fn (_ m line)
    (let ((spell ((m get (lit dialect)) get-or () (lit list-text))))
      (Str8 append (%bx-linprt m (first line))
        (if (null? spell) (Str8 append " " (List second line))
          (let ((bytes (first (List ref 3 line))))
            (Str8 append (if (and (not (null? bytes)) (int= (first bytes) 9)) "" " ") (spell bytes))))))))

; Each line from FROM to TO, as %bx-listed spells it; ?FC for a protected
; program, before any
(def %bx-list
  (fn (_ m from to)
    (%bx-prochk m)
    (List for-each
      (fn (_ line)
        (%bx-look-listing! m)
        (when (and (or (null? from) (not (int< (first line) from)))
                   (or (null? to) (not (int< to (first line)))))
          (m set! (lit dot) (first line))
          (%bx-fresh m)
          (%bx-out m (%bx-listed m line))))
      (m get (lit lines)))))

; --- statements -----------------------------------------------------------

; DELETE FROM-TO, as GWLIST.ASM runs it: FROM nil is 0 and TO nil is
; 65530 (SCNLIN).  Line TO must be in the program and FROM no later than
; it, or ?FC.  Ok is printed before the lines go, and the program goes on
; to MAIN with nothing run after (FINI): the answer is loaded's.
(def %bx-delete
  (fn (_ m from to)
    (let ((kept (%bx-deleted m from to)))
      (%bx-out m (%bx-dialect m (lit ready)))
      (%bx-newline m)
      (%bx-program! m kept)
      (lit loaded))))

; The program's lines with FROM-TO taken out, checked as DELETE checks
; them
(def %bx-deleted
  (fn (_ m from to)
    (let ((lo (if (null? from) 0 from)) (hi (if (null? to) 65530 to))
          (lines (m get (lit lines))))
      (unless (and (List any? (fn (_ l) (int= (first l) hi)) lines) (not (int< hi lo)))
        (%bx-fail "FC"))
      (List filter (fn (_ l) (or (int< (first l) lo) (int< hi (first l)))) lines))))

; RENUM NN,MM,INC, as GWMAIN.ASM's RESEQ runs it: the lines from MM on
; numbered from NN by INC (nil: 10, 0 and 10).  ?FC for an increment of
; 0, for a line before MM numbered NN or after, and for a number past
; 65529.  Each line number in the program is changed with its line
; (SCCLIN, SCCPTR), and one not in it prints Undefined line, the old
; numbers given, and stays.  The program keeps its size, so its bytes
; are written in place and the variables kept; it ends at READY.
(def %bx-renum
  (fn (_ m nn mm inc)
    (let ((nn (if (null? nn) 10 nn)) (mm (if (null? mm) 0 mm)) (inc (if (null? inc) 10 inc))
          (lines (m get (lit lines))) (refs (%bx-dialect m (lit renumber-refs))))
      (when (int= inc 0) (%bx-fail "FC"))
      (let ((below (fn (_ k) (List length (List filter (fn (_ l) (int< (first l) k)) lines)))))
        (when (int< (below nn) (below mm)) (%bx-fail "FC"))
        (let ((from (below mm)) (to (Dict make)))
          (let ((news (List map
                        (fn (_ i) (let ((n (first (List ref i lines))))
                                    (if (int< i from) n (int+ nn (int* inc (int- i from))))))
                        (List range 0 (List length lines)))))
            (List for-each (fn (_ n) (when (int< 65529 n) (%bx-fail "FC"))) news)
            (List for-each (fn (_ i) (to set! (first (List ref i lines)) (List ref i news)))
              (List range 0 (List length lines)))
            (let ((mem (%bx-mem m)) (addrs (m get (lit addrs))) (dialect (m get (lit dialect))))
              (let ((renumbered
                      (List map
                        (fn (_ i)
                          (let ((line (List ref i lines)) (a (Vector ref i addrs)))
                            (let ((got (refs (first (List ref 3 line)) (fn (_ v) (to get-or () v)))))
                              (List for-each
                                (fn (_ v)
                                  (%bx-fresh m)
                                  (%bx-out m (Str8 append "Undefined line " (%bx-linprt m v)
                                               (%bx-dialect m (lit in-text)) (%bx-linprt m (first line)))))
                                (rest got))
                              (mem-word! mem (int+ a 2) (List ref i news))
                              (mem-write! mem (int+ a 4) (first got))
                              (%bx-line dialect (List ref i news) (%bx-spelled m (first got))))))
                        (List range 0 (List length lines)))))
                (m set! (lit lines) renumbered)
                (%bx-index! m (List map (fn (_ i) (Vector ref i addrs)) (List range 0 (Vector length addrs))))
                (let ((trap (m get-or () (lit on-error))))
                  (unless (null? trap) (m set! (lit on-error) (to get-or trap trap))))
                (lit ended)))))))))

; A width W as GETWDT reads one: 1 to 255, ?FC else
(def %bx-width-of
  (fn (_ m w)
    (let ((n (%bx-byte m (%bx-eval m w)))) (if (int= n 0) (%bx-fail "FC") n))))

; The screen's width set to N, 255 a line with no end, its last comma
; column with it (SCNSWI)
(def %bx-screen-width!
  (fn (_ m n)
    (let ((w (if (int= n 255) () n))) (%bx-width! m w (%bx-last-comma m w)))))

; WIDTH X, Y, as GIO86.ASM's WIDTHS runs it.  A string X names a device,
; its width Y after a comma (PARDEV, GETWDT): SCRN: is the screen, and
; any other name ?NM, as a disk's is (ERIFN0).  Else X is the screen's
; width and Y its height (GWWID), each the current one when not given;
; BADX and BADY are a parameter that ended other than at a comma (SCNINT).
(def %bx-width
  (fn (_ m x y badx bady)
    (let ((v (if (null? x) () (%bx-eval m x))))
      (if (and (not (null? v)) (not (pair? v)))
        (do (when (or badx (null? y)) (%bx-fail "SN"))
            (let ((n (%bx-width-of m y)) (name (bytes->str (List map (fn (_ b) (if (and (int< 96 b) (int< b 123)) (int- b 32) b)) (%bx-string v)))))
              (match
                ((str=? name "SCRN:") (do (%bx-screen-width! m n) (when (%bx-key-line? m) (%bx-key-line! m)) ()))
                ((str=? name "LPT1:") (do (%bx-printer-width! m n) ()))
                (#t (%bx-fail "NM")))))
        (let ((n (if (null? v) (m get (lit width)) (%bx-byte m v))))
          (when badx (%bx-fail "FC"))
          (unless (null? y) (%bx-byte m (%bx-eval m y)))
          (when bady (%bx-fail "FC"))
          (when (and (not (null? n)) (int= n 0)) (%bx-fail "FC"))
          (unless (null? n) (%bx-screen-width! m n))
          (when (%bx-key-line? m) (%bx-key-line! m))
          ())))))

; WIDTH #N, W: file N's line width (F_WID), 255 a line with no end; ?BM
; when it is not open
(def %bx-width-file
  (fn (_ m e w)
    (let ((f (%bx-open-file! m (%bx-file-number m e))))
      (let ((n (%bx-width-of m w)))
        (files-width! f (if (int= n 255) () n))
        ()))))

; AUTO START,INC, as GWMAIN.ASM's AUTO sets it up: START the line MAIN
; numbers next (dot: the current line), INC the step (nil: the last
; AUTO's); ?FC for a step of 0.  It goes on to MAIN, which prints no Ok;
; in a program nothing runs after it.
(def %bx-auto
  (fn (_ m start inc)
    (let ((inc (if (null? inc) (m get (lit auto-inc)) inc)))
      (when (int= inc 0) (%bx-fail "FC"))
      (m set! (lit auto-inc) inc)
      (m set! (lit auto-line) (if (eq? start (lit dot)) (m get (lit dot)) start))
      (m set! (lit auto) #t)
      (lit loaded))))

; The next line AUTO numbers once line N is typed: N plus the step, AUTO
; ended past the dialect's last line (AUTRES)
(def %bx-auto-next!
  (fn (_ m n)
    (let ((k (int+ n (m get (lit auto-inc)))))
      (if (int< (%bx-dialect m (lit line-max)) k) (m set! (lit auto) #f)
        (m set! (lit auto-line) k)))))

; Where line INDEX begins
(def %bx-at-line
  (fn (_ m i) (pair i (List third (%bx-line-ref m i)))))

(def %bx-goto
  (fn (_ m n) (%bx-at-line m (%bx-find m n))))

; The stack without the FOR entry for NAME and the entries above it
(def %bx-drop-for
  (fn (_ stack name)
    (let ((go (fn (self s)
                (match
                  ((null? s) stack)
                  ((and (eq? (first (first s)) (lit for)) (str=? (List second (first s)) name)) (rest s))
                  (#t (self (rest s)))))))
      (go stack))))

; NEXT for NAME, nil for the innermost FOR: a position to loop to, or nil
; when the loop is done
(def %bx-next-one
  (fn (_ m name)
    (let ((go (fn (self s)
                (match
                  ((or (null? s) (not (eq? (first (first s)) (lit for)))) (%bx-fail "NF"))
                  ((or (null? name) (str=? (List second (first s)) name)) s)
                  (#t (self (rest s)))))))
      (let ((s (go (m get (lit stack)))))
        (let ((frame (first s)))
          (let ((var (List second frame)) (limit (List third frame)) (step (List ref 3 frame)))
            (let ((v (%bx-fit m var (%bx-arith m (lit add) (%bx-number-of m var) step))))
              (%bx-number-set! m var v)
              (if (int= ((%bx-kit m (lit cmp)) v limit) ((%bx-kit m (lit sign)) step))
                (do (m set! (lit stack) (rest s)) ())
                (do (m set! (lit stack) s) (List ref 4 frame))))))))))

(def %bx-next
  (fn (_ m names)
    (if (null? names) (%bx-next-one m ())
      (let ((go (fn (self names)
                  (if (null? names) ()
                    (let ((to (%bx-next-one m (first names))))
                      (if (null? to) (self (rest names)) to))))))
        (go names)))))

; RETURN to the last GOSUB, or to line N when N is given: a key's trap is
; on again after its routine, unless the routine turned it off (RTRNOK)
(def %bx-return
  (fn (_ m n)
    (let ((go (fn (self s)
                (match
                  ((null? s) (%bx-fail "RG"))
                  ((eq? (first (first s)) (lit gosub))
                    (do (m set! (lit stack) (rest s))
                        (%bx-event-again! m (List third (first s)))
                        (if (null? n) (List second (first s)) (%bx-goto m n))))
                  (#t (self (rest s)))))))
      (go (m get (lit stack))))))

(def %bx-dim
  (fn (_ m decls)
    (List for-each
      (fn (_ d)
        (let ((arrays (m get (lit arrays))) (key (%bx-key m (first d))))
          (when (arrays has? key) (%bx-fail "DD"))
          (arrays set! key
            (%bx-array-make m (first d)
              (List map (fn (_ e) (%bx-subscript m (%bx-eval m e))) (rest d))))))
      decls)))

; DEF FN NAME(ARG)=FORMULA: ?TM for a string name or argument, ?ID typed
; at the prompt.  As DEF does: the function's entry found or made, then the
; argument's, and the function's value bytes the formula's place in the
; text (here the line's text) and the argument's value; the fifth, a byte DEF
; pushes, is left zero.  A layout with no function entries keeps the
; definition only.
(def %bx-def
  (fn (_ m st)
    (if (null? (%bx-fn-block-size m)) (%bx-def-var m st) (%bx-def-block m st))))

; DEF FN as the 8086 runs it: the function's entry found or made, ?ID typed
; at the prompt, the first word of its value the formula's place in the
; text (here the line's text), then each parameter's entry found or made
; (SCNLIS)
(def %bx-def-block
  (fn (_ m st)
    (let ((name (List second st)) (e (%bx-fn-at! m (List second st))))
      (when (null? (m get (lit line))) (%bx-fail "ID"))
      (mem-word! (%bx-mem m) (int+ e (List length (%bx-fn-header m name)))
                 (%bx-line-text m (m get (lit index))))
      (List for-each (fn (_ p) (%bx-var-at! m p)) (List third st))
      ((m get (lit fns)) set! name (list (List third st) (List ref 3 st) (m get (lit index)))))))

(def %bx-def-var
  (fn (_ m st)
    (let ((name (List second st)) (arg (List third st)))
      (let ((e (%bx-fn-at! m name)))
        (when (%bx-string-name? m name) (%bx-fail "TM"))
        (when (null? (m get (lit line))) (%bx-fail "ID"))
        (let ((a (%bx-var-at! m arg)))
          (when (%bx-string-name? m arg) (%bx-fail "TM"))
          (unless (null? e)
            (mem-word! (%bx-mem m) (int+ e 2) (%bx-line-text m (m get (lit index))))
            (mem-word! (%bx-mem m) (int+ e 4) a))
          ((m get (lit fns)) set! name (list arg (List ref 3 st) (m get (lit index)))))))))

; NULL N: N zero bytes after each new line from now on.  GETBYT takes 0 to
; 255, and NULL refuses 239 and above as unreasonable.
(def %bx-null
  (fn (_ m e)
    (let ((n (%bx-byte m (%bx-eval m e))))
      (if (int< 238 n) (%bx-fail "FC") (m set! (lit nulls) n)))))

; POKE A,B: the address taken and checked before the byte (GETNUM); ?FC
; typed while the program is protected, once the address is read
(def %bx-poke
  (fn (_ m a b)
    (let ((at (%bx-address m (%bx-eval m a))))
      (%bx-prodir m)
      (mem-poke! (%bx-mem m) at (%bx-byte m (%bx-eval m b))))))

; WAIT A,M1[,M2]: until the byte at A, with M2's bits flipped, has one of
; M1's bits on (FNWAIT).  Only the program writes this memory, so a WAIT
; that does not hold at once waits for ever, as a KIM's does on an address
; nothing drives.
(def %bx-wait
  (fn (_ m a m1 m2)
    (let ((at (%bx-address m (%bx-eval m a))))
      (let ((and-mask (%bx-byte m (%bx-eval m m1))))
        (let ((eor-mask (if (null? m2) 0 (%bx-byte m (%bx-eval m m2)))))
          (let ((go (fn (self)
                      (%bx-look! m)
                      (let ((b (mem-peek (%bx-mem m) at)))
                        (when (int= 0 (int& (int- (int| b eor-mask) (int& b eor-mask)) and-mask))
                          (self))))))
            (go)))))))

; The number a key GET takes reads as, as FIN reads it: a digit is its
; value; a blank, . + - E , or : is zero; any other key is ?SN, reported
; as at the prompt, since TRMNOK makes the line look typed there
(def %bx-key-number
  (fn (_ m k)
    (match
      ((and (not (int< k 48)) (int< k 58)) (%bx-int m (int- k 48)))
      ((List includes? k (list 32 43 44 45 46 58 69)) (%bx-kit m (lit zero)))
      (#t (do (m set! (lit line) ()) (%bx-fail "SN"))))))

; GET V, ...: a key for each variable, waited for.  A string takes the key
; as it is; a number reads it (%bx-key-number), and a , or : left by the
; last one is ?EXTRA IGNORED, as VAREND finds it.  End of input ends the
; run, as an empty reply to INPUT does.
(def %bx-get-keys
  (fn (_ m targets)
    (let ((go (fn (self ts extra)
                (if (null? ts)
                  (do (when extra (%bx-out m (%bx-dialect m (lit extra-text))) (%bx-newline m)) ())
                  (let ((k ((m get (lit key)))))
                    (when (and (null? (m get (lit crt))) (not (null? k))) (%bx-line-before! m (bytes->str (list k))))
                    (if (null? k) (%bx-unanswered m)
                      (if (%bx-string-name? m (List second (first ts)))
                        (do (%bx-set! m (first ts) (%bx-text (list k)))
                            (self (rest ts) #f))
                        (do (%bx-set! m (first ts) (%bx-key-number m k))
                            (self (rest ts) (or (int= k 44) (int= k 58)))))))))))
      (go targets #f))))

; TARGET = E, as LET runs it: a simple variable's entry is found or made
; before E is read
(def %bx-let!
  (fn (_ m target e)
    (when (eq? (first target) (lit var)) (%bx-var-at! m (List second target)))
    (%bx-set! m target (%bx-eval m e))))

; A statement run for its effect, which goes on to the next
(def %bx-effect
  (fn (_ m st tag)
    (match
      ((eq? tag (lit print)) (%bx-output-to m (List third st) (fn (_) (%bx-print m (List second st)))))
      ((eq? tag (lit lprint)) (%bx-to-printer m (fn (_) (%bx-print m (List second st)))))
      ((eq? tag (lit open)) (%bx-open m (List second st) (List third st) (List ref 3 st) (List ref 4 st)))
      ((eq? tag (lit close)) (%bx-close m (List second st)))
      ((eq? tag (lit kill)) (%bx-kill m (List second st)))
      ((eq? tag (lit name)) (%bx-name m (List second st) (List third st)))
      ((eq? tag (lit files)) (%bx-files m (List second st)))
      ((eq? tag (lit field)) (%bx-field m (List second st) (List third st)))
      ((eq? tag (lit lset)) (%bx-set-in-place! m (List second st) (List third st) #t))
      ((eq? tag (lit rset)) (%bx-set-in-place! m (List second st) (List third st) #f))
      ((eq? tag (lit get-file)) (%bx-get-put m (List second st) (List third st) #f))
      ((eq? tag (lit put-file)) (%bx-get-put m (List second st) (List third st) #t))
      ((eq? tag (lit input-file)) (%bx-input-file m (List second st) (List third st)))
      ((eq? tag (lit line-input-file)) (%bx-line-input-file m (List second st) (List third st)))
      ((eq? tag (lit let)) (%bx-let! m (List second st) (List third st)))
      ((eq? tag (lit rem)) ())
      ((eq? tag (lit data)) ())
      ((eq? tag (lit dim)) (%bx-dim m (List second st)))
      ((eq? tag (lit read)) (%bx-read m (List second st)))
      ((eq? tag (lit restore)) (%bx-restore! m))
      ((eq? tag (lit list)) (%bx-list m (List second st) (List third st)))
      ((eq? tag (lit cls)) (%bx-cls m (List second st) (List third st)))
      ((eq? tag (lit locate)) (%bx-locate m (List second st) (List third st)))
      ((eq? tag (lit color)) (%bx-color m (List second st) (List third st)))
      ((eq? tag (lit key-line)) (%bx-key-line-set! m (List second st)))
      ((eq? tag (lit key-list)) (%bx-key-list m))
      ((eq? tag (lit key-trap)) (%bx-key-trap m (List second st) (List third st)))
      ((eq? tag (lit on-key)) (%bx-on-key m (List second st) (List third st)))
      ((eq? tag (lit key-text)) (%bx-key-text m (List second st) (List third st)))
      ((eq? tag (lit screen-mode)) (%bx-screen-mode m (List second st) (List third st)))
      ((eq? tag (lit pset)) (%bx-pset m (List ref 1 st) (List ref 2 st) (List ref 3 st) (List ref 4 st) (List ref 5 st)))
      ((eq? tag (lit line)) (%bx-gline m (List ref 1 st) (List ref 2 st) (List ref 3 st) (List ref 4 st)))
      ((eq? tag (lit circle)) (apply %bx-circle (pair m (rest st))))
      ((eq? tag (lit paint)) (apply %bx-paint (pair m (rest st))))
      ((eq? tag (lit beep)) (%bx-beep m))
      ((eq? tag (lit sound)) (%bx-sound m (List second st) (List third st)))
      ((eq? tag (lit play)) (%bx-play m (List second st)))
      ((eq? tag (lit draw)) (%bx-draw m (List second st)))
      ((eq? tag (lit get-pixels)) (%bx-get-pixels m (List ref 1 st) (List ref 2 st) (List ref 3 st)))
      ((eq? tag (lit put-pixels)) (%bx-put-pixels m (List ref 1 st) (List ref 2 st) (List ref 3 st)))
      ((eq? tag (lit llist)) (%bx-to-printer m (fn (_) (%bx-list m (List second st) (List third st)))))
      ((eq? tag (lit clear)) (%bx-clear! m))
      ((eq? tag (lit def)) (%bx-def m st))
      ((eq? tag (lit null)) (%bx-null m (List second st)))
      ((eq? tag (lit poke)) (%bx-poke m (List second st) (List third st)))
      ((eq? tag (lit wait)) (%bx-wait m (List second st) (List third st) (List ref 3 st)))
      ((eq? tag (lit deftype)) (%bx-deftype m (List second st) (List third st)))
      ((eq? tag (lit swap)) (%bx-swap m (List second st) (List third st)))
      ((eq? tag (lit erase)) (%bx-erase m (List second st)))
      ((eq? tag (lit option)) (%bx-option m (List second st)))
      ((eq? tag (lit bad)) (%bx-fail (List second st)))
      (#t (%bx-todo (List second st))))))

; A GOSUB's return, to the position POS, pushed; TRAP is the key whose trap
; made it, nil for a GOSUB statement's
(def %bx-push-gosub!
  (fn (_ m pos trap)
    (m set! (lit stack) (pair (list (lit gosub) pos trap) (m get (lit stack))))))

; A GOSUB's return, to the statements AFTER it on line INDEX, pushed
(def %bx-push-return!
  (fn (_ m index after) (%bx-push-gosub! m (pair index after) ())))

; FOR: the variable set, then its limit and step made its type
(def %bx-for
  (fn (_ m st index after)
    (let ((name (List second st)))
      (do
        (%bx-let! m (list (lit var) name) (List third st))
        (let ((limit (%bx-fit m name (%bx-eval m (List ref 3 st))))
              (step (%bx-fit m name (if (null? (List ref 4 st)) (%bx-int m 1) (%bx-eval m (List ref 4 st))))))
          (m set! (lit stack)
            (pair (list (lit for) name limit step (pair index after))
                  (%bx-drop-for (m get (lit stack)) name))))
        ()))))

(def %bx-on
  (fn (_ m st index after)
    (let ((k (%bx-byte m (%bx-eval m (List second st)))) (ns (List ref 3 st)))
      (if (or (int= k 0) (int< (List length ns) k)) ()
        (let ((to (%bx-goto m (List ref (int- k 1) ns))))
          (do (when (eq? (List third st) (lit gosub)) (%bx-push-return! m index after))
              to))))))

(def %bx-run-statement
  (fn (_ m st)
    (do (%bx-clear! m)
        (match
          ((not (null? (List second st))) (%bx-goto m (List second st)))
          ((int= (Vector length (m get (lit prog))) 0) (lit end))
          (#t (%bx-at-line m 0))))))

; What SCRTCH clears with the program: the trace (TOFF), the protection
; and AUTO
(def %bx-scratch!
  (fn (_ m)
    (m set! (lit trace) #f)
    (m set! (lit protected) #f)
    (m set! (lit auto) #f)))

(def %bx-new
  (fn (_ m)
    (do (%bx-scratch! m)
        (%bx-program! m ())
        (lit end))))

; A tape the monitor could not read or write: the KIM's display shows FFFF
; and BASIC is left, so the run ends
(def %bx-tape-error
  (fn (_ m) (do (%bx-out m "FFFF") (lit end))))

; The program, TXTTAB up to VARTAB, written to the tape with ID $FE, as
; KIM BASIC's SAVE has DUMPT do; a running program goes on
(def %bx-save
  (fn (_ m)
    (let ((mem (%bx-mem m)) (start (%bx-dialect m (lit txttab))))
      (if (tape-save (m get (lit tape)) 254 start (mem-read mem start (int- (mem-at mem (lit vartab)) start)))
        (do (%bx-out m "SAVED") (%bx-newline m) ())
        (%bx-tape-error m)))))

; A line's crunched BYTES as text: by the dialect's LIST where it spells
; crunched bytes, else detokenized
(def %bx-spelled
  (fn (_ m bs)
    (let ((dialect (m get (lit dialect))))
      ((dialect get-or (fn (_ bs) (basic-detokenize dialect bs)) (lit list-text)) bs))))

; The lines of program BYTES, as LNKPRG walks them to a link whose high
; byte is zero, each line's text its tokens spelled out: by the dialect's
; LIST where it spells crunched bytes, and to its end as the dialect's
; line-cut finds it, else at the first zero
(def %bx-program-lines
  (fn (_ m bytes)
    (let ((dialect (m get (lit dialect))))
      ; (TEXT . AFTER): the bytes up to a zero, and those past it
      (let ((upto (dialect get-or
                    (fn (_ bs)
                      (let ((go (fn (self bs acc)
                                  (match
                                    ((null? bs) (pair (List reverse acc) ()))
                                    ((int= (first bs) 0) (pair (List reverse acc) (rest bs)))
                                    (#t (self (rest bs) (pair (first bs) acc)))))))
                        (go bs ())))
                    (lit line-cut)))
            (spell (fn (_ bs) (%bx-spelled m bs))))
        (let ((go (fn (self bs acc)
                    (if (or (int< (List length bs) 4) (int= (List second bs) 0)) (List reverse acc)
                      (let ((cut (upto (List drop 4 bs))))
                        (let ((text (spell (first cut))))
                          (self (rest cut)
                            (pair (%bx-line dialect (int+ (List third bs) (int* 256 (List ref 3 bs))) text)
                                  acc))))))))
          (go bytes ()))))))

; The first record on the tape made the program at TXTTAB, as KIM BASIC's
; LOAD has LOADT do with $FF at ID: "LOADED", then the program relinked and
; its variables cleared, and the next line read with no ready prompt
(def %bx-load
  (fn (_ m)
    (let ((got (tape-load (m get (lit tape)))))
      (if (null? got) (%bx-tape-error m)
        (do (%bx-program! m (%bx-program-lines m (first got)))
            (%bx-out m "LOADED")
            (lit loaded))))))

; --- programs on disk: SAVE, LOAD, RUN and MERGE ------------------------

; The host path of the program file the string V names (PRGFIL): its name
; as OPEN takes it, ?NM for none, and ".BAS" after one with no dot
; (NAMBAS)
(def %bx-program-path
  (fn (_ m v)
    (let ((bytes (%bx-string v)))
      (when (null? bytes) (%bx-fail "NM"))
      (Str8 append (m get (lit file-prefix)) (%bx-file-name v)
        (if (List includes? 46 bytes) "" ".BAS")))))

; SAVE E [,A|,P]: the program written to the file E names, ?AO when that
; is open: with A as LIST spells it; with P protected, 254 and then its
; bytes from TXTTAB to VARTAB encoded (PROSAV); else binary, 255 and then
; the bytes as they are (BINSAV).  CLOSE writes a Control-Z after any
; (DSKCLS).  A protected program is ?FC but with P, once the file is
; opened, as PRGFL2 opens it before BINSAV's PROCHK.  The run goes on.
(def %bx-save-file
  (fn (_ m e opt)
    (let ((path (%bx-program-path m (%bx-eval m e)))
          (protect ((m get (lit dialect)) get-or () (lit protect))))
      (when (and (eq? opt (lit p)) (null? protect)) (%bx-todo "SAVE with ,P"))
      (%bx-not-open! m path)
      (let ((f (files-open path (lit output) 0)))
        (when (str? f) (%bx-fail f))
        (guard (x (do (files-close! f) (error x)))
          (if (eq? opt (lit a))
            (%bx-to-file m f (fn (_) (%bx-list m () ()) (%bx-fresh m)))
            (let ((mem (%bx-mem m)) (start (%bx-dialect m (lit txttab))))
              (let ((bytes (mem-read mem start (int- (mem-at mem (lit vartab)) start))))
                (if (eq? opt (lit p))
                  (files-write-bytes! f (pair 254 ((first protect) bytes)))
                  (do (%bx-prochk m) (files-write-bytes! f (pair 255 bytes))))))))
        (files-close! f)
        ()))))

; The next program line of F as DSKCHI reads one, (BYTES . MORE): to a
; carriage return, one just after a line feed passed over, and a line
; feed that would start the line passed over; ?BO past BUFLEN's 255
; bytes.  MORE is #f at the file's end, the bytes before it dropped
; (INCHR).
(def %bx-file-line
  (fn (_ f)
    (let ((go (fn (self acc k)
                (let ((c (files-byte f)))
                  (match
                    ((int< c 0) (pair () #f))
                    ((and (int= c 13) (not (and (not (null? acc)) (int= (first acc) 10))))
                      (pair (List reverse acc) #t))
                    ((int= c 13) (self acc k))
                    ((int= k 255) (%bx-fail "BO"))
                    ((and (int= c 10) (null? acc)) (self acc k))
                    (#t (self (pair c acc) (int+ k 1))))))))
      (go () 0))))

; F's lines entered as MAIN takes a line typed (MAINGO): one with a number
; stored, a blank one passed over, any other ?FD (DIRDO)
(def %bx-enter-file!
  (fn (self m f)
    (let ((got (%bx-file-line f)))
      (when (rest got)
        (let ((text (bytes->str (first got))))
          (unless (%bx-blank? text)
            (let ((line (%bx-numbered m text)))
              (when (null? line) (%bx-fail "FD"))
              (%bx-store! m (first line) (rest line)))))
        (self m f)))))

; The rest of F the program's bytes from TXTTAB (FSTLOD), passed through
; DECODE, then relinked; ?OM when they reach FRETOP less 86, the program
; left empty (OUTLOD)
(def %bx-binary-load!
  (fn (_ m f decode)
    (let ((mem (%bx-mem m)) (start (%bx-dialect m (lit txttab))))
      (let ((room (int- (int- (mem-at mem (lit fretop)) 86) start)))
        (let ((go (fn (self k acc)
                    (if (int= k room) (%bx-fail "OM")
                      (let ((c (files-binary-byte f)))
                        (if (int< c 0) (List reverse acc) (self (int+ k 1) (pair c acc))))))))
          (%bx-program! m (%bx-program-lines m (decode (go 0 ())))))))))

; The program read from F: none when it is empty, binary after a first
; byte of 255, protected after one of 254, its bytes decoded (PROLOD) and
; the program protected, else its lines entered
(def %bx-read-program!
  (fn (_ m f)
    (let ((b (files-byte f)) (protect ((m get (lit dialect)) get-or () (lit protect))))
      (match
        ((int< b 0) ())
        ((int= b 255) (%bx-binary-load! m f (fn (_ bytes) bytes)))
        ((and (int= b 254) (null? protect)) (%bx-todo "LOAD of a protected program"))
        ((int= b 254)
          (do (m set! (lit protected) #t) (%bx-binary-load! m f (rest protect))))
        (#t (do (files-back! f b) (%bx-enter-file! m f)))))))

; LOAD E [,R] and RUN E [,R] (LRUN): the file E names opened, the program
; cleared and every file closed, none with ,R (NLONLY), and the program
; read.  RUN and ,R then run it from its start; LOAD alone ends at the
; ready prompt, with nothing to continue.
(def %bx-load-file
  (fn (_ m e run keep)
    (let ((f (files-open (%bx-program-path m (%bx-eval m e)) (lit input) 0)))
      (when (str? f) (%bx-fail f))
      (let ((done (fn (_) (files-close! f) (m set! (lit keep-files) #f))))
        (m set! (lit keep-files) keep)
        (guard (x (do (done) (error x)))
          (do (%bx-scratch! m) (%bx-program! m ()) (%bx-read-program! m f)))
        (done)
        (if (and run (int< 0 (Vector length (m get (lit prog))))) (%bx-at-line m 0) (lit ended))))))

; MERGE E: the lines of the file E names entered among the program's
; (OKGETM); a binary or protected file is ?BM.  The ready prompt follows.
(def %bx-merge-file
  (fn (_ m e)
    (let ((f (files-open (%bx-program-path m (%bx-eval m e)) (lit input) 0)))
      (when (str? f) (%bx-fail f))
      (guard (x (do (files-close! f) (error x)))
        (%bx-merge-from! m f))
      (files-close! f)
      (lit ended))))

; F's lines entered among the program's (OKGETM): ?BM for a binary or
; protected file
(def %bx-merge-from!
  (fn (_ m f)
    (let ((b (files-byte f)))
      (unless (int< b 0)
        (when (or (int= b 255) (int= b 254)) (%bx-fail "BM"))
        (files-back! f b)
        (%bx-enter-file! m f)))))

; CHAIN [MERGE] E, LINE, ALL, DELETE RANGE, as FIVEO.ASM runs it.  The
; file E names is opened, LINE read as FRQINT reads it (0 for none) and
; RANGE checked as DELETE checks it.  The variables COMMON names are
; kept, every one with ALL; RANGE's lines are taken out; the program is
; replaced by the file's (CHNENT), or with MERGE its lines entered among
; the program's (OKGETM), the files left open.  Then OPTION BASE is put
; back (TOPTVL), with MERGE the letters' types too, the variables kept
; put back after the program, DATA read from the start, and the program
; run from LINE, its start for 0 (CHNRET).
(def %bx-chain
  (fn (_ m merge e line all range)
    (let ((f (files-open (%bx-program-path m (%bx-eval m e)) (lit input) 0)))
      (when (str? f) (%bx-fail f))
      (let ((done (fn (_) (files-close! f) (m set! (lit keep-files) #f))))
        (guard (x (do (done) (error x)))
          (let ((n (if (null? line) 0 ((%bx-kit m (lit word-bits)) (%bx-number (%bx-eval m line)))))
                (kept (if (null? range) () (%bx-deleted m (first range) (List second range)))))
            (let ((vars (%bx-chain-vars m all))
                  (base (m get (lit base))) (option (m get (lit option))) (deftbl (m get (lit deftbl))))
              (m set! (lit keep-files) #t)
              (unless (null? range) (%bx-program! m kept))
              (if merge (%bx-merge-from! m f)
                (do (%bx-scratch! m) (%bx-program! m ()) (%bx-read-program! m f)))
              (m set! (lit base) base)
              (m set! (lit option) option)
              (when merge (m set! (lit deftbl) deftbl))
              (%bx-chain-restore! m vars)
              (%bx-restore! m)
              (done)
              (match
                ((not (int= n 0)) (%bx-goto m n))
                ((int< 0 (Vector length (m get (lit prog)))) (%bx-at-line m 0))
                (#t (lit ended))))))))))

; The sign that gives a variable's key its type
(def %bx-type-sign
  (fn (_ type) (match ((int= type 3) "$") ((int= type 2) "%") ((int= type 8) "#") (#t "!"))))

; The name a variable's KEY is spelled with its sign, its type whatever
; the letters' types become
(def %bx-key-name
  (fn (_ key)
    (let ((n (Str8 length key)))
      (Str8 append (Str8 sub 0 (int- n 1) key) (%bx-type-sign (int- (str-byte-ref key (int- n 1)) 48))))))

; The keys of the variables and arrays the program's COMMON statements
; name, as CHAIN scans for them: (SIMPLES . ARRAYS).  A name with parens
; is an array's, one with none a simple variable's; one that has no entry
; is passed over.  A string between the parens is ?FC, and an error is
; given in the COMMON's line.
(def %bx-commons
  (fn (_ m)
    (let ((simples (Dict make)) (arrays (Dict make)) (here (m get (lit line))) (d (m get (lit dialect))))
      (List for-each
        (fn (_ l)
          (m set! (lit line) (first l))
          (List for-each
            (fn (_ st)
              (when (eq? (first st) (lit common))
                (List for-each
                  (fn (_ item)
                    (let ((name (first item)))
                      (if (List second item)
                        (do (unless (null? (List third item))
                              (unless (pair? (%bx-eval m (List third item))) (%bx-fail "FC")))
                            (when ((m get (lit arrays)) has? (%bx-key m name))
                              (arrays set! (%bx-key m name) #t)))
                        (unless (null? (%bx-var-at m name))
                          (simples set! (%bx-key m name) #t)))))
                  (basic-parse-common d (List second st)))))
            (List third l)))
        (m get (lit lines)))
      (m set! (lit line) here)
      (pair simples arrays))))

; The variables CHAIN keeps, every one with ALL, else those COMMON names,
; in the order they are in memory: (SIMPLES ARRAYS), each simple (NAME
; VALUE), each array (NAME BOUNDS VALUES), a string's value its text
(def %bx-chain-vars
  (fn (_ m all)
    (let ((common (if all (pair (Dict make) (Dict make)) (%bx-commons m)))
          (at (m get (lit var-at))) (arrays (m get (lit arrays))))
      (let ((kept? (fn (_ keys key) (or all (keys has? key))))
            (value (fn (_ name a)
                     (if (%bx-string-name? m name) (%bx-text (%bx-string (%bx-string-at m a)))
                       (%bx-number-at m name a)))))
        (list
          (List map (fn (_ key) (let ((name (%bx-key-name key))) (list name (value name (at get key)))))
            (List sort (fn (_ a b) (int< (at get a) (at get b)))
              (List filter (fn (_ key) (kept? (first common) key)) (at keys))))
          (List map
            (fn (_ key)
              (let ((name (%bx-key-name key)) (a (arrays get key)))
                (let ((count (List fold (fn (_ n b) (int* n (int+ b 1))) 1 (first a))))
                  (list name (first a)
                        (List map (fn (_ k) (value name (%bx-element-at m name a k))) (List range 0 count))))))
            (List sort (fn (_ a b) (int< (List second (arrays get a)) (List second (arrays get b))))
              (List filter (fn (_ key) (kept? (rest common) key)) (arrays keys)))))))))

; The variables %bx-chain-vars kept put back, in the order they were in
(def %bx-chain-restore!
  (fn (_ m vars)
    (let ((put (fn (_ name a v)
                 (if (%bx-string-name? m name) (%bx-string-to! m a v)
                   (mem-write! (%bx-mem m) a (%bx-number-bytes m name v))))))
      (List for-each (fn (_ s) (put (first s) (%bx-var-at! m (first s)) (List second s))) (first vars))
      (List for-each
        (fn (_ r)
          (let ((name (first r)))
            (let ((a (%bx-array-make m name (List second r))))
              ((m get (lit arrays)) set! (%bx-key m name) a)
              (List for-each (fn (_ k) (put name (%bx-element-at m name a k) (List ref k (List third r))))
                (List range 0 (List length (List third r)))))))
        (List second vars)))))

(def %bx-cont
  (fn (_ m index)
    (let ((at (m get (lit cont))))
      (if (or (int< -1 index) (null? at)) (%bx-fail "CN") at))))

; --- ELSE, WHILE and WEND -------------------------------------------------

; Where a false IF goes on (FALSIF): past the ELSE that matches it among
; the statements AFTER it on line INDEX, each IF between needing an ELSE
; of its own; the next line when there is none
(def %bx-else-of
  (fn (_ index after)
    (let ((go (fn (self sts k)
                (match
                  ((null? sts) (lit next-line))
                  ((eq? (first (first sts)) (lit if)) (self (rest sts) (int+ k 1)))
                  ((eq? (first (first sts)) (lit else))
                    (if (int= k 1) (pair index (rest sts)) (self (rest sts) (int- k 1))))
                  (#t (self (rest sts) k))))))
      (go after 1))))

; Where the WEND that closes a WHILE is (WNDSCN): the position past it,
; found from the statements AFTER the WHILE on line INDEX through the
; lines after, each WHILE between needing a WEND of its own; ?WH when the
; program ends first
(def %bx-wend-of
  (fn (_ m index after)
    (let ((go (fn (self i sts k)
                (match
                  ((null? sts)
                    (let ((next (%bx-after-line m i)))
                      (if (null? next) (%bx-fail "WH") (self (first next) (rest next) k))))
                  ((eq? (first (first sts)) (lit while)) (self i (rest sts) (int+ k 1)))
                  ((eq? (first (first sts)) (lit wend))
                    (if (int= k 1) (pair i (rest sts)) (self i (rest sts) (int- k 1))))
                  (#t (self i (rest sts) k))))))
      (go index after 1))))

; A WEND by where it is: its line's place and how many statements follow it
(def %bx-wend-key (fn (_ index after) (pair index (List length after))))

; The stack from the WHILE entry for the WEND at KEY (FNDWND), FOR entries
; passed over; nil when a GOSUB's or the stack's end comes first
(def %bx-find-while
  (fn (_ stack key)
    (let ((go (fn (self s)
                (match
                  ((null? s) ())
                  ((eq? (first (first s)) (lit for)) (self (rest s)))
                  ((eq? (first (first s)) (lit while))
                    (let ((k (List second (first s))))
                      (if (and (int= (first k) (first key)) (int= (rest k) (rest key))) s (self (rest s)))))
                  (#t ())))))
      (go stack))))

(def %bx-holds? (fn (_ m e) (not ((%bx-kit m (lit zero?)) (%bx-number (%bx-eval m e))))))

; WHILE E: the stack's entry for this loop, and those above it, dropped;
; then the loop entered when E holds, else gone on past its WEND
(def %bx-while
  (fn (_ m st index after)
    (let ((past (%bx-wend-of m index after)))
      (let ((key (%bx-wend-key (first past) (rest past))))
        (let ((s (%bx-find-while (m get (lit stack)) key)))
          (unless (null? s) (m set! (lit stack) (rest s))))
        (if (not (%bx-holds? m (List second st))) past
          (do (m set! (lit stack) (pair (list (lit while) key (List second st) (pair index after)) (m get (lit stack))))
              ()))))))

; WEND: ?WE with no WHILE for it; else the stack cut to that WHILE's entry
; and its formula read again on the WHILE's line, the loop going round
; when it holds and on past the WEND when it does not
(def %bx-wend
  (fn (_ m index after)
    (let ((s (%bx-find-while (m get (lit stack)) (%bx-wend-key index after))))
      (when (null? s) (%bx-fail "WE"))
      (let ((e (first s)))
        (let ((at (List ref 3 e)))
          (m set! (lit stack) s)
          (m set! (lit index) (first at))
          (m set! (lit line) (if (int< (first at) 0) () (first (%bx-line-ref m (first at)))))
          (if (%bx-holds? m (List third e)) at
            (do (m set! (lit stack) (rest s)) (pair index after))))))))

; --- DEFINT, SWAP, ERASE and OPTION BASE ---------------------------------

; DEFINT and its kin: each letter of RANGES given TYPE in DEFTBL
(def %bx-deftype
  (fn (_ m type ranges)
    (List for-each
      (fn (_ r)
        (List for-each (fn (_ i) (Vector set! i type (m get (lit deftbl))))
          (List range (first r) (int+ (rest r) 1))))
      ranges)))

; Where TARGET's value is, its variable made when it has none (PTRGET)
(def %bx-target-at
  (fn (_ m target)
    (let ((name (List second target)))
      (if (eq? (first target) (lit var)) (%bx-var-at! m name)
        (let ((args (List map (fn (_ e) (%bx-eval m e)) (List third target))))
          (let ((a (%bx-array m name (List length args))))
            (%bx-element-at m name a (%bx-slot m a args))))))))

; SWAP A, B: the two values' bytes traded.  ?TM when their types differ;
; ?FC when finding B made a variable, which moves the arrays A may be in
(def %bx-swap
  (fn (_ m a b)
    (let ((mem (%bx-mem m)) (na (List second a)) (nb (List second b)))
      (let ((at-a (%bx-target-at m a)) (arytab (mem-at mem (lit arytab))))
        (let ((at-b (%bx-target-at m b)))
          (unless (int= (%bx-type m na) (%bx-type m nb)) (%bx-fail "TM"))
          (unless (int= arytab (mem-at mem (lit arytab))) (%bx-fail "FC"))
          (let ((n (%bx-element-size m na)))
            (let ((va (mem-read mem at-a n)) (vb (mem-read mem at-b n)))
              (mem-write! mem at-a vb)
              (mem-write! mem at-b va))))))))

; ERASE NAMES: each array taken out of memory, the arrays past it moved
; down; ?FC for one there is none of
(def %bx-erase
  (fn (_ m names)
    (List for-each
      (fn (_ name)
        (let ((arrays (m get (lit arrays))) (key (%bx-key m name)) (mem (%bx-mem m)))
          (unless (arrays has? key) (%bx-fail "FC"))
          (let ((offset (List second (arrays get key))))
            (let ((n (mem-array-erase! mem (int+ (mem-at mem (lit arytab)) offset))))
              (arrays del! key)
              (List for-each
                (fn (_ k)
                  (let ((e (arrays get k)))
                    (when (int< offset (List second e))
                      (arrays set! k (list (first e) (int- (List second e) n))))))
                (arrays keys))))))
      names)))

; OPTION BASE N: the lowest subscript.  The same base again does nothing;
; another is ?DD once OPTION BASE has set one or an array is made
(def %bx-option
  (fn (_ m n)
    (let ((mem (%bx-mem m)))
      (unless (int= n (m get (lit base)))
        (when (or (m get (lit option)) (not (int= (mem-at mem (lit arytab)) (mem-at mem (lit strend)))))
          (%bx-fail "DD"))
        (m set! (lit base) n)
        (m set! (lit option) #t)))))

; ON ERROR GOTO N: 0 turns the trap off, and inside a handler prints the
; error being handled, in its line; else the trap goes to line N, ?US when
; there is none
(def %bx-on-error
  (fn (_ m n)
    (if (int= n 0)
      (do (m set! (lit on-error) ())
          (when (m get-or #f (lit in-error))
            (let ((at (m get (lit erl))))
              (m set! (lit line) (if (int= at 65535) () at))
              (%bx-fail ((%bx-dialect m (lit error-code)) (m get (lit err))))))
          ())
      (do (%bx-find m n) (m set! (lit on-error) n) ()))))

; RESUME: 0 the erring statement again, next the one after it, a line
; number a GOTO; ?RW with no error being handled
(def %bx-resume
  (fn (_ m to)
    (unless (m get-or #f (lit in-error)) (%bx-fail "RW"))
    (let ((at (m get (lit err-at))))
      (let ((pos (match
                   ((eq? to (lit next)) (pair (first at) (rest (rest at))))
                   ((int= to 0) at)
                   (#t (%bx-goto m to)))))
        (m set! (lit in-error) #f)
        pos))))

; Statement ST, run with the statements AFTER it on line INDEX
(def %bx-statement
  (fn (_ m st index after)
    (let ((tag (first st)))
      (match
        ((eq? tag (lit goto)) (%bx-goto m (List second st)))
        ((eq? tag (lit gosub))
          (let ((to (%bx-goto m (List second st))))
            (do (%bx-push-return! m index after) to)))
        ((eq? tag (lit return)) (%bx-return m (if (null? (rest st)) () (List second st))))
        ((eq? tag (lit if))
          (if (%bx-holds? m (List second st)) () (%bx-else-of index after)))
        ((eq? tag (lit else)) (lit next-line))
        ((eq? tag (lit while)) (%bx-while m st index after))
        ((eq? tag (lit wend)) (%bx-wend m index after))
        ((eq? tag (lit for)) (%bx-for m st index after))
        ((eq? tag (lit next)) (%bx-next m (List second st)))
        ; END closes every file (ENDST's CLSALL); STOP leaves them
        ((eq? tag (lit end)) (do (m set! (lit in-error) #f) (%bx-close-all! m) (lit end)))
        ((eq? tag (lit on-error)) (%bx-on-error m (List second st)))
        ((eq? tag (lit error))
          (let ((n (%bx-byte m (%bx-eval m (List second st)))))
            (if (int= n 0) (%bx-fail "FC") (%bx-fail ((%bx-dialect m (lit error-code)) n)))))
        ((eq? tag (lit resume)) (%bx-resume m (List second st)))
        ((eq? tag (lit stop)) (lit stop))
        ((eq? tag (lit on)) (%bx-on m st index after))
        ((eq? tag (lit input))
          (if (int< index 0) (%bx-fail "ID") (%bx-input m (List second st) (List third st))))
        ((eq? tag (lit line-input)) (%bx-line-input m (List second st) (List third st)))
        ((eq? tag (lit write)) (do (%bx-output-to m (List third st) (fn (_) (%bx-write m (List second st)))) ()))
        ((eq? tag (lit mid))
          (do (%bx-mid! m (List second st) (List third st) (List ref 3 st) (List ref 4 st)) ()))
        ((eq? tag (lit get))
          (if (int< index 0) (%bx-fail "ID") (%bx-get-keys m (List second st))))
        ((eq? tag (lit randomize)) (%bx-randomize m (List second st)))
        ((eq? tag (lit run)) (%bx-run-statement m st))
        ((eq? tag (lit new)) (%bx-new m))
        ; SYSTEM: every file closed (CLSALL), then the session ends
        ((eq? tag (lit system)) (do (%bx-close-all! m) (lit system)))
        ((eq? tag (lit delete)) (%bx-delete m (List second st) (List third st)))
        ((eq? tag (lit renum)) (%bx-renum m (List second st) (List third st) (List ref 3 st)))
        ((eq? tag (lit auto)) (%bx-auto m (List second st) (List third st)))
        ; TRON and TROFF: the trace flag (TRCFLG) set or cleared
        ((eq? tag (lit tron)) (do (m set! (lit trace) #t) ()))
        ((eq? tag (lit troff)) (do (m set! (lit trace) #f) ()))
        ((eq? tag (lit save)) (%bx-save m))
        ((eq? tag (lit load)) (%bx-load m))
        ((eq? tag (lit save-file)) (%bx-save-file m (List second st) (List third st)))
        ((eq? tag (lit load-file)) (%bx-load-file m (List second st) (List third st) (List ref 3 st)))
        ((eq? tag (lit merge-file)) (%bx-merge-file m (List second st)))
        ((eq? tag (lit width)) (%bx-width m (List second st) (List third st) (List ref 3 st) (List ref 4 st)))
        ((eq? tag (lit width-file)) (%bx-width-file m (List second st) (List third st)))
        ((eq? tag (lit width-lpt)) (do (%bx-printer-width! m (%bx-width-of m (List second st))) ()))
        ((eq? tag (lit chain))
          (%bx-chain m (List second st) (List third st) (List ref 3 st) (List ref 4 st) (List ref 5 st)))
        ; COMMON is passed over, as DATA is; CHAIN reads it
        ((eq? tag (lit common)) ())
        ((eq? tag (lit cont)) (%bx-cont m index))
        ; EDIT N, or EDIT . for DOT: N made DOT, then ?US when there is no
        ; line N, else the run ends there and the line is put back to be
        ; corrected
        ((eq? tag (lit edit))
          (let ((n (if (eq? (List second st) (lit dot)) (m get (lit dot)) (List second st))))
            (m set! (lit dot) n)
            (%bx-find m n)
            (m set! (lit edit-line) n)
            (lit edit)))
        (#t (do (%bx-effect m st tag) ()))))))

; The statements of line INDEX, -1 the line typed
(def %bx-statements
  (fn (_ m index)
    (if (int< index 0) (m get (lit direct)) (List third (%bx-line-ref m index)))))

; The position after the end of line INDEX, or nil at the program's end
(def %bx-after-line
  (fn (_ m index)
    (let ((i (int+ index 1)))
      (if (or (int< index 0) (not (int< i (Vector length (m get (lit prog)))))) ()
        (%bx-at-line m i)))))

; How many statements run between collects.  Each leaves some 35000 objects
; behind, and a loop is no faster with fewer collects than this.
(def %bx-sweep-every 64)

; A collect once every %bx-sweep-every statements
(def %bx-sweep
  (fn (_ m)
    (let ((n (int+ (m get-or 0 (lit steps)) 1)))
      (if (int< n %bx-sweep-every) (m set! (lit steps) n)
        (do (m set! (lit steps) 0) (Heap collect))))))

; The error E of the statement at AT taken by the ON ERROR line, when one
; is set and no error is being handled: ERR and ERL set, AT kept for
; RESUME, and the line's start answered
(def %bx-trap
  (fn (_ m e at)
    (let ((label (Err label e)))
      (if (or (m get-or #f (lit in-error)) (null? (m get-or () (lit on-error)))
              (not (List includes? label (list (lit basic) (lit basic-overflow) (lit basic-div0)))))
        (error e)
        (let ((code (match
                      ((eq? label (lit basic-overflow)) "OV")
                      ((eq? label (lit basic-div0)) "/0")
                      (#t (Err text e))))
              (n (m get (lit line))))
          (m set! (lit err) ((%bx-dialect m (lit error-number)) code))
          (m set! (lit erl) (if (null? n) 65535 n))
          (unless (null? n) (m set! (lit dot) n))
          (m set! (lit err-at) at)
          (m set! (lit in-error) #t)
          ; STKERR: no function is running
          (m set! (lit frame) ())
          (%bx-goto m (m get-or () (lit on-error))))))))

; The position after line INDEX; past the program's last line while an
; error is being handled, ?NR (PRGEND)
(def %bx-next-line
  (fn (_ m index)
    (let ((pos (%bx-after-line m index)))
      (if (and (null? pos) (not (int< index 0)) (m get-or #f (lit in-error))) (%bx-fail "NR") pos))))

; Under TRON, the line number in brackets as a program line begins (GONE4):
; STS its whole statement list, as a jump to it or the run onto it gives
(def %bx-trace
  (fn (_ m index sts)
    (unless (int< index 0)
      (let ((line (%bx-line-ref m index)))
        (when (same? sts (List third line))
          (%bx-out m (Str8 append "[" (%bx-linprt m (first line)) "]")))))))

; Run from POS to an END, a STOP or the program's end: answers end or stop,
; or loaded after a LOAD.  While ON ERROR is set each statement runs under
; the trap.  Ctrl-C ends it as a STOP does.
(def %bx-run
  (fn (_ m pos)
    (let ((go (fn (self pos)
                (if (null? pos) (lit end)
                  (let ((index (first pos)) (sts (rest pos)) (due (%bx-event-due m)))
                    (match
                      ; a key's trap taken between statements (NEWSTT)
                      ((not (null? due)) (self (%bx-event-take! m due pos)))
                      ((null? sts) (self (%bx-next-line m index)))
                      (#t (do
                        (m set! (lit running) pos)
                        (%bx-look! m)
                        (%bx-event-poll! m)
                        (%bx-sweep m)
                        (m set! (lit index) index)
                        (m set! (lit line) (if (int< index 0) () (first (%bx-line-ref m index))))
                        (when (m get-or #f (lit trace)) (%bx-trace m index sts))
                        (let ((r (if (null? (m get-or () (lit on-error)))
                                   (%bx-statement m (first sts) index (rest sts))
                                   (guard (e (%bx-trap m e pos))
                                     (%bx-statement m (first sts) index (rest sts))))))
                          (match
                            ((null? r) (self (pair index (rest sts))))
                            ((eq? r (lit next-line)) (self (%bx-next-line m index)))
                            ((eq? r (lit loaded)) r)
                            ; a program replaced: its end, with nothing to continue
                            ((eq? r (lit ended)) (lit end))
                            ((eq? r (lit edit)) r)
                            ((eq? r (lit system)) r)
                            ((or (eq? r (lit end)) (eq? r (lit stop)))
                              (do (m set! (lit cont) (pair index (rest sts))) r))
                            (#t (self r))))))))))))
      (guard (e (if (eq? (Err label e) (lit basic-break)) (%bx-broken m) (error e)))
        (go pos)))))

; --- a line typed ---------------------------------------------------------

; The dialect's " IN N" for a line of the program, nothing for the line
; typed
(def %bx-where
  (fn (_ m)
    (let ((n (m get (lit line))))
      (if (null? n) "" (Str8 append (%bx-dialect m (lit in-text)) (%bx-linprt m n))))))

(def %bx-ready
  (fn (_ m)
    (%bx-fresh m)
    (%bx-out m (%bx-dialect m (lit ready)))
    (%bx-newline m)))

; Line N put back to be corrected (EREDIT): as LIST spells it, handed to
; the machine's edit, which shows it and answers the line as corrected, or
; nil when it is left.  The answer is typed as any line is.  A machine with
; no edit prints the line, as the screen shows it.
(def %bx-edit-line
  (fn (_ m n)
    (let ((line (%bx-line-ref m (%bx-find m n)))
          (edit (m get-or () (lit edit))))
      (m set! (lit dot) n)
      (%bx-fresh m)
      (when (m get-or #f (lit protected))
        (let ((bytes (first (List ref 3 line))))
          (%bx-out m (Str8 append (%bx-linprt m n) (if (and (not (null? bytes)) (int= (first bytes) 9)) "" " ")))
          (%bx-fail "FC")))
      (let ((text (%bx-listed m line)))
        (if (null? edit)
          (do (%bx-out m text) (%bx-newline m))
          (let ((typed (edit text)))
            (m set! (lit col) 0)
            (unless (null? typed) (basic-type m typed))))))))

; A protected program's line is not put back: its number and the blank
; after it are printed (ERED4), then ?FC (BUFLIN's PROCHK) and the ready
; prompt
(def %bx-edit
  (fn (_ m n)
    (let ((r (%bx-guarded (fn (_) (do (%bx-edit-line m n) ())))))
      (unless (null? r)
        (%bx-report m r)
        (%bx-ready m)))))

; Whether error R puts its line back to be corrected (ERREDT): a syntax
; error in line N, not the line typed and not line 0, for a dialect that
; edits one
(def %bx-erredt?
  (fn (_ m r n)
    (and (not (null? n)) (not (int= n 0))
         ((m get (lit dialect)) get-or #f (lit erredt))
         (eq? (Err label r) (lit basic)) (str=? (Err text r) "SN"))))

; The statements of TEXT run as the line typed.  EDIT goes on to MAIN with
; no ready prompt, its line put back to be corrected; a syntax error in a
; line of the program has its line put back after the ready prompt.
; SYSTEM ends the session with no ready prompt: the machine's exit is
; called, and a machine with none goes on with the next line.
(def %bx-direct
  (fn (_ m text)
    (%bx-crunch-told m (basic-crunch (m get (lit dialect)) text))
    (m set! (lit direct) (basic-parse-line (m get (lit dialect)) (basic-lex (m get (lit dialect)) text)))
    (m set! (lit line) ())
    ; an end or a stop ends the printer's line first (ENDCON)
    (let ((r (%bx-guarded
               (fn (_)
                 (let ((r (%bx-run m (pair -1 (m get (lit direct))))))
                   (when (or (eq? r (lit stop)) (eq? r (lit end))) (%bx-printer-end! m))
                   r))))
          (n ()))
      (match
        ((eq? r (lit stop))
          (do (%bx-fresh m)
              (%bx-out m (Str8 append (%bx-dialect m (lit break-text)) (%bx-where m)))))
        ((eq? r (lit end)) ())
        ((eq? r (lit loaded)) ())
        ((eq? r (lit edit)) ())
        ((eq? r (lit system)) ())
        (#t (do (set! n (m get (lit line))) (%bx-report m r))))
      ; LOAD goes on to MAIN, the next line read with no ready prompt
      (match
        ((eq? r (lit loaded)) ())
        ((eq? r (lit edit)) (%bx-edit m (m get (lit edit-line))))
        ((eq? r (lit system))
          (do (when (%bx-key-line? m) (%bx-screen-free! m))
              (let ((quit (m get-or () (lit exit)))) (unless (null? quit) (quit)))))
        (#t (do (%bx-ready m)
                (when (%bx-erredt? m r n) (%bx-edit m n))))))))

; The labels a run stops for: a BASIC error, a statement not here yet, and
; an overflow or a division by zero no kit operation went on from
(def %bx-stops (list (lit basic) (lit basic-todo) (lit basic-overflow) (lit basic-div0)))

; What THUNK answers, or the BASIC error it raises
(def %bx-guarded
  (fn (_ thunk)
    (guard (e (if (List includes? (Err label e) %bx-stops) e (error e)))
      (thunk))))

; The error R printed as the dialect prints it, the stack emptied and no
; function running
(def %bx-report
  (fn (_ m r)
    (m set! (lit stack) ())
    (m set! (lit cont) ())
    (m set! (lit frame) ())
    (m set! (lit in-error) #f)
    (unless (null? (m get (lit line))) (m set! (lit dot) (m get (lit line))))
    (%bx-fresh m)
    (let ((label (Err label r)))
      (%bx-out m
        (Str8 append
          (if (eq? label (lit basic-todo)) ((%bx-dialect m (lit todo-text)) (Err text r))
            ((%bx-dialect m (lit error-text))
              (match
                ((eq? label (lit basic-overflow)) "OV")
                ((eq? label (lit basic-div0)) "/0")
                (#t (Err text r)))))
          (%bx-where m))))))

; Line N stored; ?OM when it does not fit, and the ready prompt after it.
; Under AUTO the next number is set first, and a blank line neither
; deletes the line nor is an error.
(def %bx-stored
  (fn (_ m n text)
    (m set! (lit line) ())
    (m set! (lit dot) n)
    (let ((r (%bx-guarded
               (fn (_)
                 (let ((auto (m get (lit auto))))
                   (when auto (%bx-prochk m) (%bx-auto-next! m n))
                   (unless (and auto (%bx-blank? text)) (%bx-store! m n text))
                   ())))))
      (unless (null? r)
        (%bx-report m r)
        (%bx-ready m)))))

; TEXT as a line of the program: (N . REST) when it starts with a line
; number no greater than the dialect's last, else nil.  The digits and
; the blanks after them are the number, as LINGET reads them.
(def %bx-numbered
  (fn (_ m text)
    (let ((n (Str8 length text)))
      (let ((skip (fn (self i) (if (and (int< i n) (int= (str-byte-ref text i) 32)) (self (int+ i 1)) i))))
        (let ((start (skip 0)))
          (when (and (int< start n)
                     (not (int< (str-byte-ref text start) 48)) (not (int< 57 (str-byte-ref text start))))
            (let ((go (fn (self i k)
                        (match
                          ((not (int< i n)) (pair k i))
                          ((int= (str-byte-ref text i) 32) (self (int+ i 1) k))
                          ((and (not (int< (str-byte-ref text i) 48)) (not (int< 57 (str-byte-ref text i))))
                            (self (int+ i 1) (int+ (int* k 10) (int- (str-byte-ref text i) 48))))
                          (#t (pair k i))))))
              (let ((got (go start 0)))
                (when (not (int< (%bx-dialect m (lit line-max)) (first got)))
                  (pair (first got) (Str8 sub (rest got) (int- n (rest got)) text)))))))))))

; A line's text after its number: under AUTO, the * printed after it
; skipped, and the blank after that (MAINBX)
(def %bx-auto-text
  (fn (_ m text)
    (if (and (m get (lit auto)) (m get (lit auto-star))
             (int< 0 (Str8 length text)) (int= (str-byte-ref text 0) 42))
      (let ((k (if (and (int< 1 (Str8 length text)) (int= (str-byte-ref text 1) 32)) 2 1)))
        (Str8 sub k (int- (Str8 length text) k) text))
      text)))

; A line stored when it starts with a line number, else run
(def %bx-typed
  (fn (_ m text)
    (let ((got (%bx-numbered m text)))
      (if (null? got) (%bx-direct m text) (%bx-stored m (first got) (%bx-auto-text m (rest got)))))))

; What MAIN prints under AUTO before the line is read, nil without: the
; number AUTO gives the line, then * when the program has that line
; already, else a blank
(def %bx-auto-shown
  (fn (_ m)
    (when (m get (lit auto))
      (let ((n (m get (lit auto-line))))
        (m set! (lit auto-star) (not (null? ((m get (lit at)) get n))))
        (Str8 append (%bx-linprt m n) (if (m get (lit auto-star)) "*" " "))))))

; Ctrl-C at the line AUTO numbered: AUTO ended and a new line begun
; (EDTBRK), MAIN going on with no ready prompt
(def basic-auto-break!
  (fn (_ m)
    (m set! (lit auto) #f)
    (m set! (lit auto-shown) ())
    (%bx-newline m)))

; --- starting up ----------------------------------------------------------

; The number LINGET reads from TEXT, blanks anywhere, with nothing after it:
; nil when TEXT is not one or it passes 63999
(def %bx-linget
  (fn (_ text)
    (let ((n (Str8 length text)))
      (let ((go (fn (self i k digits)
                  (match
                    ((not (int< i n)) (if digits k ()))
                    ((int= (str-byte-ref text i) 32) (self (int+ i 1) k digits))
                    ((and (not (int< (str-byte-ref text i) 48)) (not (int< 57 (str-byte-ref text i))))
                      (let ((k (int+ (int* k 10) (int- (str-byte-ref text i) 48))))
                        (if (int< 63999 k) () (self (int+ i 1) k #t))))
                    (#t ())))))
        (go 0 0 #f)))))

; Whether TEXT is blank, as the first CHRGET finds it
(def %bx-blank? (fn (_ text) (or (null? text) (= (Str8 length (Str8 trim text)) 0))))

; What INIT prints once the machine has started: the bytes free (MEMSIZ
; less TXTTAB, less the dialect's free-less) and the banner, in the
; dialect's order, then the ready prompt
(def %bx-started!
  (fn (_ m)
    (let ((dialect (m get (lit dialect))) (mem (%bx-mem m)))
      (let ((free (fn (_)
                    (%bx-out m (Str8 append
                                 (%bx-linprt m (int- (int- (mem-at mem (lit memsiz)) (mem-at mem (lit txttab)))
                                                     (dialect get-or 0 (lit free-less))))
                                 (dialect get (lit free-text))))
                    (%bx-newline m)))
            (banner (fn (_) (List for-each (fn (_ line) (%bx-out m line) (%bx-newline m)) (dialect get (lit banner))))))
        (m set! (lit boot) ())
        (%bx-clear! m)
        (if (dialect get-or #f (lit banner-first))
          (do (banner) (free))
          (do (%bx-newline m) (free) (%bx-newline m) (banner)))
        (%bx-ready m)))))

; The machine started as the dialect's does (INIT): MEMORY SIZE? (blank
; for all the RAM the dialect has) and WIDTH? (blank for its width), each
; asked again until it is answered with a number it takes, then the bytes
; free and the dialect's banner.  basic-boot-prompt is the question the
; machine is waiting on, nil once it has started; basic-boot-answer! takes
; the line typed in answer.  A dialect that asks nothing starts at once.
(def basic-boot-prompt
  (fn (_ m)
    (let ((dialect (m get (lit dialect))))
      (match
        ((eq? (m get (lit boot)) (lit memory)) (Str8 append (dialect get (lit memory-prompt)) "? "))
        ((eq? (m get (lit boot)) (lit width)) (Str8 append (dialect get (lit width-prompt)) "? "))
        (#t ())))))

(def basic-boot-answer!
  (fn (_ m reply)
    (%bx-nulls m)
    (let ((dialect (m get (lit dialect))) (start (%bx-dialect m (lit txttab))))
      (if (eq? (m get (lit boot)) (lit memory))
        (let ((k (if (%bx-blank? reply) (dialect get (lit ram-top)) (%bx-linget reply))))
          (unless (or (null? k) (not (int< (int+ start 2) k)))
            (m set! (lit mem) (mem-make (m get (lit layout)) start k))
            (m set! (lit boot) (lit width))))
        (let ((k (if (%bx-blank? reply) (m get (lit width)) (%bx-linget reply))))
          (unless (or (null? k) (int< k 16) (int< 255 k))
            (unless (%bx-blank? reply) (%bx-width! m k (int- k (int% k (dialect get (lit zone))))))
            (%bx-started! m)))))))

; The machine started, its questions asked and answered with IN's lines
(def basic-boot
  (fn (_ m)
    (basic-boot-begin! m)
    (let ((go (fn (self)
                (let ((prompt (basic-boot-prompt m)))
                  (unless (null? prompt)
                    (%bx-out m prompt)
                    (basic-boot-answer! m (%bx-echoed m ((m get (lit in)) (%bx-line-before m))))
                    (self))))))
      (go))))

; The machine made to wait on its start-up questions, the lines typed until
; it has started answering basic-boot-prompt; started at once by a
; dialect that asks none
(def basic-boot-begin!
  (fn (_ m)
    (if ((m get (lit dialect)) has? (lit memory-prompt))
      (do (m set! (lit boot) (lit memory)) (%bx-newline m))
      (%bx-started! m))
    ()))

; A line typed, upper-cased outside its strings, REM and DATA when the
; machine folds case.  The terminal has shown its new line; the zero bytes
; after it are the machine's, as INLIN ends with CRDO.
;
; Under AUTO each line is begun with its number, as GW-BASIC's screen
; shows it: handed to the machine's edit, which answers the line as
; typed, nil for ctrl-c; a machine with no edit prints the number and
; types the next line after it.  With the key line on, the terminal is
; held to the lines above it until the line has run.
(def basic-type
  (fn (_ m text)
    (%bx-echoed m text)
    (%bx-keys-forget! m)
    (when (%bx-key-line? m) (%bx-screen-hold! m))
    (let ((go (fn (self text)
                (let ((shown (m get-or () (lit auto-shown))))
                  (m set! (lit auto-shown) ())
                  (%bx-nulls m)
                  (let ((text (if (null? shown) text (Str8 append shown text))))
                    (%bx-typed m (if (m get (lit fold-case)) (basic-fold (m get (lit dialect)) text) text)))
                  (let ((shown (%bx-auto-shown m)) (edit (m get-or () (lit edit))))
                    (match
                      ((null? shown) ())
                      ((null? edit) (do (%bx-out m shown) (m set! (lit auto-shown) shown)))
                      (#t (let ((typed (edit shown)))
                            (m set! (lit col) 0)
                            (if (null? typed) (basic-auto-break! m) (self typed))))))))))
      (go text)
      (when (%bx-key-line? m) (%bx-screen-free! m))
      ())))

(provide basic/exec basic-machine basic-boot basic-boot-begin! basic-boot-prompt basic-boot-answer!
  basic-type basic-auto-break! basic-tape-file)
