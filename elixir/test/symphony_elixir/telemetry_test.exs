defmodule SymphonyElixir.TelemetryTest do
  use SymphonyElixir.TestSupport

  defp attach_telemetry(event_name, test_pid) do
    handler_id = "test-#{inspect(event_name)}-#{System.unique_integer([:positive])}"

    :telemetry.attach(
      handler_id,
      event_name,
      fn event, measurements, metadata, _config ->
        send(test_pid, {:telemetry_event, event, measurements, metadata})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler_id) end)
    handler_id
  end

  test "poll cycle emits poll start and stop telemetry events" do
    attach_telemetry([:symphony, :poll, :start], self())
    attach_telemetry([:symphony, :poll, :stop], self())

    write_workflow_file!(Workflow.workflow_file_path(), tracker_kind: "memory")
    Application.put_env(:symphony_elixir, :memory_tracker_issues, [])

    orchestrator_name = Module.concat(__MODULE__, :PollTelemetry)
    {:ok, pid} = Orchestrator.start_link(name: orchestrator_name)

    on_exit(fn ->
      if Process.alive?(pid), do: Process.exit(pid, :normal)
    end)

    assert_receive {:telemetry_event, [:symphony, :poll, :start], %{system_time: _}, _}, 5_000
    assert_receive {:telemetry_event, [:symphony, :poll, :stop], %{duration: duration}, metadata}, 5_000

    assert is_integer(duration)
    assert duration >= 0
    assert is_integer(metadata.running_count)
    assert is_integer(metadata.dispatched_count)
  end

  test "worker stop emits telemetry event on normal exit" do
    attach_telemetry([:symphony, :worker, :stop], self())

    orchestrator_name = Module.concat(__MODULE__, :WorkerStopTelemetry)
    {:ok, pid} = Orchestrator.start_link(name: orchestrator_name)

    on_exit(fn ->
      if Process.alive?(pid), do: Process.exit(pid, :normal)
    end)

    issue_id = "telemetry-worker-stop"
    issue = %Issue{
      id: issue_id,
      identifier: "MT-TEL-1",
      title: "Telemetry worker stop test",
      state: "In Progress"
    }

    initial_state = :sys.get_state(pid)
    process_ref = make_ref()

    running_entry = %{
      pid: self(),
      ref: process_ref,
      identifier: issue.identifier,
      issue: issue,
      session_id: nil,
      turn_count: 0,
      last_codex_message: nil,
      last_codex_timestamp: nil,
      last_codex_event: nil,
      started_at: DateTime.utc_now(),
      attempt: nil
    }

    :sys.replace_state(pid, fn _ ->
      initial_state
      |> Map.put(:running, %{issue_id => running_entry})
      |> Map.put(:claimed, MapSet.put(initial_state.claimed, issue_id))
    end)

    # Simulate worker exit via :DOWN message
    send(pid, {:DOWN, process_ref, :process, self(), :normal})

    assert_receive {:telemetry_event, [:symphony, :worker, :stop], %{duration: duration},
                    %{issue_id: ^issue_id, reason: :normal}},
                   5_000

    assert is_integer(duration)
    assert duration >= 0
  end

  test "codex token update emits telemetry event" do
    attach_telemetry([:symphony, :codex, :tokens], self())

    orchestrator_name = Module.concat(__MODULE__, :TokenTelemetry)
    {:ok, pid} = Orchestrator.start_link(name: orchestrator_name)

    on_exit(fn ->
      if Process.alive?(pid), do: Process.exit(pid, :normal)
    end)

    issue_id = "telemetry-tokens"
    issue = %Issue{
      id: issue_id,
      identifier: "MT-TEL-2",
      title: "Telemetry token test",
      state: "In Progress"
    }

    initial_state = :sys.get_state(pid)

    running_entry = %{
      pid: self(),
      ref: make_ref(),
      identifier: issue.identifier,
      issue: issue,
      session_id: "thread-1-turn-1",
      turn_count: 1,
      last_codex_message: nil,
      last_codex_timestamp: nil,
      last_codex_event: nil,
      started_at: DateTime.utc_now(),
      attempt: nil,
      codex_input_tokens: 0,
      codex_output_tokens: 0,
      codex_total_tokens: 0,
      codex_last_reported_input_tokens: 0,
      codex_last_reported_output_tokens: 0,
      codex_last_reported_total_tokens: 0
    }

    :sys.replace_state(pid, fn _ ->
      initial_state
      |> Map.put(:running, %{issue_id => running_entry})
      |> Map.put(:claimed, MapSet.put(initial_state.claimed, issue_id))
    end)

    # Use the same token update format as orchestrator_status_test.exs
    send(
      pid,
      {:codex_worker_update, issue_id,
       %{
         event: :notification,
         payload: %{
           "method" => "thread/tokenUsage/updated",
           "params" => %{
             "tokenUsage" => %{
               "total" => %{"inputTokens" => 100, "outputTokens" => 50, "totalTokens" => 150}
             }
           }
         },
         timestamp: DateTime.utc_now()
       }}
    )

    assert_receive {:telemetry_event, [:symphony, :codex, :tokens],
                    %{input_tokens: 100, output_tokens: 50, total_tokens: 150},
                    %{issue_id: ^issue_id}},
                   5_000
  end

  test "retry emits worker_retry telemetry event" do
    attach_telemetry([:symphony, :worker, :retry], self())

    orchestrator_name = Module.concat(__MODULE__, :RetryTelemetry)
    {:ok, pid} = Orchestrator.start_link(name: orchestrator_name)

    on_exit(fn ->
      if Process.alive?(pid), do: Process.exit(pid, :normal)
    end)

    issue_id = "telemetry-retry"
    issue = %Issue{
      id: issue_id,
      identifier: "MT-TEL-3",
      title: "Telemetry retry test",
      state: "In Progress"
    }

    initial_state = :sys.get_state(pid)
    process_ref = make_ref()

    running_entry = %{
      pid: self(),
      ref: process_ref,
      identifier: issue.identifier,
      issue: issue,
      session_id: nil,
      turn_count: 0,
      last_codex_message: nil,
      last_codex_timestamp: nil,
      last_codex_event: nil,
      started_at: DateTime.utc_now(),
      attempt: nil
    }

    :sys.replace_state(pid, fn _ ->
      initial_state
      |> Map.put(:running, %{issue_id => running_entry})
      |> Map.put(:claimed, MapSet.put(initial_state.claimed, issue_id))
    end)

    # Simulate abnormal worker exit to trigger retry
    send(pid, {:DOWN, process_ref, :process, self(), :boom})

    assert_receive {:telemetry_event, [:symphony, :worker, :retry], %{count: 1},
                    %{issue_id: ^issue_id, attempt: _}},
                   5_000
  end

  test "reconciliation emits telemetry event" do
    attach_telemetry([:symphony, :reconciliation, :stop], self())

    write_workflow_file!(Workflow.workflow_file_path(), tracker_kind: "memory")
    Application.put_env(:symphony_elixir, :memory_tracker_issues, [])

    orchestrator_name = Module.concat(__MODULE__, :ReconcileTelemetry)
    {:ok, pid} = Orchestrator.start_link(name: orchestrator_name)

    on_exit(fn ->
      if Process.alive?(pid), do: Process.exit(pid, :normal)
    end)

    # Reconciliation runs as part of the poll cycle
    assert_receive {:telemetry_event, [:symphony, :reconciliation, :stop], %{system_time: _},
                    %{running_count: 0}},
                   5_000
  end

  test "dispatch emits telemetry event when issue is dispatched" do
    attach_telemetry([:symphony, :dispatch, :start], self())

    workspace_root =
      Path.join(
        System.tmp_dir!(),
        "symphony-telemetry-dispatch-#{System.unique_integer([:positive])}"
      )

    try do
      issue = %Issue{
        id: "dispatch-tel-1",
        identifier: "MT-TEL-4",
        title: "Dispatch telemetry test",
        description: "Test",
        state: "Todo",
        priority: 1,
        url: "https://example.org"
      }

      write_workflow_file!(Workflow.workflow_file_path(),
        tracker_kind: "memory",
        workspace_root: workspace_root,
        codex_command: "echo done"
      )

      Application.put_env(:symphony_elixir, :memory_tracker_issues, [issue])

      orchestrator_name = Module.concat(__MODULE__, :DispatchTelemetry)
      {:ok, pid} = Orchestrator.start_link(name: orchestrator_name)

      on_exit(fn ->
        if Process.alive?(pid), do: Process.exit(pid, :normal)
      end)

      assert_receive {:telemetry_event, [:symphony, :dispatch, :start], %{system_time: _},
                      %{issue_id: "dispatch-tel-1", identifier: "MT-TEL-4"}},
                     10_000
    after
      File.rm_rf(workspace_root)
    end
  end
end
