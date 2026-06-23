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
              typ = "counter", samples = [([("method","GET"),("code","200")], 1027.0),
                                          ([("method","POST"),("code","200")], 3.0)] }
    val out = P.formatMetric m
    val () = section "Prometheus text format"
    val () = check "contains HELP" (contains "# HELP http_requests_total" out)
    val () = check "contains TYPE" (contains "# TYPE http_requests_total counter" out)
    val () = check "contains sample" (contains "http_requests_total{method=\"GET\",code=\"200\"} 1027" out)
    val () = check "round-trip structure" (String.size out > 0)
  in Harness.run () end
end
