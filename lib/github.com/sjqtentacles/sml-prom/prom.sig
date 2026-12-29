(* prom.sig — Prometheus text exposition format. *)

signature PROM =
sig
  type labels = (string * string) list

  (* A single emitted line. `suffix` is appended to the metric family name
     (e.g. "_bucket", "_sum", "_count" for histograms; "" for simple metrics). *)
  type sample = { suffix : string, labels : labels, value : real }

  type metric = { name : string, help : string, typ : string, samples : sample list }

  val formatMetric : metric -> string
  val formatMetrics : metric list -> string

  (* Format a real the way Prometheus expects: integers as bare integers, a
     leading "-" (not SML's "~"), and "+Inf"/"-Inf"/"NaN" for non-finite values. *)
  val formatValue : real -> string

  (* Metric and label name validity: [a-zA-Z_][a-zA-Z0-9_]* (metric names may
     also contain ':', in any position). Raises `Invalid` from the builders
     below on a bad name. *)
  exception Invalid of string
  val validName      : string -> bool   (* metric name (':' allowed)  *)
  val validLabelName : string -> bool   (* label name (no ':')        *)

  (* Convenience to build a plain (suffix-less) sample. *)
  val sample : labels -> real -> sample

  (* Typed builders. Each validates its name and label names, raising `Invalid`
     on a bad name or on a label name repeated within one label set. *)
  val counter : { name : string, help : string, samples : (labels * real) list } -> metric
  val gauge   : { name : string, help : string, samples : (labels * real) list } -> metric

  (* A histogram observation set for one label combination. *)
  type histObs = { labels : labels, buckets : (real * real) list, sum : real, count : real }

  (* `histogram {name, help, observations}` renders, per observation, the
     cumulative `_bucket{le="..."}` series (plus the `+Inf` bucket), `_sum`, and
     `_count`, all under one HELP/TYPE header. The `+Inf` bucket always comes
     from `count`: an infinite bound in `buckets` is dropped. `le` is reserved,
     so using it in `labels` raises `Invalid`. *)
  val histogram : { name : string, help : string, observations : histObs list } -> metric
end
