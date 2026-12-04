;;;; catalog.lisp

(defpackage #:cl-skills/tests/support/catalog
  (:use #:cl)
  (:export #:with-catalog #:sample-skill))

(in-package #:cl-skills/tests/support/catalog)

(defmacro with-catalog ((directory) &body body)
  `(let ((,directory (merge-pathnames
                      (format nil "cl-skills-~36r-~36r/" (get-universal-time)
                              (random (expt 36 10)))
                      (uiop:temporary-directory))))
     (ensure-directories-exist (merge-pathnames "catalog.dat" ,directory))
     (unwind-protect (progn ,@body)
       (uiop:delete-directory-tree ,directory :validate t :if-does-not-exist :ignore))))

(defun sample-skill (&rest args)
  (apply #'uiop:symbol-call :cl-skills :make-skill
         (append args
                 '(:id "hash-keys" :revision "1" :purpose "ハッシュ表のキーの一覧"
                   :keywords ("ハッシュ表" "一覧") :inputs ("ハッシュ表") :output "キー"
                   :preconditions ("表であること") :boundary-behavior "空なら空のリスト"
                   :side-effects "なし"
                   :examples ((:name "one" :input "alpha → 7" :output "alpha"))
                   :origin "Quicklisp Alexandria" :implementation-revision "alexandria-1"
                   :system "alexandria" :package "ALEXANDRIA" :symbol "HASH-TABLE-KEYS"))))
