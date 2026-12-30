structure Prom :> PROM =
struct
  type labels = (string * string) list

  type sample = { suffix : string, labels : labels, value : real }

  type metric = { name : string, help : string, typ : string, samples : sample list }

  fun esc s =
    String.translate (fn #"\"" => "\\\"" | #"\\" => "\\\\" | #"\n" => "\\n" | c => str c) s

  (* HELP text escapes only backslash and line feed; quotes stay as they are. *)
  fun escHelp s =
    String.translate (fn #"\\" => "\\\\" | #"\n" => "\\n" | c => str c) s

  fun fmtLabels [] = ""
    | fmtLabels ls = "{" ^ String.concatWith "," (List.map (fn (k,v) => k ^ "=\"" ^ esc v ^ "\"") ls) ^ "}"

  (* Real.fromString, but right on Poly/ML 5.9.2 for arm64 too: that returns
     half the value of many decimals that round to a power of two, such as
     2.220446049250313E~16 or 9223372036854775808.0. Text cut to 3 significant
     digits is not misread and is at most 1% low, which is enough to tell. Where
     Real.fromString is right this changes nothing. *)
  fun realFromString s =
    case Real.fromString s of
      NONE => NONE
    | SOME r =>
        if not (Real.== (Real.abs (#man (Real.toManExp r)), 0.5)) then SOME r
        else
          let
            fun cut (_, []) = []
              | cut (n, c :: cs) =
                  if c = #"e" orelse c = #"E" then c :: cs
                  else if not (Char.isDigit c) orelse (n = 0 andalso c = #"0")
                  then c :: cut (n, cs)
                  else (if n < 3 then c else #"0") :: cut (n + 1, cs)
          in
            case Real.fromString (String.implode (cut (0, String.explode s))) of
              SOME low => if Real.abs low > 1.5 * Real.abs r then SOME (2.0 * r) else SOME r
            | NONE => SOME r
          end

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
          in case realFromString s of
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
            then LargeInt.toString (Real.toLargeInt IEEEReal.TO_ZERO a)
            else fmtShortest a
      in sign ^ s end

  fun formatSampleLine (name, { suffix, labels, value }) =
    name ^ suffix ^ fmtLabels labels ^ " " ^ formatValue value ^ "\n"

  fun formatMetric { name, help, typ, samples } =
    "# HELP " ^ name ^ " " ^ escHelp help ^ "\n"
    ^ "# TYPE " ^ name ^ " " ^ typ ^ "\n"
    ^ String.concat (List.map (fn s => formatSampleLine (name, s)) samples)

  fun formatMetrics ms = String.concatWith "\n" (List.map formatMetric ms) ^ "\n"

  exception Invalid of string

  fun isNameStart c = Char.isAlpha c orelse c = #"_"

  fun validWith colonOk s =
    let
      fun start c = isNameStart c orelse (colonOk andalso c = #":")
      fun cont c = start c orelse Char.isDigit c
    in
      case String.explode s of
          [] => false
        | c :: rest => start c andalso List.all cont rest
    end

  fun validName s = validWith true s
  fun validLabelName s = validWith false s

  fun sample labels value = { suffix = "", labels = labels, value = value }

  fun checkName name =
    if validName name then () else raise Invalid ("invalid metric name: " ^ name)

  fun checkLabels [] = ()
    | checkLabels ((k, _) :: rest) =
        if not (validLabelName k) then raise Invalid ("invalid label name: " ^ k)
        else if List.exists (fn (k', _) => k' = k) rest then
          raise Invalid ("duplicate label name: " ^ k)
        else checkLabels rest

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
      fun checkObs { labels, buckets, sum, count } =
        (checkLabels labels;
         if List.exists (fn (k, _) => k = "le") labels
         then raise Invalid "reserved histogram label name: le" else ())
      val () = List.app checkObs observations
      fun obsSamples { labels, buckets, sum, count } =
        let (* The +Inf bucket is always generated from `count`, so a
               caller-supplied one is dropped rather than emitted twice. *)
            val finite = List.filter (fn (le, _) => not (Real.== (le, Real.posInf))) buckets
            val bucketSamples =
              List.map (fn (le, cumulative) =>
                { suffix = "_bucket", labels = ("le", formatValue le) :: labels,
                  value = cumulative }) finite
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
