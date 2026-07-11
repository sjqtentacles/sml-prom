(* demo.sml - Prometheus text exposition: a counter, a gauge, and a histogram
   rendered together with formatMetrics, formatValue on a few representative
   reals (including the non-finite cases), name validation, and the Invalid
   exception raised by a bad metric name. Deterministic: identical output on
   every run and both compilers. *)

structure P = Prom

val counter = P.counter
  { name = "http_requests_total", help = "Total HTTP requests handled",
    samples = [ ([("method", "GET"), ("status", "200")], 1027.0),
                ([("method", "POST"), ("status", "200")], 342.0) ] }

val gauge = P.gauge
  { name = "temp_celsius", help = "Current temperature",
    samples = [ ([("room", "server")], 21.5) ] }

val hist = P.histogram
  { name = "request_duration_seconds", help = "Request latency",
    observations = [ { labels = [], buckets = [(0.1, 1.0), (0.5, 3.0), (1.0, 4.0)],
                        sum = 1.2, count = 4.0 } ] }

val () = print "Rendered metrics (counter, gauge, histogram):\n"
val () = print (P.formatMetrics [counter, gauge, hist])

val () = print "formatValue on representative reals:\n"
val () =
  List.app (fn r => print ("  " ^ P.formatValue r ^ "\n"))
    [1027.0, ~5.0, 21.5, Real.posInf, Real.negInf, 0.0 / 0.0]

val () = print "\nName validation:\n"
val () = print ("  validName \"http_requests_total\" = "
                ^ Bool.toString (P.validName "http_requests_total") ^ "\n")
val () = print ("  validName \"1bad\"                 = "
                ^ Bool.toString (P.validName "1bad") ^ "\n")
val () = print ("  validLabelName \"a:b\"             = "
                ^ Bool.toString (P.validLabelName "a:b") ^ "\n")

val () = print "\nInvalid metric name raises Invalid:\n"
val () =
  (P.counter { name = "1bad", help = "x", samples = [] };
   print "  (no exception raised)\n")
  handle P.Invalid msg => print ("  caught: " ^ msg ^ "\n")
