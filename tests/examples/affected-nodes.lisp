;;;; affected-nodes.lisp

(defpackage #:cl-skills/tests/examples/affected-nodes
  (:use #:cl)
  (:import-from #:rove #:deftest #:ok)
  (:import-from #:cl-skills/src/examples/affected-nodes #:affected-nodes #:asdf-dependency-edges))

(in-package #:cl-skills/tests/examples/affected-nodes)

(deftest affected-nodes-follows-dependents
  (let ((edges '(("api" "core") ("web" "api") ("docs" "core") ("web" "docs"))))
    (ok (equal (affected-nodes edges "core") '("api" "docs" "web")))
    (ok (equal (affected-nodes (cons '("core" "web") edges) "core") '("api" "docs" "web")))
    (ok (null (affected-nodes edges "isolated")))))

(deftest affected-nodes-uses-asdf-edges
  (asdf:load-asd (asdf:system-relative-pathname "cl-skills"
                                                "tests/examples/fixtures/skill-demo.asd"))
  (ok (equal (affected-nodes (asdf-dependency-edges '("skill-demo/core" "skill-demo/api"
                                                    "skill-demo/web"))
                            "skill-demo/core")
             '("skill-demo/api" "skill-demo/web"))))
