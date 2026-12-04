;;;; held-out-demo.asd

(asdf:defsystem "held-out-demo")
(asdf:defsystem "held-out-demo/db")
(asdf:defsystem "held-out-demo/cache" :depends-on ("held-out-demo/db"))
(asdf:defsystem "held-out-demo/site" :depends-on ("held-out-demo/cache"))
(asdf:defsystem "held-out-demo/admin" :depends-on ("held-out-demo/db"))
