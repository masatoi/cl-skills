(defpackage #:cl-skills/tests/main
  (:use #:cl)
  (:import-from #:rove #:deftest #:ok))
(in-package :cl-skills/tests/main)

;; NOTE: To run this test file, execute `(asdf:test-system :cl-skills)' in your Lisp.

(deftest public-package-is-available
  (let ((package (find-package "CL-SKILLS")))
    (ok (and package (eq package (find-package "CL-SKILLS/MAIN")))
        "The public nickname resolves to the package loaded by ASDF.")))
