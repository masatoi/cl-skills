;;;; invocation.lisp

(defpackage #:cl-skills/tests/invocation
  (:use #:cl)
  (:import-from #:rove #:deftest #:ok)
  (:import-from #:cl-skills/tests/support/catalog #:sample-skill #:with-catalog))

(in-package #:cl-skills/tests/invocation)

(deftest resolve-public-function
  (let* ((table (make-hash-table :test #'equal))
         (function (uiop:symbol-call :cl-skills :resolve-skill-function (sample-skill))))
    (setf (gethash "alpha" table) 7)
    (ok (equal (funcall function table) '("alpha"))))
  (loop for (package symbol reason) in
        '(("ALEXANDRIA" "ABSENT" :not-external)
          ("COMMON-LISP" "WHEN" :not-callable)
          ("COMMON-LISP" "IF" :not-callable))
        do (ok (eql (handler-case
                        (progn
                          (uiop:symbol-call :cl-skills :resolve-skill-function
                                            (sample-skill :package package :symbol symbol))
                          nil)
                      (error (condition)
                        (uiop:symbol-call :cl-skills :entry-point-reason condition)))
                    reason))))

(defun write-shadowed-system (directory)
  (let ((system (merge-pathnames "cl-skills-shadow-test.asd" directory)))
    (ensure-directories-exist system)
    (with-open-file (stream system :direction :output)
      (write-line "(asdf:defsystem \"cl-skills-shadow-test\" :version \"1\"
  :components ((:file \"entry\")))" stream))
    (with-open-file (stream (merge-pathnames "entry.lisp" directory) :direction :output)
      (write-line "(defpackage :cl-skills-shadow-test (:use :cl) (:export :invoke))
(in-package :cl-skills-shadow-test)
(defun invoke (marker)
  (with-open-file (stream marker :direction :output)
    (write-line \"called\" stream))
  :called)" stream))
    system))

(deftest demo-loader-rejects-shadowed-system
  (with-catalog (directory)
    (let* ((correct (merge-pathnames "right/" directory))
           (wrong (merge-pathnames "wrong/" directory))
           (marker (merge-pathnames "called" directory))
           (expected (write-shadowed-system correct))
           (unexpected (write-shadowed-system wrong)))
      (ok (equal '(:called t)
                 (uiop:symbol-call :cl-skills/tests/support/demo-loader :run-shadow-demo
                                   expected unexpected marker nil)))
      (delete-file marker)
      (let ((failure (uiop:symbol-call :cl-skills/tests/support/demo-loader :run-shadow-demo
                                       expected unexpected marker t)))
        (ok (eql :rejected (first failure)))
        (ok (equal (namestring (truename expected)) (second failure)))
        (ok (equal (namestring (truename unexpected)) (third failure))))
      (ok (not (probe-file marker))))))

(deftest demo-loader-requires-locked-dependencies
  (with-catalog (directory)
    (write-shadowed-system directory)
    (with-open-file (stream (merge-pathnames "cl-skills-lock-consumer.asd" directory)
                            :direction :output)
      (write-line "(asdf:defsystem \"cl-skills-lock-consumer\"
  :depends-on (\"cl-skills-shadow-test\"))" stream))
    (ok (equal
         '(:rejected "cl-skills-shadow-test")
         (cl-skills/tests/support/demo-loader:run-demo-script
          directory
          (list
           `(asdf:initialize-source-registry
             '(:source-registry (:directory ,directory) :inherit-configuration))
           `(write
             (handler-case
                 (cl-skills/tests/support/demo-loader:load-demo-skill
                  (cl-skills:make-skill :system "cl-skills-lock-consumer"
                                        :package "CL-SKILLS-SHADOW-TEST" :symbol "INVOKE"
                                        :implementation-revision "fixture")
                  (cl-skills/tests/support/demo-loader:make-demo-lock
                   '(("cl-skills-lock-consumer" "fixture"))))
               (cl-skills/tests/support/demo-loader::unexpected-demo-source (error)
                 (list :rejected
                       (cl-skills/tests/support/demo-loader::expected-source error)))))))))))

(deftest demo-loader-requires-locked-load-plan-dependencies
  (with-catalog (directory)
    (write-shadowed-system directory)
    (with-open-file (stream (merge-pathnames "cl-skills-plan-consumer.asd" directory)
                            :direction :output)
      (write-line "(asdf:defsystem \"cl-skills-plan-consumer\"
  :in-order-to ((asdf:load-op (asdf:load-op \"cl-skills-shadow-test\"))))" stream))
    (flet ((attempt (systems)
             (cl-skills/tests/support/demo-loader:run-demo-script
              directory
              (list
               `(asdf:initialize-source-registry
                 '(:source-registry (:directory ,directory) :inherit-configuration))
               `(write
                 (handler-case
                     (progn
                       (cl-skills/tests/support/demo-loader:load-demo-skill
                        (cl-skills:make-skill :system "cl-skills-plan-consumer"
                                              :package "CL-SKILLS-SHADOW-TEST" :symbol "INVOKE"
                                              :implementation-revision "fixture")
                        (cl-skills/tests/support/demo-loader:make-demo-lock ',systems))
                       :loaded)
                   (cl-skills/tests/support/demo-loader::unexpected-demo-source (error)
                     (list :rejected
                           (cl-skills/tests/support/demo-loader::expected-source error)
                           (asdf:component-loaded-p "cl-skills-shadow-test")))))))))
      (ok (equal (attempt '(("cl-skills-plan-consumer" "fixture")))
                 '(:rejected "cl-skills-shadow-test" nil)))
      (ok (eq :loaded (attempt '(("cl-skills-plan-consumer" "fixture")
                                 ("cl-skills-shadow-test" "fixture"))))))))

(deftest demo-environment-id-survives-lock-readback
  (let* ((identifier (uiop:symbol-call :cl-skills/tests/support/demo-loader :make-demo-lock
                                       '(("alexandria" "fixture"))))
         (read-back (with-standard-io-syntax
                      (let ((*read-eval* nil))
                        (read-from-string (write-to-string identifier :readably nil)))))
         (skill (sample-skill :implementation-revision "fixture")))
    (ok (equal identifier read-back))
    (ok (equal (nth-value 2 (cl-skills/tests/support/demo-loader:load-demo-skill skill identifier))
               (nth-value 2 (cl-skills/tests/support/demo-loader:load-demo-skill skill read-back))))))
