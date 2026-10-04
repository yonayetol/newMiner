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
;; generic-generator supplies recursively specialized single-clause seeds.
;; Each cycle counts its unseen seeds, publishes the requested size, pairs
;; smaller frequent conjunctions with every base, and queues another cycle.
;; Completed left slots are consumed so old pairs cannot restart indefinitely.
;;
;; Example seed:
;; (newminer-generic-seed nested
;;   ((Likes (var 0) (Recipe (var 1) (With soda)))
;;    (Owns  (var 0) (Cup (var 1)))))

(DEF nmg-seed-fn
  (, (newminer-generic-seed $id $candidate))
  (O (- (newminer-generic-seed $id $candidate))
     (+ (nmg-candidate $id $candidate))))

;; FACT-wrapped sources use the same structural pipeline but match only source
;; data, never executable atoms in the surrounding atomspace.
(DEF nmg-fact-seed-fn
  (, (newminer-generic-fact-seed $id $candidate))
  (O (- (newminer-generic-fact-seed $id $candidate))
     (+ (nmg-fact-candidate $id $candidate))))

;; Cleanup is generic: it walks arbitrary nested atoms, drops useless clauses,
;; and permits counting only when the requested conjunction is unchanged.
(DEF nmg-normalize-fn
  (, (nmg-candidate $id $candidate))
  (O (- (nmg-candidate $id $candidate))
     (pure (nmg-normalized $id $candidate $normalized) $normalized
       (normalize_indexed_conjunction (' $candidate)))))
(DEF nmg-accept-clean-fn
  (, (nmg-normalized $id $candidate $candidate))
  (O (- (nmg-normalized $id $candidate $candidate))
     (+ (nmg-count-candidate $id $candidate))))

(DEF nmg-fact-normalize-fn
  (, (nmg-fact-candidate $id $candidate))
  (O (- (nmg-fact-candidate $id $candidate))
     (pure (nmg-fact-normalized $id $candidate $normalized) $normalized
       (normalize_indexed_conjunction (' $candidate)))))

(DEF nmg-fact-accept-clean-fn
  (, (nmg-fact-normalized $id $candidate $candidate))
  (O (- (nmg-fact-normalized $id $candidate $candidate))
     (+ (nmg-count-fact-candidate $id $candidate))))

;; Use the same query convention as freq-miner: convert indexed markers to
;; actual MM2 variables only for matching.  This traverses nested terms, so
;; e.g. (var 0) inside (Recipe ...) is shared with every other occurrence.
(DEF nmg-count-fn
  (, (nmg-count-candidate $id $candidate))
  (O
    (- (nmg-count-candidate $id $candidate))
    (+ (nmg-support $id $candidate 0))
    (pure
      (exec (newminer g310 count-generic-candidate) $query
        (O (count-fast (nmg-support $id $candidate $support) $support)
           (- (nmg-support $id $candidate 0))))
      $query
      (indices_to_vars (cons , (' $candidate))))))

(DEF nmg-count-fact-fn
  (, (nmg-count-fact-candidate $id $candidate))
  (O
    (- (nmg-count-fact-candidate $id $candidate))
    (pure (nmg-fact-query $id $candidate $query) $query
      (indices_to_vars (car-atom (' $candidate))))))

(DEF nmg-count-fact-query-fn
  (, (nmg-fact-query $id $candidate $query))
  (O
    (- (nmg-fact-query $id $candidate $query))
    (count (nmg-support $id $candidate $support) $support (FACT $query))))

(DEF nmg-filter-fn
  (, (nmg-support $id $candidate $support)
     (INPUT MIN-SUPPORT $threshold))
  (O (- (nmg-support $id $candidate $support))
     (pure (nmg-pass $id $candidate $support $pass) $pass
       (ge_i32 (i32_from_string $support) (i32_from_string $threshold)))))

(DEF nmg-size-fn
  (, (nmg-pass $id $candidate $support true))
  (O (- (nmg-pass $id $candidate $support true))
     (pure (nmg-sized $id $candidate $support $size) $size
       (size-atom (' $candidate)))))

(DEF nmg-canonicalize-fn
  (, (nmg-sized $id $candidate $support $size))
  (O (- (nmg-sized $id $candidate $support $size))
     (pure (nmg-canonical $id $size $canonical $support) $canonical
       (canonical_indexed_conjunction (' $candidate)))))

(DEF nmg-emit-fn
  (, (nmg-canonical $id $size $candidate $support))
  (O (+ (exec (newminer g411 publish-at-requested-size)
       (, (INPUT MAX-SIZE $size))
       (O (+ (expanded-conjunct $size $candidate $support)))))
     (- (nmg-canonical $id $size $candidate $support))
     (+ (nmg-left-slot $id $size $candidate $support))
     (+ (nmg-right-slot $id $size $candidate $support))))

(DEF nmg-grow-pairs-fn
  (, (nmg-left-slot $id $size $left $ls)
     (nmg-right-slot $id 1 $right $rs)
     (INPUT MAX-SIZE $max))
  (O (pure (nmg-grow-check $id $size $left $right $pass) $pass
       (lt_i32 (i32_from_string $size) (i32_from_string $max)))))

;; Extend a frequent conjunction with a single-clause base. The helper maps
;; each base variable to an existing or fresh variable and requires at least
;; one shared variable, including positions inside nested terms.
(DEF nmg-grow-variants-fn
  (, (nmg-grow-check $id $size $left $right true))
  (O (- (nmg-grow-check $id $size $left $right true))
     (pure (nmg-variants $id $variants) $variants
       (connected_indexed_extensions (' ($left $right))))))

(DEF nmg-unpack-variants-fn
  (, (nmg-variants $id ($candidate $rest))
     (DEF nmg-unpack-variants-fn $unpack-p $unpack-t))
  (O (- (nmg-variants $id ($candidate $rest)))
     (+ (newminer-generic-seed $id $candidate))
     (+ (nmg-variants $id $rest))
     (+ (exec (newminer g424 unpack-variants) $unpack-p $unpack-t))))

;; Generated seeds require another counting cycle. Restart only when there
;; is work, after the whole cons list has been unpacked.
(DEF nmg-restart-fn
  (, (newminer-generic-seed $id $candidate)
     (DEF generic-topdown-fn $p $t))
  (O (+ (exec (newminer g050 next-cycle) $p $t))))

(DEF nmg-growth-workers-fn
  (, (DEF nmg-grow-pairs-fn $a $b)
     (DEF nmg-grow-variants-fn $c $d)
     (DEF nmg-unpack-variants-fn $e $f)
     (DEF nmg-restart-fn $g $h))
  (O (+ (exec (newminer g420 pair-bases) $a $b))
     (+ (exec (newminer g421 consume-left-slots)
       (, (nmg-left-slot $id $size $candidate $support))
       (O (- (nmg-left-slot $id $size $candidate $support)))))
     (+ (exec (newminer g422 grow-variants) $c $d))
     (+ (exec (newminer g424 unpack-variants) $e $f))
     (+ (exec (newminer g430 restart) $g $h))))

(DEF nmg-drop-seen-fn
  (, (nmg-candidate $id $candidate) (nmg-seen $id $candidate))
  (O (- (nmg-candidate $id $candidate))))

(DEF nmg-save-seen-fn
  (, (nmg-candidate $id $candidate))
  (O (+ (nmg-seen $id $candidate))))

(DEF generic-topdown-fn
  (, (DEF nmg-seed-fn $seed-p $seed-t)
     (DEF nmg-fact-seed-fn $fact-seed-p $fact-seed-t)
     (DEF nmg-normalize-fn $normalize-p $normalize-t)
     (DEF nmg-accept-clean-fn $accept-p $accept-t)
     (DEF nmg-fact-normalize-fn $fact-normalize-p $fact-normalize-t)
     (DEF nmg-fact-accept-clean-fn $fact-accept-p $fact-accept-t)
     (DEF nmg-count-fn $count-p $count-t)
     (DEF nmg-count-fact-fn $fact-count-p $fact-count-t)
     (DEF nmg-count-fact-query-fn $fact-query-p $fact-query-t)
     (DEF nmg-filter-fn $filter-p $filter-t)
     (DEF nmg-size-fn $size-p $size-t)
     (DEF nmg-canonicalize-fn $canonical-p $canonical-t)
     (DEF nmg-emit-fn $emit-p $emit-t)
     (DEF nmg-growth-workers-fn $grow-p $grow-t))
  (O
    (+ (exec (newminer g100 accept-generic-seed) $seed-p $seed-t))
    (+ (exec (newminer g101 accept-generic-fact-seed) $fact-seed-p $fact-seed-t))
    (+ (exec (newminer g102 schedule-growth-workers)
       (, (DEF nmg-drop-seen-fn $a $b) (DEF nmg-save-seen-fn $c $d))
       (O (+ (exec (newminer g110 drop-seen) $a $b))
          (+ (exec (newminer g120 save-seen) $c $d)))))
    (+ (exec (newminer g200 normalize-generic-candidate) $normalize-p $normalize-t))
    (+ (exec (newminer g220 accept-clean-generic-candidate) $accept-p $accept-t))
    (+ (exec (newminer g221 normalize-generic-fact-candidate) $fact-normalize-p $fact-normalize-t))
    (+ (exec (newminer g222 accept-clean-generic-fact-candidate) $fact-accept-p $fact-accept-t))
    (+ (exec (newminer g310 count-generic-candidate) $count-p $count-t))
    (+ (exec (newminer g311 count-generic-fact-candidate) $fact-count-p $fact-count-t))
    (+ (exec (newminer g312 count-restored-generic-fact-candidate) $fact-query-p $fact-query-t))
    (+ (exec (newminer g400 filter-generic-candidate) $filter-p $filter-t))
    (+ (exec (newminer g405 size-generic-candidate) $size-p $size-t))
    (+ (exec (newminer g407 canonicalize-generic-candidate) $canonical-p $canonical-t))
    (+ (exec (newminer g410 emit-generic-candidate) $emit-p $emit-t))
    (+ (exec (newminer g419 growth-workers) $grow-p $grow-t))))
