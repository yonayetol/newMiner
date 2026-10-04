;; Evaluation errors must be visible at RUST_LOG=error, without trace enabled.
(exec (newminer test-error) (,)
  (O (pure (invalid-result $out) $out
       (connected_indexed_extensions (' ())))))
