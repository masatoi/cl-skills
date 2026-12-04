;;;; demo-loader.lisp

(defpackage #:cl-skills/tests/support/demo-loader
  (:use #:cl)
  (:export #:make-demo-lock #:load-demo-skill #:run-shadow-demo #:run-demo-script))

(in-package #:cl-skills/tests/support/demo-loader)

(define-condition unexpected-demo-source (error)
  ((expected :initarg :expected :reader expected-source)
   (actual :initarg :actual :reader actual-source))
  (:report (lambda (condition stream)
             (format stream "Expected demo source ~A, found ~A."
                     (expected-source condition) (actual-source condition)))))

(defun fingerprint-step (digest octet)
  (ldb (byte 64 0) (* (logxor digest octet) #x100000001b3)))

(defun source-fingerprint (path)
  (with-open-file (stream path :element-type '(unsigned-byte 8))
    (loop with digest = #xcbf29ce484222325
          for octet = (read-byte stream nil nil)
          while octet do (setf digest (fingerprint-step digest octet))
          finally (return (format nil "~16,'0X" digest)))))

(defun source-components (component)
  (typecase component
    (asdf:parent-component (mapcan #'source-components (asdf:component-children component)))
    (asdf:source-file (list (asdf:component-pathname component)))))

(defun demo-lock-entry (name revision)
  (let* ((system (asdf:find-system name))
         (primary (asdf:find-system (asdf:primary-system-name name)))
         (asd (namestring (truename (asdf:system-source-file primary))))
         (sources (sort (remove-duplicates
                         (mapcar (lambda (path) (namestring (truename path)))
                                 (cons asd (source-components system)))
                         :test #'string=)
                        #'string<)))
    (list name revision asd
          (mapcar (lambda (source) (cons source (source-fingerprint source))) sources))))

(defun make-demo-lock (systems)
  "Record exact paths and contents for the supplied (ASDF-system revision) pairs."
  (mapcar (lambda (entry) (apply #'demo-lock-entry entry)) systems))

(defun lock-environment-id (lock)
  (let ((description (with-standard-io-syntax
                       (write-to-string
                        (list (lisp-implementation-type) (lisp-implementation-version)
                              (asdf:asdf-version) (sort (copy-list lock) #'string< :key #'first))
                        :readably nil))))
    (format nil "fnv1a64:~16,'0X"
            (reduce #'fingerprint-step description :key #'char-code
                                                   :initial-value #xcbf29ce484222325))))

(defun require-lock-coverage (name lock)
  (let ((work (list name))
        (visited (make-hash-table :test #'equal)))
    (loop while work
          for dependency = (pop work)
          unless (gethash dependency visited)
            do (setf (gethash dependency visited) t)
               (unless (assoc dependency lock :test #'string=)
                 (error 'unexpected-demo-source :expected dependency :actual :unlocked))
               (let* ((definition (asdf:find-system dependency))
                      (primary (asdf:find-system (asdf:primary-system-name dependency))))
                 (dolist (next (append (asdf:system-depends-on definition)
                                       (asdf:system-defsystem-depends-on definition)
                                       (asdf:system-defsystem-depends-on primary)))
                   (unless (stringp next)
                     (error 'unexpected-demo-source :expected next
                                                    :actual :unsupported-dependency))
                   (push next work))
                 (dolist (component (asdf:required-components definition :other-systems t))
                   (let ((owner (asdf:component-system component)))
                     (when owner (push (asdf:component-name owner) work))))))))

(defun load-demo-skill (skill lock)
  "Load the fixed demo sources and return the entry point, revision and environment ID."
  (let* ((entry (assoc (cl-skills:skill-system skill) lock :test #'string=))
         (revision (second entry)))
    (unless (and entry (equal revision (cl-skills:skill-implementation-revision skill)))
      (error 'unexpected-demo-source :expected (cl-skills:skill-implementation-revision skill)
                                     :actual revision))
    (require-lock-coverage (cl-skills:skill-system skill) lock)
    (dolist (expected lock)
      (let ((actual (apply #'demo-lock-entry (subseq expected 0 2))))
        (unless (equal expected actual)
          (error 'unexpected-demo-source
                 :expected (if (equal (third expected) (third actual)) expected (third expected))
                 :actual (if (equal (third expected) (third actual)) actual (third actual))))))
    (unless (asdf:component-loaded-p (cl-skills:skill-system skill))
      (asdf:load-system (cl-skills:skill-system skill)))
    (values (cl-skills:resolve-skill-function skill) revision (lock-environment-id lock))))

(defun run-demo-script (directory forms)
  "Evaluate FORMS in a fresh SBCL and read its data-only result."
  (let ((script (merge-pathnames "child.lisp" directory))
        (fasls (merge-pathnames (format nil "fasls-~36R/" (random (expt 36 10))) directory))
        (root (asdf:system-source-directory "cl-skills")))
    (with-open-file (stream script :direction :output :if-exists :supersede)
      (write-line "(require :asdf)" stream)
      (let ((*package* (find-package :cl-user)))
        (dolist (form (list
                       `(asdf:initialize-output-translations
                         '(:output-translations (t ,fasls) :ignore-inherited-configuration))
                       `(asdf:load-asd ,(merge-pathnames "cl-skills.asd" root))
                       '(let ((*standard-output* *error-output*))
                         (asdf:load-system "cl-skills"))
                       `(load ,(merge-pathnames "tests/support/demo-loader.lisp" root))))
          (write form :stream stream :readably t)
          (terpri stream))
        (dolist (form forms)
          (write form :stream stream :readably t)
          (terpri stream))))
    (let ((sbcl #+sbcl (namestring sb-ext:*runtime-pathname*) #-sbcl "sbcl"))
      (multiple-value-bind (output errors status)
          (uiop:run-program (list sbcl "--noinform" "--script" (namestring script))
                            :output :string :error-output :string :ignore-error-status t)
        (unless (zerop status)
          (error "Demo process exited with status ~D:~%~A~%~A" status errors output))
        (let ((*read-eval* nil) (*package* (find-package :cl-user)))
          (read-from-string output))))))

(defun run-shadow-demo (expected unexpected marker shadow-p)
  "Exercise the source registry in a separate process against a fixed fixture."
  (let ((root (uiop:pathname-directory-pathname marker))
        (right (uiop:pathname-directory-pathname expected))
        (wrong (uiop:pathname-directory-pathname unexpected)))
    (run-demo-script
     root
     (list
      `(asdf:initialize-source-registry
        '(:source-registry (:directory ,right) :inherit-configuration))
      '(defparameter *demo-lock* (make-demo-lock '(("cl-skills-shadow-test" "fixture"))))
      `(asdf:initialize-source-registry
        '(:source-registry (:directory ,(if shadow-p wrong right))
          :inherit-configuration))
      '(asdf:clear-system "cl-skills-shadow-test")
      `(write
        (handler-case
            (multiple-value-bind (function revision environment)
                (load-demo-skill (cl-skills:make-skill
                                  :system "cl-skills-shadow-test"
                                  :package "CL-SKILLS-SHADOW-TEST" :symbol "INVOKE"
                                  :implementation-revision "fixture")
                                 *demo-lock*)
              (declare (ignore revision))
              (list (funcall function ,marker) (stringp environment)))
          (unexpected-demo-source (error)
            (list :rejected (expected-source error) (actual-source error)))))))))
