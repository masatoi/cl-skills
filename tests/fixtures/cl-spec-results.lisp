;;;; cl-spec-results.lisp

(defpackage #:cl-skills/tests/fixtures/cl-spec-results
  (:use #:cl)
  (:export #:*contract-result* #:*property-result*))

(in-package #:cl-skills/tests/fixtures/cl-spec-results)

;; Selected fields from cl-spec 1.1.1 RESULT-DATA, collected on the demo
;; contract with 100 trials, seed 42, and the property with :normal, seed 43.
;; Names are written as strings so these fixtures do not load the contract system.
(defparameter *contract-result*
  '(:schema-version 1 :record-kind :result :entity-kind :function-spec
    :name "CL-SKILLS/SRC/EXAMPLES/AFFECTED-NODES:AFFECTED-NODES"
    :status :passed :definition-digest "fnv1a64-v2:cd649c0a8803d2a1"
    :definition-digest-complete t :trials 100 :rejected 0 :seed 42 :profile :normal
    :case-report (:declared-cases (:acyclic :cyclic :isolated)
                  :cases ((:name :acyclic :called 42 :passed 42 :failed 0 :error 0)
                          (:name :cyclic :called 31 :passed 31 :failed 0 :error 0)
                          (:name :isolated :called 27 :passed 27 :failed 0 :error 0)))
    :counterexample nil :provenance (:cl-spec-version "1.1.1")
    :evidence (:gaps nil :unknowns nil
               :limitations (:single-execution-only :no-combination-coverage
                             :no-correctness-proof :no-optional-field-coverage
                             :no-boundary-coverage :target-revision-unknown))))

(defparameter *property-result*
  '(:schema-version 1 :record-kind :result :entity-kind :property
    :name "CL-SKILLS/SPECS/AFFECTED-NODES:AFFECTED-NODES-REACHABLE-AND-UNIQUE"
    :status :passed :definition-digest "fnv1a64-v2:db7e24b6a9ecd23e"
    :definition-digest-complete t :trials 100 :rejected 0 :seed 43 :profile :normal
    :case-report :not-collected :counterexample nil :provenance (:cl-spec-version "1.1.1")
    :evidence (:gaps nil :unknowns nil
               :limitations (:single-execution-only :no-combination-coverage
                             :no-correctness-proof :no-optional-field-coverage
                             :no-boundary-coverage :target-revision-unknown))))
