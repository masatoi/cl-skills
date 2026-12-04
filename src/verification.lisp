;;;; verification.lisp

(defpackage #:cl-skills/src/verification
  (:use #:cl)
  (:import-from #:cl-skills/src/registry
                #:find-skill #:skill-checks #:skill-implementation-revision
                #:store-history #:read-history)
  (:export #:record-verification #:list-verifications #:verification-status))

(in-package #:cl-skills/src/verification)

(defun check-result-reason (check result)
  (cond
    ((null result) :missing-result)
    ((and (not (eq (getf check :kind) :example))
          (not (and (stringp (getf check :definition-digest))
                    (equal (getf check :definition-digest) (getf result :definition-digest))
                    (eql 1 (getf result :digest-complete)))))
     :definition-mismatch)
    ((eq (getf result :outcome) :failed) :check-failed)
    ((not (eq (getf result :outcome) :passed)) :check-incomplete)
    ((and (not (eq (getf check :kind) :example))
          (not (and (integerp (getf result :effective-trials))
                    (>= (getf result :effective-trials) (getf check :minimum-trials 1)))))
     :insufficient-trials)
    ((some (lambda (name)
             (let ((count (second (assoc name (getf result :cases) :test #'equal))))
               (not (and (integerp count) (plusp count)))))
           (getf check :required-cases))
     :case-not-reached)))

(defun check-reason (check results)
  (let ((selected (remove-if-not (lambda (result)
                                   (and (eq (getf result :kind) (getf check :kind))
                                        (equal (getf result :name) (getf check :name))))
                                 results)))
    (if selected
        (let ((reasons (mapcar (lambda (result) (check-result-reason check result))
                               selected)))
          (or (find :check-failed reasons)
              (when (every #'identity reasons) (first reasons))))
        :missing-result)))

(defun identifiable-call-p (call)
  (let ((selection (getf call :selection)))
    (and (stringp (getf call :tool))
         (plusp (length (getf call :tool)))
         (stringp (getf call :tool-version))
         (plusp (length (getf call :tool-version)))
         (consp selection)
         (every #'stringp selection))))

(defun report-reasons (checks report)
  (let ((results nil)
        (reasons nil))
    (dolist (call (getf report :calls))
      (let* ((selection (getf call :selection))
             (execution-status (getf call :execution-status))
             (completed-p (eq execution-status :completed)))
        (cond ((not (identifiable-call-p call))
               (push (list :reason :call-metadata-missing :selection selection) reasons))
              (t
               (unless completed-p
                 (push (list :reason :run-interrupted :selection selection) reasons))
               (dolist (result (getf call :results))
                 (cond ((not (member (getf result :name) selection :test #'equal))
                        (unless (eq (getf result :outcome) :not-run)
                          (push (list :reason :selection-mismatch :selection selection
                                      :name (getf result :name))
                                reasons)))
                       ((or completed-p
                            (and (member execution-status '(:interrupted :incomplete :failed))
                                 (eq (getf result :outcome) :failed)))
                        (push result results))))))))
    (dolist (check checks)
      (let ((reason (check-reason check results)))
        (when reason
          (push (list :reason reason :kind (getf check :kind)
                      :name (getf check :name))
                reasons))))
    (nreverse reasons)))

(defun record-verification (catalog-directory id revision report)
  "Save the outcomes of one verification run for a registered skill revision."
  (let ((skill (find-skill catalog-directory id revision))
        (saved (copy-list report)))
    (unless (and skill (equal (skill-implementation-revision skill)
                              (getf report :implementation-revision)))
      (error "Verification implementation does not match skill ~S revision ~S." id revision))
    (check-type (getf report :environment-id) string)
    (setf (getf saved :reasons) (report-reasons (skill-checks skill) report))
    (store-history catalog-directory :verification id revision :run-id saved)))

(defun list-verifications (catalog-directory id revision)
  "Read verification runs for the exact skill revision, oldest first."
  (read-history catalog-directory :verification id revision))

(defun verification-status (catalog-directory id revision environment-id)
  "Classify the latest matching run for the exact revision and environment."
  (let* ((skill (find-skill catalog-directory id revision))
         (reports (list-verifications catalog-directory id revision))
         (report (find environment-id reports :from-end t :key (lambda (entry)
                                                                  (getf entry :environment-id))
                       :test #'equal))
         (checks (and skill (skill-checks skill))))
    (cond ((or (null checks) (null reports)) :unverified)
          ((null report) :stale)
          (t (let ((reasons (report-reasons checks report)))
               (cond ((find :check-failed reasons :key (lambda (entry) (getf entry :reason)))
                      :failed)
                     (reasons :incomplete)
                     (t :verified)))))))
