;;;; Test support: a request class for dispatch, a fake Clack responder, a test
;;;; condition and a Clack env (from middleware-protocol 0.2.0 tests/support.lisp
;;;; and tests/clack-test.lisp).

(in-package #:middleware-headers/tests)

;;; Request classes for dispatch

(defclass alpha-request (request) ())
(defclass beta-request (request) ())

;;; A fake Clack server side

(defun run-streaming (response)
  "Call the Clack streaming RESPONSE like a server would.
→ (values head chunks closed writer): the list given to the responder, the body
chunks written through the writer, whether the writer was closed, and the writer
the responder returned (NIL when the head carried a body)."
  (let ((head nil) (chunks '()) (closed nil) (writer nil))
    (funcall response
             (lambda (list)
               (setf head list)
               (if (cddr list)
                   nil
                   (setf writer
                         (lambda (data &key start end close)
                           (declare (ignore start end))
                           (push data chunks)
                           (when close (setf closed t))
                           nil)))))
    (values head (reverse chunks) closed writer)))

(defun streaming-app-response (head &rest chunks)
  "A Clack streaming response that sends HEAD (status headers) then CHUNKS."
  (lambda (responder)
    (let ((writer (funcall responder head)))
      (loop for (chunk . more) on chunks
            do (funcall writer chunk :close (null more))))))

;;; Conditions used by the tests

(define-condition test-error (error)
  ((tag :initarg :tag :initform nil :reader test-error-tag)))

(define-condition other-test-error (error) ())

(defun %env (&rest overrides)
  "A Clack env for GET /hello, with OVERRIDES in front."
  (append overrides
          (list :request-method :get
                :script-name ""
                :path-info "/hello"
                :query-string "a=1"
                :server-name "localhost"
                :server-port 8080
                :remote-addr "127.0.0.1"
                :headers (make-hash-table :test 'equal))))
