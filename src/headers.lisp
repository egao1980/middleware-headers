;;;; middleware-headers: RESPONSE-HEADERS-HANDLER, response headers the response lacks.
;;;;
;;;; Moved from middleware-protocol 0.2.0 (src/clack.lisp) with no behaviour change.
;;;;
;;;; RESPONSE-HEADERS-HANDLER (a mixin, subclass of HANDLER)
;;;;   Initarg :RESPONSE-HEADERS (a property list of header names, keywords or
;;;;   strings, and values; default NIL), accessor
;;;;   RESPONSE-HEADERS-HANDLER-HEADERS. Its HANDLE :AROUND method on
;;;;   (RESPONSE-HEADERS-HANDLER CLACK-REQUEST) returns
;;;;     (map-response (call-next-method) f)
;;;;   where F takes an immediate response (status headers . rest) and returns a
;;;;   NEW list (status headers* . rest): HEADERS followed by each configured
;;;;   header whose name the response does not have yet (names compared with
;;;;   STRING-EQUAL on (string name)), in the configured order. The response's
;;;;   own lists are not modified. Through MAP-RESPONSE it also works for
;;;;   streaming responses (the headers go into the head). It is an :AROUND, not
;;;;   a FINISH-RESPONSE method, so it also adds its headers to responses that an
;;;;   inner :AROUND answered without reaching the primary (a 403 from a gate):
;;;;   hooks run only when the request reaches the base method (middleware-protocol handler.lisp).
;;;;   For requests that are not CLACK-REQUESTs the method does not apply
;;;;   (pass-through).

(in-package #:middleware-headers)

(defun %add-response-headers (response additions)
  "A new immediate response: RESPONSE's headers followed by each header of the plist
ADDITIONS whose name (STRING-EQUAL) the response lacks, in order. APPEND copies
the header list, so RESPONSE's own lists are not modified."
  (destructuring-bind (status headers &rest rest) response
    (list* status
           (append headers
                   (loop for (name value) on additions by #'cddr
                         unless (loop for (present) on headers by #'cddr
                                      thereis (string-equal (string name) (string present)))
                           collect name
                           and collect value))
           rest)))

(defclass response-headers-handler (handler)
  ((%response-headers :initarg :response-headers :initform nil
                      :accessor response-headers-handler-headers))
  (:documentation "Mixin adding response headers the response does not have (file header)."))

(defmethod handle :around ((handler response-headers-handler) (request clack-request))
  "Add the configured headers the response lacks, also to streamed heads and to
short-circuit answers (file header)."
  (let ((additions (response-headers-handler-headers handler)))
    (map-response (call-next-method)
                  (lambda (response)
                    (%add-response-headers response additions)))))
