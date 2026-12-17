;;;; RESPONSE-HEADERS-HANDLER (headers.lisp): the Clack round trip with timing,
;;;; header merging, and the pass-through for other request classes.

(in-package #:middleware-headers/tests)

;;; The round trip: a Clack app wrapped with header and timing middleware
;;; behaves as a Clack app.

(defun %stack (app log &rest mixins-before-terminal)
  (clack-app (make-handler (append mixins-before-terminal '(clack-handler))
                           :app app
                           :response-headers '(:x-frame-options "DENY"
                                               :content-security-policy "default-src 'self'")
                           :timing-report (lambda (request response seconds)
                                            (push (list request response seconds) (car log)))
                           :timing-clock (let ((now 0)) (lambda () (incf now 2))))))

(deftest round-trip-immediate
  (let* ((log (list '()))
         (inner (list 200 (list :content-type "text/html") (list "<p>hi</p>")))
         (app (%stack (constantly inner) log 'response-headers-handler 'timing-handler))
         (response (funcall app (%env))))
    (ok (equal '(200 (:content-type "text/html"
                      :x-frame-options "DENY"
                      :content-security-policy "default-src 'self'")
                 ("<p>hi</p>"))
               response))
    (ok (equal '(200 (:content-type "text/html") ("<p>hi</p>")) inner)
        "the app's own lists are not modified")
    (ok (= 1 (length (car log))))
    (destructuring-bind (request reported seconds) (first (car log))
      (ok (typep request 'clack-request))
      (ok (eq inner reported) "timing sits inside the headers: it saw the app's response")
      (ok (= 2 seconds)))))

(deftest round-trip-streaming
  (let* ((log (list '()))
         (app (%stack (lambda (env)
                        (declare (ignore env))
                        (streaming-app-response (list 200 (list :content-type "text/event-stream"))
                                                "data: 1" "data: 2"))
                      log 'timing-handler 'response-headers-handler))
         (response (funcall app (%env))))
    (ok (functionp response) "still a Clack streaming response")
    (ok (null (car log)))
    (multiple-value-bind (head chunks closed) (run-streaming response)
      (ok (equal '(200 (:content-type "text/event-stream"
                        :x-frame-options "DENY"
                        :content-security-policy "default-src 'self'"))
                 head))
      (ok (equal '("data: 1" "data: 2") chunks))
      (ok closed))
    (ok (= 1 (length (car log))))
    (ok (equal '(200 (:content-type "text/event-stream"
                      :x-frame-options "DENY"
                      :content-security-policy "default-src 'self'"))
               (second (first (car log))))
        "timing sits outside the headers: it saw the head with them")))

(deftest round-trip-error-mapped-inside-headers
  (let* ((app (clack-app
               (make-handler '(response-headers-handler error-handler clack-handler)
                             :app (lambda (env) (declare (ignore env)) (error 'test-error))
                             :error-function (lambda (request c)
                                               (declare (ignore request c))
                                               (list 500 (list :content-type "text/plain")
                                                     (list "Internal error")))
                             :response-headers '(:x-frame-options "DENY")))))
    (ok (equal '(500 (:content-type "text/plain" :x-frame-options "DENY") ("Internal error"))
               (funcall app (%env))))))

(deftest response-headers-handler-sits-outside-error-handler
  ;; #1: with ERROR-HANDLER outside, the mapped 500 went out without the
  ;; configured headers. RESPONSE-HEADERS-HANDLER inherits ERROR-HANDLER, so it
  ;; precedes it in every class precedence list and that order cannot be built.
  (ok (subtypep 'response-headers-handler 'error-handler))
  (ok (signals (make-handler '(error-handler response-headers-handler clack-handler)
                             :app (lambda (env) (declare (ignore env)) (error 'test-error))
                             :response-headers '(:x-frame-options "DENY"))))
  (let ((cpl (closer-mop:class-precedence-list
              (handler-class '(timing-handler response-headers-handler clack-handler)))))
    (ok (< (position (find-class 'response-headers-handler) cpl)
           (position (find-class 'error-handler) cpl)))))

(deftest response-headers-handler-alone-lets-errors-through
  (let ((app (clack-app
              (make-handler '(response-headers-handler clack-handler)
                            :app (lambda (env) (declare (ignore env)) (error 'test-error))
                            :response-headers '(:x-frame-options "DENY")))))
    (ok (signals (funcall app (%env)) 'test-error)
        "no :error-function: the inherited error layer declines")))

(deftest-parametrize response-headers-refuse-control-characters
    ((configured)
     :ids ("cr-lf-value" "lf-value" "nul-value" "cr-name" "odd-plist" "non-string-value")
     ((list :x-a (format nil "1~C~CSet-Cookie: x=1" (code-char 13) (code-char 10))))
     ((list :x-a (format nil "1~CX-B: 2" (code-char 10))))
     ((list :x-a (format nil "1~C" (code-char 0))))
     ((list (format nil "X-A~C" (code-char 13)) "1"))
     ((list :x-a))
     ((list :x-a #\a)))
  (ok (signals (make-handler '(response-headers-handler function-handler)
                             :function (constantly (list 200 '() '()))
                             :response-headers configured)
               'invalid-response-header))
  (let ((handler (make-handler '(response-headers-handler function-handler)
                               :function (constantly (list 200 '() '())))))
    (ok (signals (setf (response-headers-handler-headers handler) configured)
                 'invalid-response-header))
    (ok (null (response-headers-handler-headers handler)) "the old value stays")))

(defclass m-token-gate (handler) ())

(defmethod handle :around ((handler m-token-gate) (request clack-request))
  (if (getf (clack-request-env request) :token-ok)
      (call-next-method)
      (list 403 (list :content-type "text/plain") (list "Forbidden"))))

(deftest round-trip-short-circuit-still-gets-headers
  (let* ((calls 0)
         (app (clack-app
               (make-handler '(response-headers-handler m-token-gate clack-handler)
                             :app (lambda (env)
                                    (declare (ignore env))
                                    (incf calls)
                                    (list 200 '() (list "secret")))
                             :response-headers '(:x-frame-options "DENY")))))
    (ok (equal '(403 (:content-type "text/plain" :x-frame-options "DENY") ("Forbidden"))
               (funcall app (%env))))
    (ok (= 0 calls))
    (ok (equal '(200 (:x-frame-options "DENY") ("secret"))
               (funcall app (%env :token-ok t))))
    (ok (= 1 calls))))

(deftest lack-style-app-as-the-primary
  ;; A Lack-style middleware (a function from app to app) around an app; the
  ;; result is the primary of a CLACK-HANDLER, below protocol middleware.
  (let* ((lack-middleware (lambda (app)
                            (lambda (env)
                              (destructuring-bind (status headers body) (funcall app env)
                                (list status (append headers (list :x-lack "1")) body)))))
         (base (lambda (env)
                 (list 200 '() (list (if (env-request env) "has request" "no request")))))
         (app (clack-app (make-handler '(response-headers-handler clack-handler)
                                       :app (funcall lack-middleware base)
                                       :response-headers '(:x-frame-options "DENY")))))
    (ok (equal '(200 (:x-lack "1" :x-frame-options "DENY") ("has request"))
               (funcall app (%env))))))

(deftest-parametrize response-headers-merge
    ((configured headers expected)
     :ids ("added" "appended" "present-kept" "case-insensitive" "order" "none")
     ('(:x-frame-options "DENY") '() '(:x-frame-options "DENY"))
     ('(:x-frame-options "DENY") '(:content-type "text/html")
      '(:content-type "text/html" :x-frame-options "DENY"))
     ('(:content-type "text/plain") '(:content-type "text/html") '(:content-type "text/html"))
     ('("X-Frame-Options" "DENY") '(:x-frame-options "SAMEORIGIN") '(:x-frame-options "SAMEORIGIN"))
     ('(:a "1" :b "2" :c "3") '(:b "0") '(:b "0" :a "1" :c "3"))
     ('() '(:c "1") '(:c "1")))
  (let* ((inner (list 200 (copy-list headers) (list "body")))
         (handler (make-handler '(response-headers-handler function-handler)
                                :function (constantly inner)
                                :response-headers configured))
         (response (handle handler (make-instance 'clack-request :env (%env)))))
    (ok (equal (list 200 expected (list "body")) response))
    (ok (equal headers (second inner)) "the response's own header list is not modified")))

(deftest response-headers-accessor
  (let ((handler (make-handler '(response-headers-handler function-handler)
                               :function (constantly (list 200 '() '())))))
    (ok (null (response-headers-handler-headers handler)))
    (setf (response-headers-handler-headers handler) '(:x-a "1"))
    (ok (equal '(200 (:x-a "1") ())
               (handle handler (make-instance 'clack-request :env (%env)))))))

(deftest clack-mixins-keep-their-own-slots
  (let* ((app (lambda (env) (declare (ignore env)) (list 200 '() '())))
         (handler (make-handler '(response-headers-handler timing-handler error-handler clack-handler)
                                :app app
                                :response-headers '(:x-a "1")
                                :error-function (constantly :mapped))))
    (ok (eq app (clack-handler-app handler)))
    (ok (equal '(:x-a "1") (response-headers-handler-headers handler)))
    (ok (eq :mapped (funcall (error-handler-function handler) nil nil)))
    (ok (= (length (closer-mop:class-slots (class-of handler)))
           (reduce #'+ '(response-headers-handler timing-handler clack-handler)
                   :key (lambda (name) (length (closer-mop:class-slots (find-class name))))))
        "no two mixins share a slot (ERROR-HANDLER's are RESPONSE-HEADERS-HANDLER's)")
    (let ((request (make-instance 'clack-request :env (%env) :properties '(:p 1))))
      (ok (eql 1 (request-property request :p)))
      (ok (equal "/hello" (getf (clack-request-env request) :path-info))
          "the env and the property bag are separate slots"))))

(deftest adapter-mixin-is-a-pass-through-for-other-request-classes
  (let* ((response (list 200 (list :content-type "text/plain") (list "ok")))
         (handler (make-handler '(response-headers-handler function-handler)
                                :function (constantly response)
                                :response-headers '(:x-frame-options "DENY"))))
    (ok (eq response (handle handler (make-instance 'alpha-request)))
        "RESPONSE-HEADERS-HANDLER is specialized on CLACK-REQUEST")))
