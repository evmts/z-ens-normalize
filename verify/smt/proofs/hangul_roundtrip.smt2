; NF.decomposed and NF.composePair, Unicode 3.12. Use integers and check
; that every mixed-radix component stays inside the Zig u21 domain.
(set-logic QF_LIA)
(declare-const cp Int)
(assert (and (<= 44032 cp) (< cp 55204)))
(define-fun s () Int (- cp 44032))
(define-fun l () Int (+ 4352 (div s 588)))
(define-fun v () Int (+ 4449 (div (mod s 588) 28)))
(define-fun t () Int (+ 4519 (mod s 28)))
(define-fun lv () Int (+ 44032 (* (- l 4352) 588) (* (- v 4449) 28)))
(check-sat)
(assert (not (and
  (<= 4352 l) (< l 4371) (<= 4449 v) (< v 4470) (<= 4519 t) (< t 4547)
  (<= 44032 lv) (< lv 55204) (= (mod (- lv 44032) 28) 0)
  (= (ite (> t 4519) (+ lv (- t 4519)) lv) cp))))
(check-sat)
