(INPUT MIN-SUPPORT 2)
(INPUT MAX-SIZE 2)

;; Two unrelated heads share the first nested position below the root.  The
;; generic level-2 path must discover this without any Inheritance-specific
;; topology and count the joined conjunction exactly.
(FACT (Likes alice tea))
(FACT (Likes bob tea))
(FACT (Owns alice cup))
(FACT (Owns bob cup))

(run-newminer-generic pairs)

(exec (newminer test-generic-pair-native)
  (,)
  (O (pure (native-joined $joined) $joined
       (join_indexed_conjunctions
         (' ((Likes (var (0 1)) (var (0 2)))))
         (' ((Owns (var (0 1)) (var (0 2)))))))))

(exec (newminer test-generic-pairs)
  (, (run-newminer-generic pairs)
     (DEF generic-generator-fn $generator-p $generator-t)
     (DEF generic-topdown-fn $topdown-p $topdown-t))
  (O (+ (exec (newminer test-generic-pairs-run) $generator-p $generator-t))
     (+ (exec (newminer test-generic-pairs-count) $topdown-p $topdown-t))))
