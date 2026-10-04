;; Generic top-down generator bridge.
;;
;; `run-newminer-generic ID` always starts at one root variable.  It delegates
;; only atom specialization (including nested structural positions) to the
;; reusable fact-specialization component; Newminer owns subsequent candidate
;; intake, normalization, support counting, and conjunction growth.
;;
;; Data contract: `(FACT atom)` is the enumerable source database.  Keeping
;; facts wrapped prevents executable miner state from becoming a candidate.

!(import! &self ../../Pattern-miner-mm2/src/freq/components/candidate-patterns)
!(import! &self ../../Pattern-miner-mm2/src/freq/components/iterative-miner)

(DEF nmg-start-fn
  (, (run-newminer-generic $id)
     (DEF frequent-miner-fn $freq-p $freq-t)
     (DEF nmg-intake-base-fn $intake-p $intake-t)
     (DEF nmg-materialize-facts-fn $facts-p $facts-t))
  (O
    (- (run-newminer-generic $id))
    ;; A fresh root variable is intentionally not a user parameter: all
    ;; generic mining begins at this top element and specializes downward.
    (+ (run-frequent-miner (NMG-ROOT $id) $root))
    (+ (nmg-generic-run $id))
    (+ (exec (newminer g005 materialize-generic-facts) $facts-p $facts-t))
    (+ (exec (newminer g010 specialize-root) $freq-p $freq-t))
    (+ (exec (newminer g011 root-recursion-workers)
      (, (DEF nmg-root-intake-fn $a $b)
         (DEF nmg-root-restore-fn $c $d)
         (DEF nmg-root-recurse-fn $e $f))
      (O (+ (exec (newminer g012 root-intake) $a $b))
         (+ (exec (newminer g013 root-restore) $c $d))
         (+ (exec (newminer g014 root-recurse) $e $f)))))
    (+ (exec (newminer g020 intake-generic-bases) $intake-p $intake-t))))

;; The depth walker expects an expression parent. Discover its structure from
;; the root variable first, then recursively specialize that expression.
(DEF nmg-root-intake-fn
  (, (candidate-pattern (NMG-ROOT $id) $candidate $support))
  (O (- (candidate-pattern (NMG-ROOT $id) $candidate $support))
     (pure (nmg-root-clean $id $clean) $clean
       (normalize_indexed_conjunction (' ($candidate))))))

(DEF nmg-root-restore-fn
  (, (nmg-root-clean $id ($candidate)))
  (O (- (nmg-root-clean $id ($candidate)))
     (pure (nmg-root-query $id $query) $query
       (indices_to_vars (' $candidate)))))

(DEF nmg-root-recurse-fn
  (, (nmg-root-query $id $query)
     (DEF iterative-miner-fn $p $t))
  (O (- (nmg-root-query $id $query))
     (+ (run-iterative-miner (NMG $id) $query))
     (+ (exec (freq f000 recursive-specialization) $p $t))))

;; The specialization component intentionally reads FACT wrappers.  Generic
;; conjunction support uses the existing fast raw-atom query path, so expose a
;; transient raw view of the same data before any candidate is counted.
(DEF nmg-materialize-facts-fn
  (, (nmg-generic-run $id) (FACT $fact))
  (O (+ $fact)))

;; Candidate patterns supplied by recursive specialization are indexed and
;; support-gated.  Feed each one through generic normalization/counting so the
;; normalizer remains the sole acceptance authority.
(DEF nmg-intake-base-fn
  (, (nmg-generic-run $run-id)
     ;; Match the run explicitly; candidates from other runs are not inputs.
     (iterative-candidate-pattern (NMG $run-id) $parent $candidate $support))
  (O
    (+ (newminer-generic-seed (NMG $run-id) ($candidate)))))

(DEF generic-generator-fn
  (, (DEF nmg-start-fn $start-p $start-t))
  (O (+ (exec (newminer g001 generic-root-start) $start-p $start-t))))
