;; Generic candidate substrate for top-down mining.
;;
;; A candidate is a tuple of arbitrary atoms.  No rule here inspects a head,
;; arity, or nesting level: `$candidate` can therefore contain n-ary atoms and
;; recursively nested terms.  Indexed variables are deliberately retained so
;; a variable may be shared at any depth and across any number of clauses.
;;
;; Input:
;;   (newminer-generic-seed ID INDEXED-CONJUNCTION)
;;
;; The seed interface is the hand-off point for the recursive skeleton walker
;; being added above it.  Keeping counting/canonical emission independent of
;; that walker prevents nested terms from being flattened or re-encoded.
;;
;; Example seed:
;; (newminer-generic-seed nested
;;   ((Likes (var 0) (Recipe (var 1) (With soda)))
;;    (Owns  (var 0) (Cup (var 1)))))

(DEF nmg-seed-fn
  (, (newminer-generic-seed $id $candidate))
  (O (- (newminer-generic-seed $id $candidate))
     (+ (nmg-candidate $id $candidate))))

;; Use the same query convention as freq-miner: convert indexed markers to
;; actual MM2 variables only for matching.  This traverses nested terms, so
;; e.g. (var 0) inside (Recipe ...) is shared with every other occurrence.
(DEF nmg-count-fn
  (, (nmg-candidate $id $candidate))
  (O
    (- (nmg-candidate $id $candidate))
    (+ (nmg-support $id $candidate 0))
    (pure
      (exec (newminer g310 count-generic-candidate) $query
        (O (count-fast (nmg-support $id $candidate $support) $support)
           (- (nmg-support $id $candidate 0))))
      $query
      (indices_to_vars (cons , (' $candidate))))))

(DEF nmg-filter-fn
  (, (nmg-support $id $candidate $support)
     (INPUT MIN-SUPPORT $threshold))
  (O (pure (nmg-pass $id $candidate $support $pass) $pass
       (ge_i32 (i32_from_string $support) (i32_from_string $threshold)))))

(DEF nmg-size-fn
  (, (nmg-pass $id $candidate $support true))
  (O (pure (nmg-sized $id $candidate $support $size) $size
       (size-atom (' $candidate)))))

(DEF nmg-canonicalize-fn
  (, (nmg-sized $id $candidate $support $size))
  (O (pure (nmg-canonical $id $size $canonical $support) $canonical
       (sort-atom (' $candidate)))))

(DEF nmg-emit-fn
  (, (nmg-canonical $id $size $candidate $support))
  (O (+ (expanded-conjunct $size $candidate $support))))

(DEF generic-topdown-fn
  (, (DEF nmg-seed-fn $seed-p $seed-t)
     (DEF nmg-count-fn $count-p $count-t)
     (DEF nmg-filter-fn $filter-p $filter-t)
     (DEF nmg-size-fn $size-p $size-t)
     (DEF nmg-canonicalize-fn $canonical-p $canonical-t)
     (DEF nmg-emit-fn $emit-p $emit-t))
  (O
    (+ (exec (newminer g100 accept-generic-seed) $seed-p $seed-t))
    (+ (exec (newminer g310 count-generic-candidate) $count-p $count-t))
    (+ (exec (newminer g400 filter-generic-candidate) $filter-p $filter-t))
    (+ (exec (newminer g405 size-generic-candidate) $size-p $size-t))
    (+ (exec (newminer g407 canonicalize-generic-candidate) $canonical-p $canonical-t))
    (+ (exec (newminer g410 emit-generic-candidate) $emit-p $emit-t))))
