defmodule CalgaryHomeSearch.Scrapers.PlaywrightRunner.MockTest do
  use ExUnit.Case, async: true

  alias CalgaryHomeSearch.Scrapers.PlaywrightRunner.Mock

  describe "start_link/1" do
    test "starts the mock GenServer with empty responses" do
      {:ok, pid} = Mock.start_link()
      assert Process.alive?(pid)
      Mock.stop(pid)
    end

    test "starts with a response map" do
      responses = %{
        {"navigate", %{url: "https://example.com"}} => {:ok, "ok"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)
      assert Process.alive?(pid)
      Mock.stop(pid)
    end
  end

  describe "navigate/2 + get_text/2 with canned HTML content" do
    test "returns canned responses for navigate and get_text calls" do
      responses = %{
        {"navigate", %{url: "https://www.realtor.ca/search"}} => {:ok, "ok"},
        {"get_text", %{selector: "h1.title"}} => {:ok, "Calgary Real Estate"},
        {"get_text", %{selector: ".listing-price"}} => {:ok, "$750,000"},
        {"get_text", %{selector: ".listing-address"}} => {:ok, "123 Main St NW, Calgary, AB"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)

      assert {:ok, "ok"} = Mock.navigate(pid, "https://www.realtor.ca/search")
      assert {:ok, "Calgary Real Estate"} = Mock.get_text(pid, "h1.title")
      assert {:ok, "$750,000"} = Mock.get_text(pid, ".listing-price")
      assert {:ok, "123 Main St NW, Calgary, AB"} = Mock.get_text(pid, ".listing-address")

      Mock.stop(pid)
    end

    test "simulates a multi-step scraper flow with navigate, wait_for_selector, and get_text" do
      responses = %{
        {"navigate", %{url: "https://housesigma.com/map"}} => {:ok, "ok"},
        {"wait_for_selector", %{selector: ".listing-card"}} => {:ok, "ok"},
        {"get_text", %{selector: ".listing-card .price"}} => {:ok, "$825,000"},
        {"get_text", %{selector: ".listing-card .mls"}} => {:ok, "A2123456"},
        {"query_selector_all", %{selector: ".listing-card"}} =>
          {:ok,
           [
             %{"text" => "$825,000 - 123 Main St"},
             %{"text" => "$799,000 - 456 Oak Ave"}
           ]}
      }

      {:ok, pid} = Mock.start_link(responses: responses)

      # Simulate scraper workflow
      assert {:ok, "ok"} = Mock.navigate(pid, "https://housesigma.com/map")
      assert {:ok, "ok"} = Mock.wait_for_selector(pid, ".listing-card")
      assert {:ok, results} = Mock.query_selector_all(pid, ".listing-card")
      assert length(results) == 2
      assert {:ok, "$825,000"} = Mock.get_text(pid, ".listing-card .price")
      assert {:ok, "A2123456"} = Mock.get_text(pid, ".listing-card .mls")

      Mock.stop(pid)
    end
  end

  describe "get_attribute/3" do
    test "returns canned attribute value" do
      responses = %{
        {"get_attribute", %{selector: "a.listing-link", attribute: "href"}} =>
          {:ok, "/listing/12345"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)
      assert {:ok, "/listing/12345"} = Mock.get_attribute(pid, "a.listing-link", "href")
      Mock.stop(pid)
    end
  end

  describe "evaluate/2" do
    test "returns canned evaluate result" do
      responses = %{
        {"evaluate", %{expression: "document.title"}} => {:ok, "Search Results"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)
      assert {:ok, "Search Results"} = Mock.evaluate(pid, "document.title")
      Mock.stop(pid)
    end

    test "returns canned JSON data from evaluate" do
      listing_data = [
        %{"mls_id" => "A2123456", "price" => 750_000, "address" => "123 Main St"},
        %{"mls_id" => "A2123457", "price" => 825_000, "address" => "456 Oak Ave"}
      ]

      responses = %{
        {"evaluate",
         %{
           expression:
             "JSON.parse(document.querySelector('script[type=\"application/ld+json\"]').textContent)"
         }} => {:ok, listing_data}
      }

      {:ok, pid} = Mock.start_link(responses: responses)

      assert {:ok, ^listing_data} =
               Mock.evaluate(
                 pid,
                 "JSON.parse(document.querySelector('script[type=\"application/ld+json\"]').textContent)"
               )

      Mock.stop(pid)
    end
  end

  describe "command-only fallback matching" do
    test "matches on command name when exact args match not found" do
      responses = %{
        {"navigate"} => {:ok, "ok"},
        {"get_text"} => {:ok, "Fallback Text"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)

      assert {:ok, "ok"} = Mock.navigate(pid, "https://any-url.com")
      assert {:ok, "Fallback Text"} = Mock.get_text(pid, ".any-selector")

      Mock.stop(pid)
    end

    test "exact match takes precedence over command-only match" do
      responses = %{
        {"get_text"} => {:ok, "Fallback"},
        {"get_text", %{selector: ".specific"}} => {:ok, "Specific Match"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)

      assert {:ok, "Specific Match"} = Mock.get_text(pid, ".specific")
      assert {:ok, "Fallback"} = Mock.get_text(pid, ".other")

      Mock.stop(pid)
    end
  end

  describe "string-key command matching" do
    test "matches on bare command string when exact args match not found" do
      responses = %{
        "navigate" => {:ok, "ok"},
        "get_text" => {:ok, "Fallback Text"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)

      assert {:ok, "ok"} = Mock.navigate(pid, "https://any-url.com")
      assert {:ok, "Fallback Text"} = Mock.get_text(pid, ".any-selector")

      Mock.stop(pid)
    end

    test "exact match takes precedence over string-key match" do
      responses = %{
        "get_text" => {:ok, "Fallback"},
        {"get_text", %{selector: ".specific"}} => {:ok, "Specific Match"}
      }

      {:ok, pid} = Mock.start_link(responses: responses)

      assert {:ok, "Specific Match"} = Mock.get_text(pid, ".specific")
      assert {:ok, "Fallback"} = Mock.get_text(pid, ".other")

      Mock.stop(pid)
    end
  end

  describe "function-based responses" do
    test "calls function with args to produce response" do
      responses = %{
        "get_text" => fn
          %{selector: ".price"} -> {:ok, "$750,000"}
          %{selector: ".address"} -> {:ok, "123 Main St"}
          _ -> {:error, "unknown selector"}
        end,
        "navigate" => fn _args -> {:ok, "ok"} end
      }

      {:ok, pid} = Mock.start_link(responses: responses)

      assert {:ok, "ok"} = Mock.navigate(pid, "https://example.com")
      assert {:ok, "$750,000"} = Mock.get_text(pid, ".price")
      assert {:ok, "123 Main St"} = Mock.get_text(pid, ".address")
      assert {:error, "unknown selector"} = Mock.get_text(pid, ".unknown")

      Mock.stop(pid)
    end
  end

  describe "no match behavior" do
    test "returns error when no matching response exists" do
      {:ok, pid} = Mock.start_link(responses: %{})
      assert {:error, :no_mock_response} = Mock.get_text(pid, ".nonexistent")
      Mock.stop(pid)
    end
  end

  describe "stop/1" do
    test "shuts down the mock cleanly" do
      {:ok, pid} = Mock.start_link()
      ref = Process.monitor(pid)
      assert :ok = Mock.stop(pid)
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 5_000
    end

    test "returns :ok if already stopped" do
      {:ok, pid} = Mock.start_link()
      Mock.stop(pid)
      Process.sleep(50)
      assert :ok = Mock.stop(pid)
    end
  end

  describe "scraper runner option pattern" do
    test "mock can be used as a drop-in replacement for PlaywrightRunner" do
      # This test demonstrates the pattern that scraper modules will use:
      # pass runner: Mock with canned responses for testing

      responses = %{
        {"navigate", %{url: "https://www.realtor.ca/search"}} => {:ok, "ok"},
        {"wait_for_selector", %{selector: ".listing-card"}} => {:ok, "ok"},
        {"get_text", %{selector: ".listing-card:nth-child(1) .price"}} => {:ok, "$750,000"},
        {"get_text", %{selector: ".listing-card:nth-child(1) .address"}} =>
          {:ok, "123 Main St NW"},
        {"get_text", %{selector: ".listing-card:nth-child(1) .mls"}} => {:ok, "A2123456"},
        {"evaluate", %{expression: "window.__LISTING_DATA__"}} =>
          {:ok,
           %{
             "listings" => [
               %{
                 "mls" => "A2123456",
                 "price" => 750_000,
                 "address" => "123 Main St NW, Calgary, AB",
                 "bedrooms" => 3,
                 "bathrooms" => 2.5,
                 "sqft" => 1800,
                 "lat" => 51.0447,
                 "lng" => -114.0719
               }
             ]
           }}
      }

      {:ok, runner} = Mock.start_link(responses: responses)

      # Simulate what a Playwright-based scraper would do
      assert {:ok, "ok"} = Mock.navigate(runner, "https://www.realtor.ca/search")
      assert {:ok, "ok"} = Mock.wait_for_selector(runner, ".listing-card")

      assert {:ok, data} = Mock.evaluate(runner, "window.__LISTING_DATA__")
      assert [listing | _] = data["listings"]
      assert listing["mls"] == "A2123456"
      assert listing["price"] == 750_000
      assert listing["address"] == "123 Main St NW, Calgary, AB"

      Mock.stop(runner)
    end
  end
end
