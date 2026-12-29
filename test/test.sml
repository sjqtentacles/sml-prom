structure Tests =
struct
  open Harness
  structure P = Prom
  fun contains needle hay =
    let val n = String.size needle val h = String.size hay
        fun loop i = i + n <= h andalso (String.substring (hay, i, n) = needle orelse loop (i + 1))
    in n = 0 orelse loop 0 end
  fun run () =
  let
    val m = { name = "http_requests_total", help = "Total HTTP requests",
              typ = "counter", samples = [P.sample [("method","GET"),("code","200")] 1027.0,
                                          P.sample [("method","POST"),("code","200")] 3.0] }
    val out = P.formatMetric m
    val () = section "Prometheus text format"
    val () = check "contains HELP" (contains "# HELP http_requests_total" out)
    val () = check "contains TYPE" (contains "# TYPE http_requests_total counter" out)
    val () = check "contains sample" (contains "http_requests_total{method=\"GET\",code=\"200\"} 1027" out)
    val () = check "round-trip structure" (String.size out > 0)

    val () = section "formatValue"
    val () = checkString "integer-valued real" ("1027", P.formatValue 1027.0)
    val () = checkString "zero" ("0", P.formatValue 0.0)
    val () = check "negative formatted with dash"
               (String.isPrefix "-" (P.formatValue (~5.0)))
    val () = check "fractional retained"
               (contains "." (P.formatValue 3.14))
    val () = checkString "positive infinity" ("+Inf", P.formatValue Real.posInf)
    val () = checkString "negative infinity" ("-Inf", P.formatValue Real.negInf)
    val () = checkString "nan" ("NaN", P.formatValue (0.0 / 0.0))

    val () = section "name validation"
    val () = checkBool "valid metric name" (true, P.validName "http_requests_total")
    val () = checkBool "metric name with colon" (true, P.validName "app:requests:rate")
    val () = checkBool "leading digit invalid" (false, P.validName "1foo")
    val () = checkBool "empty invalid" (false, P.validName "")
    val () = checkBool "dash invalid" (false, P.validName "foo-bar")
    val () = checkBool "valid label name" (true, P.validLabelName "method")
    val () = checkBool "label colon invalid" (false, P.validLabelName "a:b")

    val () = section "counter / gauge builders"
    val c = P.counter { name = "hits_total", help = "hits", samples = [([], 5.0)] }
    val cOut = P.formatMetric c
    val () = check "counter TYPE" (contains "# TYPE hits_total counter" cOut)
    val () = check "counter sample value" (contains "hits_total 5" cOut)
    val g = P.gauge { name = "temp_celsius", help = "temp", samples = [([], 21.5)] }
    val () = check "gauge TYPE" (contains "# TYPE temp_celsius gauge" (P.formatMetric g))
    val () = checkRaises "counter rejects bad name"
               (fn () => P.counter { name = "1bad", help = "x", samples = [] })
    val () = checkRaises "gauge rejects bad label"
               (fn () => P.gauge { name = "ok", help = "x", samples = [([("a:b","v")], 1.0)] })

    val () = section "histogram builder"
    val h = P.histogram
      { name = "req_duration_seconds", help = "latency",
        observations = [ { labels = [],
                           buckets = [(0.1, 1.0), (0.5, 3.0), (1.0, 4.0)],
                           sum = 1.2, count = 4.0 } ] }
    val hOut = P.formatMetric h
    val () = check "histogram TYPE"
               (contains "# TYPE req_duration_seconds histogram" hOut)
    val () = check "bucket le=0.1"
               (contains "req_duration_seconds_bucket{le=\"0.1\"} 1" hOut)
    val () = check "bucket le=0.5"
               (contains "req_duration_seconds_bucket{le=\"0.5\"} 3" hOut)
    val () = check "bucket +Inf"
               (contains "req_duration_seconds_bucket{le=\"+Inf\"} 4" hOut)
    val () = check "histogram sum"
               (contains "req_duration_seconds_sum" hOut)
    val () = check "histogram count 4"
               (contains "req_duration_seconds_count 4" hOut)

    val () = section "large integral values"
    (* Report an unexpected exception as a failed check, not an aborted run. *)
    fun attempt f = f () handle e => "raised " ^ exnName e
    val () = checkString "2^31 - 1" ("2147483647", attempt (fn () => P.formatValue 2147483647.0))
    val () = checkString "2^31" ("2147483648", attempt (fn () => P.formatValue 2147483648.0))
    val () = checkString "-2^31" ("-2147483648", attempt (fn () => P.formatValue ~2147483648.0))
    val () = checkString "-2^31 - 1" ("-2147483649", attempt (fn () => P.formatValue ~2147483649.0))
    val () = checkString "10^15 - 1" ("999999999999999", attempt (fn () => P.formatValue 999999999999999.0))
    val () = checkString "10^15" ("1000000000000000", attempt (fn () => P.formatValue 1E15))

    val () = section "HELP escaping"
    val () = checkString "line feed and backslash escaped, quote kept"
               ("# HELP m a\\nb\\\\c\"d\n# TYPE m gauge\n",
                P.formatMetric { name = "m", help = "a\nb\\c\"d", typ = "gauge", samples = [] })

    val () = section "metric names starting with a colon"
    val () = checkBool "leading colon valid" (true, P.validName ":up")
    val () = checkBool "lone colon valid" (true, P.validName ":")
    val () = checkBool "digit after leading colon" (true, P.validName ":1")
    val () = checkBool "label with leading colon invalid" (false, P.validLabelName ":up")
    val () = checkString "counter accepts leading colon"
               ("# HELP :up h\n# TYPE :up counter\n:up 1\n",
                attempt (fn () => P.formatMetric
                  (P.counter { name = ":up", help = "h", samples = [([], 1.0)] })))

    val () = section "label sets"
    fun raisesInvalid name f =
      check name ((ignore (f ()); false) handle P.Invalid _ => true | _ => false)
    fun hist labels buckets =
      P.histogram { name = "h", help = "h",
                    observations = [ { labels = labels, buckets = buckets,
                                       sum = 1.0, count = 3.0 } ] }
    val () = raisesInvalid "counter rejects a repeated label"
               (fn () => P.counter { name = "c", help = "h",
                                     samples = [([("a","1"),("a","2")], 5.0)] })
    val () = raisesInvalid "gauge rejects a non-adjacent repeated label"
               (fn () => P.gauge { name = "g", help = "h",
                                   samples = [([("a","1"),("b","2"),("a","1")], 5.0)] })
    val () = raisesInvalid "histogram rejects a repeated label"
               (fn () => hist [("a","1"),("a","2")] [(0.1, 1.0)])
    val () = raisesInvalid "histogram rejects the reserved label le"
               (fn () => hist [("le","x")] [(0.1, 1.0)])
    val () = checkString "same label name in different samples is fine"
               ("# HELP c h\n# TYPE c counter\nc{a=\"1\"} 5\nc{a=\"2\"} 6\n",
                P.formatMetric (P.counter { name = "c", help = "h",
                                            samples = [([("a","1")], 5.0), ([("a","2")], 6.0)] }))
    val () = checkString "le is an ordinary label on a counter"
               ("# HELP c h\n# TYPE c counter\nc{le=\"1\"} 5\n",
                P.formatMetric (P.counter { name = "c", help = "h",
                                            samples = [([("le","1")], 5.0)] }))

    val () = section "histogram +Inf bucket"
    val expected =
      "# HELP h h\n# TYPE h histogram\nh_bucket{le=\"1\"} 2\n\
      \h_bucket{le=\"+Inf\"} 3\nh_sum 1\nh_count 3\n"
    val () = checkString "generated when absent"
               (expected, P.formatMetric (hist [] [(1.0, 2.0)]))
    val () = checkString "emitted once when supplied"
               (expected, P.formatMetric (hist [] [(1.0, 2.0), (Real.posInf, 3.0)]))

    (* Poly/ML 5.9.2 reads these decimals as half their value. *)
    val () = section "large powers of two"
    val () = checkString "2^63" ("9223372036854775808", P.formatValue (Math.pow (2.0, 63.0)))
    val () = checkString "-2^63" ("-9223372036854775808", P.formatValue (~ (Math.pow (2.0, 63.0))))
  in Harness.run () end
end
