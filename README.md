# sml-prom

[![CI](https://github.com/sjqtentacles/sml-prom/actions/workflows/ci.yml/badge.svg)](https://github.com/sjqtentacles/sml-prom/actions/workflows/ci.yml)

Prometheus text exposition format for Standard ML. Formats metrics into the
plain-text format scraped by Prometheus and compatible tools (Grafana Agent,
VictoriaMetrics, etc.).

## API sketch

```sml
(* Define a metric *)
val m : Prom.metric = {
  name    = "http_requests_total",
  help    = "Total HTTP requests handled",
  typ     = "counter",
  samples = [
    ([("method", "GET"),  ("status", "200")], 1027.0),
    ([("method", "POST"), ("status", "200")],  342.0),
    ([("method", "GET"),  ("status", "404")],   15.0)
  ]
}

(* Render as Prometheus text exposition *)
val text : string = Prom.formatMetric m
(*
# HELP http_requests_total Total HTTP requests handled
# TYPE http_requests_total counter
http_requests_total{method="GET",status="200"} 1027.0
http_requests_total{method="POST",status="200"} 342.0
http_requests_total{method="GET",status="404"} 15.0
*)

(* Render multiple metrics at once *)
val page : string = Prom.formatMetrics [m, otherMetric]
```

## Types

```sml
type labels = (string * string) list
type metric = { name : string, help : string, typ : string,
                samples : (labels * real) list }
```

## Known limitations

- **Output only**: this library formats metrics for scraping; it does not
  implement a `/metrics` HTTP endpoint or a Prometheus pull server.
- No histogram or summary quantile rendering (only gauge and counter semantics
  are meaningfully supported via `samples`).
- Label name validation (must match `[a-zA-Z_][a-zA-Z0-9_]*`) is not enforced;
  invalid label names produce invalid exposition output.
- `typ` is written verbatim — use `"counter"`, `"gauge"`, `"histogram"`, or
  `"summary"` per the Prometheus data model.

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
  prom.sml     formatMetric / formatMetrics
  prom.mlb
test/
  test.sml     format correctness tests
```

## License

MIT. See [LICENSE](LICENSE).
