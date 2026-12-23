# 1つの PR の数字を、OpenTelemetry の形（OTLP の JSON）のトレースにする。send-metrics.sh が呼び出す。
# 入力: summarize-pr.jq が書いた JSON。引数: $trace（トレースの番号）

def nano: fromdate | "\(.)000000000";
def text($key; $value): {key: $key, value: {stringValue: ($value | tostring)}};
# 区間の番号は8バイト。トレースの番号の後ろに、並び順を付けて決める
def span_id($n): $trace[:12] + ($n + 1 | tostring | "0000"[length:] + .);

. as $pr
# Langfuse は、トレースの項目で絞り込めるように、すべての区間に同じ項目を付けることを求めている
| [ text("langfuse.trace.name"; "PR #\(.pr)"),
    text("langfuse.environment"; "github"),
    {key: "langfuse.trace.tags", value: {arrayValue: {values: [{stringValue: .made_by}]}}},
    text("langfuse.trace.metadata.pr"; .pr),
    text("langfuse.trace.metadata.issue"; .issue // "なし"),
    text("langfuse.trace.metadata.made_by"; .made_by)
  ] as $common
| {resourceSpans: [{
    resource: {attributes: [text("service.name"; "kakehashi-backend")]},
    scopeSpans: [{
      scope: {name: "record-metrics"},
      spans: (
        [{traceId: $trace, spanId: span_id(0), name: "依頼からマージまで", kind: 1,
          startTimeUnixNano: (.started_at | nano), endTimeUnixNano: (.merged_at | nano),
          attributes: ($common + [text("langfuse.observation.type"; "span")])}]
        + [.usage | to_entries[] | .key as $i | .value | (.finished_at | fromdate) as $end
          | {traceId: $trace, spanId: span_id($i + 1), parentSpanId: span_id(0), name: .workflow, kind: 1,
             startTimeUnixNano: "\($end - (.duration_ms / 1000 | floor))000000000", endTimeUnixNano: "\($end)000000000",
             attributes: ($common + [
               text("langfuse.observation.type"; "generation"),
               text("langfuse.observation.model.name"; .models[0] // "不明"),
               text("langfuse.observation.cost_details"; {total: .cost_usd} | tojson),
               text("langfuse.observation.metadata.turns"; .turns)])}]
      )
    }]
  }]}
