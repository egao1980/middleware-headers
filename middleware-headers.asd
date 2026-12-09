(defsystem "middleware-headers"
  :version "0.1.0"
  :description "middleware-protocol mixin RESPONSE-HEADERS-HANDLER: adds configured response headers the response lacks, also to streamed heads and short-circuit answers"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ((:version "middleware-protocol" "0.3.0")
               "middleware-backend-clack")
  :pathname "src"
  :serial t
  :components ((:file "package")
               (:file "headers"))
  :in-order-to ((test-op (test-op "middleware-headers/tests"))))

(defsystem "middleware-headers/tests"
  :depends-on ("middleware-headers"
               "middleware-timing"
               "middleware-backend-clack"
               "rove"
               "closer-mop")
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "support")
               (:file "headers-test"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "tests failed for ~A" (component-name c)))))
