structure Prom :> PROM =
struct
  type labels = (string * string) list
  type metric = { name : string, help : string, typ : string, samples : (labels * real) list }

  fun esc s =
    String.translate (fn #"\"" => "\\\"" | #"\\" => "\\\\" | #"\n" => "\\n" | c => str c) s

  fun fmtLabels [] = ""
    | fmtLabels ls = "{" ^ String.concatWith "," (List.map (fn (k,v) => k ^ "=\"" ^ esc v ^ "\"") ls) ^ "}"

  fun formatSample (name, labels, value) =
    name ^ fmtLabels labels ^ " " ^ Real.toString value ^ "\n"

  fun formatMetric { name, help, typ, samples } =
    "# HELP " ^ name ^ " " ^ help ^ "\n"
    ^ "# TYPE " ^ name ^ " " ^ typ ^ "\n"
    ^ String.concat (List.map (fn (ls, v) => formatSample (name, ls, v)) samples)

  fun formatMetrics ms = String.concatWith "\n" (List.map formatMetric ms) ^ "\n"
end
