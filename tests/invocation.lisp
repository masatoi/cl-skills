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
