;;;; Startup runs in the same Lisp image that answers cl-mcp requests.

(require :asdf)
(require :sb-posix)
(load #p"/deps/quicklisp/setup.lisp")
(setf asdf:*central-registry* nil
      asdf:*system-definition-search-functions*
      (remove 'ql:local-projects-searcher asdf:*system-definition-search-functions*))
(asdf:initialize-source-registry
 '(:source-registry (:directory "/work/core/") (:directory "/work/")
   (:directory "/deps/cl-mcp/") (:directory "/deps/cl-spec/")
   :ignore-inherited-configuration))
(ql:quickload "yason" :silent t)

(defun startup-record (&rest fields)
  (let ((record (make-hash-table :test #'equal)))
    (loop for (key value) on fields by #'cddr do (setf (gethash key record) value))
    record))

(defun canonical-asd (path)
  (when path
    (namestring (truename path))))

(defun selected-cl-skills-asd ()
  (let ((system (asdf:find-system "cl-skills" nil)))
    (when system
      (canonical-asd (asdf:system-source-file system)))))

(defun public-api-status ()
  (let ((package (find-package "CL-SKILLS"))
        (api (make-hash-table :test #'equal)))
    (dolist (name '("REGISTER-SKILL" "SEARCH-SKILLS" "RESOLVE-SKILL-FUNCTION") api)
      (multiple-value-bind (symbol status) (when package (find-symbol name package))
        (setf (gethash name api)
              (startup-record "status" (and status (string-downcase status))
                              "fboundp" (if (and symbol (fboundp symbol))
                                           yason:true yason:false)))))))

(let* ((condition (uiop:getenv "BENCH_CONDITION"))
       (catalog-p (equal condition "catalog"))
       (expected (when catalog-p (or (uiop:getenv "BENCH_EXPECTED_ASD")
                                    "/work/core/cl-skills.asd")))
       (record (startup-record "type" "worker.startup" "status" "failed"
                               "condition" condition "pid" (sb-posix:getpid)
                               "lisp" (lisp-implementation-version)
                               "expected_asd" expected "actual_asd" nil "api" nil)))
  (flet ((emit ()
           (yason:encode record *standard-output*)
           (terpri)
           (finish-output)))
    (handler-case
        (progn
          (unless (member condition '("catalog" "source") :test #'equal)
            (error "Unknown benchmark condition: ~S" condition))
          (when catalog-p
            (setf (gethash "actual_asd" record) (selected-cl-skills-asd)
                  (gethash "expected_asd" record) (canonical-asd expected))
            (unless (equal (gethash "expected_asd" record) (gethash "actual_asd" record))
              (error "cl-skills source mismatch"))
            (asdf:load-system "cl-skills")
            (setf (gethash "actual_asd" record) (selected-cl-skills-asd)
                  (gethash "api" record) (public-api-status))
            (unless (equal (gethash "expected_asd" record) (gethash "actual_asd" record))
              (error "cl-skills source mismatch after loading"))
            (maphash (lambda (name entry)
                       (unless (and (equal "external" (gethash "status" entry))
                                    (eq yason:true (gethash "fboundp" entry)))
                         (error "cl-skills public API unavailable: ~A" name)))
                     (gethash "api" record)))
          (ql:quickload "cl-mcp" :silent t)
          (unless (or catalog-p (not (find-package "CL-SKILLS")))
            (error "cl-skills is loaded in the source condition"))
          ;; Read the package-qualified call after cl-mcp has been loaded.
          (multiple-value-bind (server port)
              (funcall (find-symbol "START-HTTP-SERVER" "CL-MCP")
                       :port 0 :host "127.0.0.1" :worker-pool nil :tool-groups '(:cl-spec))
            (declare (ignore server))
            (setf (gethash "port" record) port
                  (gethash "status" record) "passed")
            (emit)))
      (error (error)
        (setf (gethash "error" record) (princ-to-string error))
        (emit)
        (uiop:quit 65)))))
(loop (sleep 3600))
