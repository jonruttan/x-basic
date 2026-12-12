; # x-basic -- BASIC on x-lang
;
; ## lib/basic/lex.x -- a line's text to tokens
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; Microsoft's CRUNCH, as rules, in one of two ways the dialect names.
;
; anywhere (the 6502): a reserved word is found wherever its bytes are,
; inside a name or not, so FORI=1TO9 is FOR I = 1 TO 9 and SCORE is SC OR
; E.  Every other byte is a token of its own, and the parser joins letters
; into names and digits into numbers, as CHRGET reads them.
;
; name-start (the 8086): a name is a letter and then letters, digits and
; dots, and a reserved word is one only where a name starts and when no
; letter, digit or dot follows it, so FORI is a name.  The Lexer's longest
; match is that rule: the name FORI is longer than the word FOR.  A word
; ending in ( needs nothing after it, and so do the dialect's prefix words
; (FN, USR), which a name that starts with them is split at.  ' is a
; remark anywhere.
;
; The tokens of a text partition it: blanks are tokens too, so a token's
; place is the length of those before it.  REM takes the rest of the line,
; DATA the text up to a colon outside quotes, and a string runs to its
; closing quote or the end of the line; where the Lexer reads REM and DATA
; as words (name-start) the tokens after them are joined into the span.
;
; A token is (TAG TEXT): kw a reserved word, as the dialect names it after
; its aliases; rem, data and str the spans; name a name (name-start); c any
; other byte.  basic-lex drops the blanks.

(module basic/lex)
(import x/type/list)
(import x/type/str)
(import x/type/dict)
(import x/reader/lexer)
(import x/core/doors int+ int- int< int= str-byte-ref)

; A dialect's lexer, made when a line of it is first read
(def %basic-lexers (Dict make))

(def %basic-name-start? (fn (_ dialect) (eq? (dialect get-or (lit anywhere) (lit crunch)) (lit name-start))))

(def %basic-rules
  (fn (_ dialect)
    (let ((words (Lexer table (lit kw)
                   (List append (dialect get (lit words)) (List map first (dialect get (lit aliases))))))
          (str (Lexer until (lit str) "\"" "\"" (lit take) (lit to-end)))
          (blank (Lexer run (lit blank) " \n" " \n")))
      (if (%basic-name-start? dialect)
        (list str
              (Lexer until (lit rem) "'" "\n" (lit to-end))
              words
              (Lexer run (lit name) (list (pair 65 90)) (list (pair 65 90) (pair 48 57) 46))
              blank
              (Lexer any (lit c)))
        (list (Lexer until (lit rem) "REM" "\n" (lit to-end))
              (Lexer nested (lit data) "DATA" (lit d)
                (list (list (lit d) 58 () (list (pair "\"" (lit q))))
                      (list (lit q) 34 () ()))
                (lit to-end))
              str
              words
              blank
              (Lexer any (lit c)))))))

(def %basic-lexer
  (fn (_ dialect)
    (let ((name (dialect get (lit name))))
      (unless (%basic-lexers has? name)
        (%basic-lexers set! name (Lexer make (%basic-rules dialect))))
      (%basic-lexers get name))))

(def %basic-kw? (fn (_ tok word) (and (eq? (first tok) (lit kw)) (str=? (List second tok) word))))

(def %basic-joined (fn (_ toks) (Str8 join "" (List map (fn (_ t) (List second t)) toks))))

; TOKS, the Lexer's, with REM and DATA read as words made the spans they
; open, and a name that starts with one of the dialect's prefix words split
; after it, the rest read again
(def %basic-spans
  (fn (_ dialect toks)
    (let ((prefixes (dialect get-or () (lit prefix-words))))
      (let ((go (fn (self ts acc)
                  (if (null? ts) (List reverse acc)
                    (let ((t (first ts)))
                      (match
                        ((%basic-kw? t "REM")
                          (List reverse (pair (list (lit rem) (Str8 append "REM" (%basic-joined (rest ts)))) acc)))
                        ((%basic-kw? t "DATA")
                          (let ((upto (fn (self xs got)
                                        (match
                                          ((null? xs) (pair (List reverse got) ()))
                                          ((and (eq? (first (first xs)) (lit c)) (str=? (List second (first xs)) ":"))
                                            (pair (List reverse (pair (first xs) got)) (rest xs)))
                                          (#t (self (rest xs) (pair (first xs) got)))))))
                            (let ((cut (upto (rest ts) ())))
                              (self (rest cut)
                                    (pair (list (lit data) (Str8 append "DATA" (%basic-joined (first cut)))) acc)))))
                        ((eq? (first t) (lit name))
                          (let ((text (List second t)))
                            (let ((p (List find (fn (_ p) (and (int< (Str8 length p) (Str8 length text))
                                                               (Str8 starts? p text)))
                                       prefixes)))
                              (if (null? p) (self (rest ts) (pair t acc))
                                (let ((k (Str8 length p)))
                                  (self (List append (%basic-read dialect (Str8 sub k (int- (Str8 length text) k) text))
                                                     (rest ts))
                                        (pair (list (lit kw) p) acc)))))))
                        (#t (self (rest ts) (pair t acc)))))))))
        (go toks ())))))

; TEXT's tokens, blanks included, the spans made
(def %basic-read
  (fn (_ dialect text) (%basic-spans dialect ((%basic-lexer dialect) read-str text))))

; TOKS with GO and blanks before TO or UB made GOTO or GOSUB, where the
; dialect has go-words (CRUNCH's GOSTEX check): "GO " matched, then CHRGTR
; steps one byte on and past blanks, then TO, else UB from where TO's match
; stopped.  So GO SUB with one blank is GOSUB, and GO TO needs two.
(def %basic-go-words
  (fn (_ dialect toks)
    (if (not (dialect get-or #f (lit go-words))) toks
      (let ((go (fn (self ts acc)
                  (if (null? ts) (List reverse acc)
                    (let ((t (first ts)))
                      (if (not (and (eq? (first t) (lit name)) (str=? (List second t) "GO")
                                    (not (null? (rest ts))) (Str8 starts? " " (List second (first (rest ts))))))
                        (self (rest ts) (pair t acc))
                        (let ((text (%basic-joined (rest ts))))
                          (let ((n (Str8 length text)))
                            (let ((at (fn (_ i) (if (int< i n) (str-byte-ref text i) 0)))
                                  (blanks (fn (self i) (if (and (int< i n) (int= (str-byte-ref text i) 32)) (self (int+ i 1)) i))))
                              (let ((word-at (fn (_ i word)
                                             (let ((k (Str8 length word)))
                                               (let ((step (fn (self i j)
                                                             (match
                                                               ((not (int< j k)) (pair #t i))
                                                               ((int= (at i) (str-byte-ref word j)) (self (int+ i 1) (int+ j 1)))
                                                               (#t (pair #f i))))))
                                                 (step i 0))))))
                                (let ((to (word-at (blanks 2) "TO")))
                                  (let ((hit (if (first to) (pair "GOTO" (rest to))
                                               (let ((ub (word-at (rest to) "UB")))
                                                 (if (first ub) (pair "GOSUB" (rest ub)) ())))))
                                    (if (null? hit) (self (rest ts) (pair t acc))
                                      (self (%basic-read dialect (Str8 sub (rest hit) (int- n (rest hit)) text))
                                            (pair (list (lit kw) (first hit)) acc)))))))))))))))
        (go toks ())))))

; TEXT's tokens without the blanks, each alias spelled as the word it
; stands for, and each string constant (str TEXT ORD), ORD its place among
; the line's strings
(def basic-lex
  (fn (_ dialect text)
    (let ((aliases (dialect get (lit aliases))))
      (let ((go (fn (self toks k acc)
                  (if (null? toks) (List reverse acc)
                    (let ((tok (first toks)))
                      (match
                        ((eq? (first tok) (lit blank)) (self (rest toks) k acc))
                        ((eq? (first tok) (lit kw))
                          (let ((hit (List find (fn (_ a) (str=? (first a) (List second tok))) aliases)))
                            (self (rest toks) k (pair (if (null? hit) tok (list (lit kw) (rest hit))) acc))))
                        ((eq? (first tok) (lit str))
                          (self (rest toks) (int+ k 1) (pair (list (lit str) (List second tok) k) acc)))
                        (#t (self (rest toks) k (pair tok acc)))))))))
        (go (%basic-go-words dialect (%basic-read dialect text)) 0 ())))))

; Where a span token's own text starts: past REM's, ''s and DATA's word,
; which is folded with the rest
(def %basic-span-skip
  (fn (_ tok)
    (match
      ((eq? (first tok) (lit rem)) (if (Str8 starts? "'" (List second tok)) 1 3))
      ((eq? (first tok) (lit data)) 4)
      (#t 0))))

; TEXT with every byte outside a string, a remark and DATA's items
; upper-cased, so `print a` is PRINT A.  The spans are found by lexing the
; upper-cased text, whose bytes stand where TEXT's do.
(def basic-fold
  (fn (_ dialect text)
    (let ((up (Str8 upcase text)))
      (if (str=? up text) text
        (let ((go (fn (self toks at acc)
                    (if (null? toks) (Str8 join "" (List reverse acc))
                      (let ((tok (first toks)))
                        (let ((n (Str8 length (List second tok)))
                              (k (if (eq? (first tok) (lit str)) 0 (%basic-span-skip tok))))
                          (self (rest toks) (int+ at n)
                                (if (or (eq? (first tok) (lit str)) (int< 0 k))
                                  (pair (Str8 sub (int+ at k) (int- n k) text) (pair (Str8 sub at k up) acc))
                                  (pair (Str8 sub at n up) acc)))))))))
          (go (%basic-read dialect up) 0 ()))))))

; --- CRUNCH ---------------------------------------------------------------

; The bytes WORD is stored as: the dialect's token for it, or 128 and its
; place among the words
(def %basic-token
  (fn (_ dialect word)
    (let ((words (dialect get (lit words))) (tokens (dialect get-or () (lit tokens))))
      (if (null? tokens) (list (int+ 128 (List index-of word words)))
        (List ref (List index-of word words) tokens)))))

; TEXT's bytes, as a list
(def %basic-bytes
  (fn (_ text)
    (let ((go (fn (self i acc) (if (int< i 0) acc (self (int- i 1) (pair (str-byte-ref text i) acc))))))
      (go (int- (Str8 length text) 1) ()))))

(def %basic-digit? (fn (_ b) (and (not (int< b 48)) (int< b 58))))

; TOKS with their first N characters gone, a token they end inside read
; again from the byte after them
(def %basic-drop
  (fn (_ dialect toks n)
    (if (int= n 0) toks
      (let ((k (Str8 length (List second (first toks)))))
        (if (not (int< n k)) (%basic-drop dialect (rest toks) (int- n k))
          (let ((text (List second (first toks))))
            (List append (%basic-read dialect (Str8 sub n (int- k n) text)) (rest toks))))))))

; TEXT, a stored line after its number, as CRUNCH stores it: (BYTES STRS
; DATAS OVERFLOWS), BYTES the line's bytes, STRS the offset of each string
; constant's first byte (past its quote) in order, DATAS each DATA item's,
; and OVERFLOWS how many constants overflowed, each going on.  A
; reserved word is its token; ? is PRINT's; a remark, a string and DATA's
; items to the colon are copied; the dialect's words that CRUNCH puts a
; colon before have one, and ' is stored as :REM'.  A dialect with a
; constant reader has numbers stored as its constants, as CRUNCH's DONUM
; says: after a word of its line-words a line number, after a name a digit
; kept as it is, elsewhere a constant; & always starts one.  The words of
; plus-after have a + after them.
(def basic-crunch
  (fn (_ dialect text)
    (let ((out (Dict make)) (aliases (dialect get (lit aliases)))
          (colons (dialect get-or () (lit colon-before)))
          (pluses (dialect get-or () (lit plus-after)))
          (constant (dialect get-or () (lit constant)))
          (line-number (dialect get-or () (lit line-number)))
          (line-words (dialect get-or () (lit line-words))))
      (out set! (lit bytes) ())
      (out set! (lit strs) ())
      (out set! (lit datas) ())
      (out set! (lit overflows) 0)
      (out set! (lit at) 0)
      (let ((put (fn (_ byte)
                   (out set! (lit bytes) (pair byte (out get (lit bytes))))
                   (out set! (lit at) (int+ (out get (lit at)) 1))))
            (mark (fn (_ key) (out set! key (pair (out get (lit at)) (out get key))))))
        (let ((put-all (fn (_ bs) (List for-each put bs)))
              (word (fn (_ w) (%basic-token dialect w))))
          ; DATA's items in TEXT from I: each item's first byte past its
          ; blanks marked, an empty item where it ends
          (let ((items (fn (_ text i)
                         (let ((n (Str8 length text)))
                           (let ((go (fn (self i fresh quoted)
                                       (if (not (int< i n)) (when fresh (mark (lit datas)))
                                         (let ((b (str-byte-ref text i)))
                                           (match
                                             (quoted (do (put b) (self (int+ i 1) #f (not (int= b 34)))))
                                             ((int= b 32) (do (put 32) (self (int+ i 1) fresh #f)))
                                             ((int= b 58) (do (when fresh (mark (lit datas))) (put 58)))
                                             ((int= b 44)
                                               (do (when fresh (mark (lit datas))) (put 44) (self (int+ i 1) #t #f)))
                                             ((int= b 34)
                                               (do (put 34) (when fresh (mark (lit datas))) (self (int+ i 1) #f #t)))
                                             (#t (do (when fresh (mark (lit datas))) (put b) (self (int+ i 1) #f #f)))))))))
                             (go i #t #f))))))
            ; DONUM, what a digit starts: float a constant, line a line
            ; number, name nothing (it goes on a name)
            (let ((go (fn (self toks donum)
                        (unless (null? toks)
                          (let ((tag (first (first toks))) (text (List second (first toks))))
                            (let ((b (str-byte-ref text 0)))
                              (match
                                ((eq? tag (lit kw))
                                  (let ((hit (List find (fn (_ a) (str=? (first a) text)) aliases)))
                                    (let ((w (if (null? hit) text (rest hit))))
                                      (when (List includes? w colons) (put 58))
                                      (put-all (word w))
                                      (when (List includes? w pluses) (put-all (word "+")))
                                      (self (rest toks) (if (List includes? w line-words) (lit line) (lit float))))))
                                ((eq? tag (lit rem))
                                  (if (Str8 starts? "'" text)
                                    (do (put 58) (put-all (word "REM")) (put-all (word "'"))
                                        (put-all (List drop 1 (%basic-bytes text))))
                                    (do (put-all (word "REM")) (put-all (List drop 3 (%basic-bytes text))))))
                                ((eq? tag (lit data))
                                  (do (put-all (word "DATA")) (items text 4) (self (rest toks) (lit float))))
                                ((eq? tag (lit str))
                                  (do (put 34) (mark (lit strs)) (put-all (List drop 1 (%basic-bytes text)))
                                      (self (rest toks) donum)))
                                ((eq? tag (lit name)) (do (put-all (%basic-bytes text)) (self (rest toks) (lit name))))
                                ((or (null? constant) (not (eq? tag (lit c))))
                                  (do (put-all (%basic-bytes text)) (self (rest toks) donum)))
                                ((int= b 58) (do (put 58) (self (rest toks) (lit float))))
                                ((or (int= b 38)
                                     (and (eq? donum (lit float)) (or (int= b 46) (%basic-digit? b)))
                                     (and (eq? donum (lit line)) (%basic-digit? b)))
                                  (let ((got (guard (e (if (eq? (Err label e) (lit basic-overflow))
                                                         (do (out set! (lit overflows) (int+ (out get (lit overflows)) 1))
                                                             (Assoc get (lit value) (e data)))
                                                         (error e)))
                                               ((if (int= b 38) constant (if (eq? donum (lit line)) line-number constant))
                                                 (%basic-joined toks) 0))))
                                    (put-all (first got))
                                    (self (%basic-drop dialect toks (rest got))
                                          (if (eq? donum (lit name)) (lit float) donum))))
                                (#t
                                  (do (put b)
                                      (self (rest toks)
                                            (if (and (eq? donum (lit name)) (not (int= b 46)) (not (%basic-digit? b)))
                                              (lit float) donum)))))))))))
              (go (%basic-go-words dialect (%basic-read dialect text)) (lit float)))
            (list (List reverse (out get (lit bytes)))
                  (List reverse (out get (lit strs)))
                  (List reverse (out get (lit datas)))
                  (out get (lit overflows)))))))))

; The text of crunched BYTES, each token its reserved word, as LIST prints
; it; a byte that starts no token is kept
(def basic-detokenize
  (fn (_ dialect bytes)
    (let ((words (dialect get (lit words))))
      (let ((pairs (List map (fn (_ w) (pair (%basic-token dialect w) w)) words)))
        (let ((match-at (fn (_ bs)
                          (List find
                            (fn (_ p) (let ((k (List length (first p))))
                                        (and (not (int< (List length bs) k)) (equal? (List take k bs) (first p)))))
                            pairs))))
          (let ((go (fn (self bs acc)
                      (if (null? bs) (Str8 join "" (List reverse acc))
                        (if (int< (first bs) 128) (self (rest bs) (pair (bytes->str (list (first bs))) acc))
                          (let ((hit (match-at bs)))
                            (if (null? hit) (self (rest bs) (pair (bytes->str (list (first bs))) acc))
                              (self (List drop (List length (first hit)) bs) (pair (rest hit) acc)))))))))
            (go bytes ())))))))

(provide basic/lex basic-lex basic-fold basic-crunch basic-detokenize)
