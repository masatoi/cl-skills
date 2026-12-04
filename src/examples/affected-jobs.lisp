;;;; affected-jobs.lisp

(defpackage #:cl-skills/src/examples/affected-jobs
  (:use #:cl)
  (:import-from #:alexandria #:hash-table-keys)
  (:import-from #:cl-skills/src/examples/affected-nodes #:affected-nodes)
  (:export #:affected-jobs))

(in-package #:cl-skills/src/examples/affected-jobs)

(defun affected-jobs (job-table changed)
  "Return affected jobs from JOB-TABLE, which maps job names to prerequisite names."
  (affected-nodes (loop for job in (hash-table-keys job-table)
                        append (loop for prerequisite in (gethash job job-table)
                                     collect (list job prerequisite)))
                  changed))
