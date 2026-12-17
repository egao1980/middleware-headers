(defpackage #:middleware-headers
  (:use #:cl #:middleware-protocol #:middleware-backend-clack)
  (:nicknames #:stack-middleware-headers)
  (:documentation "RESPONSE-HEADERS-HANDLER, a middleware-protocol mixin for Clack requests
(file header of headers.lisp).")
  (:export #:response-headers-handler
           #:response-headers-handler-headers
           #:invalid-response-header
           #:invalid-response-header-headers
           #:invalid-response-header-reason))
