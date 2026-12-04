(asdf:defsystem "cl-skills"
  :class :package-inferred-system
  :description "Reusable Common Lisp procedures for AI agents"
  :version "0.1.0"
  :license "MIT"
  :depends-on ("cl-skills/main")
  :in-order-to ((test-op (test-op "cl-skills/tests"))))

(asdf:defsystem "cl-skills/example-specs"
  :description "Executable contracts for the cl-skills demonstration"
  :depends-on ("cl-skills/src/examples/affected-nodes" "cl-spec/check-it")
  :components ((:file "specs/affected-nodes")))

(asdf:defsystem "cl-skills/tests"
  :description "Rove tests for cl-skills"
  :depends-on ("cl-skills" "rove" "alexandria" "cl-skills/src/examples/affected-nodes" "cl-skills/src/examples/affected-jobs")
  :components ((:module "tests"
                :serial t
                :components ((:file "main")
                             (:file "support/catalog")
                             (:file "support/demo-loader")
                             (:file "support/spec-evidence")
                             (:file "registry")
                             (:file "search")
                             (:file "invocation")
                             (:file "fixtures/cl-spec-results")
                             (:file "verification")
                             (:file "examples/affected-nodes")
                             (:file "examples/affected-jobs")
                             (:file "session-reuse"))))
  :perform (test-op (operation system)
             (declare (ignore operation))
             (unless (uiop:symbol-call :rove :run system)
               (error "The cl-skills test suite failed."))))
