;;;; affected-jobs.lisp

(defpackage #:cl-skills/tests/examples/affected-jobs
  (:use #:cl)
  (:import-from #:rove #:deftest #:ok)
  (:import-from #:cl-skills/tests/support/catalog #:with-catalog))

(in-package #:cl-skills/tests/examples/affected-jobs)

(deftest adapts-and-registers-job-workflow
  (asdf:load-system "cl-skills/src/examples/affected-jobs")
  (with-catalog (directory)
    (let ((jobs (make-hash-table :test #'equal))
          (skill (cl-skills:make-skill
                  :id "affected-jobs" :revision "1" :purpose "ジョブの影響"
                  :system "cl-skills/src/examples/affected-jobs"
                  :package "CL-SKILLS/SRC/EXAMPLES/AFFECTED-JOBS" :symbol "AFFECTED-JOBS")))
      (setf (gethash "index" jobs) '("fetch")
            (gethash "notify" jobs) '("index" "fetch"))
      (cl-skills:register-skill directory skill)
      (let* ((hit (first (cl-skills:search-skills directory '("ジョブ"))))
             (function (cl-skills:resolve-skill-function hit)))
        (ok (equal (funcall function jobs "fetch") '("index" "notify")))))))
