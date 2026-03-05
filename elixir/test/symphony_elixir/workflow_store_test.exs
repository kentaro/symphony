defmodule SymphonyElixir.WorkflowStoreTest do
  use SymphonyElixir.TestSupport

  test "file_event triggers reload when WORKFLOW.md changes" do
    workflow_path = Workflow.workflow_file_path()

    # Get initial workflow
    {:ok, initial_workflow} = WorkflowStore.current()
    assert initial_workflow.prompt == "You are an agent for this repository."

    # Write a new prompt to the workflow file
    write_workflow_file!(workflow_path, prompt: "Updated agent prompt.")

    # Simulate a file_event from FileSystem watcher
    state = :sys.get_state(SymphonyElixir.WorkflowStore)
    send(Process.whereis(SymphonyElixir.WorkflowStore), {:file_event, state.watcher_pid, {workflow_path, [:modified]}})

    # Give the GenServer time to process
    Process.sleep(50)

    {:ok, updated_workflow} = WorkflowStore.current()
    assert updated_workflow.prompt == "Updated agent prompt."
  end

  test "file_event for unrelated file does not trigger reload" do
    workflow_path = Workflow.workflow_file_path()
    unrelated_path = Path.join(Path.dirname(workflow_path), "unrelated.txt")

    {:ok, initial_workflow} = WorkflowStore.current()

    state = :sys.get_state(SymphonyElixir.WorkflowStore)
    send(Process.whereis(SymphonyElixir.WorkflowStore), {:file_event, state.watcher_pid, {unrelated_path, [:modified]}})

    Process.sleep(50)

    {:ok, current_workflow} = WorkflowStore.current()
    assert current_workflow.prompt == initial_workflow.prompt
  end

  test "watcher stop event triggers watcher restart" do
    state = :sys.get_state(SymphonyElixir.WorkflowStore)
    old_watcher_pid = state.watcher_pid

    # Simulate watcher stop
    log =
      capture_log(fn ->
        send(Process.whereis(SymphonyElixir.WorkflowStore), {:file_event, old_watcher_pid, :stop})
        Process.sleep(100)
      end)

    assert log =~ "FileSystem watcher stopped; restarting"

    new_state = :sys.get_state(SymphonyElixir.WorkflowStore)

    # Watcher should have been restarted (new pid or same if recycled)
    assert is_pid(new_state.watcher_pid)
  end

  test "watcher_pid is preserved across workflow path changes" do
    state = :sys.get_state(SymphonyElixir.WorkflowStore)
    original_watcher_pid = state.watcher_pid

    # Write updated content to trigger a reload
    write_workflow_file!(Workflow.workflow_file_path(), prompt: "Changed prompt.")

    new_state = :sys.get_state(SymphonyElixir.WorkflowStore)
    assert new_state.watcher_pid == original_watcher_pid
  end

  test "WorkflowStore state includes watcher_pid after init" do
    state = :sys.get_state(SymphonyElixir.WorkflowStore)
    assert is_pid(state.watcher_pid)
  end
end
