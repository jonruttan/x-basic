; # x-basic -- BASIC on x-lang
;
; ## lib/basic/parse.x -- tokens to statements
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A line's tokens to its statements, each a list headed by its name.  Every
; reader here takes the dialect D and the tokens and answers (RESULT .
; TOKENS-LEFT).  A statement that does not parse becomes (bad "SN"), which
; raises when it is reached, as Microsoft's BASICs report syntax when they
; run a line and not when it is typed.
;
; IF is (if EXPR) followed by what came after THEN as statements of the same
; line: a false IF skips the rest of the line, and THEN 100 is GOTO 100.
;
; Expressions, loosest first: IMP, EQV, XOR, OR, AND, NOT, the relations,
; + and -, MOD, \, * and /, a sign, ^.  So NOT A=B is NOT (A=B), -2^2 is
; -4, and 2^-1 is .5.  A level whose word is not one of the dialect's
; reserved words is never met: the 6502's has no \, MOD, XOR, EQV or IMP.
;
;   (num N) (str TEXT) (var NAME) (elem NAME ARGS) (call WORD ARGS)
;   (neg E) (not E) (op WORD A B) (rel MASK A B)
;
; A number is read by the dialect's reader (its numbers' read) from the
; text of the tokens: the 6502's FIN runs on crunched text, where a
; reserved word other than + and - ends it, the 8086's on the text as
; typed.  A name is its first characters, as many as the dialect keeps,
; and its type sign, one of the dialect's; MASK holds 1 for <, 2 for = and
; 4 for >.

(module basic/parse)
(import x/type/list)
(import x/type/str)
(import x/type/dict)
(import x/type/err)
(import x/core/doors int+ int- int* int< int= int| str-byte-ref)
(import basic/lex basic-lex)

(def %bp-fail (fn (_) (Err raise (lit basic) "SN")))

; --- tokens ---------------------------------------------------------------

(def %bp-kw?
  (fn (_ ts word)
    (and (not (null? ts)) (eq? (first (first ts)) (lit kw))
         (str=? (List second (first ts)) word))))

(def %bp-c?
  (fn (_ ts ch)
    (and (not (null? ts)) (eq? (first (first ts)) (lit c))
         (str=? (List second (first ts)) ch))))

; The byte of a one-byte token, or nil
(def %bp-byte
  (fn (_ ts)
    (if (or (null? ts) (not (eq? (first (first ts)) (lit c)))) ()
      (str-byte-ref (List second (first ts)) 0))))

(def %bp-letter? (fn (_ b) (and (not (null? b)) (not (int< b 65)) (not (int< 90 b)))))
(def %bp-digit? (fn (_ b) (and (not (null? b)) (not (int< b 48)) (not (int< 57 b)))))

; Whether TS starts a name: a name token, or a letter
(def %bp-name? (fn (_ ts) (or (and (not (null? ts)) (eq? (first (first ts)) (lit name))) (%bp-letter? (%bp-byte ts)))))

; Whether TS is at the end of a statement: a colon, or a ' remark or an
; ELSE, which CRUNCH stores after one
(def %bp-end?
  (fn (_ ts)
    (or (null? ts) (%bp-c? ts ":") (%bp-kw? ts "ELSE")
        (and (eq? (first (first ts)) (lit rem)) (Str8 starts? "'" (List second (first ts)))))))

(def %bp-expect-c
  (fn (_ ts ch) (if (%bp-c? ts ch) (rest ts) (%bp-fail))))

(def %bp-expect-kw
  (fn (_ ts word) (if (%bp-kw? ts word) (rest ts) (%bp-fail))))

; --- numbers and names ----------------------------------------------------

; Digits at TS: (BYTES . TS-LEFT)
(def %bp-digits
  (fn (_ ts)
    (let ((go (fn (self ts acc)
                (let ((b (%bp-byte ts)))
                  (if (%bp-digit? b) (self (rest ts) (pair b acc))
                    (pair (List reverse acc) ts))))))
      (go ts ()))))

; A line number: digits only, no more than the dialect's last
(def %bp-line-number
  (fn (_ d ts)
    (let ((got (%bp-digits ts)))
      (if (null? (first got)) (%bp-fail)
        (let ((n (List fold (fn (_ n b) (int+ (int* n 10) (int- b 48))) 0 (first got))))
          (if (int< (d get (lit line-max)) n) (%bp-fail) (pair n (rest got))))))))

; The text a number is read from at TS: every token's, or for crunched
; text those up to a reserved word other than + and -
(def %bp-number-text
  (fn (_ d ts)
    (let ((raw (eq? (d get (lit number-text)) (lit raw))))
      (let ((go (fn (self ts acc)
                  (if (or (null? ts)
                          (and (not raw) (eq? (first (first ts)) (lit kw))
                               (not (List includes? (List second (first ts)) (list "+" "-")))))
                    (Str8 join "" (List reverse acc))
                    (self (rest ts) (pair (List second (first ts)) acc))))))
        (go ts ())))))

; TS with its first N characters gone: a token they end inside is read
; again from the byte after them
(def %bp-drop-chars
  (fn (_ d ts n)
    (if (int= n 0) ts
      (let ((k (Str8 length (List second (first ts)))))
        (if (not (int< n k)) (%bp-drop-chars d (rest ts) (int- n k))
          (let ((text (List second (first ts))))
            (List append (basic-lex d (Str8 sub n (int- k n) text)) (rest ts))))))))

; The number at TS, read by the dialect, and the overflow it raised going
; on, or nil: ((NUMBER . TS-LEFT) . RAISED), the first nil when TS holds no
; number
(def %bp-fin
  (fn (_ d ts)
    (let ((reader ((d get (lit numbers)) get (lit read))) (text (%bp-number-text d ts)))
      (let ((got (guard (e (if (eq? (Err label e) (lit basic-overflow))
                             (pair (Assoc get (lit value) (e data)) e)
                             (error e)))
                   (pair (reader text 0) ()))))
        (pair (if (null? (first got)) () (pair (first (first got)) (%bp-drop-chars d ts (rest (first got)))))
              (rest got))))))

; The number at TS: (NUMBER . TS-LEFT), or nil.  An overflow goes on with
; the number it gives; CRUNCH tells of it as the line is entered.
(def %bp-read-number (fn (_ d ts) (first (%bp-fin d ts))))

(def %bp-number
  (fn (_ d ts)
    (let ((got (%bp-read-number d ts)))
      (if (null? got) (%bp-fail) (pair (list (lit num) (first got)) (rest got))))))

; A name at TS: a name token, or a letter then letters and digits; then a
; type sign.  The name kept is as many characters as the dialect keeps,
; and the sign; one longer than the dialect allows is ?SN.
(def %bp-name
  (fn (_ d ts)
    (unless (%bp-name? ts) (%bp-fail))
    (let ((got (if (eq? (first (first ts)) (lit name)) (pair (List second (first ts)) (rest ts))
                 (let ((go (fn (self ts acc)
                             (let ((b (%bp-byte ts)))
                               (if (or (%bp-letter? b) (%bp-digit? b)) (self (rest ts) (pair b acc))
                                 (pair (bytes->str (List reverse acc)) ts))))))
                   (go ts ())))))
      (let ((text (first got)) (keep (d get (lit name-length))) (limit (d get-or () (lit name-limit))))
        (when (and (not (null? limit)) (int< limit (Str8 length text))) (%bp-fail))
        (let ((sign (let ((t (rest got)))
                      (if (and (not (null? t)) (eq? (first (first t)) (lit c))
                               (Str8 includes? (List second (first t)) (d get (lit suffixes))))
                        (List second (first t)) ""))))
          (pair (Str8 append (if (int< keep (Str8 length text)) (Str8 sub 0 keep text) text) sign)
                (if (= (Str8 length sign) 0) (rest got) (rest (rest got)))))))))

; Expressions separated by commas, to a closing parenthesis
(def %bp-args
  (fn (_ d ts)
    (let ((go (fn (self ts acc)
                (let ((got (basic-parse-expr d ts)))
                  (if (%bp-c? (rest got) ",") (self (rest (rest got)) (pair (first got) acc))
                    (pair (List reverse (pair (first got) acc)) (%bp-expect-c (rest got) ")")))))))
      (go ts ()))))

; A variable, or an array element when a parenthesis follows
(def %bp-target
  (fn (_ d ts)
    (let ((got (%bp-name d ts)))
      (if (%bp-c? (rest got) "(")
        (let ((args (%bp-args d (rest (rest got)))))
          (pair (list (lit elem) (first got) (first args)) (rest args)))
        (pair (list (lit var) (first got)) (rest got))))))

; --- expressions ----------------------------------------------------------

; The functions, by reserved word, and how many arguments each takes: a
; list of the counts it accepts
(def %bp-functions
  (list (pair "SGN" (list 1)) (pair "INT" (list 1)) (pair "ABS" (list 1))
        (pair "USR" (list 1)) (pair "FRE" (list 1)) (pair "POS" (list 1))
        (pair "SQR" (list 1)) (pair "RND" (list 1)) (pair "LOG" (list 1))
        (pair "EXP" (list 1)) (pair "COS" (list 1)) (pair "SIN" (list 1))
        (pair "TAN" (list 1)) (pair "ATN" (list 1)) (pair "PEEK" (list 1))
        (pair "LEN" (list 1)) (pair "STR$" (list 1)) (pair "VAL" (list 1))
        (pair "ASC" (list 1)) (pair "CHR$" (list 1)) (pair "LEFT$" (list 2))
        (pair "RIGHT$" (list 2)) (pair "MID$" (list 2 3))
        (pair "CINT" (list 1)) (pair "CSNG" (list 1)) (pair "CDBL" (list 1)) (pair "FIX" (list 1))
        (pair "HEX$" (list 1)) (pair "OCT$" (list 1)) (pair "SPACE$" (list 1))
        (pair "STRING$" (list 2)) (pair "INSTR" (list 2 3))
        (pair "MKI$" (list 1)) (pair "MKS$" (list 1)) (pair "MKD$" (list 1))
        (pair "CVI" (list 1)) (pair "CVS" (list 1)) (pair "CVD" (list 1))
        (pair "EOF" (list 1)) (pair "LOC" (list 1)) (pair "LOF" (list 1)) (pair "LPOS" (list 1)) (pair "SCREEN" (list 2 3)) (pair "POINT" (list 2))))

(def %bp-primary
  (fn (_ d ts)
    ; a statement that ends where a value starts is the dialect's own error
    ; (EVAL)
    (let ((t (if (%bp-end? ts) (Err raise (lit basic) (d get-or "SN" (lit no-operand))) (first ts))))
      (match
        ((eq? (first t) (lit str))
          (let ((text (List second t)))
            (let ((n (Str8 length text)))
              (pair (list (lit str)
                          (if (and (int< 1 n) (int= (str-byte-ref text (int- n 1)) 34))
                            (Str8 sub 1 (int- n 2) text)
                            (Str8 sub 1 (int- n 1) text))
                          (List ref 2 t))
                    (rest ts)))))
        ((%bp-c? ts "(")
          (let ((got (basic-parse-expr d (rest ts))))
            (pair (first got) (%bp-expect-c (rest got) ")"))))
        ((or (%bp-digit? (%bp-byte ts)) (%bp-c? ts ".") (%bp-c? ts "&")) (%bp-number d ts))
        ((%bp-name? ts) (%bp-target d ts))
        ; FN, a name, and its argument in parentheses (FNDOER); where the
        ; dialect keeps a parameter block, its arguments or none: (fn NAME
        ; ARGS), ARGS nil with no parentheses
        ((%bp-kw? ts "FN")
          (let ((name (%bp-name d (rest ts))))
            (match
              ((null? (d get-or () (lit fn-block)))
                (let ((got (basic-parse-expr d (%bp-expect-c (rest name) "("))))
                  (pair (list (lit fn) (first name) (first got)) (%bp-expect-c (rest got) ")"))))
              ((%bp-c? (rest name) "(")
                (let ((args (%bp-args d (rest (rest name)))))
                  (pair (list (lit fn) (first name) (first args)) (rest args))))
              (#t (pair (list (lit fn) (first name) ()) (rest name))))))
        ; a function the dialect lets go without its argument, as RND is
        ((and (eq? (first t) (lit kw)) (not (%bp-c? (rest ts) "("))
              (List find (fn (_ w) (str=? w (List second t))) (d get-or () (lit bare-calls))))
          (pair (list (lit call) (List second t) ()) (rest ts)))
        ((eq? (first t) (lit kw))
          (let ((fun (List find (fn (_ f) (str=? (first f) (List second t))) %bp-functions)))
            (if (null? fun) (%bp-fail)
              (let ((args (%bp-args d (%bp-expect-c (rest ts) "("))))
                (if (List includes? (List length (first args)) (rest fun))
                  (pair (list (lit call) (first fun) (first args)) (rest args))
                  (%bp-fail))))))
        (#t (%bp-fail))))))

; The operand of ^: a sign may lead it
(def %bp-power-operand
  (fn (_ d ts)
    (match
      ((%bp-kw? ts "-")
        (let ((got (%bp-power-operand d (rest ts)))) (pair (list (lit neg) (first got)) (rest got))))
      ((%bp-kw? ts "+") (%bp-power-operand d (rest ts)))
      (#t (%bp-primary d ts)))))

(def %bp-power
  (fn (_ d ts)
    (let ((go (fn (self got)
                (if (%bp-kw? (rest got) "^")
                  (let ((r (%bp-power-operand d (rest (rest got)))))
                    (self (pair (list (lit op) "^" (first got) (first r)) (rest r))))
                  got))))
      (go (%bp-primary d ts)))))

(def %bp-sign
  (fn (_ d ts)
    (match
      ((%bp-kw? ts "-")
        (let ((got (%bp-sign d (rest ts)))) (pair (list (lit neg) (first got)) (rest got))))
      ((%bp-kw? ts "+") (%bp-sign d (rest ts)))
      (#t (%bp-power d ts)))))

; A left-associative level: operands read by NEXT, joined by WORDS
(def %bp-level
  (fn (_ d ts next words)
    (let ((go (fn (self got)
                (let ((hit (List find (fn (_ w) (%bp-kw? (rest got) w)) words)))
                  (if (null? hit) got
                    (let ((r (next d (rest (rest got)))))
                      (self (pair (list (lit op) hit (first got) (first r)) (rest r)))))))))
      (go (next d ts)))))

(def %bp-product (fn (_ d ts) (%bp-level d ts %bp-sign (list "*" "/"))))
(def %bp-quotient (fn (_ d ts) (%bp-level d ts %bp-product (list "\\"))))
(def %bp-modulus (fn (_ d ts) (%bp-level d ts %bp-quotient (list "MOD"))))
(def %bp-sum (fn (_ d ts) (%bp-level d ts %bp-modulus (list "+" "-"))))

; The relation the < = > tokens at TS spell: (MASK . TS-LEFT), MASK 0 when
; there is none
(def %bp-relation
  (fn (_ ts)
    (let ((go (fn (self ts mask)
                (match
                  ((%bp-kw? ts "<") (self (rest ts) (int| mask 1)))
                  ((%bp-kw? ts "=") (self (rest ts) (int| mask 2)))
                  ((%bp-kw? ts ">") (self (rest ts) (int| mask 4)))
                  (#t (pair mask ts))))))
      (go ts 0))))

(def %bp-compare
  (fn (_ d ts)
    (let ((go (fn (self got)
                (let ((rel (%bp-relation (rest got))))
                  (if (int= (first rel) 0) got
                    (let ((r (%bp-sum d (rest rel))))
                      (self (pair (list (lit rel) (first rel) (first got) (first r)) (rest r)))))))))
      (go (%bp-sum d ts)))))

(def %bp-not
  (fn (_ d ts)
    (if (%bp-kw? ts "NOT")
      (let ((got (%bp-not d (rest ts)))) (pair (list (lit not) (first got)) (rest got)))
      (%bp-compare d ts))))

(def %bp-and (fn (_ d ts) (%bp-level d ts %bp-not (list "AND"))))
(def %bp-or (fn (_ d ts) (%bp-level d ts %bp-and (list "OR"))))
(def %bp-xor (fn (_ d ts) (%bp-level d ts %bp-or (list "XOR"))))
(def %bp-eqv (fn (_ d ts) (%bp-level d ts %bp-xor (list "EQV"))))

(def basic-parse-expr (fn (_ d ts) (%bp-level d ts %bp-eqv (list "IMP"))))

; A number at TS with its sign, as FIN reads one from DATA, INPUT or VAL:
; (NUMBER . TS-LEFT), or nil when TS holds none.  An overflow reading it is
; raised again with this answer as its value.
(def basic-parse-value
  (fn (_ d ts)
    (let ((neg (%bp-kw? ts "-")))
      (let ((ts (if (or neg (%bp-kw? ts "+")) (rest ts) ts)))
        (if (not (or (%bp-digit? (%bp-byte ts)) (%bp-c? ts ".") (%bp-c? ts "&"))) ()
          (let ((fin (%bp-fin d ts)))
            (let ((got (first fin)) (raised (rest fin)))
              (if (null? got) ()
                (let ((answer (pair (if neg (list (lit neg) (list (lit num) (first got))) (list (lit num) (first got)))
                                    (rest got))))
                  (if (null? raised) answer
                    (Err raise (Err label raised) (Err text raised) (list (pair (lit value) answer)))))))))))))

; --- DATA and INPUT items -------------------------------------------------

; A DATA token's text without the word and the colon that ended it
(def %bp-data-text
  (fn (_ text)
    (let ((n (Str8 length text)))
      (if (and (int< 4 n) (int= (str-byte-ref text (int- n 1)) 58))
        (Str8 sub 4 (int- n 5) text)
        (Str8 sub 4 (int- n 4) text)))))

; TEXT split at its commas outside quotes, each item with its leading
; blanks gone: (quoted TEXT) inside quotes, else (plain TEXT) with its
; trailing blanks kept
(def basic-items
  (fn (_ text)
    (let ((n (Str8 length text)))
      (let ((skip (fn (self i) (if (and (int< i n) (int= (str-byte-ref text i) 32)) (self (int+ i 1)) i)))
            (upto (fn (self i b) (if (or (not (int< i n)) (int= (str-byte-ref text i) b)) i (self (int+ i 1) b)))))
        (let ((go (fn (self i acc)
                    (let ((s (skip i)))
                      (if (and (int< s n) (int= (str-byte-ref text s) 34))
                        (let ((close (upto (int+ s 1) 34)))
                          (let ((item (list (lit quoted) (Str8 sub (int+ s 1) (int- close (int+ s 1)) text)))
                                (comma (upto close 44)))
                            (if (int< comma n) (self (int+ comma 1) (pair item acc))
                              (List reverse (pair item acc)))))
                        (let ((comma (upto s 44)))
                          (let ((item (list (lit plain) (Str8 sub s (int- comma s) text))))
                            (if (int< comma n) (self (int+ comma 1) (pair item acc))
                              (List reverse (pair item acc))))))))))
          (go 0 ()))))))

; --- statements -----------------------------------------------------------

; Targets separated by commas, to the end of the statement
(def %bp-targets
  (fn (_ d ts)
    (let ((go (fn (self ts acc)
                (let ((got (%bp-target d ts)))
                  (if (%bp-c? (rest got) ",") (self (rest (rest got)) (pair (first got) acc))
                    (pair (List reverse (pair (first got) acc)) (rest got)))))))
      (go ts ()))))

; Line numbers separated by commas
(def %bp-line-numbers
  (fn (_ d ts)
    (let ((go (fn (self ts acc)
                (let ((got (%bp-line-number d ts)))
                  (if (%bp-c? (rest got) ",") (self (rest (rest got)) (pair (first got) acc))
                    (pair (List reverse (pair (first got) acc)) (rest got)))))))
      (go ts ()))))

; USING F; V [;|, V]... to the end of the statement (PRINUS): the item
; (using F VALUES END), END 'crlf when the list ends the statement, 'none
; after a last ; or , and 'sn when something else follows a value, which
; FNSTRF finds only once that value is printed
(def %bp-using
  (fn (_ d ts)
    (let ((f (basic-parse-expr d ts)))
      (let ((ts (%bp-expect-c (rest f) ";"))
            (skip (fn (self ts) (if (%bp-end? ts) ts (self (rest ts))))))
        (if (%bp-end? ts) (pair (list (lit using) (first f) () (lit none)) ts)
          (let ((go (fn (self ts acc)
                      (let ((got (basic-parse-expr d ts)))
                        (let ((acc (pair (first got) acc)) (ts (rest got)))
                          (match
                            ((%bp-end? ts) (pair (list (lit using) (first f) (List reverse acc) (lit crlf)) ts))
                            ((or (%bp-c? ts ";") (%bp-c? ts ","))
                              (if (%bp-end? (rest ts))
                                (pair (list (lit using) (first f) (List reverse acc) (lit none)) (rest ts))
                                (self (rest ts) acc)))
                            (#t (pair (list (lit using) (first f) (List reverse acc) (lit sn)) (skip ts)))))))))
            (go ts ())))))))

(def %bp-print-items
  (fn (_ d ts)
    (let ((go (fn (self ts acc)
                (match
                  ((%bp-end? ts) (pair (List reverse acc) ts))
                  ((%bp-c? ts ";") (self (rest ts) (pair (list (lit semi)) acc)))
                  ((%bp-c? ts ",") (self (rest ts) (pair (list (lit comma)) acc)))
                  ((%bp-kw? ts "USING")
                    (let ((got (%bp-using d (rest ts))))
                      (pair (List reverse (pair (first got) acc)) (rest got))))
                  ((or (%bp-kw? ts "TAB(") (%bp-kw? ts "SPC("))
                    (let ((got (basic-parse-expr d (rest ts))))
                      (self (%bp-expect-c (rest got) ")")
                            (pair (list (if (%bp-kw? ts "TAB(") (lit tab) (lit spc)) (first got))
                                  acc))))
                  (#t (let ((got (basic-parse-expr d ts)))
                        (self (rest got) (pair (list (lit expr) (first got)) acc))))))))
      (go ts ()))))

(def %bp-assign
  (fn (_ d ts)
    (let ((target (%bp-target d ts)))
      (let ((value (basic-parse-expr d (%bp-expect-kw (rest target) "="))))
        (pair (list (list (lit let) (first target) (first value))) (rest value))))))

; MID$(V$, N [, M]) = E, where the dialect has the statement (LHSMID)
(def %bp-mid
  (fn (_ d ts)
    (let ((target (%bp-target d (%bp-expect-c ts "("))))
      (let ((n (basic-parse-expr d (%bp-expect-c (rest target) ","))))
        (let ((m (if (%bp-c? (rest n) ",") (basic-parse-expr d (rest (rest n))) (pair () (rest n)))))
          (let ((value (basic-parse-expr d (%bp-expect-kw (%bp-expect-c (rest m) ")") "="))))
            (pair (list (list (lit mid) (first target) (first n) (first m) (first value))) (rest value))))))))

; FOR V = A TO B [STEP C]; V a number variable, an integer only where the
; dialect allows one
(def %bp-for
  (fn (_ d ts)
    (let ((name (%bp-name d ts)))
      (when (or (Str8 ends? "$" (first name))
                (and (Str8 ends? "%" (first name)) (not (d get-or #f (lit for-integer)))))
        (%bp-fail))
      (let ((from (basic-parse-expr d (%bp-expect-kw (rest name) "="))))
        (let ((to (basic-parse-expr d (%bp-expect-kw (rest from) "TO"))))
          (let ((step (if (%bp-kw? (rest to) "STEP") (basic-parse-expr d (rest (rest to)))
                        (pair () (rest to)))))
            (pair (list (list (lit for) (first name) (first from) (first to) (first step)))
                  (rest step))))))))

(def %bp-next
  (fn (_ d ts)
    (if (%bp-end? ts) (pair (list (list (lit next) ())) ts)
      (let ((go (fn (self ts acc)
                  (let ((got (%bp-name d ts)))
                    (if (%bp-c? (rest got) ",") (self (rest (rest got)) (pair (first got) acc))
                      (pair (list (list (lit next) (List reverse (pair (first got) acc))))
                            (rest got)))))))
        (go ts ())))))

(def %bp-dim
  (fn (_ d ts)
    (let ((go (fn (self ts acc)
                (let ((name (%bp-name d ts)))
                  (let ((args (%bp-args d (%bp-expect-c (rest name) "("))))
                    (let ((acc2 (pair (pair (first name) (first args)) acc)))
                      (if (%bp-c? (rest args) ",") (self (rest (rest args)) acc2)
                        (pair (list (list (lit dim) (List reverse acc2))) (rest args)))))))))
      (go ts ()))))

; IF E THEN N, IF E GOTO N, or IF E THEN statements
(def %bp-if
  (fn (_ d ts)
    (let ((test (basic-parse-expr d ts)))
      (let ((after (rest test)))
        (match
          ((%bp-kw? after "GOTO")
            (let ((n (%bp-line-number d (rest after))))
              (pair (list (list (lit if) (first test)) (list (lit goto) (first n))) (rest n))))
          ((%bp-kw? after "THEN")
            (if (%bp-digit? (%bp-byte (rest after)))
              (let ((n (%bp-line-number d (rest after))))
                (pair (list (list (lit if) (first test)) (list (lit goto) (first n))) (rest n)))
              (pair (list (list (lit if) (first test))) (pair (list (lit c) ":") (rest after)))))
          (#t (%bp-fail)))))))

(def %bp-on
  (fn (_ d ts)
    (match
      ; ON ERROR GOTO N
      ((%bp-kw? ts "ERROR") (%bp-jump d (%bp-expect-kw (rest ts) "GOTO") (lit on-error)))
      ((and (%bp-kw? ts "KEY") (d has? (lit keys))) (%bp-on-key d (rest ts)))
      (#t (%bp-on-formula d ts)))))

(def %bp-on-formula
  (fn (_ d ts)
    (let ((which (basic-parse-expr d ts)))
      (let ((kind (match
                    ((%bp-kw? (rest which) "GOTO") (lit goto))
                    ((%bp-kw? (rest which) "GOSUB") (lit gosub))
                    (#t (%bp-fail)))))
        (let ((ns (%bp-line-numbers d (rest (rest which)))))
          (pair (list (list (lit on) (first which) kind (first ns))) (rest ns)))))))

; An input statement's quoted prompt and the semicolon after it, or nil
(def %bp-prompt
  (fn (_ d ts)
    (if (and (not (null? ts)) (eq? (first (first ts)) (lit str)))
      (let ((got (%bp-primary d ts)))
        (pair (List second (first got)) (%bp-expect-c (rest got) ";")))
      (pair () ts))))

(def %bp-input
  (fn (_ d ts)
    (let ((prompt (%bp-prompt d ts)))
      (let ((targets (%bp-targets d (rest prompt))))
        (pair (list (list (lit input) (first prompt) (first targets))) (rest targets))))))

; LINE INPUT ["PROMPT";] V$
(def %bp-line-input
  (fn (_ d ts)
    (let ((prompt (%bp-prompt d ts)))
      (let ((target (%bp-target d (rest prompt))))
        (pair (list (list (lit line-input) (first prompt) (first target))) (rest target))))))

; WRITE [E [{,|;} E]...]: the formulas, either mark between two
(def %bp-write
  (fn (_ d ts)
    (if (%bp-end? ts) (pair (list (list (lit write) ())) ts)
      (let ((go (fn (self ts acc)
                  (let ((got (basic-parse-expr d ts)))
                    (if (or (%bp-c? (rest got) ",") (%bp-c? (rest got) ";"))
                      (self (rest (rest got)) (pair (first got) acc))
                      (pair (list (list (lit write) (List reverse (pair (first got) acc)))) (rest got)))))))
        (go ts ())))))

; --- files ----------------------------------------------------------------

; Whether TS starts with a file number's # (a file statement's FILGET)
(def %bp-file? (fn (_ d ts) (and (d get-or #f (lit files)) (%bp-c? ts "#"))))

; A file number, its # optional (POFNUM): (FORMULA . TS-LEFT)
(def %bp-file-number
  (fn (_ d ts) (basic-parse-expr d (if (%bp-c? ts "#") (rest ts) ts))))

; A file number with its # and the comma after it (FILGET): (FORMULA .
; TS-LEFT)
(def %bp-file-comma
  (fn (_ d ts)
    (let ((got (basic-parse-expr d (%bp-expect-c ts "#"))))
      (pair (first got) (%bp-expect-c (rest got) ",")))))

; TS past the letters of WORD, read as SYNCHR reads them one at a time,
; whatever tokens they are in
(def %bp-letters
  (fn (_ d ts word)
    (if (%bp-letters? ts word) (%bp-drop-chars d ts (Str8 length word)) (%bp-fail))))

; LOAD E [,R], or RUN E [,R] when RUN is set: (load-file E RUN KEEP), ,R
; running the program with the files left open (LRUN)
(def %bp-load
  (fn (_ d ts run)
    (let ((e (basic-parse-expr d ts)))
      (if (not (%bp-c? (rest e) ",")) (pair (list (list (lit load-file) (first e) run #f)) (rest e))
        (let ((after (%bp-letters d (rest (rest e)) "R")))
          (if (%bp-end? after) (pair (list (list (lit load-file) (first e) #t #t)) after) (%bp-fail)))))))

; CHAIN [MERGE] E [,[LINE] [,ALL] [,DELETE RANGE]] as (chain MERGE E
; LINE ALL RANGE): LINE a formula or nil, RANGE DELETE's (FROM TO) or
; nil.  A comma with no LINE goes on to ALL or DELETE, and DELETE follows
; ALL only after a comma.
(def %bp-chain
  (fn (_ d ts)
    (let ((merge (%bp-kw? ts "MERGE")))
      (let ((e (basic-parse-expr d (if merge (rest ts) ts))))
        (let ((out (fn (_ line all range ts) (pair (list (list (lit chain) merge (first e) line all range)) ts)))
              (deleting (fn (_ ts)
                          (let ((got (%bp-list d (%bp-expect-kw ts "DELETE"))))
                            (pair (rest (first (first got))) (rest got))))))
          (let ((options (fn (_ line ts)
                           (if (%bp-kw? ts "DELETE")
                             (let ((r (deleting ts))) (out line #f (first r) (rest r)))
                             (let ((after (%bp-letters d ts "ALL")))
                               (if (%bp-end? after) (out line #t () after)
                                 (let ((r (deleting (%bp-expect-c after ","))))
                                   (out line #t (first r) (rest r)))))))))
            (if (%bp-end? (rest e)) (out () #f () (rest e))
              (let ((ts (%bp-expect-c (rest e) ",")))
                (if (%bp-c? ts ",") (options () (rest ts))
                  (let ((line (basic-parse-expr d ts)))
                    (if (%bp-end? (rest line)) (out (first line) #f () (rest line))
                      (options (first line) (%bp-expect-c (rest line) ",")))))))))))))

; COMMON's tokens, kept as (common TOKENS) to be read when CHAIN looks
; for them: run, it is passed over as DATA is
(def %bp-common
  (fn (_ ts)
    (let ((go (fn (self ts acc)
                (if (%bp-end? ts) (pair (list (list (lit common) (List reverse acc))) ts)
                  (self (rest ts) (pair (first ts) acc))))))
      (go ts ()))))

; COMMON's TOKENS read as its items, each (NAME ARRAY DIMS): ARRAY
; whether parens follow the name, DIMS the formula between them or nil
(def basic-parse-common
  (fn (_ d ts)
    (if (null? ts) ()
      (let ((go (fn (self ts acc)
                  (let ((name (%bp-name d ts)))
                    (let ((item (if (not (%bp-c? (rest name) "(")) (pair (list (first name) #f ()) (rest name))
                                  (let ((ts (rest (rest name))))
                                    (if (%bp-c? ts ")") (pair (list (first name) #t ()) (rest ts))
                                      (let ((dims (basic-parse-expr d ts)))
                                        (pair (list (first name) #t (first dims)) (%bp-expect-c (rest dims) ")"))))))))
                      (match
                        ((null? (rest item)) (List reverse (pair (first item) acc)))
                        (#t (self (%bp-expect-c (rest item) ",") (pair (first item) acc)))))))))
        (go ts ())))))

; SAVE E [,A or ,P]: (save-file E OPT), OPT a, p or nil
(def %bp-save
  (fn (_ d ts)
    (let ((e (basic-parse-expr d ts)))
      (if (not (%bp-c? (rest e) ",")) (pair (list (list (lit save-file) (first e) ())) (rest e))
        (let ((ts (rest (rest e))))
          (let ((word (match ((%bp-letters? ts "A") "A") ((%bp-letters? ts "P") "P") (#t (%bp-fail)))))
            (let ((after (%bp-letters d ts word)))
              (if (%bp-end? after)
                (pair (list (list (lit save-file) (first e) (if (str=? word "A") (lit a) (lit p)))) after)
                (%bp-fail)))))))))

; Whether the letters at TS start with WORD's
(def %bp-letters?
  (fn (_ ts word)
    (let ((go (fn (self ts text)
                (if (or (null? ts) (not (int< (Str8 length text) (Str8 length word))))
                  (Str8 starts? word text)
                  (self (rest ts) (Str8 append text (List second (first ts))))))))
      (go ts ""))))

; OPEN MODE, [#]N, NAME [, LENGTH], or OPEN NAME [FOR mode] AS [#]N [LEN =
; LENGTH], the mode INPUT, OUTPUT or APPEND, random with no FOR: (open
; MODE NAME N LENGTH), MODE the formula of the first form or the mode's
; word, LENGTH nil when none is given
(def %bp-open
  (fn (_ d ts)
    (let ((first-e (basic-parse-expr d ts)))
      (if (%bp-c? (rest first-e) ",")
        (let ((n (%bp-file-number d (rest (rest first-e)))))
          (let ((name (basic-parse-expr d (%bp-expect-c (rest n) ","))))
            (let ((len (if (%bp-c? (rest name) ",") (basic-parse-expr d (rest (rest name))) (pair () (rest name)))))
              (pair (list (list (lit open) (first first-e) (first name) (first n) (first len))) (rest len)))))
        (let ((mode (let ((ts (rest first-e)))
                      (if (not (%bp-kw? ts "FOR")) (pair (lit random) ts)
                        (let ((ts (rest ts)))
                          (match
                            ((%bp-kw? ts "INPUT") (pair (lit input) (rest ts)))
                            ((%bp-letters? ts "A") (pair (lit append) (%bp-letters d ts "APPEND")))
                            (#t (pair (lit output) (%bp-letters d ts "OUTPUT")))))))))
          (let ((n (%bp-file-number d (%bp-letters d (rest mode) "AS"))))
            (let ((len (if (and (eq? (first mode) (lit random)) (%bp-kw? (rest n) "LEN"))
                         (basic-parse-expr d (%bp-expect-kw (rest (rest n)) "="))
                         (pair () (rest n)))))
              (pair (list (list (lit open) (first mode) (first first-e) (first n) (first len))) (rest len)))))))))

; CLOSE [[#]N [, [#]N]...]: (close NS), NS nil for every file
(def %bp-close
  (fn (_ d ts)
    (if (%bp-end? ts) (pair (list (list (lit close) ())) ts)
      (let ((go (fn (self ts acc)
                  (let ((got (%bp-file-number d ts)))
                    (if (%bp-c? (rest got) ",") (self (rest (rest got)) (pair (first got) acc))
                      (pair (list (list (lit close) (List reverse (pair (first got) acc)))) (rest got)))))))
        (go ts ())))))

; FIELD [#]N, W AS TARGET [, W AS TARGET]...: (field N ITEMS), each item
; (W . TARGET)
(def %bp-field
  (fn (_ d ts)
    (let ((n (%bp-file-number d ts)))
      (let ((go (fn (self ts acc)
                  (if (not (%bp-c? ts ",")) (pair (list (list (lit field) (first n) (List reverse acc))) ts)
                    (let ((w (basic-parse-expr d (rest ts))))
                      (let ((target (%bp-target d (%bp-letters d (rest w) "AS"))))
                        (self (rest target) (pair (pair (first w) (first target)) acc))))))))
        (go (rest n) ())))))

; LSET or RSET TARGET = E: (TAG TARGET E)
(def %bp-set-in-place
  (fn (_ d ts tag)
    (let ((target (%bp-target d ts)))
      (let ((value (basic-parse-expr d (%bp-expect-kw (rest target) "="))))
        (pair (list (list tag (first target) (first value))) (rest value))))))

; GET or PUT [#]N [, R]: (TAG N R), R nil when not given
(def %bp-get-put
  (fn (_ d ts tag)
    (let ((n (%bp-file-number d ts)))
      (let ((r (if (%bp-c? (rest n) ",") (basic-parse-expr d (rest (rest n))) (pair () (rest n)))))
        (pair (list (list tag (first n) (first r))) (rest r))))))

; LIST, LIST N, LIST N-, LIST -M, LIST N-M
(def %bp-list
  (fn (_ d ts)
    (let ((from (if (%bp-digit? (%bp-byte ts)) (%bp-line-number d ts) (pair () ts))))
      (if (%bp-kw? (rest from) "-")
        (let ((to (if (%bp-digit? (%bp-byte (rest (rest from))))
                    (%bp-line-number d (rest (rest from)))
                    (pair () (rest (rest from))))))
          (pair (list (list (lit list) (first from) (first to))) (rest to)))
        (pair (list (list (lit list) (first from) (first from))) (rest from))))))

; RENUM [NN][,[MM][,INC]], as RESEQ scans it: NN and MM nil when not
; given; INC after a second comma, 0 when it has no digits (LINGET)
(def %bp-renum
  (fn (_ d ts)
    (let ((opt (fn (_ ts) (if (%bp-digit? (%bp-byte ts)) (%bp-line-number d ts) (pair () ts)))))
      (let ((nn (opt ts)))
        (if (%bp-end? (rest nn)) (pair (list (list (lit renum) (first nn) () ())) (rest nn))
          (let ((mm (opt (%bp-expect-c (rest nn) ","))))
            (if (%bp-end? (rest mm)) (pair (list (list (lit renum) (first nn) (first mm) ())) (rest mm))
              (let ((inc (opt (%bp-expect-c (rest mm) ","))))
                (pair (list (list (lit renum) (first nn) (first mm) (if (null? (first inc)) 0 (first inc))))
                      (rest inc))))))))))

; Up to N parameters read as SCNINT reads them: (PARAMS BAD TS), PARAMS
; N formulas, each nil when not given.  A parameter is missing at the
; end or at a comma, and a comma or ) after one is passed over.  BAD is
; the index of the one that ends at anything else, which is ?FC once it
; is read, nil when none does, and TS what follows, nil after BAD.
(def %bp-scnints
  (fn (_ d ts n)
    (let ((go (fn (self ts i acc)
                (if (int= i n) (list (List reverse acc) () ts)
                  (match
                    ((%bp-end? ts) (self ts (int+ i 1) (pair () acc)))
                    ((%bp-c? ts ",") (self (rest ts) (int+ i 1) (pair () acc)))
                    (#t
                      (let ((e (basic-parse-expr d ts)))
                        (match
                          ((%bp-end? (rest e)) (self (rest e) (int+ i 1) (pair (first e) acc)))
                          ((or (%bp-c? (rest e) ",") (%bp-c? (rest e) ")"))
                            (self (rest (rest e)) (int+ i 1) (pair (first e) acc)))
                          (#t (list (List append (List reverse (pair (first e) acc))
                                                 (List map (fn (_ x) ()) (List range (int+ i 1) n)))
                                    i ()))))))))))
      (go ts 0 ()))))

; Whether BAD, a parameter's index or nil, is I
(def %bp-bad? (fn (_ bad i) (and (not (null? bad)) (int= bad i))))

; CLS [N] as (cls N BAD); LOCATE [Y] [,[X] [,[CURSOR] [,[START] [,[STOP]]]]]
; as (locate PARAMS BAD), each read as SCNINT reads it
(def %bp-scnint-statement
  (fn (_ d ts tag n)
    (let ((got (%bp-scnints d ts n)))
      (pair (list (list tag (first got) (List second got))) (List third got)))))

; ( N ) after KEY, a key's number: (N . TOKENS)
(def %bp-key-number
  (fn (_ d ts)
    (let ((n (basic-parse-expr d (%bp-expect-c ts "("))))
      (pair (first n) (%bp-expect-c (rest n) ")")))))

; KEY(N) ON, OFF or STOP as (key-trap N HOW), HOW on, off or stop (SEVSTT)
(def %bp-key-trap
  (fn (_ d ts)
    (let ((n (%bp-key-number d ts)))
      (let ((how (match
                   ((%bp-kw? (rest n) "ON") (lit on))
                   ((%bp-kw? (rest n) "OFF") (lit off))
                   ((%bp-kw? (rest n) "STOP") (lit stop))
                   (#t (%bp-fail)))))
        (pair (list (list (lit key-trap) (first n) how)) (rest (rest n)))))))

; ON KEY(N) GOSUB LINE as (on-key N LINE), LINE 0 when no digits follow
; (ONGOTP, LINGET)
(def %bp-on-key
  (fn (_ d ts)
    (let ((n (%bp-key-number d ts)))
      (let ((ts (%bp-expect-kw (rest n) "GOSUB")))
        (let ((line (if (%bp-digit? (%bp-byte ts)) (%bp-line-number d ts) (pair 0 ts))))
          (pair (list (list (lit on-key) (first n) (first line))) (rest line)))))))

; KEY ON and KEY OFF as (key-line ON?), KEY LIST as (key-list), KEY N, TEXT
; as (key-text N TEXT), and KEY(N) (KEYS)
(def %bp-key
  (fn (_ d ts)
    (match
      ((%bp-c? ts "(") (%bp-key-trap d ts))
      ((%bp-kw? ts "ON") (pair (list (list (lit key-line) #t)) (rest ts)))
      ((%bp-kw? ts "OFF") (pair (list (list (lit key-line) #f)) (rest ts)))
      ((%bp-kw? ts "LIST") (pair (list (list (lit key-list))) (rest ts)))
      (#t (let ((n (basic-parse-expr d ts)))
            (let ((text (basic-parse-expr d (%bp-expect-c (rest n) ","))))
              (pair (list (list (lit key-text) (first n) (first text))) (rest text))))))))

; A point, [STEP] (X, Y), as (STEP? X Y) and the tokens after (SCAND)
(def %bp-point
  (fn (_ d ts)
    (let ((step (%bp-kw? ts "STEP")))
      (let ((x (basic-parse-expr d (%bp-expect-c (if step (rest ts) ts) "("))))
        (let ((y (basic-parse-expr d (%bp-expect-c (rest x) ","))))
          (pair (list step (first x) (first y)) (%bp-expect-c (rest y) ")")))))))

; PSET [STEP] (X, Y) [, ATTR] as (pset STEP? X Y ATTR PRESET?), ATTR nil
; when not given, a comma after the point with none after it as well
; (PSETC, ATRENT)
(def %bp-pset
  (fn (_ d ts preset)
    (let ((p (%bp-point d ts)))
      (let ((at (rest p)))
        (if (or (%bp-end? at) (%bp-c? (%bp-expect-c at ",") ","))
          (pair (list (List append (pair (lit pset) (first p)) (list () preset))) (if (%bp-end? at) at (rest at)))
          (let ((a (basic-parse-expr d (rest at))))
            (pair (list (List append (pair (lit pset) (first p)) (list (first a) preset))) (rest a))))))))

; A name token NAME at TS
(def %bp-name-is?
  (fn (_ ts name)
    (and (not (null? ts)) (eq? (first (first ts)) (lit name)) (str=? (List second (first ts)) name))))

; The first point of a statement: a @ passed over, then the point, or nil
; for the last point when a - is next, which is left (SCAN1)
(def %bp-point1
  (fn (_ d ts)
    (let ((ts (if (%bp-c? ts "@") (rest ts) ts)))
      (if (%bp-kw? ts "-") (pair () ts) (%bp-point d ts)))))

; GET [@][STEP] (X1, Y1) - [STEP] (X2, Y2), ARRAY as (get-pixels FROM TO
; NAME), FROM nil for the last point (GPUTG, GTARRY)
(def %bp-get-pixels
  (fn (_ d ts)
    (let ((from (%bp-point1 d ts)))
      (let ((to (%bp-point d (%bp-expect-kw (rest from) "-"))))
        (let ((name (%bp-name d (%bp-expect-c (rest to) ","))))
          (pair (list (list (lit get-pixels) (first from) (first to) (first name))) (rest name)))))))

; PUT [@][STEP] (X, Y), ARRAY [, ACTION] as (put-pixels POINT NAME ACTION),
; ACTION one of GFUNTB's words, XOR when not given (PUT1)
(def %bp-put-pixels
  (fn (_ d ts)
    (let ((p (%bp-point1 d ts)))
      (let ((name (%bp-name d (%bp-expect-c (rest p) ","))))
        (let ((put (fn (_ action ts) (pair (list (list (lit put-pixels) (first p) (first name) action)) ts))))
          (if (%bp-end? (rest name)) (put "XOR" (rest name))
            (let ((ts (%bp-expect-c (rest name) ",")))
              (let ((action (List find (fn (_ w) (%bp-kw? ts w)) (list "OR" "AND" "PRESET" "PSET" "XOR"))))
                (if (null? action) (%bp-fail) (put action (rest ts)))))))))))

; LINE [[STEP] (X1, Y1)] - [STEP] (X2, Y2) [, [ATTR] [, B[F]]] as (line
; FROM TO ATTR BOX), FROM nil for the last point, each point (STEP? X Y),
; ATTR nil when not given, BOX nil, b or bf (GLINE, SCAN1, ATRSCN)
(def %bp-line
  (fn (_ d ts)
    (let ((from (%bp-point1 d ts)))
      (let ((to (%bp-point d (if (%bp-kw? (rest from) "-") (rest (rest from)) (%bp-fail)))))
        (let ((at (rest to))
              (line (fn (_ attr box ts) (pair (list (list (lit line) (first from) (first to) attr box)) ts))))
          (if (%bp-end? at) (line () () at)
            (let ((after (%bp-expect-c at ",")))
              (let ((a (if (%bp-c? after ",") (pair () after) (basic-parse-expr d after))))
                (let ((ts (rest a)))
                  (if (%bp-end? ts) (line (first a) () ts)
                    (let ((ts (%bp-expect-c ts ",")))
                      (match
                        ((%bp-name-is? ts "BF") (line (first a) (lit bf) (rest ts)))
                        ((and (%bp-name-is? ts "B") (%bp-name-is? (rest ts) "F")) (line (first a) (lit bf) (rest (rest ts))))
                        ((%bp-name-is? ts "B") (line (first a) (lit b) (rest ts)))
                        (#t (%bp-fail))))))))))))))

; N graphics arguments after TS as (ARGS . TOKENS), each nil when not
; given: at the statement's end, or with a comma after the one before it
; (ATRSCN, CGTCNT).  A comma with nothing after it is ?MO.
(def %bp-graphics-args
  (fn (_ d ts n)
    (let ((go (fn (self ts n got)
                (match
                  ((int= n 0) (pair got ts))
                  ((%bp-end? ts) (self ts (int- n 1) (List append got (list ()))))
                  (#t
                    (let ((ts (%bp-expect-c ts ",")))
                      (if (%bp-c? ts ",") (self ts (int- n 1) (List append got (list ())))
                        (let ((e (basic-parse-expr d ts)))
                          (self (rest e) (int- n 1) (List append got (list (first e))))))))))))
      (go ts n ()))))

; CIRCLE [STEP] (X, Y), R [, [ATTR] [, [START] [, [END] [, ASPECT]]]] as
; (circle POINT R ATTR START END ASPECT)
(def %bp-circle
  (fn (_ d ts)
    (let ((p (%bp-point1 d ts)))
      (let ((r (basic-parse-expr d (%bp-expect-c (rest p) ","))))
        (let ((args (%bp-graphics-args d (rest r) 4)))
          (pair (list (List append (list (lit circle) (first p) (first r)) (first args))) (rest args)))))))

; PAINT [STEP] (X, Y) [, [ATTR] [, BORDER]] as (paint POINT ATTR BORDER)
(def %bp-paint
  (fn (_ d ts)
    (let ((p (%bp-point1 d ts)))
      (let ((args (%bp-graphics-args d (rest p) 2)))
        (pair (list (List append (list (lit paint) (first p)) (first args))) (rest args))))))

; WIDTH #N, W as (width-file N W); WIDTH LPRINT W as (width-lpt W); else
; WIDTH [X] [, [Y]] as (width X Y BADX BADY), X a screen width or a
; device's name, Y a height or a device's width, each nil when not given.
; Each is read as SCNINT reads it: a comma or ) after it is passed over,
; and anything else is BAD, ?FC once it is read.  The statement ends
; after Y.
(def %bp-width
  (fn (_ d ts)
    (match
      ((%bp-c? ts "#")
        (let ((n (%bp-file-comma d ts)))
          (let ((w (basic-parse-expr d (rest n))))
            (pair (list (list (lit width-file) (first n) (first w))) (rest w)))))
      ((%bp-kw? ts "LPRINT")
        (let ((w (basic-parse-expr d (rest ts))))
          (pair (list (list (lit width-lpt) (first w))) (rest w))))
      (#t
        (let ((got (%bp-scnints d ts 2)))
          (let ((xy (first got)) (bad (List second got)))
            (pair (list (list (lit width) (first xy) (List second xy) (%bp-bad? bad 0) (%bp-bad? bad 1)))
                  (List third got))))))))

; AUTO [N|.][,[INC]] as (auto START INC): START 10 when nothing follows,
; the current line for ., else the number LINGET reads, 0 for none; INC
; 10 after START alone, nil for the last AUTO's after a bare comma, else
; the number read, 0 for none
(def %bp-auto
  (fn (_ d ts)
    (let ((opt (fn (_ ts) (if (%bp-digit? (%bp-byte ts)) (%bp-line-number d ts) (pair 0 ts)))))
      (if (%bp-end? ts) (pair (list (list (lit auto) 10 10)) ts)
        (let ((start (if (%bp-c? ts ".") (pair (lit dot) (rest ts)) (opt ts))))
          (if (%bp-end? (rest start)) (pair (list (list (lit auto) (first start) 10)) (rest start))
            (let ((ts (%bp-expect-c (rest start) ",")))
              (if (%bp-end? ts) (pair (list (list (lit auto) (first start) ())) ts)
                (let ((inc (opt ts)))
                  (pair (list (list (lit auto) (first start) (first inc))) (rest inc)))))))))))

; EDIT N, or EDIT . for the current line (LINSPC)
(def %bp-edit
  (fn (_ d ts)
    (if (%bp-c? ts ".") (pair (list (list (lit edit) (lit dot))) (rest ts))
      (let ((got (%bp-line-number d ts)))
        (pair (list (list (lit edit) (first got))) (rest got))))))

; TS split at its first colon: (BEFORE . FROM-THE-COLON)
(def %bp-to-colon
  (fn (_ ts)
    (let ((go (fn (self ts acc)
                (if (%bp-end? ts) (pair (List reverse acc) ts) (self (rest ts) (pair (first ts) acc))))))
      (go ts ()))))

; A DEF's formula: its expression, or (bad CODE) when it does not parse whole.
; DEF skips the formula's text as DATA does and FN reads it, so its error
; is the call's.
(def %bp-formula
  (fn (_ d ts)
    (guard (e (if (eq? (Err label e) (lit basic)) (list (lit bad) (Err text e)) (error e)))
      (let ((got (basic-parse-expr d ts)))
        (if (null? (rest got)) (first got) (list (lit bad) "SN"))))))

; The parameters of a DEF, read from after its "(" to the ")" (SCNLIS):
; (NAMES . REST)
(def %bp-params
  (fn (_ d ts)
    (let ((go (fn (self ts acc)
                (let ((got (%bp-name d ts)))
                  (if (%bp-c? (rest got) ")") (pair (List reverse (pair (first got) acc)) (rest (rest got)))
                    (self (%bp-expect-c (rest got) ",") (pair (first got) acc)))))))
      (go ts ()))))

; DEF FN NAME(ARG)=FORMULA: (def NAME ARG FORMULA).  Where the dialect
; keeps a parameter block, DEF FN NAME, its parameters in parentheses or
; none, then = and the formula: (def NAME PARAMS FORMULA), PARAMS nil with
; no parentheses.  DEF reads only the parameters and skips the rest as DATA
; does, so with no = the formula is bad, an error for the call.
(def %bp-def-block
  (fn (_ d name)
    (let ((params (if (%bp-c? (rest name) "(") (%bp-params d (rest (rest name))) (pair () (rest name)))))
      (let ((rest-of (%bp-to-colon (rest params))))
        (pair (list (list (lit def) (first name) (first params)
                          (if (%bp-kw? (first rest-of) "=") (%bp-formula d (rest (first rest-of))) (list (lit bad) "SN"))))
              (rest rest-of))))))

(def %bp-def
  (fn (_ d ts)
    (let ((name (%bp-name d (%bp-expect-kw ts "FN"))))
      (if (not (null? (d get-or () (lit fn-block)))) (%bp-def-block d name)
        (let ((arg (%bp-name d (%bp-expect-c (rest name) "("))))
          (let ((formula (%bp-to-colon (%bp-expect-kw (%bp-expect-c (rest arg) ")") "="))))
            (pair (list (list (lit def) (first name) (first arg) (%bp-formula d (first formula))))
                  (rest formula))))))))

; A statement with a line number after it, or none
(def %bp-jump
  (fn (_ d ts tag)
    (let ((n (%bp-line-number d ts)))
      (pair (list (list tag (first n))) (rest n)))))

; The words a statement may start with that need nothing after them
(def %bp-bare
  (list (pair "END" (lit end)) (pair "STOP" (lit stop)) (pair "RETURN" (lit return))
        (pair "RESTORE" (lit restore)) (pair "NEW" (lit new)) (pair "CLEAR" (lit clear))
        (pair "CONT" (lit cont)) (pair "SAVE" (lit save)) (pair "LOAD" (lit load))
        (pair "WEND" (lit wend)) (pair "SYSTEM" (lit system))
        (pair "TRON" (lit tron)) (pair "TROFF" (lit troff))))

; ELSE N or ELSE statements: (else), the statements after it its clause
(def %bp-else
  (fn (_ d ts)
    (if (%bp-digit? (%bp-byte ts))
      (let ((n (%bp-line-number d ts)))
        (pair (list (list (lit else)) (list (lit goto) (first n))) (rest n)))
      (pair (list (list (lit else))) (pair (list (lit c) ":") ts)))))

; The letter at TS, a one-letter name: (OFFSET . TS-LEFT), OFFSET from A
(def %bp-letter
  (fn (_ ts)
    (if (and (not (null? ts)) (eq? (first (first ts)) (lit name)) (int= (Str8 length (List second (first ts))) 1))
      (pair (int- (str-byte-ref (List second (first ts)) 0) 65) (rest ts))
      (%bp-fail))))

; DEFINT, DEFSNG, DEFDBL or DEFSTR's letters and ranges of letters, each
; (FROM . TO), TO not before FROM (DEFCON): (deftype TYPE RANGES)
(def %bp-deftype
  (fn (_ type ts)
    (let ((go (fn (self ts acc)
                (let ((from (%bp-letter ts)))
                  (let ((to (if (%bp-kw? (rest from) "-") (%bp-letter (rest (rest from))) from)))
                    (when (int< (first to) (first from)) (%bp-fail))
                    (let ((acc (pair (pair (first from) (first to)) acc)))
                      (if (%bp-c? (rest to) ",") (self (rest (rest to)) acc)
                        (pair (list (list (lit deftype) type (List reverse acc))) (rest to)))))))))
      (go ts ()))))

; SWAP A, B
(def %bp-swap
  (fn (_ d ts)
    (let ((a (%bp-target d ts)))
      (let ((b (%bp-target d (%bp-expect-c (rest a) ","))))
        (pair (list (list (lit swap) (first a) (first b))) (rest b))))))

; ERASE A, B ...: the arrays' names
(def %bp-erase
  (fn (_ d ts)
    (let ((go (fn (self ts acc)
                (let ((got (%bp-name d ts)))
                  (if (%bp-c? (rest got) ",") (self (rest (rest got)) (pair (first got) acc))
                    (pair (list (list (lit erase) (List reverse (pair (first got) acc)))) (rest got)))))))
      (go ts ()))))

; OPTION BASE 0 or 1, the digit read as the next character (the Lexer
; keeps BASE1 one name)
(def %bp-option
  (fn (_ ts)
    (unless (and (not (null? ts)) (eq? (first (first ts)) (lit name)) (Str8 starts? "BASE" (List second (first ts))))
      (%bp-fail))
    (let ((text (List second (first ts))))
      (let ((digit (if (int< 4 (Str8 length text))
                     (pair (Str8 sub 4 (int- (Str8 length text) 4) text) (rest ts))
                     (if (and (not (null? (rest ts))) (eq? (first (first (rest ts))) (lit c)))
                       (pair (List second (first (rest ts))) (rest (rest ts)))
                       (%bp-fail)))))
        (match
          ((str=? (first digit) "0") (pair (list (list (lit option) 0)) (rest digit)))
          ((str=? (first digit) "1") (pair (list (list (lit option) 1)) (rest digit)))
          (#t (%bp-fail)))))))

; One statement at TS: (STATEMENTS . TS-LEFT)
(def %bp-statement
  (fn (_ d ts)
    (let ((t (first ts)))
      (match
        ((eq? (first t) (lit rem)) (pair (list (list (lit rem))) (rest ts)))
        ; the colon that ended the DATA token is the separator after it
        ((eq? (first t) (lit data))
          (pair (list (list (lit data) (basic-items (%bp-data-text (List second t)))))
                (if (Str8 ends? ":" (List second t)) (pair (list (lit c) ":") (rest ts)) (rest ts))))
        ((%bp-name? ts) (%bp-assign d ts))
        ((not (eq? (first t) (lit kw))) (%bp-fail))
        (#t
          (let ((word (List second t)) (ts (rest ts)))
            (let ((bare (List find (fn (_ b) (str=? (first b) word)) %bp-bare)))
              (match
                ; a word the dialect reserves but whose statement is not
                ; this one's yet
                ((List includes? word (d get-or () (lit todo-words))) (pair (list (list (lit todo) word)) ()))
                ; a program saved to, loaded from or merged from a file
                ((and (str=? word "SAVE") (d get-or #f (lit files))) (%bp-save d ts))
                ((and (str=? word "LOAD") (d get-or #f (lit files))) (%bp-load d ts #f))
                ((and (str=? word "CHAIN") (d get-or #f (lit files))) (%bp-chain d ts))
                ((and (str=? word "COMMON") (d get-or #f (lit files))) (%bp-common ts))
                ((and (str=? word "MERGE") (d get-or #f (lit files)))
                  (let ((got (basic-parse-expr d ts)))
                    (pair (list (list (lit merge-file) (first got))) (rest got))))
                ; RETURN N, for a dialect that has it (RETURN)
                ((and (str=? word "RETURN") (d get-or #f (lit return-line)) (not (%bp-end? ts)))
                  (%bp-jump d ts (lit return)))
                ((not (null? bare)) (pair (list (list (rest bare))) ts))
                ; PRINT, or PRINT #N, to a file: (print ITEMS N), N nil
                ; for the screen
                ((str=? word "PRINT")
                  (let ((file (if (%bp-file? d ts) (%bp-file-comma d ts) (pair () ts))))
                    (let ((got (%bp-print-items d (rest file))))
                      (pair (list (list (lit print) (first got) (first file))) (rest got)))))
                ; LPRINT as (lprint ITEMS), LLIST's range as LIST's
                ((and (str=? word "LPRINT") (d get-or #f (lit files)))
                  (let ((got (%bp-print-items d ts)))
                    (pair (list (list (lit lprint) (first got))) (rest got))))
                ((and (str=? word "LLIST") (d get-or #f (lit files)))
                  (let ((got (%bp-list d ts)))
                    (pair (list (pair (lit llist) (rest (first (first got))))) (rest got))))
                ((str=? word "LET") (%bp-assign d ts))
                ((str=? word "GOTO") (%bp-jump d ts (lit goto)))
                ((str=? word "GOSUB") (%bp-jump d ts (lit gosub)))
                ((and (str=? word "GO") (%bp-kw? ts "TO")) (%bp-jump d (rest ts) (lit goto)))
                ((str=? word "IF") (%bp-if d ts))
                ((str=? word "FOR") (%bp-for d ts))
                ((str=? word "NEXT") (%bp-next d ts))
                ((str=? word "DIM") (%bp-dim d ts))
                ((str=? word "ON") (%bp-on d ts))
                ((str=? word "READ")
                  (let ((got (%bp-targets d ts)))
                    (pair (list (list (lit read) (first got))) (rest got))))
                ; INPUT #N, and LINE INPUT #N, read a file: (input-file N
                ; TARGETS) and (line-input-file N TARGET)
                ((and (str=? word "INPUT") (%bp-file? d ts))
                  (let ((file (%bp-file-comma d ts)))
                    (let ((got (%bp-targets d (rest file))))
                      (pair (list (list (lit input-file) (first file) (first got))) (rest got)))))
                ((str=? word "INPUT") (%bp-input d ts))
                ((and (str=? word "LINE") (%bp-kw? ts "INPUT") (%bp-file? d (rest ts)))
                  (let ((file (%bp-file-comma d (rest ts))))
                    (let ((got (%bp-target d (rest file))))
                      (pair (list (list (lit line-input-file) (first file) (first got))) (rest got)))))
                ((and (str=? word "LINE") (%bp-kw? ts "INPUT")) (%bp-line-input d (rest ts)))
                ((and (str=? word "LINE") (d get-or #f (lit graphics))) (%bp-line d ts))
                ; WRITE, or WRITE #N, to a file: (write FORMULAS N)
                ((str=? word "WRITE")
                  (let ((file (if (%bp-file? d ts) (%bp-file-comma d ts) (pair () ts))))
                    (let ((got (%bp-write d (rest file))))
                      (pair (list (List append (first (first got)) (list (first file)))) (rest got)))))
                ((and (str=? word "OPEN") (d get-or #f (lit files))) (%bp-open d ts))
                ((and (str=? word "CLOSE") (d get-or #f (lit files))) (%bp-close d ts))
                ; RESET closes every file
                ((and (str=? word "RESET") (d get-or #f (lit files))) (pair (list (list (lit close) ())) ts))
                ((and (str=? word "KILL") (d get-or #f (lit files)))
                  (let ((got (basic-parse-expr d ts)))
                    (pair (list (list (lit kill) (first got))) (rest got))))
                ((and (str=? word "NAME") (d get-or #f (lit files)))
                  (let ((old (basic-parse-expr d ts)))
                    (let ((new (basic-parse-expr d (%bp-letters d (rest old) "AS"))))
                      (pair (list (list (lit name) (first old) (first new))) (rest new)))))
                ((and (str=? word "FILES") (d get-or #f (lit files)))
                  (if (%bp-end? ts) (pair (list (list (lit files) ())) ts)
                    (let ((got (basic-parse-expr d ts)))
                      (pair (list (list (lit files) (first got))) (rest got)))))
                ((and (str=? word "FIELD") (d get-or #f (lit files))) (%bp-field d ts))
                ((and (str=? word "LSET") (d get-or #f (lit files))) (%bp-set-in-place d ts (lit lset)))
                ((and (str=? word "RSET") (d get-or #f (lit files))) (%bp-set-in-place d ts (lit rset)))
                ; the graphics GET and PUT start with ( or @
                ((and (or (str=? word "GET") (str=? word "PUT")) (d get-or #f (lit files)))
                  (if (and (or (%bp-c? ts "(") (%bp-c? ts "@")) (d get-or #f (lit graphics)))
                    (if (str=? word "GET") (%bp-get-pixels d ts) (%bp-put-pixels d ts))
                    (%bp-get-put d ts (if (str=? word "GET") (lit get-file) (lit put-file)))))
                ((and (str=? word "MID$") (d get-or #f (lit mid-statement))) (%bp-mid d ts))
                ; RUN, RUN N, or RUN E [,R] to run a program file
                ((str=? word "RUN")
                  (match
                    ((%bp-end? ts) (pair (list (list (lit run) ())) ts))
                    ((and (d get-or #f (lit files)) (null? (first (%bp-digits ts)))) (%bp-load d ts #t))
                    (#t (%bp-jump d ts (lit run)))))
                ((and (str=? word "CLS") (d get-or #f (lit screen))) (%bp-scnint-statement d ts (lit cls) 1))
                ((and (str=? word "LOCATE") (d get-or #f (lit screen))) (%bp-scnint-statement d ts (lit locate) 5))
                ((and (str=? word "COLOR") (d get-or #f (lit screen))) (%bp-scnint-statement d ts (lit color) 3))
                ((and (str=? word "KEY") (d has? (lit keys))) (%bp-key d ts))
                ((and (str=? word "SCREEN") (d get-or #f (lit graphics))) (%bp-scnint-statement d ts (lit screen-mode) 4))
                ((and (or (str=? word "PSET") (str=? word "PRESET")) (d get-or #f (lit graphics))) (%bp-pset d ts (str=? word "PRESET")))
                ((and (str=? word "CIRCLE") (d get-or #f (lit graphics))) (%bp-circle d ts))
                ((and (str=? word "PAINT") (d get-or #f (lit graphics))) (%bp-paint d ts))
                ((and (str=? word "BEEP") (d get-or #f (lit sound))) (pair (list (list (lit beep))) ts))
                ((and (str=? word "PLAY") (d get-or #f (lit sound)))
                  (let ((e (basic-parse-expr d ts))) (pair (list (list (lit play) (first e))) (rest e))))
                ((and (str=? word "DRAW") (d get-or #f (lit graphics)))
                  (let ((e (basic-parse-expr d ts))) (pair (list (list (lit draw) (first e))) (rest e))))
                ((and (str=? word "SOUND") (d get-or #f (lit sound)))
                  (let ((f (basic-parse-expr d ts)))
                    (let ((dur (basic-parse-expr d (%bp-expect-c (rest f) ","))))
                      (pair (list (list (lit sound) (first f) (first dur))) (rest dur)))))
                ((str=? word "LIST") (%bp-list d ts))
                ((str=? word "RENUM") (%bp-renum d ts))
                ((and (str=? word "WIDTH") (d get-or #f (lit files))) (%bp-width d ts))
                ((str=? word "AUTO") (%bp-auto d ts))
                ; DELETE's range, scanned as LIST's is (SCNLIN)
                ((str=? word "DELETE")
                  (let ((got (%bp-list d ts)))
                    (pair (list (pair (lit delete) (rest (first (first got))))) (rest got))))
                ((and (str=? word "EDIT") (d get-or #f (lit erredt))) (%bp-edit d ts))
                ((str=? word "DEF") (%bp-def d ts))
                ((str=? word "NULL")
                  (let ((got (basic-parse-expr d ts)))
                    (pair (list (list (lit null) (first got))) (rest got))))
                ((str=? word "GET")
                  (let ((got (%bp-targets d ts)))
                    (pair (list (list (lit get) (first got))) (rest got))))
                ((str=? word "WAIT")
                  (let ((a (basic-parse-expr d ts)))
                    (let ((m1 (basic-parse-expr d (%bp-expect-c (rest a) ","))))
                      (if (%bp-c? (rest m1) ",")
                        (let ((m2 (basic-parse-expr d (rest (rest m1)))))
                          (pair (list (list (lit wait) (first a) (first m1) (first m2))) (rest m2)))
                        (pair (list (list (lit wait) (first a) (first m1) ())) (rest m1))))))
                ((str=? word "ELSE") (%bp-else d ts))
                ((str=? word "WHILE")
                  (let ((got (basic-parse-expr d ts)))
                    (pair (list (list (lit while) (first got))) (rest got))))
                ((str=? word "DEFINT") (%bp-deftype 2 ts))
                ((str=? word "DEFSNG") (%bp-deftype 4 ts))
                ((str=? word "DEFDBL") (%bp-deftype 8 ts))
                ((str=? word "DEFSTR") (%bp-deftype 3 ts))
                ((str=? word "SWAP") (%bp-swap d ts))
                ((str=? word "ERASE") (%bp-erase d ts))
                ((str=? word "OPTION") (%bp-option ts))
                ; RESUME, RESUME NEXT or RESUME N, 0 the same as none
                ((str=? word "RESUME")
                  (match
                    ((%bp-end? ts) (pair (list (list (lit resume) 0)) ts))
                    ((%bp-kw? ts "NEXT") (pair (list (list (lit resume) (lit next))) (rest ts)))
                    (#t (%bp-jump d ts (lit resume)))))
                ((str=? word "ERROR")
                  (let ((got (basic-parse-expr d ts)))
                    (pair (list (list (lit error) (first got))) (rest got))))
                ; RANDOMIZE, the seed asked for when no formula follows
                ((str=? word "RANDOMIZE")
                  (if (%bp-end? ts) (pair (list (list (lit randomize) ())) ts)
                    (let ((got (basic-parse-expr d ts)))
                      (pair (list (list (lit randomize) (first got))) (rest got)))))
                ((str=? word "POKE")
                  (let ((a (basic-parse-expr d ts)))
                    (let ((b (basic-parse-expr d (%bp-expect-c (rest a) ","))))
                      (pair (list (list (lit poke) (first a) (first b))) (rest b)))))
                (#t (pair (list (list (lit todo) word)) ()))))))))))

; A line's tokens as its statements.  Parsing stops at the first statement
; that does not parse, which becomes (bad CODE).
(def basic-parse-line
  (fn (_ d ts)
    (let ((go (fn (self ts acc)
                (match
                  ((null? ts) (List reverse acc))
                  ((%bp-c? ts ":") (self (rest ts) acc))
                  (#t
                    (let ((got (guard (e (if (eq? (Err label e) (lit basic)) (list (lit bad) (Err text e)) (error e)))
                                 (let ((r (%bp-statement d ts)))
                                   (if (%bp-end? (rest r)) r (%bp-fail))))))
                      (if (eq? (first got) (lit bad)) (List reverse (pair got acc))
                        (self (rest got) (List append (List reverse (first got)) acc)))))))))
      (go ts ()))))

(provide basic/parse basic-parse-line basic-parse-expr basic-parse-value basic-items basic-parse-common)
