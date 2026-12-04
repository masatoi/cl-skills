;;;; search.lisp

(defpackage #:cl-skills/tests/search
  (:use #:cl)
  (:import-from #:rove #:deftest #:ok)
  (:import-from #:cl-skills/tests/support/catalog #:with-catalog #:sample-skill))

(in-package #:cl-skills/tests/search)

(deftest search-by-purpose
  (with-catalog (directory)
    (cl-skills:register-skill
     directory (sample-skill :id "hash-values" :purpose "ハッシュ表の値の一覧"
                             :output "値"
                             :examples '((:name "one" :input "alpha → 7" :output "7"))))
    (cl-skills:register-skill directory (sample-skill))
    (let ((hits (uiop:symbol-call :cl-skills :search-skills directory '("ハッシュ表" "一覧"))))
      (ok (equal (mapcar #'cl-skills:skill-id hits) '("hash-keys" "hash-values")))
      (ok (equal (mapcar #'cl-skills:skill-output hits) '("キー" "値")))
      (ok (equal (mapcar (lambda (hit) (getf (first (cl-skills:skill-examples hit)) :output))
                         hits)
                 '("alpha" "7"))))
    (ok (null (uiop:symbol-call :cl-skills :search-skills directory '("  " ""))))
    (ok (null (uiop:symbol-call :cl-skills :search-skills directory '("該当なし"))))))
