# sml-prom

[![CI](https://github.com/sjqtentacles/sml-prom/actions/workflows/ci.yml/badge.svg)](https://github.com/sjqtentacles/sml-prom/actions/workflows/ci.yml)

Prometheus text exposition format for Standard ML. Formats metrics into the
plain-text format scraped by Prometheus and compatible tools (Grafana Agent,
VictoriaMetrics, etc.), with typed `counter`/`gauge`/`histogram` builders, name
validation, and Prometheus-correct float formatting.

## API

```sml
type labels = (string * string) list
type sample = { suffix : string, labels : labels, value : real }
type metric = { name : string, help : string, typ : string, samples : sample list }

val formatMetric  : metric -> string
val formatMetrics : metric list -> string
val formatValue   : real -> string
val sample        : labels -> real -> sample

exception Invalid of string
val validName      : string -> bool
val validLabelName : string -> bool

val counter : { name : string, help : string, samples : (labels * real) list } -> metric
val gauge   : { name : string, help : string, samples : (labels * real) list } -> metric

type histObs = { labels : labels, buckets : (real * real) list, sum : real, count : real }
val histogram : { name : string, help : string, observations : histObs list } -> metric
```

### Typed builders

```sml
val m = Prom.counter {
  name = "http_requests_total",
  help = "Total HTTP requests handled",
  samples = [ ([("method","GET"),("status","200")], 1027.0),
              ([("method","POST"),("status","200")], 342.0) ] }

print (Prom.formatMetric m)
(*
# HELP http_requests_total Total HTTP requests handled
# TYPE http_requests_total counter
http_requests_total{method="GET",status="200"} 1027
http_requests_total{method="POST",status="200"} 342
*)
```

`counter`/`gauge` validate the metric and label names, raising `Invalid` on
violations of `[a-zA-Z_][a-zA-Z0-9_]*` (metric names may also contain `:`).

### Histograms

```sml
val h = Prom.histogram {
  name = "request_duration_seconds",
  help = "Request latency",
  observations = [ { labels = [],
                     buckets = [(0.1, 1.0), (0.5, 3.0), (1.0, 4.0)],
                     sum = 1.2, count = 4.0 } ] }
(* emits _bucket{le="0.1"}, ... _bucket{le="+Inf"}, _sum, _count under one
   HELP/TYPE header *)
```

### Float formatting

`formatValue` matches Prometheus expectations: integral reals render without a
decimal point, negatives use a leading `-` (not SML's `~`), and non-finite
values render as `+Inf` / `-Inf` / `NaN`.

```sml
Prom.formatValue 1027.0          (* "1027"  *)
Prom.formatValue (~5.0)          (* "-5"    *)
Prom.formatValue Real.posInf     (* "+Inf"  *)
```

## Known limitations

- **Output only**: this library formats metrics for scraping; it does not
  implement a `/metrics` HTTP endpoint or a Prometheus pull server.
- Summary quantiles are not rendered (counter, gauge, and histogram are
  supported via the typed builders; `typ` may still be set verbatim on a hand-
  built `metric` for other types).
- Histogram buckets must be supplied with their cumulative counts; this library
  does not aggregate raw observations into buckets for you.

## Installing with smlpkg

```sh
smlpkg add github.com/sjqtentacles/sml-prom
smlpkg sync
```

Reference from your `.mlb`:

```
lib/github.com/sjqtentacles/sml-prom/prom.mlb
```

## Building and testing

```sh
make test        # MLton
make test-poly   # Poly/ML
make all-tests   # both
make clean
```

## Project layout

```
sml.pkg
Makefile
lib/github.com/sjqtentacles/sml-prom/
  prom.sig     PROM signature
  prom.sml     formatValue + counter/gauge/histogram + formatMetric(s)
  prom.mlb
test/
  test.sml     format, formatValue, validation, builders, histogram
```

## License

MIT. See [LICENSE](LICENSE).
