(defpackage #:middleware-headers/tests
  (:use #:cl #:rove #:middleware-protocol #:middleware-backend-clack #:middleware-timing #:middleware-headers)
  (:documentation "Rove suite of middleware-headers. Moved from middleware-protocol 0.2.0's suite
with no assertion changed. Specification: the file headers of src/."))

(in-package #:middleware-headers/tests)
