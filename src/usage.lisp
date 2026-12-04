;;;; usage.lisp

(defpackage #:cl-skills/src/usage
  (:use #:cl)
  (:import-from #:cl-skills/src/registry #:store-history #:read-history)
  (:export #:record-skill-use #:list-skill-uses))

(in-package #:cl-skills/src/usage)

(defun record-skill-use (catalog-directory id revision usage)
  "Save a selection or rejection, and any actual invocation or adaptation."
  (check-type (getf usage :usage-id) string)
  (check-type (getf usage :decision) (member :selected :rejected))
  (store-history catalog-directory :usage id revision :usage-id usage))

(defun list-skill-uses (catalog-directory id revision)
  "Read the skill revision's usage history, oldest first."
  (read-history catalog-directory :usage id revision))
