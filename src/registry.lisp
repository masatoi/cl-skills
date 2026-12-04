;;;; registry.lisp

(defpackage #:cl-skills/src/registry
  (:use #:cl)
  (:import-from #:uiop #:ensure-directory-pathname)
  (:export #:make-skill #:skill #:skill-id #:skill-revision #:skill-purpose
           #:skill-keywords #:skill-inputs #:skill-output #:skill-preconditions
           #:skill-boundary-behavior #:skill-side-effects #:skill-examples
           #:skill-origin #:skill-implementation-revision #:skill-dependencies
           #:skill-system #:skill-package #:skill-symbol #:skill-checks
           #:register-skill #:find-skill #:list-skills
           #:skill-revision-conflict #:catalog-format-error
           #:store-history #:read-history #:catalog-history-conflict))

(in-package #:cl-skills/src/registry)

(defstruct skill
  "A versioned description of a reusable procedure and its required checks."
  (id "" :type string :read-only t)
  (revision "" :type string :read-only t)
  (purpose "" :type string :read-only t)
  (keywords nil :type list :read-only t)
  (inputs nil :type list :read-only t)
  (output "" :type string :read-only t)
  (preconditions nil :type list :read-only t)
  (boundary-behavior "" :type string :read-only t)
  (side-effects "" :type string :read-only t)
  (examples nil :type list :read-only t)
  (origin "" :type string :read-only t)
  (implementation-revision "" :type string :read-only t)
  (dependencies nil :type list :read-only t)
  (system "" :type string :read-only t)
  (package "" :type string :read-only t)
  (symbol "" :type string :read-only t)
  (checks nil :type list :read-only t))

(setf (documentation 'make-skill 'function)
      "Describe a callable procedure, its sources, representative examples, and checks.")

(define-condition skill-revision-conflict (error)
  ((id :initarg :id :reader conflicting-skill-id)
   (revision :initarg :revision :reader conflicting-skill-revision))
  (:documentation "A skill revision is already registered with different content.")
  (:report (lambda (condition stream)
             (format stream "Skill ~S revision ~S already has different content."
                     (conflicting-skill-id condition) (conflicting-skill-revision condition)))))

(define-condition catalog-format-error (error)
  ((source :initarg :source :reader format-error-source)
   (reason :initarg :reason :reader format-error-reason))
  (:documentation "A catalog snapshot has an invalid format or unsupported schema.")
  (:report (lambda (condition stream)
             (format stream "Invalid catalog ~A: ~A."
                     (format-error-source condition) (format-error-reason condition)))))

(defparameter *skill-fields*
  '(:id :revision :purpose :keywords :inputs :output :preconditions :boundary-behavior
    :side-effects :examples :origin :implementation-revision :dependencies
    :system :package :symbol :checks))

(defun proper-list-p (value)
  (and (listp value) (ignore-errors (list-length value))))

(deftype proper-list () '(satisfies proper-list-p))

(defun validate-fields (value fields)
  (check-type value proper-list)
  (unless (and (evenp (length value))
               (loop for (key item) on value by #'cddr
                     always (member key fields)))
    (error 'type-error :datum value :expected-type 'proper-list)))

(defun validate-strings (value)
  (check-type value proper-list)
  (dolist (item value) (check-type item string)))

(defun validate-skill (skill)
  (dolist (value (list (skill-keywords skill) (skill-inputs skill)
                       (skill-preconditions skill) (skill-dependencies skill)))
    (validate-strings value))
  (let ((examples (skill-examples skill))
        (checks (skill-checks skill)))
    (check-type examples proper-list)
    (dolist (example examples)
      (validate-fields example '(:name :input :output))
      (dolist (field '(:name :input :output))
        (check-type (getf example field) string)))
    (check-type checks proper-list)
    (dolist (check checks)
      (validate-fields check '(:kind :name :definition-digest :minimum-trials :required-cases))
      (check-type (getf check :name) string)
      (check-type (getf check :kind) (member :example :function-spec :property))
      (unless (eq (getf check :kind) :example)
        (check-type (getf check :definition-digest) (or null string))
        (check-type (getf check :minimum-trials) (integer 1))
        (validate-strings (getf check :required-cases)))))
  skill)

(defun skill-record (skill)
  (list (skill-id skill) (skill-revision skill) (skill-purpose skill)
        (skill-keywords skill) (skill-inputs skill) (skill-output skill)
        (skill-preconditions skill) (skill-boundary-behavior skill)
        (skill-side-effects skill) (skill-examples skill) (skill-origin skill)
        (skill-implementation-revision skill) (skill-dependencies skill)
        (skill-system skill) (skill-package skill) (skill-symbol skill) (skill-checks skill)))

(defun record-skill (record)
  (apply #'make-skill (loop for key in *skill-fields* for value in record
                           append (list key value))))

(defparameter *catalog-keywords*
  '(:name :input :output :kind :example :function-spec :property
    :definition-digest :minimum-trials :required-cases
    :verification :run-id :implementation-revision :environment-id :calls
    :tool :tool-version :selection :execution-status :results :outcome :digest-complete
    :effective-trials :cases :seed :trials :profile :verification-gaps :counterexample
    :reasons :reason :passed :failed :interrupted :not-run :incomplete :verified
    :missing-result :definition-mismatch :insufficient-trials :case-not-reached
    :check-incomplete :run-interrupted :check-failed :call-metadata-missing :selection-mismatch
    :completed :original-status :requested-trials
    :usage :usage-id :terms :decision :selected :rejected :entry-point :adaptation))

(defun catalog-error (source reason)
  (error 'catalog-format-error :source source :reason reason))

(defun write-value (value stream)
  (typecase value
    (string (format stream "S~D~%" (length value)) (write-string value stream))
    (integer (format stream "I~D~%" value))
    (keyword
     (unless (member value *catalog-keywords*)
       (catalog-error (pathname stream) (format nil "unsupported keyword ~S" value)))
     (format stream "K~A~%" (symbol-name value)))
    (list
     (format stream "L~D~%" (length value))
     (dolist (element value) (write-value element stream)))
    (otherwise (catalog-error (pathname stream) "unsupported value"))))

(defun complete-line (stream)
  (multiple-value-bind (line unterminated-p) (read-line stream nil nil)
    (when (or (null line) unterminated-p)
      (error 'end-of-file :stream stream))
    line))

(defun value-number (line stream &key nonnegative)
  (let ((number (parse-integer line :start 1 :junk-allowed t)))
    (unless (and number (string= (write-to-string number :base 10 :radix nil)
                                 line :start2 1)
                 (or (not nonnegative) (not (minusp number))))
      (catalog-error (pathname stream) "invalid data length or integer"))
    number))

(defun read-value (stream)
  (let ((line (complete-line stream)))
    (case (and (plusp (length line)) (char line 0))
      (#\I (value-number line stream))
      (#\S (let* ((length (value-number line stream :nonnegative t))
                   (value (make-string length)))
              (unless (= (read-sequence value stream) length)
                (error 'end-of-file :stream stream))
              value))
      (#\L (loop repeat (value-number line stream :nonnegative t)
                  collect (read-value stream)))
      (#\K (let ((keyword (find-symbol (subseq line 1) :keyword)))
              (unless (member keyword *catalog-keywords*)
                (catalog-error (pathname stream) "unknown keyword"))
              keyword))
      (otherwise (catalog-error (pathname stream) "invalid value tag")))))

(defun read-snapshot (path)
  (with-open-file (stream path)
    (unless (string= (complete-line stream) "CL-SKILLS")
      (catalog-error path "invalid header"))
    (let* ((version (read-value stream))
           (data (read-value stream)))
      (unless (and (string= (complete-line stream) "COMPLETE")
                   (null (read-char stream nil nil)))
        (catalog-error path "invalid completion marker"))
      (unless (or (eql version 1)
                  (and (eql version 2) (listp data) (= (length data) 2)))
        (catalog-error path (format nil "unsupported schema or envelope ~S" version)))
      (let ((records (if (eql version 1) data (first data)))
            (history (and (eql version 2) (second data))))
        (unless (and (listp history) (listp records)
                     (every (lambda (record)
                              (and (listp record) (= (length record) (length *skill-fields*))))
                            records))
          (catalog-error path "invalid skill records"))
        (values records history)))))

(defun catalog-paths (directory)
  (let ((pattern (make-pathname :name :wild :type :wild
                                :defaults (ensure-directory-pathname directory))))
    (sort (loop for path in (directory pattern)
                for name = (pathname-name path)
                for generation = (and (member (pathname-type path) '("dat" "pending")
                                              :test #'equal)
                                      (stringp name) (>= (length name) 9)
                                      (string= "catalog-" name :end2 8)
                                      (ignore-errors (parse-integer name :start 8)))
                when (and generation (plusp generation))
                  collect (cons generation path))
          #'> :key #'car)))

(defun read-catalog (directory)
  (let* ((paths (catalog-paths directory))
         (next-generation (1+ (or (caar paths) 0))))
    (loop for (nil . path) in paths
          when (equal (pathname-type path) "dat")
            do (handler-case
                   (multiple-value-bind (records history) (read-snapshot path)
                     (dolist (record records) (validate-skill (record-skill record)))
                     (return (values records next-generation history)))
                 (end-of-file () (catalog-error path "incomplete published snapshot"))
                 (type-error (condition)
                   (catalog-error path (princ-to-string condition)))
                 (stream-error (condition)
                   (catalog-error path (princ-to-string condition))))
          finally (return (values nil next-generation nil)))))

(defun save-catalog (directory generation records history)
  (let* ((path (merge-pathnames (format nil "catalog-~D.dat" generation)
                                (ensure-directory-pathname directory)))
         (pending (make-pathname :type "pending" :defaults path)))
    (ensure-directories-exist pending)
    (with-open-file (stream pending :direction :output :if-does-not-exist :create
                                   :if-exists :error)
      (write-line "CL-SKILLS" stream)
      (write-value (if history 2 1) stream)
      (write-value (if history (list records history) records) stream)
      (write-line "COMPLETE" stream))
    (when (probe-file path)
      (error 'file-error :pathname path))
    (rename-file pending path)))

(defun find-record (id revision records)
  (find-if (lambda (record)
             (and (string= id (first record)) (string= revision (second record))))
           records))

(defun same-skill-record-p (left right)
  (loop for field in *skill-fields*
        for left-value in left
        for right-value in right
        always (if (member field '(:examples :checks))
                   (equal (mapcar #'ordered-event-fields left-value)
                          (mapcar #'ordered-event-fields right-value))
                   (equal left-value right-value))))

(defun register-skill (catalog-directory skill)
  "Persist SKILL once per ID and revision in CATALOG-DIRECTORY."
  (multiple-value-bind (records generation history) (read-catalog catalog-directory)
    (let* ((entry (skill-record (validate-skill skill)))
           (saved (find-record (skill-id skill) (skill-revision skill) records)))
      (cond ((null saved)
             (save-catalog catalog-directory generation (cons entry records) history))
            ((not (same-skill-record-p saved entry))
             (error 'skill-revision-conflict :id (skill-id skill)
                                             :revision (skill-revision skill))))))
  skill)

(defun find-skill (catalog-directory id revision)
  "Return the exact saved skill revision, or NIL if it is absent."
  (let ((entry (find-record id revision (read-catalog catalog-directory))))
    (when entry (record-skill entry))))

(defun list-skills (catalog-directory)
  "Read all saved skill revisions from CATALOG-DIRECTORY."
  (mapcar #'record-skill (read-catalog catalog-directory)))

(define-condition catalog-history-conflict (error)
  ((event-id :initarg :event-id :reader conflicting-event-id))
  (:documentation "A history ID is already used by a different record.")
  (:report (lambda (condition stream)
             (format stream "History event ~S already has different content."
                     (conflicting-event-id condition)))))

(defun same-history-p (entry kind id revision)
  (destructuring-bind (entry-kind entry-id entry-revision value) entry
    (declare (ignore value))
    (and (eq entry-kind kind) (equal entry-id id) (equal entry-revision revision))))

(defun ordered-event-fields (event)
  (sort (loop for (key value) on event by #'cddr
              collect (list key
                            (if (member key '(:calls :results :reasons))
                                (mapcar #'ordered-event-fields value)
                                value)))
        #'string< :key (lambda (field) (symbol-name (first field)))))

(defun store-history (directory kind id revision event-key event)
  "Append EVENT for a registered revision, deduplicating by EVENT-KEY."
  (validate-fields event *catalog-keywords*)
  (multiple-value-bind (records generation history) (read-catalog directory)
    (unless (find-record id revision records)
      (error "Unknown skill ~S revision ~S." id revision))
    (let* ((event-id (getf event event-key))
           (existing (find-if (lambda (entry)
                                (and (same-history-p entry kind id revision)
                                     (equal (getf (fourth entry) event-key) event-id)))
                              history)))
      (check-type event-id string)
      (cond ((null existing)
             (save-catalog directory generation records
                           (append history (list (list kind id revision event)))))
            ((not (equal (ordered-event-fields (fourth existing))
                         (ordered-event-fields event)))
             (error 'catalog-history-conflict :event-id event-id)))))
  event)

(defun read-history (directory kind id revision)
  "Return persisted history of KIND for the named revision, in insertion order."
  (multiple-value-bind (records generation history) (read-catalog directory)
    (declare (ignore records generation))
    (loop for entry in history when (same-history-p entry kind id revision)
          collect (fourth entry))))
