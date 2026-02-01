defmodule CalgaryHomeSearch.Scrapers.RealtorCaTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Scrapers.RealtorCa
  alias CalgaryHomeSearch.Listings

  # Sample raw listing data as extracted by the Playwright JS extraction script
  @sample_listing %{
    "mls_id" => "A2098765",
    "address" => "123 Main St SW, Calgary, AB",
    "price_text" => "$750,000",
    "bedrooms_text" => "3",
    "bathrooms_text" => "2.5",
    "property_type" => "Single Family",
    "listing_url" => "https://www.realtor.ca/real-estate/12345/123-main-st-sw-calgary"
  }

  @sample_listing_2 %{
    "mls_id" => "A2098766",
    "address" => "456 Centre St N, Calgary, AB",
    "price_text" => "$825,000",
    "bedrooms_text" => "4",
    "bathrooms_text" => "3",
    "property_type" => "Townhouse",
    "listing_url" => "https://www.realtor.ca/real-estate/67890/456-centre-st-n-calgary"
  }

  @sample_listing_3 %{
    "mls_id" => "A2098767",
    "address" => "789 Bow Trail SW, Calgary, AB",
    "price_text" => "$799,900",
    "bedrooms_text" => "5",
    "bathrooms_text" => "3.5",
    "property_type" => "Single Family",
    "listing_url" => "https://www.realtor.ca/real-estate/11111/789-bow-trail-sw-calgary"
  }

  # Sample sold listings
  @sample_sold_listing %{
    "mls_id" => "A2098770",
    "address" => "100 Sold Ave SW, Calgary, AB",
    "price_text" => "$780,000",
    "bedrooms_text" => "3",
    "bathrooms_text" => "2",
    "property_type" => "Single Family",
    "listing_url" => "https://www.realtor.ca/real-estate/22222/100-sold-ave-sw-calgary"
  }

  @sample_sold_listing_2 %{
    "mls_id" => "A2098771",
    "address" => "200 Closed Cres NW, Calgary, AB",
    "price_text" => "$810,000",
    "bedrooms_text" => "4",
    "bathrooms_text" => "3.5",
    "property_type" => "Townhouse",
    "listing_url" => "https://www.realtor.ca/real-estate/33333/200-closed-cres-nw-calgary"
  }

  # Sample detail page data as extracted by the detail JS script
  @sample_detail %{
    "address" => "123 Main St SW, Calgary, AB T2P 1A1",
    "price_text" => "$750,000",
    "mls_id" => "A2098765",
    "bedrooms_text" => "3",
    "bathrooms_text" => "2.5",
    "sqft_text" => "1,850 sqft",
    "lot_size_text" => "5,200 sqft",
    "year_built_text" => "2005",
    "property_tax_text" => "$3,450",
    "parking_text" => "2",
    "days_on_market_text" => "14",
    "property_type" => "Single Family",
    "lat" => 51.0447,
    "lng" => -114.0719,
    "original_list_price_text" => "$765,000",
    "sold_price_text" => nil,
    "sold_date_text" => nil,
    "price_history" => [
      %{"date" => "Jan 15, 2026", "price" => "$765,000"},
      %{"date" => "Jan 28, 2026", "price" => "$750,000"}
    ]
  }

  describe "parse_listing/1" do
    test "maps Playwright-extracted fields to listing params" do
      assert {:ok, params} = RealtorCa.parse_listing(@sample_listing)

      assert params.address == "123 Main St SW, Calgary, AB"
      assert params.price == 750_000
      assert params.bedrooms == 3
      assert params.bathrooms == 2.5
      assert params.sqft == nil
      assert params.lat == nil
      assert params.lng == nil

      assert params.listing_url ==
               "https://www.realtor.ca/real-estate/12345/123-main-st-sw-calgary"

      assert params.listing_source == "realtor_ca"
      assert params.status == "active"
      assert params.mls_id == "A2098765"
      assert params.property_type == "Single Family"
      assert params.sold_price == nil
    end

    test "handles missing optional fields gracefully" do
      raw = %{"address" => "789 Unknown Ave"}

      assert {:ok, params} = RealtorCa.parse_listing(raw)

      assert params.address == "789 Unknown Ave"
      assert params.price == nil
      assert params.bedrooms == nil
      assert params.bathrooms == nil
      assert params.sqft == nil
      assert params.lat == nil
      assert params.lng == nil
      assert params.mls_id == nil
      assert params.listing_url == nil
      assert params.listing_source == "realtor_ca"
      assert params.sold_price == nil
      assert params.year_built == nil
      assert params.lot_size_sqft == nil
      assert params.parking_spaces == nil
      assert params.property_tax == nil
      assert params.days_on_market == nil
      assert params.original_list_price == nil
      assert params.sold_date == nil
      assert params.price_history == []
    end

    test "handles completely empty raw data" do
      assert {:ok, params} = RealtorCa.parse_listing(%{})

      assert params.address == nil
      assert params.price == nil
      assert params.listing_url == nil
      assert params.mls_id == nil
      assert params.listing_source == "realtor_ca"
      assert params.sold_price == nil
    end

    test "parses integer price values" do
      raw = %{"price_text" => 500_000, "address" => "Test St"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.price == 500_000
    end

    test "parses price with dollar sign and commas" do
      raw = %{"price_text" => "$825,500"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.price == 825_500
    end

    test "builds listing URL from full URL" do
      assert {:ok, params} = RealtorCa.parse_listing(@sample_listing)

      assert params.listing_url ==
               "https://www.realtor.ca/real-estate/12345/123-main-st-sw-calgary"
    end

    test "builds listing URL from relative URL" do
      raw = %{"listing_url" => "/real-estate/12345/test-listing"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.listing_url == "https://www.realtor.ca/real-estate/12345/test-listing"
    end

    test "falls back to listing_id for URL" do
      raw = %{"listing_id" => "12345"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.listing_url == "https://www.realtor.ca/real-estate/12345"
    end

    test "falls back to mls_id for URL when no listing_url or listing_id" do
      raw = %{"mls_id" => "A2098765"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.listing_url == "https://www.realtor.ca/real-estate/A2098765"
    end

    test "parses bedrooms with non-numeric characters" do
      raw = %{"bedrooms_text" => "3 bd"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.bedrooms == 3
    end

    test "parses bathrooms with non-numeric characters" do
      raw = %{"bathrooms_text" => "2.5 ba"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.bathrooms == 2.5
    end

    test "sold listing has status 'sold' and sold_price populated" do
      raw = Map.put(@sample_listing, "_status", "sold")
      assert {:ok, params} = RealtorCa.parse_listing(raw)

      assert params.status == "sold"
      assert params.sold_price == 750_000
      assert params.price == 750_000
    end

    test "active listing has no sold_price" do
      raw = Map.put(@sample_listing, "_status", "active")
      assert {:ok, params} = RealtorCa.parse_listing(raw)

      assert params.status == "active"
      assert params.sold_price == nil
      assert params.price == 750_000
    end

    test "defaults to active status when _status not present" do
      assert {:ok, params} = RealtorCa.parse_listing(@sample_listing)

      assert params.status == "active"
      assert params.sold_price == nil
    end

    test "parses detail page fields from enriched stub" do
      # Simulate a stub enriched with detail page data
      enriched = Map.merge(@sample_listing, @sample_detail)

      assert {:ok, params} = RealtorCa.parse_listing(enriched)

      assert params.sqft == 1_850
      assert params.lot_size_sqft == 5_200
      assert params.year_built == 2005
      assert params.property_tax == 3_450
      assert params.parking_spaces == 2
      assert params.days_on_market == 14
      assert params.lat == 51.0447
      assert params.lng == -114.0719
      assert params.original_list_price == 765_000
      assert params.price_history == @sample_detail["price_history"]
    end

    test "parses lat/lng from float values" do
      raw = %{"lat" => 51.0447, "lng" => -114.0719}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.lat == 51.0447
      assert params.lng == -114.0719
    end

    test "parses lat/lng from string values" do
      raw = %{"lat" => "51.0447", "lng" => "-114.0719"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.lat == 51.0447
      assert params.lng == -114.0719
    end

    test "parses lot size in acres" do
      raw = %{"lot_size_text" => "0.25 acres"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.lot_size_sqft == 10_890
    end

    test "parses lot size in sqft" do
      raw = %{"lot_size_text" => "5,200 sqft"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.lot_size_sqft == 5_200
    end

    test "parses sold date in ISO format" do
      raw = %{"sold_date_text" => "2026-01-15", "_status" => "sold", "price_text" => "$780,000"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.sold_date == ~D[2026-01-15]
    end

    test "parses sold date in Month DD, YYYY format" do
      raw = %{
        "sold_date_text" => "January 15, 2026",
        "_status" => "sold",
        "price_text" => "$780,000"
      }

      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.sold_date == ~D[2026-01-15]
    end

    test "parses sold date in MM/DD/YYYY format" do
      raw = %{"sold_date_text" => "01/15/2026", "_status" => "sold", "price_text" => "$780,000"}
      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.sold_date == ~D[2026-01-15]
    end

    test "sold listing uses detail sold_price when available" do
      raw =
        @sample_listing
        |> Map.put("_status", "sold")
        |> Map.put("sold_price_text", "$795,000")

      assert {:ok, params} = RealtorCa.parse_listing(raw)

      assert params.status == "sold"
      # sold_price comes from detail page's sold_price_text
      assert params.sold_price == 795_000
      # price comes from the search card's price_text
      assert params.price == 750_000
    end

    test "sold listing falls back to card price when no detail sold_price" do
      raw =
        @sample_listing
        |> Map.put("_status", "sold")
        |> Map.put("sold_price_text", nil)

      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert params.sold_price == 750_000
    end

    test "preserves price_history entries from detail page" do
      raw =
        Map.put(@sample_listing, "price_history", [
          %{"date" => "2026-01-15", "price" => "$765,000"},
          %{"date" => "2026-01-28", "price" => "$750,000"}
        ])

      assert {:ok, params} = RealtorCa.parse_listing(raw)
      assert length(params.price_history) == 2
      assert Enum.at(params.price_history, 0)["price"] == "$765,000"
    end

    test "returns empty price_history when none present" do
      assert {:ok, params} = RealtorCa.parse_listing(@sample_listing)
      assert params.price_history == []
    end
  end

  describe "fetch_listings/1 with mock runner (search only)" do
    test "fetches active and sold listings from both search passes" do
      sequence = [
        # Pass 1: active
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing, @sample_listing_2]},
        {:ok, false},
        # Pass 2: sold
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_sold_listing]},
        {:ok, false}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 3
      assert Enum.at(results, 0)["_status"] == "active"
      assert Enum.at(results, 0)["mls_id"] == "A2098765"
      assert Enum.at(results, 1)["_status"] == "active"
      assert Enum.at(results, 1)["mls_id"] == "A2098766"
      assert Enum.at(results, 2)["_status"] == "sold"
      assert Enum.at(results, 2)["mls_id"] == "A2098770"
    end

    test "paginates through multiple pages on active pass" do
      sequence = [
        # Pass 1, page 1
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, true},
        {:ok, true},
        # Pass 1, page 2
        {:ok, "ok"},
        {:ok, [@sample_listing_2, @sample_listing_3]},
        {:ok, false},
        # Pass 2 (sold): single page
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_sold_listing]},
        {:ok, false}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 4
      assert Enum.at(results, 0)["mls_id"] == "A2098765"
      assert Enum.at(results, 1)["mls_id"] == "A2098766"
      assert Enum.at(results, 2)["mls_id"] == "A2098767"
      assert Enum.at(results, 3)["_status"] == "sold"
    end

    test "returns empty list when both passes find no listings" do
      sequence = [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []},
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert results == []
    end

    test "returns sold listings even when active pass navigation fails" do
      sequence = [
        {:error, "Navigation timeout"},
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_sold_listing]},
        {:ok, false}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 1
      assert Enum.at(results, 0)["_status"] == "sold"
    end

    test "returns active listings even when sold pass navigation fails" do
      sequence = [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false},
        {:error, "Navigation timeout"}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 1
      assert Enum.at(results, 0)["_status"] == "active"
    end

    test "returns error when runner fails to start" do
      assert {:error, :browser_unavailable} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.FailRunner,
                 runner_opts: []
               )
    end

    test "returns empty list when extraction errors occur on both passes" do
      sequence = [
        {:ok, "ok"},
        {:ok, "ok"},
        {:error, "JavaScript error"},
        {:ok, "ok"},
        {:ok, "ok"},
        {:error, "JavaScript error"}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert results == []
    end

    test "sold listings have _status tag for parse_listing to use" do
      sequence = [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false},
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_sold_listing, @sample_sold_listing_2]},
        {:ok, false}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      active_raw = Enum.at(results, 0)
      {:ok, active_parsed} = RealtorCa.parse_listing(active_raw)
      assert active_parsed.status == "active"
      assert active_parsed.sold_price == nil

      sold_raw_1 = Enum.at(results, 1)
      {:ok, sold_parsed_1} = RealtorCa.parse_listing(sold_raw_1)
      assert sold_parsed_1.status == "sold"
      assert sold_parsed_1.sold_price == 780_000

      sold_raw_2 = Enum.at(results, 2)
      {:ok, sold_parsed_2} = RealtorCa.parse_listing(sold_raw_2)
      assert sold_parsed_2.status == "sold"
      assert sold_parsed_2.sold_price == 810_000
    end
  end

  describe "fetch_listings/1 with detail page extraction" do
    test "fetches detail pages for each listing stub" do
      # Sequence: search pass 1 -> search pass 2 -> detail pages
      sequence = [
        # Pass 1 (active): 1 listing
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false},
        # Pass 2 (sold): no results
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []},
        # Detail page for listing 1: navigate -> wait_for_selector -> evaluate
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, @sample_detail}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 1

      # The stub should be enriched with detail data
      result = Enum.at(results, 0)
      assert result["sqft_text"] == "1,850 sqft"
      assert result["year_built_text"] == "2005"
      assert result["lot_size_text"] == "5,200 sqft"
      assert result["property_tax_text"] == "$3,450"
      assert result["parking_text"] == "2"
      assert result["days_on_market_text"] == "14"
      assert result["lat"] == 51.0447
      assert result["lng"] == -114.0719
      assert result["original_list_price_text"] == "$765,000"
      assert length(result["price_history"]) == 2

      # Parse the enriched stub
      {:ok, parsed} = RealtorCa.parse_listing(result)
      assert parsed.sqft == 1_850
      assert parsed.year_built == 2005
      assert parsed.lot_size_sqft == 5_200
      assert parsed.property_tax == 3_450
      assert parsed.parking_spaces == 2
      assert parsed.days_on_market == 14
      assert parsed.lat == 51.0447
      assert parsed.lng == -114.0719
      assert parsed.original_list_price == 765_000
    end

    test "fetches details for multiple listings" do
      detail_1 = %{
        "sqft_text" => "1,850 sqft",
        "lat" => 51.0447,
        "lng" => -114.0719,
        "year_built_text" => "2005",
        "price_history" => []
      }

      detail_2 = %{
        "sqft_text" => "2,200 sqft",
        "lat" => 51.0500,
        "lng" => -114.0800,
        "year_built_text" => "2010",
        "price_history" => []
      }

      sequence = [
        # Pass 1 (active): 2 listings
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing, @sample_listing_2]},
        {:ok, false},
        # Pass 2 (sold): no results
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []},
        # Detail page 1: navigate -> wait_for_selector -> evaluate
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, detail_1},
        # Detail page 2: navigate -> wait_for_selector -> evaluate
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, detail_2}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 2

      # First listing enriched
      {:ok, parsed_1} = RealtorCa.parse_listing(Enum.at(results, 0))
      assert parsed_1.sqft == 1_850
      assert parsed_1.lat == 51.0447
      assert parsed_1.year_built == 2005

      # Second listing enriched
      {:ok, parsed_2} = RealtorCa.parse_listing(Enum.at(results, 1))
      assert parsed_2.sqft == 2_200
      assert parsed_2.lat == 51.0500
      assert parsed_2.year_built == 2010
    end

    test "skips failed detail page loads without aborting" do
      sequence = [
        # Pass 1 (active): 2 listings
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing, @sample_listing_2]},
        {:ok, false},
        # Pass 2 (sold): no results
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []},
        # Detail page 1: navigation times out
        {:error, "Navigation timeout after 30s"},
        # Detail page 2: succeeds
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, @sample_detail}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      # Both listings still returned
      assert length(results) == 2

      # First listing has no detail data (detail page failed)
      {:ok, parsed_1} = RealtorCa.parse_listing(Enum.at(results, 0))
      assert parsed_1.sqft == nil
      assert parsed_1.lat == nil

      # Second listing has detail data
      {:ok, parsed_2} = RealtorCa.parse_listing(Enum.at(results, 1))
      assert parsed_2.sqft == 1_850
      assert parsed_2.lat == 51.0447
    end

    test "skips detail page when listing has no URL" do
      listing_no_url = %{
        "mls_id" => "A2098768",
        "address" => "No URL Lane SW, Calgary, AB",
        "price_text" => "$700,000"
      }

      sequence = [
        # Pass 1 (active): 1 listing without URL
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [listing_no_url]},
        {:ok, false},
        # Pass 2 (sold): no results
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []}
        # No detail page calls expected since listing has no URL
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 1
      {:ok, parsed} = RealtorCa.parse_listing(Enum.at(results, 0))
      assert parsed.mls_id == "A2098768"
      assert parsed.sqft == nil
    end

    test "skips detail pages when fetch_details is false" do
      sequence = [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false},
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []}
        # No detail page calls — fetch_details: false
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: false
               )

      assert length(results) == 1
      {:ok, parsed} = RealtorCa.parse_listing(Enum.at(results, 0))
      assert parsed.sqft == nil
      assert parsed.lat == nil
    end

    test "handles detail extraction error gracefully" do
      sequence = [
        # Pass 1 (active): 1 listing
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false},
        # Pass 2 (sold): no results
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []},
        # Detail page: navigate ok, wait ok, evaluate fails
        {:ok, "ok"},
        {:ok, "ok"},
        {:error, "JavaScript evaluation error"}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      # Listing still returned, just without detail data
      assert length(results) == 1
      {:ok, parsed} = RealtorCa.parse_listing(Enum.at(results, 0))
      assert parsed.sqft == nil
      assert parsed.lat == nil
      # Search data is still present
      assert parsed.address == "123 Main St SW, Calgary, AB"
      assert parsed.price == 750_000
    end

    test "merges detail data with search stub preserving stub values" do
      # Detail page returns data that overlaps with search stub
      # Stub values should be preserved (Map.put_new behavior)
      detail_with_overlap = %{
        "address" => "123 Main St SW, Calgary, AB T2P 1A1",
        "price_text" => "$749,000",
        "sqft_text" => "1,850 sqft",
        "lat" => 51.0447,
        "lng" => -114.0719,
        "price_history" => []
      }

      sequence = [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false},
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []},
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, detail_with_overlap}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      result = Enum.at(results, 0)
      # Stub address preserved (already present)
      assert result["address"] == "123 Main St SW, Calgary, AB"
      # Stub price preserved (already present)
      assert result["price_text"] == "$750,000"
      # New detail-only fields added
      assert result["sqft_text"] == "1,850 sqft"
      assert result["lat"] == 51.0447
    end

    test "enriches sold listings with detail page data" do
      sold_detail = %{
        "sqft_text" => "1,650 sqft",
        "lat" => 51.0500,
        "lng" => -114.0800,
        "sold_price_text" => "$785,000",
        "sold_date_text" => "2026-01-20",
        "price_history" => [%{"date" => "2026-01-01", "price" => "$800,000"}]
      }

      sequence = [
        # Pass 1 (active): no results
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []},
        # Pass 2 (sold): 1 listing
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_sold_listing]},
        {:ok, false},
        # Detail page
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, sold_detail}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0,
                 fetch_details: true
               )

      assert length(results) == 1
      result = Enum.at(results, 0)
      {:ok, parsed} = RealtorCa.parse_listing(result)

      assert parsed.status == "sold"
      assert parsed.sqft == 1_650
      assert parsed.lat == 51.0500
      assert parsed.sold_price == 785_000
      assert parsed.sold_date == ~D[2026-01-20]
      assert length(parsed.price_history) == 1
    end
  end

  describe "upsert logic" do
    test "upsert_listing/1 creates a new listing from parsed Playwright data" do
      {:ok, parsed} = RealtorCa.parse_listing(@sample_listing)
      assert {:ok, listing} = Listings.upsert_listing(parsed)

      assert listing.address == "123 Main St SW, Calgary, AB"
      assert listing.price == 750_000
      assert listing.mls_id == "A2098765"

      assert listing.listing_url ==
               "https://www.realtor.ca/real-estate/12345/123-main-st-sw-calgary"

      assert listing.listing_source == "realtor_ca"
      assert listing.status == "active"
      assert listing.property_type == "Single Family"
      assert listing.sold_price == nil
    end

    test "upsert_listing/1 updates all data fields on duplicate mls_id" do
      {:ok, parsed} = RealtorCa.parse_listing(@sample_listing)
      assert {:ok, _first} = Listings.upsert_listing(parsed)

      updated_params = Map.merge(parsed, %{price: 775_000, status: "sold", sold_price: 775_000})
      assert {:ok, second} = Listings.upsert_listing(updated_params)

      assert second.price == 775_000
      assert second.status == "sold"
      assert second.sold_price == 775_000
      assert second.mls_id == "A2098765"

      all_listings = Listings.list_listings()
      assert length(all_listings) == 1
    end

    test "upsert_listing/1 does not create duplicates on re-run (mls_id dedup)" do
      {:ok, parsed_1} = RealtorCa.parse_listing(@sample_listing)
      {:ok, parsed_2} = RealtorCa.parse_listing(@sample_listing_2)

      assert {:ok, _} = Listings.upsert_listing(parsed_1)
      assert {:ok, _} = Listings.upsert_listing(parsed_2)
      assert length(Listings.list_listings()) == 2

      assert {:ok, _} = Listings.upsert_listing(parsed_1)
      assert {:ok, _} = Listings.upsert_listing(parsed_2)
      assert length(Listings.list_listings()) == 2
    end

    test "upsert_listing/1 creates sold listing with sold_price" do
      raw = Map.put(@sample_sold_listing, "_status", "sold")
      {:ok, parsed} = RealtorCa.parse_listing(raw)
      assert {:ok, listing} = Listings.upsert_listing(parsed)

      assert listing.status == "sold"
      assert listing.sold_price == 780_000
      assert listing.price == 780_000
      assert listing.mls_id == "A2098770"
    end

    test "upsert_listing/1 creates listing with detail page data" do
      enriched = Map.merge(@sample_listing, @sample_detail)
      {:ok, parsed} = RealtorCa.parse_listing(enriched)
      assert {:ok, listing} = Listings.upsert_listing(parsed)

      assert listing.sqft == 1_850
      assert listing.year_built == 2005
      assert listing.lot_size_sqft == 5_200
      assert listing.property_tax == 3_450
      assert listing.parking_spaces == 2
      assert listing.days_on_market == 14
      assert listing.lat == 51.0447
      assert listing.lng == -114.0719
      assert listing.original_list_price == 765_000
    end
  end
end

# SequenceMock: returns responses in order for pagination testing.
# Defined at top level to avoid module redefinition warnings.
defmodule CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock do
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
defmodule CalgaryHomeSearch.Scrapers.RealtorCaTest.FailRunner do
  def start_link(_opts), do: {:error, :browser_unavailable}
  def stop(_pid), do: :ok
end
