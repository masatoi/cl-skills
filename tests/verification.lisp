;;;; verification.lisp

(defpackage #:cl-skills/tests/verification
  (:use #:cl)
  (:import-from #:rove #:deftest #:ok)
  (:import-from #:cl-skills/tests/support/catalog #:with-catalog #:sample-skill))

(in-package #:cl-skills/tests/verification)

(defparameter *required-checks*
  '((:kind :function-spec :name "target" :definition-digest "contract"
     :minimum-trials 1 :required-cases ("normal"))
    (:kind :property :name "property" :definition-digest "property"
     :minimum-trials 1)))

(defun contract-result (&rest fields)
  (append fields '(:kind :function-spec :name "target" :outcome :passed
                   :definition-digest "contract" :digest-complete 1 :effective-trials 2
                   :cases (("normal" 2)))))

(defun property-result ()
  '(:kind :property :name "property" :outcome :passed
    :definition-digest "property" :digest-complete 1 :effective-trials 2))

(defun report (id &rest calls)
  (list :run-id id :implementation-revision "alexandria-1" :environment-id "E1" :calls calls))

(defun check-call (result)
  (list :tool "cl-spec" :tool-version "fixture" :execution-status :completed
        :selection (list (getf result :name)) :results (list result)))

(defun record-report (directory report)
  (uiop:symbol-call :cl-skills :record-verification directory "hash-keys" "1" report))

(defun status (directory &optional (environment "E1") (revision "1"))
  (uiop:symbol-call :cl-skills :verification-status directory "hash-keys" revision environment))

(deftest verification-follows-version-and-environment
  (with-catalog (directory)
    (cl-skills:register-skill directory (sample-skill :checks *required-checks*))
    (record-report directory (report "R1" (check-call (contract-result))))
    (record-report directory (report "R2" (check-call (property-result))))
    (ok (eql :incomplete (status directory)))
    (record-report directory (report "R3" (check-call (contract-result))
                                         (check-call (property-result))))
    (ok (eql :verified (status directory)))
    (ok (eql :stale (status directory "E2")))
    (cl-skills:register-skill directory (sample-skill :revision "2" :checks *required-checks*))
    (ok (eql :unverified (status directory "E1" "2")))
    (ok (= 3 (length (uiop:symbol-call :cl-skills :list-verifications
                                      directory "hash-keys" "1"))))))

(deftest verification-keeps-failure-and-gaps
  (with-catalog (directory)
    (cl-skills:register-skill directory (sample-skill :checks *required-checks*))
    (loop for fields in '((:outcome :failed :counterexample nil)
                          (:outcome :interrupted) (:effective-trials nil)
                          (:definition-digest nil) (:definition-digest "different")
                          (:cases (("normal" 0))))
          for i from 0
          do (record-report directory (report (format nil "run-~D" i)
                                              (check-call (contract-result-copy fields))
                                              (check-call (property-result))))
             (ok (eql (if (zerop i) :failed :incomplete) (status directory))))
    (let ((reports (uiop:symbol-call :cl-skills :list-verifications directory "hash-keys" "1")))
      (ok (every (lambda (report) (getf report :reasons)) reports)))))

(defun contract-result-copy (fields)
  (let ((result (copy-list (contract-result))))
    (loop for (key value) on fields by #'cddr do (setf (getf result key) value))
    result))

(deftest verification-round-trips-cl-spec-results
  (let* ((contract (symbol-value (find-symbol "*CONTRACT-RESULT*"
                                             :cl-skills/tests/fixtures/cl-spec-results)))
         (property (symbol-value (find-symbol "*PROPERTY-RESULT*"
                                             :cl-skills/tests/fixtures/cl-spec-results)))
         (calls (mapcar (lambda (data)
                          (uiop:symbol-call :cl-skills/tests/support/spec-evidence
                                            :cl-spec-call data))
                        (list contract property)))
         (checks (mapcar (lambda (call)
                           (uiop:symbol-call :cl-skills/tests/support/spec-evidence
                                             :cl-spec-required-check call))
                         calls)))
    (with-catalog (directory)
      (cl-skills:register-skill directory (sample-skill :checks checks))
      (record-report directory (apply #'report "actual-cl-spec" calls))
      (ok (eql :verified (status directory)))
      (let* ((saved (first (uiop:symbol-call :cl-skills :list-verifications
                                            directory "hash-keys" "1")))
             (results (mapcar (lambda (call) (first (getf call :results)))
                              (getf saved :calls))))
        (ok (equal (mapcar (lambda (result) (getf result :effective-trials)) results)
                   '(100 100)))
        (ok (equal (getf (first results) :cases)
                   '(("acyclic" 42) ("cyclic" 31) ("isolated" 27))))
        (ok (member "target-revision-unknown"
                    (getf (second results) :verification-gaps) :test #'string=))))))

(deftest upgrade-keeps-registered-skills
  (with-catalog (directory)
    (let ((original (sample-skill :checks '((:kind :example :name "one")))))
      (cl-skills:register-skill directory original)
      (ok (probe-file (merge-pathnames "catalog-1.dat" directory)))
      (record-report directory
                     (report "first-check" (check-call '(:kind :example :name "one"
                                                         :outcome :passed))))
      (ok (eql :verified (status directory)))
      (ok (equal (cl-skills:skill-examples original)
                 (cl-skills:skill-examples
                  (cl-skills:find-skill directory "hash-keys" "1")))))))

(deftest verification-requires-identified-completed-calls
  (with-catalog (directory)
    (cl-skills:register-skill directory (sample-skill :checks '((:kind :example :name "one"))))
    (let ((result '(:kind :example :name "one" :outcome :passed)))
      (record-report directory (report "missing-metadata" (list :results (list result))))
      (ok (eql :incomplete (status directory)))
      (record-report directory (report "failed-execution"
                                       (list :tool "rove" :tool-version "test"
                                             :selection '("one") :execution-status :failed
                                             :results (list result))))
      (ok (eql :incomplete (status directory))))))

(deftest verification-uses-only-observations-from-the-selection
  (with-catalog (directory)
    (cl-skills:register-skill directory (sample-skill :checks '((:kind :example :name "one"))))
    (let ((success '(:kind :example :name "one" :outcome :passed))
          (failure '(:kind :example :name "one" :outcome :failed :counterexample nil)))
      (flet ((observation (selection result execution-status)
               (list :tool "rove" :tool-version "test" :selection selection
                     :execution-status execution-status :results (list result))))
        (record-report directory (report "unselected-pass"
                                         (observation '("other") success :completed)))
        (ok (eq :incomplete (status directory)))
        (ok (find :selection-mismatch
                  (getf (first (cl-skills:list-verifications directory "hash-keys" "1"))
                        :reasons)
                  :key (lambda (reason) (getf reason :reason))))
        (record-report directory (report "unselected-fail"
                                         (observation '("other") failure :interrupted)))
        (ok (eq :incomplete (status directory)))
        (record-report directory (report "interrupted-pass"
                                         (observation '("one") success :interrupted)))
        (ok (eq :incomplete (status directory)))
        (record-report directory (report "interrupted-fail"
                                         (observation '("one") failure :interrupted)))
        (ok (eq :failed (status directory)))))))

(deftest verification-does-not-infer-a-missing-tool-version
  (with-catalog (directory)
    (let* ((fixture (symbol-value (find-symbol "*PROPERTY-RESULT*"
                                               :cl-skills/tests/fixtures/cl-spec-results)))
           (data (copy-list fixture)))
      (remf data :provenance)
      (let* ((call (uiop:symbol-call :cl-skills/tests/support/spec-evidence :cl-spec-call data))
             (check (uiop:symbol-call :cl-skills/tests/support/spec-evidence
                                     :cl-spec-required-check call)))
        (cl-skills:register-skill directory (sample-skill :checks (list check)))
        (record-report directory (report "missing-tool-version" call))
        (ok (null (getf call :tool-version)))
        (ok (eq :incomplete (status directory)))))))

(deftest verification-reconciles-not-run-entries-across-calls
  (with-catalog (directory)
    (cl-skills:register-skill
     directory (sample-skill :checks '((:kind :example :name "a") (:kind :example :name "b"))))
    (let ((first-call '(:tool "rove" :tool-version "test" :execution-status :completed
                        :selection ("a")
                        :results ((:kind :example :name "a" :outcome :passed)
                                  (:kind :example :name "b" :outcome :not-run))))
          (second-call '(:tool "rove" :tool-version "test" :execution-status :completed
                         :selection ("b")
                         :results ((:kind :example :name "b" :outcome :passed)))))
      (record-report directory (report "without-second-call" first-call))
      (ok (eq :incomplete (status directory)))
      (record-report directory (report "with-second-call" first-call second-call))
      (ok (eq :verified (status directory))))))
