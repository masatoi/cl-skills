;;;; skill-demo.asd

(asdf:defsystem "skill-demo")
(asdf:defsystem "skill-demo/core")
(asdf:defsystem "skill-demo/api" :depends-on ("skill-demo/core"))
(asdf:defsystem "skill-demo/web" :depends-on ("skill-demo/api"))
