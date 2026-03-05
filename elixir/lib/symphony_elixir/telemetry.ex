defmodule SymphonyElixir.Telemetry do
  @moduledoc """
  Telemetry event helpers for the Symphony orchestrator.

  ## Events

  The following telemetry events are emitted:

    * `[:symphony, :poll, :start]` — Poll cycle started.
      * Measurements: `%{system_time: integer}`
      * Metadata: `%{}`

    * `[:symphony, :poll, :stop]` — Poll cycle completed.
      * Measurements: `%{duration: integer}` (milliseconds)
      * Metadata: `%{dispatched_count: integer, running_count: integer}`

    * `[:symphony, :dispatch, :start]` — Agent dispatched for an issue.
      * Measurements: `%{system_time: integer}`
      * Metadata: `%{issue_id: binary, identifier: binary}`

    * `[:symphony, :worker, :stop]` — Worker completed (normal or error).
      * Measurements: `%{duration: integer}` (milliseconds)
      * Metadata: `%{issue_id: binary, identifier: binary, reason: term}`

    * `[:symphony, :worker, :retry]` — Retry scheduled for an issue.
      * Measurements: `%{count: 1}`
      * Metadata: `%{issue_id: binary, identifier: binary, attempt: integer}`

    * `[:symphony, :codex, :tokens]` — Token usage update from Codex.
      * Measurements: `%{input_tokens: integer, output_tokens: integer, total_tokens: integer}`
      * Metadata: `%{issue_id: binary}`

    * `[:symphony, :reconciliation, :stop]` — Reconciliation cycle completed.
      * Measurements: `%{system_time: integer}`
      * Metadata: `%{running_count: integer}`
  """

  @prefix [:symphony]

  @doc "Emit a poll cycle start event."
  @spec poll_start(map()) :: :ok
  def poll_start(metadata) do
    :telemetry.execute(@prefix ++ [:poll, :start], %{system_time: System.system_time()}, metadata)
  end

  @doc "Emit a poll cycle stop event with duration in milliseconds."
  @spec poll_stop(integer(), map()) :: :ok
  def poll_stop(duration_ms, metadata) do
    :telemetry.execute(@prefix ++ [:poll, :stop], %{duration: duration_ms}, metadata)
  end

  @doc "Emit an agent dispatch event."
  @spec dispatch(map()) :: :ok
  def dispatch(metadata) do
    :telemetry.execute(
      @prefix ++ [:dispatch, :start],
      %{system_time: System.system_time()},
      metadata
    )
  end

  @doc "Emit a worker stop event with duration in milliseconds."
  @spec worker_stop(integer(), map()) :: :ok
  def worker_stop(duration_ms, metadata) do
    :telemetry.execute(@prefix ++ [:worker, :stop], %{duration: duration_ms}, metadata)
  end

  @doc "Emit a worker retry event."
  @spec worker_retry(map()) :: :ok
  def worker_retry(metadata) do
    :telemetry.execute(@prefix ++ [:worker, :retry], %{count: 1}, metadata)
  end

  @doc "Emit a codex token usage event."
  @spec codex_tokens(map(), map()) :: :ok
  def codex_tokens(measurements, metadata) do
    :telemetry.execute(@prefix ++ [:codex, :tokens], measurements, metadata)
  end

  @doc "Emit a reconciliation stop event."
  @spec reconciliation_stop(map()) :: :ok
  def reconciliation_stop(metadata) do
    :telemetry.execute(
      @prefix ++ [:reconciliation, :stop],
      %{system_time: System.system_time()},
      metadata
    )
  end
end
