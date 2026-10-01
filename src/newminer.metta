;; Top-down structural specialization for connected Inheritance conjunctions.
;; Public result is intentionally identical to freq-miner:
;; (expanded-conjunct size canonical-indexed-conjunction support)
;;
;; Direction: variable-only connected skeleton -> structural support gate ->
;; observed constants -> canonical specialization -> exact support gate.

;; Public request: (run-newminer)

(DEF nm-start-skeleton-2-fn
  (, (INPUT MAX-SIZE 2))
  (O (+ (nm-skeleton 2))))

(DEF nm-start-skeleton-3-fn
  (, (INPUT MAX-SIZE 3))
  (O (+ (nm-skeleton 3))))

;; Count the shared-subject skeleton once, before any constants are introduced.
(DEF nm-count-skeleton-2-fn
  (, (nm-skeleton 2))
  (O
    (- (nm-skeleton 2))
    (+ (nm-skeleton-support 2 0))
    (+ (exec (newminer n110 count-skeleton-2)
      (, (Inheritance $subject $left) (Inheritance $subject $right))
      (O (count-fast (nm-skeleton-support 2 $support) $support)
         (- (nm-skeleton-support 2 0)))))))

(DEF nm-count-skeleton-3-fn
  (, (nm-skeleton 3))
  (O
    (- (nm-skeleton 3))
    (+ (nm-skeleton-support 3 0))
    (+ (exec (newminer n111 count-skeleton-3)
      (, (Inheritance $subject $first)
         (Inheritance $subject $second)
         (Inheritance $subject $third))
      (O (count-fast (nm-skeleton-support 3 $support) $support)
         (- (nm-skeleton-support 3 0)))))))

(DEF nm-filter-skeleton-fn
  (, (nm-skeleton-support $size $support) (INPUT MIN-SUPPORT $threshold))
  (O (pure (nm-skeleton-pass $size $pass) $pass
       (ge_i32 (i32_from_string $support) (i32_from_string $threshold)))))

;; The predicates are the first incremental specialization of the variable
;; skeleton. sort-atom gives freq-miner's canonical indexed conjunction form.
(DEF nm-specialize-2-fn
  (, (nm-skeleton-pass 2 true)
     (Inheritance $subject $left) (Inheritance $subject $right))
  (O (pure (nm-candidate 2 $candidate) $candidate
       (sort-atom (' ((Inheritance (var 0) $left)
                      (Inheritance (var 0) $right)))))))

(DEF nm-specialize-3-fn
  (, (nm-skeleton-pass 3 true)
     (Inheritance $subject $first)
     (Inheritance $subject $second)
     (Inheritance $subject $third))
  (O (pure (nm-candidate 3 $candidate) $candidate
       (sort-atom (' ((Inheritance (var 0) $first)
                      (Inheritance (var 0) $second)
                      (Inheritance (var 0) $third)))))))

;; A conjunction is a set: matching the same fact twice is never a candidate.
(DEF nm-drop-repeat-2-fn
  (, (nm-candidate 2 ((Inheritance (var 0) $predicate)
                       (Inheritance (var 0) $predicate))))
  (O (- (nm-candidate 2 ((Inheritance (var 0) $predicate)
                          (Inheritance (var 0) $predicate))))))

(DEF nm-drop-repeat-3-a-fn
  (, (nm-candidate 3 ((Inheritance (var 0) $first)
                       (Inheritance (var 0) $first)
                       (Inheritance (var 0) $third))))
  (O (- (nm-candidate 3 ((Inheritance (var 0) $first)
                          (Inheritance (var 0) $first)
                          (Inheritance (var 0) $third))))))

(DEF nm-drop-repeat-3-b-fn
  (, (nm-candidate 3 ((Inheritance (var 0) $first)
                       (Inheritance (var 0) $second)
                       (Inheritance (var 0) $first))))
  (O (- (nm-candidate 3 ((Inheritance (var 0) $first)
                          (Inheritance (var 0) $second)
                          (Inheritance (var 0) $first))))))

(DEF nm-drop-repeat-3-c-fn
  (, (nm-candidate 3 ((Inheritance (var 0) $first)
                       (Inheritance (var 0) $second)
                       (Inheritance (var 0) $second))))
  (O (- (nm-candidate 3 ((Inheritance (var 0) $first)
                          (Inheritance (var 0) $second)
                          (Inheritance (var 0) $second))))))

;; Exact support uses precisely the existing miner's indexed-conjunction query
;; convention: indices are temporarily converted to shared real variables.
(DEF nm-count-candidates-fn
  (, (nm-candidate $size $candidate))
  (O
    (- (nm-candidate $size $candidate))
    (+ (nm-candidate-support $size $candidate 0))
    (pure
      (exec (newminer n310 count-specialization) $query
        (O (count-fast (nm-candidate-support $size $candidate $support) $support)
           (- (nm-candidate-support $size $candidate 0))))
      $query
      (indices_to_vars (cons , (' $candidate))))))

(DEF nm-filter-candidates-fn
  (, (nm-candidate-support $size $candidate $support)
     (INPUT MIN-SUPPORT $threshold))
  (O (pure (nm-candidate-pass $size $candidate $support $pass) $pass
       (ge_i32 (i32_from_string $support) (i32_from_string $threshold)))))

(DEF nm-emit-results-fn
  (, (nm-candidate-pass $size $candidate $support true))
  (O (+ (expanded-conjunct $size $candidate $support))))

(DEF newminer-fn
  (, (run-newminer)
     (DEF nm-start-skeleton-2-fn $start-2-p $start-2-t)
     (DEF nm-start-skeleton-3-fn $start-3-p $start-3-t)
     (DEF nm-count-skeleton-2-fn $skeleton-2-p $skeleton-2-t)
     (DEF nm-count-skeleton-3-fn $skeleton-3-p $skeleton-3-t)
     (DEF nm-filter-skeleton-fn $filter-skeleton-p $filter-skeleton-t)
     (DEF nm-specialize-2-fn $specialize-2-p $specialize-2-t)
     (DEF nm-specialize-3-fn $specialize-3-p $specialize-3-t)
     (DEF nm-drop-repeat-2-fn $drop-2-p $drop-2-t)
     (DEF nm-drop-repeat-3-a-fn $drop-3a-p $drop-3a-t)
     (DEF nm-drop-repeat-3-b-fn $drop-3b-p $drop-3b-t)
     (DEF nm-drop-repeat-3-c-fn $drop-3c-p $drop-3c-t)
     (DEF nm-count-candidates-fn $count-p $count-t)
     (DEF nm-filter-candidates-fn $filter-p $filter-t)
     (DEF nm-emit-results-fn $emit-p $emit-t))
  (O
    (- (run-newminer))
    (+ (exec (newminer n010 start-skeleton-2) $start-2-p $start-2-t))
    (+ (exec (newminer n011 start-skeleton-3) $start-3-p $start-3-t))
    (+ (exec (newminer n100 count-skeleton-2) $skeleton-2-p $skeleton-2-t))
    (+ (exec (newminer n101 count-skeleton-3) $skeleton-3-p $skeleton-3-t))
    (+ (exec (newminer n120 filter-skeleton) $filter-skeleton-p $filter-skeleton-t))
    (+ (exec (newminer n200 specialize-skeleton-2) $specialize-2-p $specialize-2-t))
    (+ (exec (newminer n201 specialize-skeleton-3) $specialize-3-p $specialize-3-t))
    (+ (exec (newminer n210 remove-repeat-2) $drop-2-p $drop-2-t))
    (+ (exec (newminer n211 remove-repeat-3a) $drop-3a-p $drop-3a-t))
    (+ (exec (newminer n212 remove-repeat-3b) $drop-3b-p $drop-3b-t))
    (+ (exec (newminer n213 remove-repeat-3c) $drop-3c-p $drop-3c-t))
    (+ (exec (newminer n300 count-specializations) $count-p $count-t))
    (+ (exec (newminer n400 filter-specializations) $filter-p $filter-t))
    (+ (exec (newminer n410 emit-results) $emit-p $emit-t))))
