;;;; spec-evidence.lisp

(defpackage #:cl-skills/tests/support/spec-evidence
  (:use #:cl)
  (:export #:cl-spec-call #:cl-spec-required-check))

(in-package #:cl-skills/tests/support/spec-evidence)

(defun check-name (name)
  (etypecase name
    (string name)
    (symbol (format nil "~A:~A" (package-name (symbol-package name)) (symbol-name name)))))

(defun evidence-note (value)
  (if (symbolp value)
      (string-downcase (symbol-name value))
      (let ((*print-circle* t) (*print-level* 5) (*print-length* 20))
        (prin1-to-string value))))

(defun measured-trials (data)
  (let ((trials (getf data :trials))
        (rejected (getf data :rejected)))
    (when (and (typep trials '(integer 0))
               (or (eq (getf data :entity-kind) :property)
                   (and (typep rejected '(integer 0)) (<= rejected trials))))
      (if (eq (getf data :entity-kind) :function-spec)
          (- trials rejected)
          trials))))

(defun cl-spec-call (data)
  "Project a versioned cl-spec RESULT-DATA record to one catalog call."
  (let* ((kind (getf data :entity-kind))
         (case-report (getf data :case-report))
         (evidence (getf data :evidence))
         (raw-status (getf data :status))
         (counterexample (getf data :counterexample))
         (saved-counterexample
           (when counterexample
             (handler-case
                 (let ((*print-circle* t)) (write-to-string counterexample :readably t))
               (print-not-readable () nil))))
         (result
           (list :kind kind :name (check-name (getf data :name))
                 :outcome (cond ((not (eql (getf data :schema-version) 1)) :incomplete)
                                ((member raw-status '(:passed :failed)) raw-status)
                                (t :incomplete))
                 :original-status (evidence-note raw-status)
                 :reason (when (getf data :failure-reason)
                           (evidence-note (getf data :failure-reason)))
                 :requested-trials (getf data :budget)
                 :definition-digest (getf data :definition-digest)
                 :digest-complete (if (getf data :definition-digest-complete) 1 0)
                 :effective-trials (measured-trials data)
                 :cases (when (listp case-report)
                          (loop for row in (getf case-report :cases)
                                collect (list (evidence-note (getf row :name))
                                              (getf row :called))))
                 :seed (when (getf data :seed) (format nil "~D" (getf data :seed)))
                 :profile (when (getf data :profile)
                            (evidence-note (getf data :profile)))
                 :verification-gaps (mapcar #'evidence-note
                                            (append (getf evidence :gaps)
                                                    (getf evidence :unknowns)
                                                    (getf evidence :limitations)))
                 :counterexample saved-counterexample)))
    (list :tool "cl-spec"
          :tool-version (getf (getf data :provenance) :cl-spec-version "unknown")
          :execution-status (if (and (eql (getf data :schema-version) 1)
                                     (member raw-status '(:passed :failed)))
                                :completed
                                :incomplete)
          :selection (list (evidence-note kind) (getf result :name))
          :results (list result))))

(defun cl-spec-required-check (call &key (minimum-trials 1) required-cases)
  "Build a required check matching the identity of the single result in CALL."
  (let ((result (first (getf call :results))))
    (list :kind (getf result :kind) :name (getf result :name)
          :definition-digest (getf result :definition-digest)
          :minimum-trials minimum-trials
          :required-cases (or required-cases (mapcar #'first (getf result :cases))))))
