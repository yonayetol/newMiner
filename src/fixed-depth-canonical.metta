;; Canonical indexed conjunctions for K=1..3, entirely in MM2 rules.
;; Request: (fd-canonicalize ID INDEXED-CONJUNCTION)
;; Result:  (fd-canonical ID CANONICAL-CONJUNCTION)
;; ID must identify a single request pattern within the batch.
;;
;; Instantiate ((fd-canonical-batch STAGE) $p $t), then schedule that rule
;; after the batch of requests at (fd STAGE ...). Its workers finish inside
;; STAGE, so c040 can serve support requests and u100 can serve children.
;;
;; Each clause permutation is independently alpha-renamed by first occurrence.
;; Taking the bytewise minimum AFTER renaming is necessary: sorting clauses
;; before renaming is not invariant under the input variable labels.
;; sort-atom compares whole expression bytes, matching that minimum exactly.

((fd-canonical-batch $stage)
  (,)
  (O
    (+ (exec (fd $stage c010)
      (, (fd-canonicalize $id ($a)))
      (O (+ (fdc-size $id 1))
         (+ (fdc-order $id 0 ($a))))))
    (+ (exec (fd $stage c010)
      (, (fd-canonicalize $id ($a $b)))
      (O (+ (fdc-size $id 2))
         (+ (fdc-order $id 0 ($a $b)))
         (+ (fdc-order $id 1 ($b $a))))))
    (+ (exec (fd $stage c010)
      (, (fd-canonicalize $id ($a $b $c)))
      (O (+ (fdc-size $id 3))
         (+ (fdc-order $id 0 ($a $b $c)))
         (+ (fdc-order $id 1 ($a $c $b)))
         (+ (fdc-order $id 2 ($b $a $c)))
         (+ (fdc-order $id 3 ($b $c $a)))
         (+ (fdc-order $id 4 ($c $a $b)))
         (+ (fdc-order $id 5 ($c $b $a))))))
    (+ (exec (fd $stage c020)
      (, (fd-canonicalize $id $pattern))
      (O (- (fd-canonicalize $id $pattern)))))
    (+ (exec (fd $stage c030)
      (, (fdc-order $id $slot $order))
      (O (- (fdc-order $id $slot $order))
         (pure (fdc-variables $id $slot $variables) $variables
           (indices_to_vars (' $order))))))
    (+ (exec (fd $stage c040)
      (, (fdc-variables $id $slot $variables))
      (O (- (fdc-variables $id $slot $variables))
         (pure (fdc-normalized $id $slot $normalized) $normalized
           (vars_to_indices (' $variables))))))
    (+ (exec (fd $stage c050)
      (, (fdc-size $id 1) (fdc-normalized $id 0 $only))
      (O (+ (fd-canonical $id $only)))))
    (+ (exec (fd $stage c050)
      (, (fdc-size $id 2)
         (fdc-normalized $id 0 $a) (fdc-normalized $id 1 $b))
      (O (pure (fdc-sorted $id $sorted) $sorted
           (sort-atom (' ($a $b)))))))
    (+ (exec (fd $stage c050)
      (, (fdc-size $id 3)
         (fdc-normalized $id 0 $a) (fdc-normalized $id 1 $b)
         (fdc-normalized $id 2 $c) (fdc-normalized $id 3 $d)
         (fdc-normalized $id 4 $e) (fdc-normalized $id 5 $f))
      (O (pure (fdc-sorted $id $sorted) $sorted
           (sort-atom (' ($a $b $c $d $e $f)))))))
    (+ (exec (fd $stage c060)
      (, (fdc-sorted $id $sorted))
      (O (- (fdc-sorted $id $sorted))
         (pure (fd-canonical $id $canonical) $canonical
           (car-atom (' $sorted))))))
    (+ (exec (fd $stage c090)
      (, (fdc-normalized $id $slot $normalized))
      (O (- (fdc-normalized $id $slot $normalized)))))
    (+ (exec (fd $stage c090)
      (, (fdc-size $id $size))
      (O (- (fdc-size $id $size)))))))
