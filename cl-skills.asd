(asdf:defsystem "cl-skills"
  :class :package-inferred-system
  :description "Reusable Common Lisp procedures for AI agents"
  :version "0.1.0"
  :depends-on ("cl-skills/main")
  :in-order-to ((test-op (test-op "cl-skills/tests"))))

(asdf:defsystem "cl-skills/tests"
  :description "Rove tests for cl-skills"
  :depends-on ("cl-skills" "rove")
  :components ((:module "tests"
                :components ((:file "main"))))
  :perform (test-op (operation system)
             (declare (ignore operation))
             (unless (uiop:symbol-call :rove :run system)
               (error "The cl-skills test suite failed."))))
