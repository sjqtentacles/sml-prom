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
  in Harness.run () end
end
