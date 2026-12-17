;;;; middleware-headers: RESPONSE-HEADERS-HANDLER, response headers the response lacks.
;;;;
;;;; Moved from middleware-protocol 0.2.0 (src/clack.lisp).
;;;;
;;;; RESPONSE-HEADERS-HANDLER (a mixin, subclass of ERROR-HANDLER)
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
;;;;
;;;; Order (since 0.2.0)
;;;;   A subclass of ERROR-HANDLER, so it precedes ERROR-HANDLER in every class
;;;;   precedence list (middleware-protocol handler.lisp: a layer that must sit
;;;;   outside another inherits from it). Responses an ERROR-HANDLER makes from
;;;;   conditions carry the headers. Listing ERROR-HANDLER before it signals
;;;;   CLOS's ERROR when the class is built. With no :ERROR-FUNCTION the
;;;;   inherited error layer declines, so conditions go on as before.
;;;;
;;;; Validation (since 0.2.0)
;;;;   The :RESPONSE-HEADERS initarg and (SETF RESPONSE-HEADERS-HANDLER-HEADERS)
;;;;   signal INVALID-RESPONSE-HEADER (an ERROR; readers
;;;;   INVALID-RESPONSE-HEADER-HEADERS, -REASON) unless the value is a property
;;;;   list of non-empty string designators and strings or integers with no CR,
;;;;   LF or NUL in a name or string value. A refused SETF keeps the old value.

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

(define-condition invalid-response-header (error)
  ((headers :initarg :headers :reader invalid-response-header-headers)
   (reason :initarg :reason :reader invalid-response-header-reason))
  (:report (lambda (condition stream)
             (format stream "Invalid :RESPONSE-HEADERS ~S: ~A"
                     (invalid-response-header-headers condition)
                     (invalid-response-header-reason condition))))
  (:documentation "Signalled when configured response headers are not a plist of names
(string designators) and values (strings or integers), or a name or value holds CR,
LF or NUL (file header)."))

(defun %header-text-ok-p (string)
  "True when STRING holds no CR, LF or NUL: the characters that end or split a
header line."
  (notany (lambda (char) (member (char-code char) '(0 10 13))) string))

(defun %check-response-headers (headers)
  "HEADERS, or signal INVALID-RESPONSE-HEADER (file header)."
  (flet ((fail (reason &rest arguments)
           (error 'invalid-response-header
                  :headers headers :reason (apply #'format nil reason arguments))))
    (unless (and (listp headers) (evenp (or (list-length headers) 1)))
      (fail "not a property list"))
    (loop for (name value) on headers by #'cddr
          do (unless (and (typep name '(or string symbol)) (plusp (length (string name))))
               (fail "header name ~S is not a non-empty string designator" name))
             (unless (%header-text-ok-p (string name))
               (fail "header name ~S holds CR, LF or NUL" name))
             (unless (typep value '(or string integer))
               (fail "value ~S of ~S is neither a string nor an integer" value name))
             (unless (or (integerp value) (%header-text-ok-p value))
               (fail "value ~S of ~S holds CR, LF or NUL" value name)))
    headers))

(defclass response-headers-handler (error-handler)
  ((%response-headers :initarg :response-headers :initform nil
                      :accessor response-headers-handler-headers))
  (:documentation "Mixin adding response headers the response does not have. A subclass of
ERROR-HANDLER, so it sits outside it in every handler (file header)."))

(defmethod initialize-instance :after ((handler response-headers-handler) &key)
  (%check-response-headers (response-headers-handler-headers handler)))

(defmethod (setf response-headers-handler-headers) :before
  (headers (handler response-headers-handler))
  (%check-response-headers headers))

(defmethod handle :around ((handler response-headers-handler) (request clack-request))
  "Add the configured headers the response lacks, also to streamed heads and to
short-circuit answers (file header)."
  (let ((additions (response-headers-handler-headers handler)))
    (map-response (call-next-method)
                  (lambda (response)
                    (%add-response-headers response additions)))))
