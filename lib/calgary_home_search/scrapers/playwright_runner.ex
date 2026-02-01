defmodule CalgaryHomeSearch.Scrapers.PlaywrightRunner do
  @moduledoc """
  GenServer that spawns a Node.js Playwright process via Erlang Port and provides
  a clean API for sending browser automation commands and receiving results.

  Uses JSON-over-stdio protocol to communicate with scripts/playwright/scraper.js.
  Each command gets a unique ID and responses are correlated by ID.
  """

  use GenServer

  require Logger

  @default_timeout 30_000
  @default_selector_timeout 10_000

  # --- Public API ---

  @doc """
  Starts the PlaywrightRunner GenServer and launches the Node.js process.

  ## Options
    * `:headless` - whether to run browser in headless mode (default: true)
    * `:node_path` - path to the node binary (default: auto-detect)
    * `:script_path` - path to scraper.js (default: scripts/playwright/scraper.js)
  """
  def start_link(opts \\ []) do
    {gen_opts, runner_opts} = Keyword.split(opts, [:name])
    GenServer.start_link(__MODULE__, runner_opts, gen_opts)
  end

  @doc """
  Navigates to the given URL. Waits for DOM content loaded.

  ## Options
    * `:timeout` - navigation timeout in ms (default: 30000)
  """
  def navigate(pid, url, opts \\ []) do
    timeout = Keyword.get(opts, :timeout, @default_timeout)
    call(pid, "navigate", %{url: url, timeout: timeout}, timeout + 5_000)
  end

  @doc """
  Waits for a CSS selector to appear on the page.

  ## Options
    * `:timeout` - wait timeout in ms (default: 10000)
  """
  def wait_for_selector(pid, selector, opts \\ []) do
    timeout = Keyword.get(opts, :timeout, @default_selector_timeout)
    call(pid, "wait_for_selector", %{selector: selector, timeout: timeout}, timeout + 5_000)
  end

  @doc """
  Returns list of text content for all elements matching the selector.
  """
  def query_selector_all(pid, selector) do
    call(pid, "query_selector_all", %{selector: selector})
  end

  @doc """
  Gets the inner text of the first element matching the selector.
  """
  def get_text(pid, selector) do
    call(pid, "get_text", %{selector: selector})
  end

  @doc """
  Gets the value of an attribute from the first element matching the selector.
  """
  def get_attribute(pid, selector, attribute) do
    call(pid, "get_attribute", %{selector: selector, attribute: attribute})
  end

  @doc """
  Evaluates arbitrary JavaScript in the browser and returns the result.
  """
  def evaluate(pid, expression) do
    call(pid, "evaluate", %{expression: expression})
  end

  @doc """
  Sends the close command to shut down the browser and closes the port.
  """
  def stop(pid) do
    GenServer.call(pid, :stop, @default_timeout)
  catch
    :exit, _ -> :ok
  end

  # --- GenServer Callbacks ---

  @impl true
  def init(opts) do
    node_path = Keyword.get(opts, :node_path, find_node())
    script_path = Keyword.get(opts, :script_path, default_script_path())
    headless = Keyword.get(opts, :headless, true)

    port =
      Port.open(
        {:spawn_executable, node_path},
        [
          :binary,
          :exit_status,
          {:args, [script_path]},
          {:line, 1_048_576},
          :stderr_to_stdout
        ]
      )

    state = %{
      port: port,
      pending: %{},
      stopping: false
    }

    # Launch the browser synchronously during init
    id = unique_id()
    send_command(port, id, "launch", %{headless: headless})

    case wait_for_response(port, id, @default_timeout) do
      {:ok, _result} ->
        {:ok, state}

      {:error, error} ->
        Logger.error("PlaywrightRunner: browser launch failed: #{inspect(error)}")
        {:stop, {:launch_failed, error}}
    end
  end

  @impl true
  def handle_call({:command, _command, _args, _timeout}, _from, %{stopping: true} = state) do
    {:reply, {:error, :stopping}, state}
  end

  def handle_call({:command, command, args, timeout}, from, state) do
    id = unique_id()
    send_command(state.port, id, command, args)
    timer = Process.send_after(self(), {:timeout, id}, timeout)
    pending = Map.put(state.pending, id, {from, timer})
    {:noreply, %{state | pending: pending}}
  end

  def handle_call(:stop, from, state) do
    id = unique_id()
    send_command(state.port, id, "close", %{})
    timer = Process.send_after(self(), {:timeout, id}, 5_000)
    pending = Map.put(state.pending, id, {from, timer})
    {:noreply, %{state | pending: pending, stopping: true}}
  end

  @impl true
  def handle_info({port, {:data, {:eol, line}}}, %{port: port} = state) do
    case decode_response(line) do
      {:ok, id, result} ->
        handle_response(id, {:ok, result}, state)

      {:error, id, error} ->
        handle_response(id, {:error, error}, state)

      :invalid ->
        Logger.debug("PlaywrightRunner: non-JSON output: #{line}")
        {:noreply, state}
    end
  end

  def handle_info({port, {:data, {:noeol, _chunk}}}, %{port: port} = state) do
    # Partial line — the {:line, ...} option should assemble complete lines,
    # but if a line exceeds the buffer, we get noeol chunks. Ignore for now.
    {:noreply, state}
  end

  def handle_info({port, {:exit_status, status}}, %{port: port} = state) do
    Logger.warning("PlaywrightRunner: Node process exited with status #{status}")

    # Reply to all pending callers with error
    for {_id, {from, timer}} <- state.pending do
      Process.cancel_timer(timer)
      GenServer.reply(from, {:error, "Node process exited with status #{status}"})
    end

    {:stop, {:node_exit, status}, %{state | pending: %{}, port: nil}}
  end

  def handle_info({:timeout, id}, state) do
    case Map.pop(state.pending, id) do
      {{from, _timer}, pending} ->
        GenServer.reply(from, {:error, :timeout})
        {:noreply, %{state | pending: pending}}

      {nil, _} ->
        {:noreply, state}
    end
  end

  def handle_info(_msg, state) do
    {:noreply, state}
  end

  @impl true
  def terminate(_reason, %{port: port}) when is_port(port) do
    try do
      send_command(port, unique_id(), "close", %{})
      Port.close(port)
    rescue
      _ -> :ok
    catch
      _, _ -> :ok
    end

    :ok
  end

  def terminate(_reason, _state), do: :ok

  # --- Private Helpers ---

  defp handle_response(id, response, state) do
    case Map.pop(state.pending, id) do
      {{from, timer}, pending} ->
        Process.cancel_timer(timer)
        GenServer.reply(from, response)

        if state.stopping and map_size(pending) == 0 do
          {:stop, :normal, %{state | pending: pending}}
        else
          {:noreply, %{state | pending: pending}}
        end

      {nil, _} ->
        Logger.warning("PlaywrightRunner: unexpected response for id=#{id}")
        {:noreply, state}
    end
  end

  defp call(pid, command, args, timeout \\ @default_timeout) do
    GenServer.call(pid, {:command, command, args, timeout}, timeout + 5_000)
  end

  defp send_command(port, id, command, args) do
    payload = Jason.encode!(%{id: id, command: command, args: args})
    Port.command(port, payload <> "\n")
  end

  defp wait_for_response(port, expected_id, timeout) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        case decode_response(line) do
          {:ok, ^expected_id, result} ->
            {:ok, result}

          {:error, ^expected_id, error} ->
            {:error, error}

          _other ->
            # Unexpected output (e.g., stderr), keep waiting
            wait_for_response(port, expected_id, timeout)
        end

      {^port, {:exit_status, status}} ->
        {:error, "Node process exited with status #{status}"}
    after
      timeout ->
        {:error, :timeout}
    end
  end

  defp decode_response(line) do
    case Jason.decode(line) do
      {:ok, %{"id" => id, "result" => result}} ->
        {:ok, id, result}

      {:ok, %{"id" => id, "error" => error}} ->
        {:error, id, error}

      _ ->
        :invalid
    end
  end

  defp unique_id do
    System.unique_integer([:positive, :monotonic])
  end

  defp find_node do
    case System.find_executable("node") do
      nil -> raise "node executable not found in PATH"
      path -> path
    end
  end

  defp default_script_path do
    Path.join([File.cwd!(), "scripts", "playwright", "scraper.js"])
  end
end
