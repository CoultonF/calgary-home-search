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
  end

  # -------------------------------------------------------------------
  # fetch_listings/1 with SequenceMock
  # -------------------------------------------------------------------

  describe "fetch_listings/1" do
    test "successful login and single page of results" do
      sequence = [
        # Login: navigate to login page
        {:ok, "ok"},
        # Login: wait for email input
        {:ok, "ok"},
        # Login: evaluate login JS
        {:ok, %{"success" => true}},
        # Search: navigate to search page
        {:ok, "ok"},
        # Search: wait for results container
        {:ok, "ok"},
        # Search: extract listings from page 1
        {:ok, [@sample_listing, @sample_listing_2]},
        # Search: check for next page
        {:ok, false}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0
               )

      assert length(results) == 2
      assert Enum.at(results, 0)["mls"] == "A2099001"
      assert Enum.at(results, 0)["_status"] == "active"
      assert Enum.at(results, 1)["mls"] == "A2099002"
      assert Enum.at(results, 1)["_status"] == "active"
    end

    test "paginates through multiple pages" do
      sequence = [
        # Login: navigate, wait, evaluate
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, %{"success" => true}},
        # Search: navigate
        {:ok, "ok"},
        # Search: wait for results
        {:ok, "ok"},
        # Page 1: extract listings
        {:ok, [@sample_listing]},
        # Page 1: check next page -> true
        {:ok, true},
        # Page 1: click next page -> true
        {:ok, true},
        # Page 2: wait for results
        {:ok, "ok"},
        # Page 2: extract listings
        {:ok, [@sample_listing_2, @sample_listing_3]},
        # Page 2: check next page -> false
        {:ok, false}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0
               )

      assert length(results) == 3
      assert Enum.at(results, 0)["mls"] == "A2099001"
      assert Enum.at(results, 1)["mls"] == "A2099002"
      assert Enum.at(results, 2)["mls"] == "A2099003"
    end

    test "returns empty results when no listings found" do
      sequence = [
        # Login: navigate, wait, evaluate
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, %{"success" => true}},
        # Search: navigate
        {:ok, "ok"},
        # Search: wait for results
        {:ok, "ok"},
        # Page 1: no listings
        {:ok, []}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "returns empty results when login fails (no credentials)" do
      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: []],
                 config: [email: nil, password: nil],
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "returns empty results when login fails (empty credentials)" do
      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: []],
                 config: [email: "", password: ""],
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "returns empty results when login form submission fails" do
      sequence = [
        # Login: navigate to login page
        {:ok, "ok"},
        # Login: wait for email input
        {:ok, "ok"},
        # Login: evaluate login JS returns error
        {:ok, %{"error" => "email_input_not_found"}}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "returns empty results when login page navigation fails" do
      sequence = [
        # Login: navigate to login page fails
        {:error, "Navigation timeout"}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0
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

    test "returns empty list when search navigation fails after successful login" do
      sequence = [
        # Login: navigate, wait, evaluate
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, %{"success" => true}},
        # Search: navigate fails
        {:error, "Navigation timeout"}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "returns empty list when listing extraction errors occur" do
      sequence = [
        # Login: navigate, wait, evaluate
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, %{"success" => true}},
        # Search: navigate
        {:ok, "ok"},
        # Search: wait for results
        {:ok, "ok"},
        # Extraction error
        {:error, "JavaScript error"}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "listings are tagged with active status" do
      sequence = [
        # Login
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, %{"success" => true}},
        # Search
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, false}
      ]

      assert {:ok, results} =
               HouseSigma.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.HouseSigmaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 config: @valid_config,
                 rate_limit_ms: 0
               )

      raw = Enum.at(results, 0)
      {:ok, parsed} = HouseSigma.parse_listing(raw)
      assert parsed.status == "active"
      assert parsed.sold_price == nil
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
