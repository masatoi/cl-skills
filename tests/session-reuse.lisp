;;;; session-reuse.lisp

(defpackage #:cl-skills/tests/session-reuse
  (:use #:cl)
  (:import-from #:rove #:deftest #:ok)
  (:import-from #:cl-skills/tests/support/catalog #:with-catalog #:sample-skill)
  (:import-from #:cl-skills/tests/support/demo-loader #:run-demo-script #:make-demo-lock))

(in-package #:cl-skills/tests/session-reuse)

(deftest usage-keeps-skill-revision-intact
  (with-catalog (directory)
    (let* ((checks '((:kind :example :name "one")))
           (original (sample-skill :checks checks))
           (accepted '(:usage-id "job" :terms ("影響") :decision :selected
                       :entry-point "AFFECTED-NODES" :adaptation "ジョブ表を辺に変換"))
           (rejected '(:usage-id "upstream" :terms ("依存先") :decision :rejected
                       :reason "影響先の向きとは逆")))
      (cl-skills:register-skill directory original)
      (cl-skills:record-verification
       directory "hash-keys" "1"
       '(:run-id "example" :implementation-revision "alexandria-1" :environment-id "E1"
         :calls ((:tool "rove" :tool-version "test" :execution-status :completed
                  :selection ("one") :results ((:kind :example :name "one" :outcome :passed))))))
      (dolist (event (list accepted rejected
                           '(:decision :selected :entry-point "AFFECTED-NODES"
                             :usage-id "job" :adaptation "ジョブ表を辺に変換" :terms ("影響"))))
        (uiop:symbol-call :cl-skills :record-skill-use directory "hash-keys" "1" event))
      (ok (equal (uiop:symbol-call :cl-skills :list-skill-uses directory "hash-keys" "1")
                 (list accepted rejected)))
      (let ((saved (cl-skills:find-skill directory "hash-keys" "1")))
        (ok (equal (cl-skills:skill-examples saved) (cl-skills:skill-examples original)))
        (ok (equal (cl-skills:skill-checks saved) checks)))
      (ok (eq :verified (cl-skills:verification-status directory "hash-keys" "1" "E1")))
      (cl-skills:register-skill directory (sample-skill :revision "2" :inputs '("ジョブ表")))
      (ok (eq :unverified (cl-skills:verification-status directory "hash-keys" "2" "E1"))))))

(deftest fresh-session-reuses-unknown-asdf-input
  (with-catalog (directory)
    (let* ((system "cl-skills/src/examples/affected-nodes")
           (lock (make-demo-lock (list (list system "fixture"))))
           (fixture (asdf:system-relative-pathname "cl-skills"
                                                  "tests/examples/fixtures/held-out-demo.asd"))
           (skill (cl-skills:make-skill
                   :id "affected-nodes" :revision "1" :purpose "依存関係の影響"
                   :system system :package "CL-SKILLS/SRC/EXAMPLES/AFFECTED-NODES"
                   :symbol "AFFECTED-NODES" :implementation-revision "fixture"
                   :examples '((:name "registered-graph" :input "api depends on core"
                                :output "api"))
                   :checks '((:kind :example :name "registered-graph")))))
      (cl-skills:register-skill directory skill)
      (run-demo-script
       directory
       (list
        '(defpackage #:cl-skills/tests/session-reuse (:use #:cl))
        `(let ((skill (cl-skills:find-skill ,directory "affected-nodes" "1")))
           (multiple-value-bind (function revision environment)
               (cl-skills/tests/support/demo-loader:load-demo-skill skill ',lock)
             (assert (equal (funcall function '(("api" "core")) "core") '("api")))
             (cl-skills:record-verification
              ,directory "affected-nodes" "1"
              (list :run-id "example" :implementation-revision revision
                    :environment-id environment
                    :calls '((:tool "sbcl" :tool-version "test" :execution-status :completed
                              :selection ("registered-graph")
                              :results ((:kind :example :name "registered-graph"
                                         :outcome :passed))))))
             (write :recorded)))))
      (ok (equal (run-demo-script
                  directory
                  (list
                   '(defpackage #:cl-skills/tests/session-reuse (:use #:cl))
                   `(let* ((skill (first (cl-skills:search-skills
                                          ,directory '("影響" "依存関係"))))
                           (systems '("held-out-demo/db" "held-out-demo/cache"
                                      "held-out-demo/site" "held-out-demo/admin")))
                      (multiple-value-bind (function revision environment)
                          (cl-skills/tests/support/demo-loader:load-demo-skill skill ',lock)
                        (declare (ignore revision))
                        (assert (eq (cl-skills:verification-status
                                     ,directory "affected-nodes" "1" environment)
                                    :verified))
                        (asdf:load-asd ,fixture)
                        (write
                         (list
                          (funcall function
                                   (uiop:symbol-call :cl-skills/src/examples/affected-nodes
                                                     :asdf-dependency-edges systems)
                                   "held-out-demo/db")
                          (asdf:system-depends-on (asdf:find-system "held-out-demo/site"))))))))
                 '(("held-out-demo/admin" "held-out-demo/cache" "held-out-demo/site")
                   ("held-out-demo/cache")))))))
