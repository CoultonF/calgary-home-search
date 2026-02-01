defmodule CalgaryHomeSearch.Scrapers.HouseSigmaTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Scrapers.HouseSigma
  alias CalgaryHomeSearch.Listings

  @sample_listing %{
    "id_listing" => "abc123",
    "mls" => "A2099001",
    "address" => "100 Stephen Ave SW",
    "city" => "Calgary",
    "province" => "AB",
    "list_price" => "$680,000",
    "bedroom" => "3",
    "bathroom" => "2.5",
    "house_area" => "1800 sqft",
    "lat" => "51.0453",
    "lng" => "-114.0625"
  }

  @sample_listing_2 %{
    "id_listing" => "def456",
    "mls" => "A2099002",
    "address" => "200 4th Ave SW",
    "city" => "Calgary",
    "province" => "AB",
    "list_price" => "$540,000",
    "bedroom" => "4",
    "bathroom" => "3.0",
    "house_area" => "2200",
    "lat" => "51.0512",
    "lng" => "-114.0734"
  }

  @sample_listing_3 %{
    "id_listing" => "ghi789",
    "mls" => "A2099003",
    "address" => "300 Centre St N",
    "city" => "Calgary",
    "province" => "AB",
    "list_price" => "$750,000",
    "bedroom" => "5",
    "bathroom" => "3.5",
    "house_area" => "2600 sqft",
    "lat" => "51.0600",
    "lng" => "-114.0500"
  }

  @sample_detail %{
    "house_area" => "1850 sqft",
    "lot_size_text" => "5000 sqft",
    "year_built_text" => "2005",
    "property_tax_text" => "$3,200",
    "parking_text" => "2",
    "days_on_market_text" => "15",
    "property_type" => "Detached",
    "original_list_price_text" => "$699,000",
    "lat" => "51.0454",
    "lng" => "-114.0626",
    "price_history" => [
      %{"date" => "2025-06-01", "price" => "$699,000"},
      %{"date" => "2025-07-15", "price" => "$680,000"}
    ]
  }

  @valid_config [email: "test@example.com", password: "secret123"]

  # -------------------------------------------------------------------
  # parse_listing/1
  # -------------------------------------------------------------------

  describe "parse_listing/1" do
    test "maps HouseSigma Playwright-extracted fields to listing params with default active status" do
      assert {:ok, params} = HouseSigma.parse_listing(@sample_listing)

      assert params.address == "100 Stephen Ave SW, Calgary, AB"
      assert params.price == 680_000
      assert params.bedrooms == 3
      assert params.bathrooms == 2.5
      assert params.sqft == 1800
      assert params.lat == 51.0453
      assert params.lng == -114.0625

      assert params.listing_url ==
               "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=abc123"

      assert params.listing_source == "house_sigma"
      assert params.status == "active"
      assert params.mls_id == "A2099001"
      assert params.sold_price == nil
    end

    test "uses sold_price when _status is sold" do
      raw = @sample_listing |> Map.put("_status", "sold") |> Map.put("sold_price", "$650,000")
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 650_000
      assert params.status == "sold"
      assert params.sold_price == 650_000
    end

    test "uses list_price when _status is active" do
      raw = Map.put(@sample_listing, "_status", "active")
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 680_000
      assert params.status == "active"
      assert params.sold_price == nil
    end

    test "handles numeric (non-string) values" do
      raw = %{
        "id_listing" => "def456",
        "mls" => "A2099002",
        "address" => "200 4th Ave SW",
        "city" => "Calgary",
        "province" => "AB",
        "list_price" => 540_000,
        "bedroom" => 4,
        "bathroom" => 3.0,
        "house_area" => 2200,
        "lat" => 51.0512,
        "lng" => -114.0734
      }

      assert {:ok, params} = HouseSigma.parse_listing(raw)

      assert params.address == "200 4th Ave SW, Calgary, AB"
      assert params.price == 540_000
      assert params.bedrooms == 4
      assert params.bathrooms == 3.0
      assert params.sqft == 2200
      assert params.lat == 51.0512
      assert params.lng == -114.0734
    end

    test "falls back to sold_price when list_price is nil for active status" do
      raw = %{@sample_listing | "list_price" => nil} |> Map.put("sold_price", "$650,000")
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 650_000
    end

    test "falls back to list_price when sold_price is nil for sold status" do
      raw = @sample_listing |> Map.put("_status", "sold") |> Map.put("sold_price", nil)
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 680_000
      assert params.sold_price == 680_000
    end

    test "handles missing optional fields gracefully" do
      raw = %{
        "address" => "789 Unknown Ave",
        "city" => "Calgary",
        "province" => "AB"
      }

      assert {:ok, params} = HouseSigma.parse_listing(raw)

      assert params.address == "789 Unknown Ave, Calgary, AB"
      assert params.price == nil
      assert params.bedrooms == nil
      assert params.bathrooms == nil
      assert params.sqft == nil
      assert params.lat == nil
      assert params.lng == nil
      assert params.listing_url == nil
      assert params.listing_source == "house_sigma"
    end

    test "handles completely empty raw data" do
      assert {:ok, params} = HouseSigma.parse_listing(%{})

      assert params.address == nil
      assert params.price == nil
      assert params.listing_url == nil
      assert params.listing_source == "house_sigma"
    end

    test "builds listing URL from id_listing" do
      assert {:ok, params} = HouseSigma.parse_listing(@sample_listing)

      assert params.listing_url ==
               "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=abc123"
    end

    test "falls back to mls for listing URL when no id_listing" do
      raw = Map.delete(@sample_listing, "id_listing")
      assert {:ok, params} = HouseSigma.parse_listing(raw)

      assert params.listing_url ==
               "https://housesigma.com/bkv2/landing/rootpage/listing?id_listing=A2099001"
    end

    test "falls back to address_full when address components are missing" do
      raw = %{"address_full" => "100 Stephen Ave SW, Calgary, AB T2P 1J4"}
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.address == "100 Stephen Ave SW, Calgary, AB T2P 1J4"
    end

    test "handles float price values" do
      raw = %{@sample_listing | "list_price" => 650_000.50}
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.price == 650_001
    end

    # --- Detail page fields ---

    test "parses detail page fields: lot_size, year_built, property_tax, parking, days_on_market" do
      raw = Map.merge(@sample_listing, @sample_detail)
      assert {:ok, params} = HouseSigma.parse_listing(raw)

      assert params.lot_size_sqft == 5000
      assert params.year_built == 2005
      assert params.property_tax == 3200
      assert params.parking_spaces == 2
      assert params.days_on_market == 15
      assert params.property_type == "Detached"
      assert params.original_list_price == 699_000
    end

    test "parses lot size in acres" do
      raw = Map.merge(@sample_listing, %{"lot_size_text" => "0.25 acres"})
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.lot_size_sqft == 10_890
    end

    test "parses sold_date in ISO format" do
      raw = Map.merge(@sample_listing, %{"_status" => "sold", "sold_date_text" => "2025-11-15"})
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.sold_date == ~D[2025-11-15]
    end

    test "parses sold_date in MM/DD/YYYY format" do
      raw = Map.merge(@sample_listing, %{"_status" => "sold", "sold_date_text" => "11/15/2025"})
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.sold_date == ~D[2025-11-15]
    end

    test "parses sold_date in text format" do
      raw =
        Map.merge(@sample_listing, %{"_status" => "sold", "sold_date_text" => "Nov 15, 2025"})

      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.sold_date == ~D[2025-11-15]
    end

    test "preserves price_history from detail page" do
      raw =
        Map.merge(@sample_listing, %{
          "price_history" => [
            %{"date" => "2025-06-01", "price" => "$699,000"},
            %{"date" => "2025-07-15", "price" => "$680,000"}
          ]
        })

      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert length(params.price_history) == 2
      assert Enum.at(params.price_history, 0)["date"] == "2025-06-01"
    end

    test "prefers detail page sold_price_text over card price for sold listings" do
      raw =
        @sample_listing
        |> Map.put("_status", "sold")
        |> Map.put("sold_price", "$650,000")
        |> Map.put("sold_price_text", "$660,000")

      assert {:ok, params} = HouseSigma.parse_listing(raw)
      # price comes from sold_price (card), sold_price from sold_price_text (detail)
      assert params.price == 650_000
      assert params.sold_price == 660_000
    end

    test "detail fields default to nil when not present" do
      assert {:ok, params} = HouseSigma.parse_listing(@sample_listing)

      assert params.lot_size_sqft == nil
      assert params.year_built == nil
      assert params.property_tax == nil
      assert params.parking_spaces == nil
      assert params.days_on_market == nil
      assert params.original_list_price == nil
      assert params.sold_date == nil
      assert params.price_history == []
    end

    test "handles integer lat/lng from detail page" do
      raw = Map.merge(@sample_listing, %{"lat" => 51, "lng" => -114})
      assert {:ok, params} = HouseSigma.parse_listing(raw)
      assert params.lat == 51.0
      assert params.lng == -114.0
    end
  end

  # -------------------------------------------------------------------
  # fetch_listings/1 — two-pass search with SequenceMock
  # -------------------------------------------------------------------

  describe "fetch_listings/1" do
    # Helper: login sequence (3 calls)
    defp login_sequence do
      [
        # Login: navigate to login page
        {:ok, "ok"},
        # Login: wait for email input
        {:ok, "ok"},
        # Login: evaluate login JS
        {:ok, %{"success" => true}}
      ]
    end

    # Helper: single-page search sequence with results
    # 4 calls: navigate, wait, extract, check_next
    defp search_sequence(listings) when length(listings) > 0 do
      [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, listings},
        {:ok, false}
      ]
    end

    # Helper: empty search sequence
    # 3 calls: navigate, wait, extract (empty list → no check_next)
    defp search_sequence([]) do
      [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []}
      ]
    end

    test "runs two search passes (active + sold) and combines results" do
      # Active search pass
      # Sold search pass
      sequence =
        login_sequence() ++
          search_sequence([@sample_listing]) ++
          search_sequence([@sample_listing_2])

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 2

      # First result is from active pass
      active = Enum.at(results, 0)
      assert active["mls"] == "A2099001"
      assert active["_status"] == "active"

      # Second result is from sold pass
      sold = Enum.at(results, 1)
      assert sold["mls"] == "A2099002"
      assert sold["_status"] == "sold"
    end

    test "sold listings have status set to sold" do
      # Active search pass (empty)
      # Sold search pass
      sequence =
        login_sequence() ++
          search_sequence([]) ++
          search_sequence([@sample_listing |> Map.put("sold_price", "$650,000")])

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 1
      raw = Enum.at(results, 0)
      assert raw["_status"] == "sold"

      {:ok, parsed} = HouseSigma.parse_listing(raw)
      assert parsed.status == "sold"
      assert parsed.sold_price == 650_000
    end

    test "paginates through multiple pages in both passes" do
      active_paginated = [
        # Active: navigate, wait
        {:ok, "ok"},
        {:ok, "ok"},
        # Active page 1: extract, check next (true), click next
        {:ok, [@sample_listing]},
        {:ok, true},
        {:ok, true},
        # Active page 2: wait, extract, check next (false)
        {:ok, "ok"},
        {:ok, [@sample_listing_2]},
        {:ok, false}
      ]

      sold_single_page = search_sequence([@sample_listing_3])

      sequence = login_sequence() ++ active_paginated ++ sold_single_page

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 3
      assert Enum.at(results, 0)["_status"] == "active"
      assert Enum.at(results, 1)["_status"] == "active"
      assert Enum.at(results, 2)["_status"] == "sold"
    end

    test "returns empty results when no listings found in either pass" do
      sequence =
        login_sequence() ++
          search_sequence([]) ++
          search_sequence([])

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert results == []
    end

    test "handles partial failure: active fails, sold succeeds" do
      # Active search: navigate fails
      # Sold search: succeeds
      sequence =
        login_sequence() ++
          [{:error, "Navigation timeout"}] ++
          search_sequence([@sample_listing])

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 1
      assert Enum.at(results, 0)["_status"] == "sold"
    end

    test "returns empty results when login fails (no credentials)" do
      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: []],
                 config: [email: nil, password: nil],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert results == []
    end

    test "returns empty results when login fails (empty credentials)" do
      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: []],
                 config: [email: "", password: ""],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert results == []
    end

    test "returns empty results when login form submission fails" do
      sequence = [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, %{"error" => "email_input_not_found"}}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert results == []
    end

    test "returns empty results when login page navigation fails" do
      sequence = [
        {:error, "Navigation timeout"}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert results == []
    end

    test "returns error when runner fails to start" do
      assert {:error, :browser_unavailable} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.FailRunner,
                 runner_opts: [],
                 config: @valid_config
               )
    end

    test "returns empty list when extraction errors occur" do
      sequence =
        login_sequence() ++
          [
            # Active: navigate, wait
            {:ok, "ok"},
            {:ok, "ok"},
            # Extraction error
            {:error, "JavaScript error"}
          ] ++
          search_sequence([])

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert results == []
    end

    test "session/login persists across both search passes (single browser session)" do
      # Verify that login only happens once, not before each search pass
      # The login is 3 calls, then both search passes use the same session
      sequence =
        login_sequence() ++
          search_sequence([@sample_listing]) ++
          search_sequence([@sample_listing_2])

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      # If login was called twice, we'd need more sequence entries and it would fail
      assert length(results) == 2
    end
  end

  # -------------------------------------------------------------------
  # fetch_listings/1 — detail page extraction
  # -------------------------------------------------------------------

  describe "fetch_listings/1 with detail pages" do
    defp login_sequence_detail do
      [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, %{"success" => true}}
      ]
    end

    # Single-page search with results (4 calls)
    defp search_sequence_detail(listings) when length(listings) > 0 do
      [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, listings},
        {:ok, false}
      ]
    end

    # Empty search (3 calls — no check_next)
    defp search_sequence_detail([]) do
      [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []}
      ]
    end

    # Detail page calls: navigate, wait_for_selector, evaluate
    defp detail_sequence(detail_data) do
      [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, detail_data}
      ]
    end

    test "fetches detail page for each listing and merges data" do
      # Empty sold pass
      # Detail page for the one listing
      sequence =
        login_sequence_detail() ++
          search_sequence_detail([@sample_listing]) ++
          search_sequence_detail([]) ++
          detail_sequence(@sample_detail)

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 1
      enriched = Enum.at(results, 0)

      # Stub values preserved
      assert enriched["mls"] == "A2099001"
      assert enriched["address"] == "100 Stephen Ave SW"

      # Detail values added
      assert enriched["lot_size_text"] == "5000 sqft"
      assert enriched["year_built_text"] == "2005"
      assert enriched["property_tax_text"] == "$3,200"
      assert enriched["parking_text"] == "2"
      assert enriched["days_on_market_text"] == "15"
      assert enriched["property_type"] == "Detached"
      assert enriched["original_list_price_text"] == "$699,000"
    end

    test "fetches detail pages for multiple listings across both passes" do
      # Active: 1 listing
      # Sold: 1 listing
      # Detail for listing 1
      # Detail for listing 2
      sequence =
        login_sequence_detail() ++
          search_sequence_detail([@sample_listing]) ++
          search_sequence_detail([@sample_listing_2]) ++
          detail_sequence(%{"lot_size_text" => "5000 sqft"}) ++
          detail_sequence(%{"lot_size_text" => "6000 sqft", "sold_price_text" => "$520,000"})

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 2

      # Active listing enriched
      active = Enum.at(results, 0)
      assert active["lot_size_text"] == "5000 sqft"
      assert active["_status"] == "active"

      # Sold listing enriched with sold_price_text
      sold = Enum.at(results, 1)
      assert sold["lot_size_text"] == "6000 sqft"
      assert sold["sold_price_text"] == "$520,000"
      assert sold["_status"] == "sold"
    end

    test "failed detail page load is logged and skipped, not aborted" do
      # Empty sold pass
      # Detail for listing 1 fails (navigate timeout)
      # Detail for listing 2 succeeds
      sequence =
        login_sequence_detail() ++
          search_sequence_detail([@sample_listing, @sample_listing_2]) ++
          search_sequence_detail([]) ++
          [{:error, "Navigation timeout"}] ++
          detail_sequence(%{"lot_size_text" => "6000 sqft"})

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 2

      # First listing has no detail data (failed)
      first = Enum.at(results, 0)
      assert first["lot_size_text"] == nil

      # Second listing has detail data
      second = Enum.at(results, 1)
      assert second["lot_size_text"] == "6000 sqft"
    end

    test "listing without URL skips detail page" do
      listing_no_url = %{
        "address" => "100 Stephen Ave SW",
        "city" => "Calgary",
        "province" => "AB",
        "list_price" => "$680,000",
        "mls" => nil
      }

      sequence =
        login_sequence_detail() ++
          search_sequence_detail([listing_no_url]) ++
          search_sequence_detail([])

      # No detail page calls needed since listing has no URL

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 1
    end

    test "fetch_details: false skips detail page extraction" do
      sequence =
        login_sequence_detail() ++
          search_sequence_detail([@sample_listing]) ++
          search_sequence_detail([])

      # No detail page calls in sequence

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 1
      # No detail data
      assert Enum.at(results, 0)["lot_size_text"] == nil
    end

    test "detail data merges preserving stub values" do
      # Stub has house_area "1800 sqft", detail also has house_area "1850 sqft"
      # Map.put_new should preserve the stub value
      sequence =
        login_sequence_detail() ++
          search_sequence_detail([@sample_listing]) ++
          search_sequence_detail([]) ++
          detail_sequence(%{"house_area" => "1850 sqft", "lot_size_text" => "5000 sqft"})

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      enriched = Enum.at(results, 0)
      # Stub value preserved
      assert enriched["house_area"] == "1800 sqft"
      # Detail value added (new field)
      assert enriched["lot_size_text"] == "5000 sqft"
    end

    test "sold listing enriched with detail sold_price and sold_date" do
      sold_listing =
        @sample_listing
        |> Map.put("sold_price", "$650,000")

      sold_detail = %{
        "sold_price_text" => "$660,000",
        "sold_date_text" => "2025-11-15",
        "lot_size_text" => "5000 sqft"
      }

      # Empty active pass
      # Sold pass with one listing
      # Detail page for sold listing
      sequence =
        login_sequence_detail() ++
          search_sequence_detail([]) ++
          search_sequence_detail([sold_listing]) ++
          detail_sequence(sold_detail)

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 1
      raw = Enum.at(results, 0)
      assert raw["_status"] == "sold"
      assert raw["sold_price_text"] == "$660,000"
      assert raw["sold_date_text"] == "2025-11-15"

      {:ok, parsed} = HouseSigma.parse_listing(raw)
      assert parsed.status == "sold"
      assert parsed.sold_price == 660_000
      assert parsed.sold_date == ~D[2025-11-15]
      assert parsed.lot_size_sqft == 5000
    end

    test "price history extracted from detail page" do
      detail_with_history = %{
        "price_history" => [
          %{"date" => "2025-06-01", "price" => "$699,000"},
          %{"date" => "2025-07-15", "price" => "$680,000"}
        ]
      }

      sequence =
        login_sequence_detail() ++
          search_sequence_detail([@sample_listing]) ++
          search_sequence_detail([]) ++
          detail_sequence(detail_with_history)

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      raw = Enum.at(results, 0)
      assert length(raw["price_history"]) == 2

      {:ok, parsed} = HouseSigma.parse_listing(raw)
      assert length(parsed.price_history) == 2
    end

    test "detail extraction error is skipped gracefully" do
      sequence =
        login_sequence_detail() ++
          search_sequence_detail([@sample_listing]) ++
          search_sequence_detail([]) ++
          [
            # Detail: navigate ok, wait ok, extraction fails
            {:ok, "ok"},
            {:ok, "ok"},
            {:error, "JavaScript error"}
          ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 1
      # Listing returned without detail enrichment
      assert Enum.at(results, 0)["mls"] == "A2099001"
    end
  end

  # -------------------------------------------------------------------
  # upsert integration
  # -------------------------------------------------------------------

  describe "upsert logic" do
    test "parsed HouseSigma listing can be upserted with mls_id" do
      {:ok, parsed} = HouseSigma.parse_listing(@sample_listing)
      assert {:ok, listing} = Listings.upsert_listing(parsed)

      assert listing.address == "100 Stephen Ave SW, Calgary, AB"
      assert listing.price == 680_000
      assert listing.listing_source == "house_sigma"
      assert listing.mls_id == "A2099001"
    end

    test "upsert updates all data fields on duplicate mls_id" do
      {:ok, parsed} = HouseSigma.parse_listing(@sample_listing)
      assert {:ok, _first} = Listings.upsert_listing(parsed)

      updated_params = Map.merge(parsed, %{price: 640_000, status: "sold"})
      assert {:ok, second} = Listings.upsert_listing(updated_params)

      assert second.price == 640_000
      assert second.status == "sold"
      assert second.mls_id == "A2099001"

      # Deduped on mls_id — only one record
      assert length(Listings.list_listings()) == 1
    end

    test "upsert merges data when same mls_id comes from different listing_source" do
      # First insert from house_sigma
      {:ok, parsed_hs} = HouseSigma.parse_listing(@sample_listing)
      assert {:ok, first} = Listings.upsert_listing(parsed_hs)

      assert first.listing_source == "house_sigma"
      assert first.mls_id == "A2099001"

      # Second insert from realtor_ca with same mls_id but different source/data
      realtor_params = %{
        address: "100 Stephen Avenue SW, Calgary, AB",
        price: 690_000,
        bedrooms: 3,
        bathrooms: 2.5,
        sqft: 1900,
        listing_url: "https://www.realtor.ca/real-estate/12345/100-stephen-ave-sw",
        listing_source: "realtor_ca",
        status: "active",
        lat: 51.0454,
        lng: -114.0626,
        mls_id: "A2099001",
        property_type: "Single Family",
        year_built: 2005
      }

      assert {:ok, second} = Listings.upsert_listing(realtor_params)

      # Should merge into the same record — all fields replaced
      assert second.mls_id == "A2099001"
      assert second.listing_source == "realtor_ca"
      assert second.price == 690_000
      assert second.sqft == 1900
      assert second.property_type == "Single Family"
      assert second.year_built == 2005
      assert second.listing_url == "https://www.realtor.ca/real-estate/12345/100-stephen-ave-sw"

      # Only one record in the DB
      assert length(Listings.list_listings()) == 1
    end

    test "upserts sold listing with detail page data" do
      raw =
        @sample_listing
        |> Map.put("_status", "sold")
        |> Map.put("sold_price", "$650,000")
        |> Map.merge(%{
          "sold_date_text" => "2025-11-15",
          "lot_size_text" => "5000 sqft",
          "year_built_text" => "2005",
          "property_type" => "Detached"
        })

      {:ok, parsed} = HouseSigma.parse_listing(raw)
      assert {:ok, listing} = Listings.upsert_listing(parsed)

      assert listing.status == "sold"
      assert listing.sold_price == 650_000
      assert listing.sold_date == ~D[2025-11-15]
      assert listing.lot_size_sqft == 5000
      assert listing.year_built == 2005
      assert listing.property_type == "Detached"
    end
  end
end

# SequenceMock: returns responses in order for multi-step flow testing.
defmodule CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock do
  use GenServer

  def start_link(opts) do
    sequence = Keyword.get(opts, :sequence, [])
    GenServer.start_link(__MODULE__, sequence)
  end

  def navigate(pid, _url, _opts \\ []), do: GenServer.call(pid, :next)
  def wait_for_selector(pid, _sel, _opts \\ []), do: GenServer.call(pid, :next)
  def evaluate(pid, _expr), do: GenServer.call(pid, :next)
  def stop(pid), do: GenServer.stop(pid, :normal)

  @impl true
  def init(sequence), do: {:ok, %{sequence: sequence, index: 0}}

  @impl true
  def handle_call(:next, _from, %{sequence: seq, index: idx} = state) do
    response = Enum.at(seq, idx, {:ok, nil})
    {:reply, response, %{state | index: idx + 1}}
  end
end

# FailRunner: always fails to start, for testing error handling.
defmodule CalgaryHomeSearch.Scrapers.HouseSigmaTest.FailRunner do
  def start_link(_opts), do: {:error, :browser_unavailable}
  def stop(_pid), do: :ok
end
