(* prom.sig — Prometheus text exposition format. *)

signature PROM =
sig
  type labels = (string * string) list
  type metric = { name : string, help : string, typ : string, samples : (labels * real) list }

  val formatMetric : metric -> string
  val formatMetrics : metric list -> string
end
