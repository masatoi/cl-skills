;;;; invocation.lisp

(defpackage #:cl-skills/src/invocation
  (:use #:cl)
  (:import-from #:asdf #:component-loaded-p)
  (:import-from #:cl-skills/src/registry #:skill-system #:skill-package #:skill-symbol)
  (:export #:resolve-skill-function #:skill-entry-point-unavailable #:entry-point-reason))

(in-package #:cl-skills/src/invocation)

(define-condition skill-entry-point-unavailable (error)
  ((skill :initarg :skill :reader unavailable-skill)
   (reason :initarg :reason :reader entry-point-reason))
  (:documentation "The registered entry point cannot be called in this Lisp image.")
  (:report (lambda (condition stream)
             (let ((skill (unavailable-skill condition)))
               (format stream "Cannot resolve ~A:~A from ~A (~A)."
                       (skill-package skill) (skill-symbol skill) (skill-system skill)
                       (entry-point-reason condition))))))

(defun resolve-skill-function (skill)
  "Resolve SKILL's external function in its already loaded ASDF system."
  (flet ((unavailable (reason)
           (error 'skill-entry-point-unavailable :skill skill :reason reason)))
    (unless (component-loaded-p (skill-system skill))
      (unavailable :system-not-loaded))
    (let ((package (find-package (skill-package skill))))
      (unless package (unavailable :package-not-found))
      (multiple-value-bind (symbol visibility) (find-symbol (skill-symbol skill) package)
        (unless (eq visibility :external)
          (unavailable :not-external))
        (unless (and (fboundp symbol) (not (macro-function symbol))
                     (not (special-operator-p symbol)))
          (unavailable :not-callable))
        (fdefinition symbol)))))
