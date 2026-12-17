# middleware-headers

`response-headers-handler`, a [middleware-protocol](https://github.com/egao1980/middleware-protocol) mixin: adds configured response headers that the response does not have yet.

- `:response-headers`: a plist of names and values. Names compare with `string-equal`; the response's own lists are not modified.
- Also adds them to streamed heads and to answers an inner layer gave without reaching the primary (a 403 from a gate).
- Sits outside `error-handler`: the class inherits it, so 500s made from conditions carry the headers too. Listing `error-handler` first is an error when the handler class is built. With no `:error-function` the inherited layer lets conditions through.
- `:response-headers` is checked when set: `invalid-response-header` unless it is a plist of names and strings or integers with no CR, LF or NUL.
- Package `middleware-headers`, nickname `stack-middleware-headers`. The file header of `src/headers.lisp` is the specification.
- HTTP request accessors are Clack-specific for now: the mixin applies to `clack-request` from [middleware-backend-clack](https://github.com/egao1980/middleware-backend-clack) and passes other requests through. A later slice makes this backend-neutral.

```lisp
(asdf:load-system "middleware-headers")

(stack-middleware-clack:clack-app
 (stack-middleware:make-handler '(stack-middleware-headers:response-headers-handler
                                  stack-middleware-clack:clack-handler)
                                :app #'my-clack-app
                                :response-headers '(:x-frame-options "DENY")))
```

From [middleware-protocol 0.2.0](https://github.com/egao1980/middleware-protocol/tree/3b89e54373479b28f43eba09bcf05bcc4db93d9e) (`src/clack.lisp`), moved with no behaviour change. The tests load [middleware-timing](https://github.com/egao1980/middleware-timing) for the round trips.

```sh
cl-repo test --system middleware-headers
```

## License

MIT, see [LICENSE](LICENSE).
