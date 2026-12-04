;;;; affected-nodes.lisp

(defpackage #:cl-skills/src/examples/affected-nodes
  (:use #:cl)
  (:export #:affected-nodes #:asdf-dependency-edges))

(in-package #:cl-skills/src/examples/affected-nodes)

(defun affected-nodes (edges changed)
  "Find sorted transitive dependents of CHANGED in (dependent prerequisite) EDGES."
  (let ((dependents (make-hash-table :test #'equal))
        (visited (make-hash-table :test #'equal))
        (work (list changed))
        (result nil))
    (dolist (edge edges)
      (destructuring-bind (dependent prerequisite) edge
        (push dependent (gethash prerequisite dependents))))
    (setf (gethash changed visited) t)
    (loop while work
          for node = (pop work)
          do (dolist (dependent (gethash node dependents))
               (unless (gethash dependent visited)
                 (setf (gethash dependent visited) t)
                 (push dependent result)
                 (push dependent work))))
    (sort result #'string<)))

(defun asdf-dependency-edges (systems)
  "Return (dependent prerequisite) edges for the named ASDF systems' string dependencies."
  (loop for name in systems
        for definition = (asdf:find-system name)
        append (loop for dependency in (asdf:system-depends-on definition)
                     when (stringp dependency)
                       collect (list (asdf:component-name definition) dependency))))
