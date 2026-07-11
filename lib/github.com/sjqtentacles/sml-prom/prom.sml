structure Prom :> PROM =
struct
  type labels = (string * string) list

  type sample = { suffix : string, labels : labels, value : real }

  type metric = { name : string, help : string, typ : string, samples : sample list }

  fun esc s =
    String.translate (fn #"\"" => "\\\"" | #"\\" => "\\\\" | #"\n" => "\\n" | c => str c) s

  fun fmtLabels [] = ""
    | fmtLabels ls = "{" ^ String.concatWith "," (List.map (fn (k,v) => k ^ "=\"" ^ esc v ^ "\"") ls) ^ "}"

  (* The shortest fixed-decimal representation of `a` (>= 0.0) that reparses
     to the same real: search FIX(0), FIX(1), ... and stop at the first
     round-trip. Unlike Real.toString, this is byte-identical across MLton
     and Poly/ML (they agree on Real.fmt but not on shortest-repr choices).
     Only a value whose exact decimal needs more than 15 fixed digits (very
     small or very large non-integral magnitudes) falls back to scientific
     notation, which the two compilers also render identically. *)
  fun fmtShortest a =
    let
      fun tryDigits n =
        if n > 15 then NONE
        else
          let val s = Real.fmt (StringCvt.FIX (SOME n)) a
          in case Real.fromString s of
                 SOME a' => if Real.== (a', a) then SOME s else tryDigits (n + 1)
               | NONE => tryDigits (n + 1)
          end
    in
      case tryDigits 0 of
          SOME s => s
        | NONE =>
            String.translate (fn #"~" => "-" | #"E" => "e" | c => str c)
              (Real.fmt (StringCvt.SCI (SOME 16)) a)
    end

  (* Prometheus float formatting: bare integers for integral values, a leading
     "-" rather than SML's "~", and +Inf/-Inf/NaN for non-finite values. *)
  fun formatValue v =
    if Real.isNan v then "NaN"
    else if Real.== (v, Real.posInf) then "+Inf"
    else if Real.== (v, Real.negInf) then "-Inf"
    else
      let val sign = if v < 0.0 then "-" else ""
          val a = Real.abs v
          val s =
            if Real.== (a, Real.realFloor a) andalso a < 1E15
            then Int.toString (Real.trunc a)
            else fmtShortest a
      in sign ^ s end

  fun formatSampleLine (name, { suffix, labels, value }) =
    name ^ suffix ^ fmtLabels labels ^ " " ^ formatValue value ^ "\n"

  fun formatMetric { name, help, typ, samples } =
    "# HELP " ^ name ^ " " ^ help ^ "\n"
    ^ "# TYPE " ^ name ^ " " ^ typ ^ "\n"
    ^ String.concat (List.map (fn s => formatSampleLine (name, s)) samples)

  fun formatMetrics ms = String.concatWith "\n" (List.map formatMetric ms) ^ "\n"

  exception Invalid of string

  fun isNameStart c = Char.isAlpha c orelse c = #"_"
  fun isNameCont c = Char.isAlphaNum c orelse c = #"_"

  fun validWith colonOk s =
    case String.explode s of
        [] => false
      | c :: rest =>
          isNameStart c
          andalso List.all (fn ch => isNameCont ch orelse (colonOk andalso ch = #":")) rest

  fun validName s = validWith true s
  fun validLabelName s = validWith false s

  fun sample labels value = { suffix = "", labels = labels, value = value }

  fun checkName name =
    if validName name then () else raise Invalid ("invalid metric name: " ^ name)

  fun checkLabels labels =
    List.app (fn (k, _) =>
      if validLabelName k then () else raise Invalid ("invalid label name: " ^ k)) labels

  fun simpleMetric (typ, { name, help, samples }) =
    (checkName name;
     List.app (fn (ls, _) => checkLabels ls) samples;
     { name = name, help = help, typ = typ,
       samples = List.map (fn (ls, v) => { suffix = "", labels = ls, value = v }) samples })

  fun counter args = simpleMetric ("counter", args)
  fun gauge args = simpleMetric ("gauge", args)

  type histObs = { labels : labels, buckets : (real * real) list, sum : real, count : real }

  fun histogram { name, help, observations } =
    let
      val () = checkName name
      val () = List.app (fn { labels, ... } => checkLabels labels) observations
      fun obsSamples { labels, buckets, sum, count } =
        let val bucketSamples =
              List.map (fn (le, cumulative) =>
                { suffix = "_bucket", labels = ("le", formatValue le) :: labels,
                  value = cumulative }) buckets
            val infSample =
              { suffix = "_bucket", labels = ("le", "+Inf") :: labels, value = count }
            val sumSample = { suffix = "_sum", labels = labels, value = sum }
            val countSample = { suffix = "_count", labels = labels, value = count }
        in bucketSamples @ [infSample, sumSample, countSample] end
    in
      { name = name, help = help, typ = "histogram",
        samples = List.concat (List.map obsSamples observations) }
    end
end
