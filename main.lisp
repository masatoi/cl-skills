;;;; main.lisp

(defpackage #:cl-skills/main
  (:nicknames #:cl-skills)
  (:use #:cl)
  (:import-from #:cl-skills/src/registry
                #:make-skill #:skill #:skill-id #:skill-revision #:skill-purpose
                #:skill-keywords #:skill-inputs #:skill-output #:skill-preconditions
                #:skill-boundary-behavior #:skill-side-effects #:skill-examples
                #:skill-origin #:skill-implementation-revision #:skill-dependencies
                #:skill-system #:skill-package #:skill-symbol #:skill-checks
                #:register-skill #:find-skill #:list-skills
                #:skill-revision-conflict #:catalog-format-error)
  (:import-from #:cl-skills/src/search
                #:search-skills)
  (:import-from #:cl-skills/src/invocation
                #:resolve-skill-function #:skill-entry-point-unavailable #:entry-point-reason)
  (:import-from #:cl-skills/src/verification
                #:record-verification #:list-verifications #:verification-status)
  (:import-from #:cl-skills/src/usage
                #:record-skill-use #:list-skill-uses)
  (:export #:make-skill #:skill #:skill-id #:skill-revision #:skill-purpose
           #:skill-keywords #:skill-inputs #:skill-output #:skill-preconditions
           #:skill-boundary-behavior #:skill-side-effects #:skill-examples
           #:skill-origin #:skill-implementation-revision #:skill-dependencies
           #:skill-system #:skill-package #:skill-symbol #:skill-checks
           #:register-skill #:find-skill #:list-skills
           #:skill-revision-conflict #:catalog-format-error
           #:search-skills
           #:resolve-skill-function #:skill-entry-point-unavailable #:entry-point-reason
           #:record-verification #:list-verifications #:verification-status
           #:record-skill-use #:list-skill-uses))

(in-package #:cl-skills/main)
