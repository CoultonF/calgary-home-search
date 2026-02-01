defmodule CalgaryHomeSearch.Scrapers.PlaywrightRunnerTest do
  use ExUnit.Case, async: true

  alias CalgaryHomeSearch.Scrapers.PlaywrightRunner

  @script_path Path.join([File.cwd!(), "scripts", "playwright", "scraper.js"])

  defp start_runner(_context) do
    {:ok, pid} = PlaywrightRunner.start_link(script_path: @script_path)
    on_exit(fn -> PlaywrightRunner.stop(pid) end)
    %{runner: pid}
  end

  describe "start_link/1" do
    test "starts the GenServer and launches the browser" do
      {:ok, pid} = PlaywrightRunner.start_link(script_path: @script_path)
      assert Process.alive?(pid)
      PlaywrightRunner.stop(pid)
    end

    test "returns error when script path is invalid" do
      Process.flag(:trap_exit, true)

      result = PlaywrightRunner.start_link(script_path: "/nonexistent/scraper.js")

      case result do
        {:error, _} ->
          :ok

        {:ok, pid} ->
          # Process should die quickly due to bad script
          assert_receive {:EXIT, ^pid, _reason}, 5_000
      end
    end
  end

  describe "evaluate/2" do
    setup :start_runner

    test "evaluates JavaScript and returns the result", %{runner: pid} do
      assert {:ok, 42} = PlaywrightRunner.evaluate(pid, "21 + 21")
    end

    test "evaluates JavaScript returning a string", %{runner: pid} do
      assert {:ok, "hello"} = PlaywrightRunner.evaluate(pid, "'hello'")
    end

    test "evaluates JavaScript returning an object", %{runner: pid} do
      assert {:ok, %{"a" => 1, "b" => 2}} =
               PlaywrightRunner.evaluate(pid, "({a: 1, b: 2})")
    end

    test "evaluates JavaScript returning null", %{runner: pid} do
      assert {:ok, nil} = PlaywrightRunner.evaluate(pid, "null")
    end

    test "evaluates JavaScript returning an array", %{runner: pid} do
      assert {:ok, [1, 2, 3]} = PlaywrightRunner.evaluate(pid, "[1, 2, 3]")
    end
  end

  describe "navigate/2" do
    setup :start_runner

    test "navigates to a data URL and extracts content", %{runner: pid} do
      html = "data:text/html,<html><body><h1>Test Page</h1></body></html>"
      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:ok, "Test Page"} = PlaywrightRunner.get_text(pid, "h1")
    end
  end

  describe "get_text/2" do
    setup :start_runner

    test "gets inner text of a selector", %{runner: pid} do
      html = "data:text/html,<html><body><p id='msg'>Hello World</p></body></html>"
      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:ok, "Hello World"} = PlaywrightRunner.get_text(pid, "#msg")
    end

    test "returns error for nonexistent selector", %{runner: pid} do
      html = "data:text/html,<html><body></body></html>"
      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:error, _} = PlaywrightRunner.get_text(pid, "#nonexistent")
    end
  end

  describe "get_attribute/3" do
    setup :start_runner

    test "gets attribute value from a selector", %{runner: pid} do
      html =
        "data:text/html,<html><body><a id='link' href='https://example.com'>Link</a></body></html>"

      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:ok, "https://example.com"} = PlaywrightRunner.get_attribute(pid, "#link", "href")
    end

    test "returns error for nonexistent selector", %{runner: pid} do
      html = "data:text/html,<html><body></body></html>"
      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:error, _} = PlaywrightRunner.get_attribute(pid, "#nonexistent", "href")
    end
  end

  describe "query_selector_all/2" do
    setup :start_runner

    test "returns list of text content for matching elements", %{runner: pid} do
      html =
        "data:text/html,<html><body><ul><li>Item 1</li><li>Item 2</li><li>Item 3</li></ul></body></html>"

      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:ok, results} = PlaywrightRunner.query_selector_all(pid, "li")
      assert length(results) == 3
      texts = Enum.map(results, & &1["text"])
      assert texts == ["Item 1", "Item 2", "Item 3"]
    end

    test "returns empty list when no elements match", %{runner: pid} do
      html = "data:text/html,<html><body></body></html>"
      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:ok, []} = PlaywrightRunner.query_selector_all(pid, ".nonexistent")
    end
  end

  describe "wait_for_selector/3" do
    setup :start_runner

    test "succeeds when selector is already present", %{runner: pid} do
      html = "data:text/html,<html><body><div id='target'>Found</div></body></html>"
      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:ok, "ok"} = PlaywrightRunner.wait_for_selector(pid, "#target", timeout: 5_000)
    end

    test "returns error when selector not found within timeout", %{runner: pid} do
      html = "data:text/html,<html><body></body></html>"
      assert {:ok, "ok"} = PlaywrightRunner.navigate(pid, html)
      assert {:error, _} = PlaywrightRunner.wait_for_selector(pid, "#missing", timeout: 500)
    end
  end

  describe "stop/1" do
    test "shuts down the browser and GenServer cleanly" do
      {:ok, pid} = PlaywrightRunner.start_link(script_path: @script_path)
      ref = Process.monitor(pid)
      assert Process.alive?(pid)

      assert {:ok, "ok"} = PlaywrightRunner.stop(pid)
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 5_000
    end

    test "returns :ok even if process is already stopped" do
      {:ok, pid} = PlaywrightRunner.start_link(script_path: @script_path)
      PlaywrightRunner.stop(pid)
      # Give process time to terminate
      Process.sleep(100)
      # Calling stop again should not crash
      assert :ok = PlaywrightRunner.stop(pid)
    end
  end

  describe "process cleanup" do
    test "port is closed when GenServer process is killed" do
      Process.flag(:trap_exit, true)
      {:ok, pid} = PlaywrightRunner.start_link(script_path: @script_path)
      ref = Process.monitor(pid)

      # Verify it works before killing
      assert {:ok, 1} = PlaywrightRunner.evaluate(pid, "1")

      # Kill the process
      Process.exit(pid, :kill)
      assert_receive {:DOWN, ^ref, :process, ^pid, :killed}, 5_000
    end
  end
end
