;; Compression-first unary conjunction miner for MM2/MORK.
;;
;; Scope of this first vertical slice:
;;   (Inheritance subject predicate)
;;   -> subject-anchored pairs and triples of predicates.
;;
;; Unlike a frequency miner, support is an intermediate bound. A candidate is
;; retained only when its explicit description-length utility is positive:
;;   pair:   2 * support - 4
;;   triple: 4 * support - 5
;;
;; Pairs whose support is below MIN-SUPPORT are never expanded into triples.
;; This is the Stitch-like corpus-guided top-down pruning point: every triple
;; extension has support no larger than its parent pair.

;; Public request: (run-newminer)
;; Public scored candidates: (newminer-compressive $size $predicates $support $utility)

(DEF nm-seed-pairs-fn
  (, (Inheritance $subject $left)
     (Inheritance $subject $right))
  (O
    (pure (nm-pair $predicates) $predicates
      (sort-atom (' ($left $right))))))

;; A conjunction is a set of literals. Remove degenerate candidates caused by
;; matching the same database fact more than once before they reach count-fast.
(DEF nm-drop-repeated-pairs-fn
  (, (nm-pair ($predicate $predicate)))
  (O (- (nm-pair ($predicate $predicate)))))

;; count-fast runs the generated conjunction in MORK. The zero seed means an
;; unsupported candidate receives a real support value rather than no result.
(DEF nm-count-pairs-fn
  (, (nm-pair ($left $right)))
  (O
    (- (nm-pair ($left $right)))
    (+ (nm-support 2 ($left $right) 0))
    (+ (exec (newminer n110 count-pair)
      (, (Inheritance $subject $left)
         (Inheritance $subject $right))
      (O
        (count-fast (nm-support 2 ($left $right) $support) $support)
        (- (nm-support 2 ($left $right) 0)))))))

;; Score pair candidates, publish positive compression, and retain only the
;; support-passing parents for the next top-down expansion step.
(DEF nm-score-pairs-fn
  (, (nm-support 2 $predicates $support)
     (INPUT MIN-SUPPORT $min-support))
  (O
    (pure (nm-pair-utility $predicates $support $utility) $utility
      (i32_to_string
        (sub_i32
          (sum_i32 (i32_from_string $support) (i32_from_string $support))
          (i32_from_string 4))))
    (pure (nm-pair-frequent $predicates $support $frequent) $frequent
      (ge_i32 (i32_from_string $support) (i32_from_string $min-support)))
    (- (nm-support 2 $predicates $support))))

(DEF nm-publish-pairs-fn
  (, (nm-pair-utility $predicates $support $utility))
  (O
    (pure (nm-pair-positive $predicates $support $utility $positive) $positive
      (gt_i32 (i32_from_string $utility) (i32_from_string 0)))))

(DEF nm-emit-pairs-fn
  (, (nm-pair-positive $predicates $support $utility true))
  (O (+ (newminer-compressive 2 $predicates $support $utility))))

;; The parent must have passed support before we consider any third predicate.
;; Sorting makes alpha/order-equivalent conjunctions coalesce as one fact.
(DEF nm-expand-pairs-fn
  (, (nm-pair-frequent ($left $middle) $support true)
     (Inheritance $subject $right))
  (O
    (pure (nm-triple $predicates) $predicates
      (sort-atom (' ($left $middle $right))))))

(DEF nm-drop-first-second-triples-fn
  (, (nm-triple ($first $first $third)))
  (O (- (nm-triple ($first $first $third)))))

(DEF nm-drop-first-third-triples-fn
  (, (nm-triple ($first $second $first)))
  (O (- (nm-triple ($first $second $first)))))

(DEF nm-drop-second-third-triples-fn
  (, (nm-triple ($first $second $second)))
  (O (- (nm-triple ($first $second $second)))))

(DEF nm-count-triples-fn
  (, (nm-triple ($left $middle $right)))
  (O
    (- (nm-triple ($left $middle $right)))
    (+ (nm-support 3 ($left $middle $right) 0))
    (+ (exec (newminer n410 count-triple)
      (, (Inheritance $subject $left)
         (Inheritance $subject $middle)
         (Inheritance $subject $right))
      (O
        (count-fast (nm-support 3 ($left $middle $right) $support) $support)
        (- (nm-support 3 ($left $middle $right) 0)))))))

(DEF nm-score-triples-fn
  (, (nm-support 3 $predicates $support))
  (O
    (pure (nm-triple-utility $predicates $support $utility) $utility
      (i32_to_string
        (sub_i32
          (sum_i32
            (sum_i32 (i32_from_string $support) (i32_from_string $support))
            (sum_i32 (i32_from_string $support) (i32_from_string $support)))
          (i32_from_string 5))))
    (- (nm-support 3 $predicates $support))))

(DEF nm-publish-triples-fn
  (, (nm-triple-utility $predicates $support $utility))
  (O
    (pure (nm-triple-positive $predicates $support $utility $positive) $positive
      (gt_i32 (i32_from_string $utility) (i32_from_string 0)))))

(DEF nm-emit-triples-fn
  (, (nm-triple-positive $predicates $support $utility true))
  (O (+ (newminer-compressive 3 $predicates $support $utility))))

(DEF newminer-fn
  (, (run-newminer)
     (DEF nm-seed-pairs-fn $seed-p $seed-t)
     (DEF nm-drop-repeated-pairs-fn $pair-distinct-p $pair-distinct-t)
     (DEF nm-count-pairs-fn $pair-count-p $pair-count-t)
     (DEF nm-score-pairs-fn $pair-score-p $pair-score-t)
     (DEF nm-publish-pairs-fn $pair-publish-p $pair-publish-t)
     (DEF nm-emit-pairs-fn $pair-emit-p $pair-emit-t)
     (DEF nm-expand-pairs-fn $expand-p $expand-t)
     (DEF nm-drop-first-second-triples-fn $triple-first-second-p $triple-first-second-t)
     (DEF nm-drop-first-third-triples-fn $triple-first-third-p $triple-first-third-t)
     (DEF nm-drop-second-third-triples-fn $triple-second-third-p $triple-second-third-t)
     (DEF nm-count-triples-fn $triple-count-p $triple-count-t)
     (DEF nm-score-triples-fn $triple-score-p $triple-score-t)
     (DEF nm-publish-triples-fn $triple-publish-p $triple-publish-t)
     (DEF nm-emit-triples-fn $triple-emit-p $triple-emit-t))
  (O
    (- (run-newminer))
    (+ (exec (newminer n010 seed-pairs) $seed-p $seed-t))
    (+ (exec (newminer n020 drop-repeated-pairs) $pair-distinct-p $pair-distinct-t))
    (+ (exec (newminer n100 count-pairs) $pair-count-p $pair-count-t))
    (+ (exec (newminer n200 score-pairs) $pair-score-p $pair-score-t))
    (+ (exec (newminer n220 publish-pairs) $pair-publish-p $pair-publish-t))
    (+ (exec (newminer n230 emit-pairs) $pair-emit-p $pair-emit-t))
    (+ (exec (newminer n300 expand-support-passing-pairs) $expand-p $expand-t))
    (+ (exec (newminer n310 drop-first-second-triples) $triple-first-second-p $triple-first-second-t))
    (+ (exec (newminer n311 drop-first-third-triples) $triple-first-third-p $triple-first-third-t))
    (+ (exec (newminer n312 drop-second-third-triples) $triple-second-third-p $triple-second-third-t))
    (+ (exec (newminer n400 count-triples) $triple-count-p $triple-count-t))
    (+ (exec (newminer n500 score-triples) $triple-score-p $triple-score-t))
    (+ (exec (newminer n520 publish-triples) $triple-publish-p $triple-publish-t))
    (+ (exec (newminer n530 emit-triples) $triple-emit-p $triple-emit-t))))
