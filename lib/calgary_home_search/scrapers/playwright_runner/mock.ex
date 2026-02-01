defmodule CalgaryHomeSearch.Scrapers.PlaywrightRunner.Mock do
  @moduledoc """
  Mock PlaywrightRunner for testing scrapers without launching a real browser.

  Implements the same API as `PlaywrightRunner` but returns canned responses
  based on a response map provided in `start_link/1`.

  ## Usage

      responses = %{
        {"navigate", %{url: "https://example.com"}} => {:ok, "ok"},
        {"get_text", %{selector: "h1"}} => {:ok, "Page Title"},
        {"evaluate", %{expression: "document.title"}} => {:ok, "Page Title"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)
      {:ok, "ok"} = Mock.navigate(pid, "https://example.com")
      {:ok, "Page Title"} = Mock.get_text(pid, "h1")

  ## Response Matching

  Responses are matched by `{command, args}` tuples. The `args` map is compared
  for equality. If no exact match is found, the mock tries a command-only match
  using `{command}` as the key. If still no match, returns `{:error, :no_mock_response}`.
  """

  use GenServer

  # --- Public API ---

  def start_link(opts \\ []) do
    responses = Keyword.get(opts, :responses, %{})
    {gen_opts, _} = Keyword.split(opts, [:name])
    GenServer.start_link(__MODULE__, responses, gen_opts)
  end

  def navigate(pid, url, _opts \\ []) do
    GenServer.call(pid, {:command, "navigate", %{url: url}})
  end

  def wait_for_selector(pid, selector, _opts \\ []) do
    GenServer.call(pid, {:command, "wait_for_selector", %{selector: selector}})
  end

  def query_selector_all(pid, selector) do
    GenServer.call(pid, {:command, "query_selector_all", %{selector: selector}})
  end

  def get_text(pid, selector) do
    GenServer.call(pid, {:command, "get_text", %{selector: selector}})
  end

  def get_attribute(pid, selector, attribute) do
    GenServer.call(pid, {:command, "get_attribute", %{selector: selector, attribute: attribute}})
  end

  def evaluate(pid, expression) do
    GenServer.call(pid, {:command, "evaluate", %{expression: expression}})
  end

  def stop(pid) do
    GenServer.call(pid, :stop)
  catch
    :exit, _ -> :ok
  end

  # --- GenServer Callbacks ---

  @impl true
  def init(responses) do
    {:ok, %{responses: responses}}
  end

  @impl true
  def handle_call({:command, command, args}, _from, state) do
    response = lookup_response(state.responses, command, args)
    {:reply, response, state}
  end

  def handle_call(:stop, _from, state) do
    {:stop, :normal, :ok, state}
  end

  # --- Private Helpers ---

  defp lookup_response(responses, command, args) do
    cond do
      # Exact match on {command, args}
      Map.has_key?(responses, {command, args}) ->
        Map.get(responses, {command, args})

      # Command-only match (fallback)
      Map.has_key?(responses, {command}) ->
        Map.get(responses, {command})

      # Default: check for a function-based response
      true ->
        find_function_response(responses, command, args)
    end
  end

  defp find_function_response(responses, command, args) do
    case Enum.find(responses, fn
           {{^command, fun}, _} when is_function(fun) -> fun.(args)
           _ -> false
         end) do
      {_, response} -> response
      nil -> {:error, :no_mock_response}
    end
  end
end
