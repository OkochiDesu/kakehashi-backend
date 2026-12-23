# 1つの PR の数字を、OpenTelemetry の形（OTLP の JSON）のトレースにする。send-metrics.sh が呼び出す。
# 入力: summarize-pr.jq が書いた JSON。引数: $trace（トレースの番号）

# 1秒より細かい時刻も受け取る（道具の時刻はミリ秒まである）
def nano: capture("^(?<s>[^.Z]+)([.](?<ms>[0-9]+))?Z$") | "\(.s + "Z" | fromdate)\(.ms // "" | . + "000000000"[length:])";
def text($key; $value): {key: $key, value: {stringValue: ($value | tostring)}};
# 区間の番号は8バイト。トレースの番号の後ろに、並び順を付けて決める
def span_id($n): $trace[:12] + ($n + 1 | tostring | "0000"[length:] + .);
def tool_id($run; $n): $trace[12:21] + ($run | tostring | "000"[length:] + .) + ($n | tostring | "0000"[length:] + .);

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
        + [.usage | to_entries[] | .key as $i | .value | (.finished_at | fromdate) as $end | (.tools // []) as $tools
          | "\($end - (.duration_ms / 1000 | floor))000000000" as $start
          | {traceId: $trace, spanId: span_id($i + 1), parentSpanId: span_id(0), name: .workflow, kind: 1,
             startTimeUnixNano: $start, endTimeUnixNano: "\($end)000000000",
             attributes: ($common + [
               text("langfuse.observation.type"; "generation"),
               text("langfuse.observation.model.name"; .models[0] // "不明"),
               text("langfuse.observation.cost_details"; {total: .cost_usd} | tojson),
               text("langfuse.observation.metadata.turns"; .turns)]
               # 道具の記録がない古い使用量では、0回と区別するため、回数を送らない
               + (if .tools == null then [] else [
                 text("langfuse.observation.metadata.tools"; $tools | length),
                 text("langfuse.observation.metadata.tool_errors"; [$tools[] | select(.status == "error")] | length),
                 text("langfuse.observation.metadata.tool_denials"; [$tools[] | select(.status == "denied")] | length)] end))},
            # 道具を1回使うごとに、1つの区間にする
            ($tools | to_entries[] | .key as $n | .value
              | (if .started_at then .started_at | nano else $start end) as $from
              | {traceId: $trace, spanId: tool_id($i; $n), parentSpanId: span_id($i + 1), kind: 1,
                 name: (.name + (if .command then ": \(.command)" else "" end)),
                 startTimeUnixNano: $from, endTimeUnixNano: (if .ended_at then .ended_at | nano else $from end),
                 attributes: ($common + [
                   text("langfuse.observation.type"; "tool"),
                   text("langfuse.observation.level"; {error: "ERROR", denied: "WARNING"}[.status] // "DEFAULT"),
                   text("langfuse.observation.metadata.status"; .status),
                   text("langfuse.observation.metadata.subagent"; .subagent)])})]
      )
    }]
  }]}
