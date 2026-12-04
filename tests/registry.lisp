;;;; registry.lisp

(defpackage #:cl-skills/tests/registry
  (:use #:cl)
  (:import-from #:rove #:deftest #:ok #:signals)
  (:import-from #:cl-skills/tests/support/catalog #:with-catalog #:sample-skill))

(in-package #:cl-skills/tests/registry)

(deftest registry-round-trip-and-retry
  (with-catalog (directory)
    (let ((skill (sample-skill :purpose (format nil "キー~%の一覧"))))
      (uiop:symbol-call :cl-skills :register-skill directory skill)
      (uiop:symbol-call :cl-skills :register-skill directory skill)
      (ok (= 1 (length (directory (merge-pathnames "catalog-*.dat" directory)))))
      (let ((saved (uiop:symbol-call :cl-skills :find-skill directory "hash-keys" "1")))
        (dolist (reader '(:skill-purpose :skill-preconditions :skill-examples
                          :skill-implementation-revision :skill-package :skill-symbol))
          (ok (equal (uiop:symbol-call :cl-skills reader saved)
                     (uiop:symbol-call :cl-skills reader skill)))))
      (ok (signals (uiop:symbol-call :cl-skills :register-skill directory
                                    (sample-skill :purpose "異なる用途"))
                   'cl-skills:skill-revision-conflict))
      (uiop:symbol-call :cl-skills :register-skill directory (sample-skill :revision "2"))
      (ok (uiop:symbol-call :cl-skills :find-skill directory "hash-keys" "1"))
      (ok (uiop:symbol-call :cl-skills :find-skill directory "hash-keys" "2")))))

(deftest registry-recovers-after-interrupted-save
  (with-catalog (directory)
    (uiop:symbol-call :cl-skills :register-skill directory (sample-skill))
    (with-open-file (stream (merge-pathnames "catalog-2.pending" directory)
                            :direction :output :element-type '(unsigned-byte 8))
      (loop for char across (format nil "CL-SKILLS~%I1~%L1~%S30~%")
            do (write-byte (char-code char) stream))
      (write-byte #xe9 stream))
    (ok (uiop:symbol-call :cl-skills :find-skill directory "hash-keys" "1"))
    (ok (null (uiop:symbol-call :cl-skills :find-skill directory "hash-keys" "2")))
    (uiop:symbol-call :cl-skills :register-skill directory (sample-skill :revision "2"))
    (ok (probe-file (merge-pathnames "catalog-3.dat" directory)))
    (ok (uiop:symbol-call :cl-skills :find-skill directory "hash-keys" "2"))))

(deftest registry-reports-malformed-completed-generation
  (with-catalog (directory)
    (cl-skills:register-skill directory (sample-skill))
    (with-open-file (stream (merge-pathnames "catalog-2.dat" directory) :direction :output)
      (format stream "CL-SKILLS~%I1~%L1~%S300~%abcCOMPLETE~%"))
    (ok (signals (cl-skills:find-skill directory "hash-keys" "1")
                 'cl-skills:catalog-format-error))))

(deftest registry-rejects-invalid-skill-fields
  (with-catalog (directory)
    (ok (signals (cl-skills:register-skill directory (sample-skill :keywords '(17)))
                 'type-error))
    (ok (signals (cl-skills:register-skill
                  directory
                  (sample-skill :checks '((:kind :property :name "p" :minimum-trials -1))))
                 'type-error))
    (ok (not (cl-skills:find-skill directory "hash-keys" "1")))))
