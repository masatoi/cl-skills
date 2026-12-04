;;;; affected-nodes.lisp

(defpackage #:cl-skills/specs/affected-nodes
  (:use #:cl)
  (:import-from #:cl-skills/src/examples/affected-nodes #:affected-nodes)
  (:import-from #:cl-spec #:defspec-function #:defgenerator #:defproperty)
  (:export #:affected-nodes-reachable-and-unique))

(in-package #:cl-skills/specs/affected-nodes)

(defun reachable (edges changed)
  (let ((reached nil))
    (loop for before = (length reached)
          do (loop for (dependent prerequisite) in edges
                   when (or (string= prerequisite changed)
                            (member prerequisite reached :test #'string=))
                     do (pushnew dependent reached :test #'string=))
          until (= before (length reached)))
    reached))

(defun impacted (edges changed)
  (sort (remove changed (reachable edges changed) :test #'string=) #'string<))

(defun isolated-p (edges changed)
  (notany (lambda (edge) (member changed edge :test #'string=)) edges))

(defun cyclic-p (edges changed)
  (member changed (reachable edges changed) :test #'string=))

(defun graph-arguments (shape extra-edges)
  (list (append (case shape
                  (0 '(("b" "a") ("c" "b") ("c" "a")))
                  (1 '(("b" "a") ("c" "b") ("a" "c")))
                  (2 '(("c" "b"))))
                (when (and (/= shape 2) extra-edges)
                  '(("d" "b")))
                (loop for n in extra-edges
                      for dependent = (nth (mod n 3) '("d" "e" "f"))
                      for prerequisite = (nth (floor n 3) '("d" "e" "f"))
                      when (or (/= shape 0) (string< prerequisite dependent))
                        collect (list dependent prerequisite)))
        "a"))

(defgenerator affected-nodes-arguments ()
  (graph-arguments (random 3)
                   (loop repeat (random 12) collect (random 9))))

(defspec-function affected-nodes
  "Return the sorted proper set of reachable dependents of the changed node."
  (:args (edges (list-of (tuple string string))) (changed string))
  (:args-generator affected-nodes-arguments)
  (:cases
    (:acyclic
      (:when (and (not (isolated-p edges changed)) (not (cyclic-p edges changed))))
      (:returns (list-of string))
      (:post (equal result (impacted edges changed))))
    (:cyclic
      (:when (cyclic-p edges changed))
      (:returns (list-of string))
      (:post (equal result (impacted edges changed))))
    (:isolated
      (:when (isolated-p edges changed))
      (:returns (list-of string))
      (:post (null result)))))

(defproperty affected-nodes-reachable-and-unique
    ((shape (range integer 0 2)) (extra-edges (list-of (range integer 0 8))))
  "Reachability, uniqueness, canonical order, and preservation of the input."
  (:about affected-nodes)
  (:trials (:normal 100))
  (destructuring-bind (edges changed) (graph-arguments shape extra-edges)
    (let ((before (copy-tree edges))
          (actual (affected-nodes edges changed)))
      (and (equal edges before)
           (equal actual (impacted before changed))))))
