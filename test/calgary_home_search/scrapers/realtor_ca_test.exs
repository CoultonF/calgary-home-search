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
  end

  describe "fetch_listings/1 with mock runner" do
    test "fetches active and sold listings from both search passes" do
      # Two-pass flow with SequenceMock:
      # Pass 1 (active): navigate -> wait_for_selector -> extract -> check_next -> false
      # rate_limit between passes (sleep 0ms)
      # Pass 2 (sold): navigate -> wait_for_selector -> extract -> check_next -> false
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
                 rate_limit_ms: 0
               )

      # 2 active + 1 sold = 3 total
      assert length(results) == 3

      # Active listings tagged with _status "active"
      assert Enum.at(results, 0)["_status"] == "active"
      assert Enum.at(results, 0)["mls_id"] == "A2098765"
      assert Enum.at(results, 1)["_status"] == "active"
      assert Enum.at(results, 1)["mls_id"] == "A2098766"

      # Sold listing tagged with _status "sold"
      assert Enum.at(results, 2)["_status"] == "sold"
      assert Enum.at(results, 2)["mls_id"] == "A2098770"
    end

    test "paginates through multiple pages on active pass" do
      # Pass 1 (active): 2 pages of results
      # Pass 2 (sold): 1 page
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
                 rate_limit_ms: 0
               )

      # 3 active + 1 sold = 4 total
      assert length(results) == 4
      assert Enum.at(results, 0)["mls_id"] == "A2098765"
      assert Enum.at(results, 1)["mls_id"] == "A2098766"
      assert Enum.at(results, 2)["mls_id"] == "A2098767"
      assert Enum.at(results, 3)["_status"] == "sold"
    end

    test "returns empty list when both passes find no listings" do
      sequence = [
        # Pass 1 (active): no results
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []},
        # Pass 2 (sold): no results
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, []}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "returns sold listings even when active pass navigation fails" do
      sequence = [
        # Pass 1 (active): navigation fails
        {:error, "Navigation timeout"},
        # Pass 2 (sold): succeeds
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_sold_listing]},
        {:ok, false}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0
               )

      assert length(results) == 1
      assert Enum.at(results, 0)["_status"] == "sold"
    end

    test "returns active listings even when sold pass navigation fails" do
      sequence = [
        # Pass 1 (active): succeeds
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false},
        # Pass 2 (sold): navigation fails
        {:error, "Navigation timeout"}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0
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
        # Pass 1: navigation ok, extraction errors
        {:ok, "ok"},
        {:ok, "ok"},
        {:error, "JavaScript error"},
        # Pass 2: navigation ok, extraction errors
        {:ok, "ok"},
        {:ok, "ok"},
        {:error, "JavaScript error"}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "sold listings have _status tag for parse_listing to use" do
      sequence = [
        # Pass 1 (active): 1 listing
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false},
        # Pass 2 (sold): 2 sold listings
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_sold_listing, @sample_sold_listing_2]},
        {:ok, false}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0
               )

      # Parse each and verify status/sold_price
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

      # Verify only one record exists (deduped on mls_id)
      all_listings = Listings.list_listings()
      assert length(all_listings) == 1
    end

    test "upsert_listing/1 does not create duplicates on re-run (mls_id dedup)" do
      {:ok, parsed_1} = RealtorCa.parse_listing(@sample_listing)
      {:ok, parsed_2} = RealtorCa.parse_listing(@sample_listing_2)

      # First run
      assert {:ok, _} = Listings.upsert_listing(parsed_1)
      assert {:ok, _} = Listings.upsert_listing(parsed_2)
      assert length(Listings.list_listings()) == 2

      # Second run (simulating re-scrape) — same mls_ids, no duplicates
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
