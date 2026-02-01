defmodule CalgaryHomeSearch.Scrapers.RealtorCaTest do
  use CalgaryHomeSearch.DataCase

  alias CalgaryHomeSearch.Scrapers.RealtorCa
  alias CalgaryHomeSearch.Scrapers.PlaywrightRunner.Mock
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
    end

    test "handles completely empty raw data" do
      assert {:ok, params} = RealtorCa.parse_listing(%{})

      assert params.address == nil
      assert params.price == nil
      assert params.listing_url == nil
      assert params.mls_id == nil
      assert params.listing_source == "realtor_ca"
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
  end

  describe "fetch_listings/1 with mock runner" do
    test "fetches listings from a single page" do
      extract_js = extract_listings_js()
      check_next_js = check_next_page_js()

      responses = %{
        {"navigate"} => {:ok, "ok"},
        {"wait_for_selector"} => {:ok, "ok"},
        {"evaluate", %{expression: extract_js}} => {:ok, [@sample_listing, @sample_listing_2]},
        {"evaluate", %{expression: check_next_js}} => {:ok, false}
      }

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: Mock,
                 runner_opts: [responses: responses],
                 rate_limit_ms: 0
               )

      assert length(results) == 2
      assert Enum.at(results, 0)["mls_id"] == "A2098765"
      assert Enum.at(results, 1)["mls_id"] == "A2098766"
    end

    test "paginates through multiple pages using sequence mock" do
      # SequenceMock returns responses in order regardless of command type.
      # Sequence of calls for a 2-page scrape:
      # 1. navigate -> ok
      # 2. wait_for_selector -> ok
      # 3. evaluate (extract page 1) -> [listing1]
      # 4. evaluate (check_next_page) -> true (has next page)
      # 5. evaluate (click_next_page) -> true (clicked)
      # 6. wait_for_selector -> ok
      # 7. evaluate (extract page 2) -> [listing2, listing3]
      # 8. evaluate (check_next_page) -> false (no more pages)
      sequence = [
        {:ok, "ok"},
        {:ok, "ok"},
        {:ok, [@sample_listing]},
        {:ok, true},
        {:ok, true},
        {:ok, "ok"},
        {:ok, [@sample_listing_2, @sample_listing_3]},
        {:ok, false}
      ]

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.SequenceMock,
                 runner_opts: [sequence: sequence],
                 rate_limit_ms: 0
               )

      assert length(results) == 3
      assert Enum.at(results, 0)["mls_id"] == "A2098765"
      assert Enum.at(results, 1)["mls_id"] == "A2098766"
      assert Enum.at(results, 2)["mls_id"] == "A2098767"
    end

    test "returns empty list when no listings found" do
      extract_js = extract_listings_js()

      responses = %{
        {"navigate"} => {:ok, "ok"},
        {"wait_for_selector"} => {:ok, "ok"},
        {"evaluate", %{expression: extract_js}} => {:ok, []}
      }

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: Mock,
                 runner_opts: [responses: responses],
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "returns empty list when navigation fails" do
      responses = %{
        {"navigate"} => {:error, "Navigation timeout"}
      }

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: Mock,
                 runner_opts: [responses: responses],
                 rate_limit_ms: 0
               )

      assert results == []
    end

    test "returns error when runner fails to start" do
      assert {:error, :browser_unavailable} =
               RealtorCa.fetch_listings(
                 runner: CalgaryHomeSearch.Scrapers.RealtorCaTest.FailRunner,
                 runner_opts: []
               )
    end

    test "returns empty list when extraction errors occur" do
      extract_js = extract_listings_js()

      responses = %{
        {"navigate"} => {:ok, "ok"},
        {"wait_for_selector"} => {:ok, "ok"},
        {"evaluate", %{expression: extract_js}} => {:error, "JavaScript error"}
      }

      assert {:ok, results} =
               RealtorCa.fetch_listings(
                 runner: Mock,
                 runner_opts: [responses: responses],
                 rate_limit_ms: 0
               )

      assert results == []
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
    end

    test "upsert_listing/1 updates all data fields on duplicate mls_id" do
      {:ok, parsed} = RealtorCa.parse_listing(@sample_listing)
      assert {:ok, _first} = Listings.upsert_listing(parsed)

      updated_params = Map.merge(parsed, %{price: 775_000, status: "sold"})
      assert {:ok, second} = Listings.upsert_listing(updated_params)

      assert second.price == 775_000
      assert second.status == "sold"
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
  end

  # Helper to get the JS expression values for mock matching.
  # These must match the exact module attribute values in RealtorCa.
  defp extract_listings_js do
    """
    (() => {
      const listings = [];
      // Try multiple possible selectors for listing cards
      const cardSelectors = [
        '[class*="listingCard"]',
        '[class*="cardCon"]',
        '.listingCard',
        '[data-testid*="listing"]',
        '.cardList .card'
      ];

      let cards = [];
      for (const sel of cardSelectors) {
        cards = document.querySelectorAll(sel);
        if (cards.length > 0) break;
      }

      cards.forEach(card => {
        try {
          const listing = {};

          // MLS ID - look for it in various places
          const mlsEl = card.querySelector('[class*="mlsNum"], [class*="mlsNumber"], [class*="MlsNumber"]');
          if (mlsEl) {
            listing.mls_id = mlsEl.textContent.trim().replace(/^MLS[®#:\\s]*/i, '');
          }

          // Address
          const addrEl = card.querySelector('[class*="address"], [class*="Address"], .cardAddress');
          if (addrEl) {
            listing.address = addrEl.textContent.trim();
          }

          // Price
          const priceEl = card.querySelector('[class*="price"], [class*="Price"], .cardPrice');
          if (priceEl) {
            listing.price_text = priceEl.textContent.trim();
          }

          // Bedrooms
          const bedEl = card.querySelector('[class*="bed"], [class*="Bed"]');
          if (bedEl) {
            listing.bedrooms_text = bedEl.textContent.trim();
          }

          // Bathrooms
          const bathEl = card.querySelector('[class*="bath"], [class*="Bath"]');
          if (bathEl) {
            listing.bathrooms_text = bathEl.textContent.trim();
          }

          // Property type
          const typeEl = card.querySelector('[class*="propertyType"], [class*="PropertyType"], [class*="buildingType"]');
          if (typeEl) {
            listing.property_type = typeEl.textContent.trim();
          }

          // Listing URL - from link element
          const linkEl = card.querySelector('a[href*="/real-estate/"]');
          if (linkEl) {
            listing.listing_url = linkEl.href;
            // Try to extract MLS from URL if not found elsewhere
            if (!listing.mls_id) {
              const urlMatch = linkEl.href.match(/\\/real-estate\\/(\\d+)\\//);
              if (urlMatch) listing.listing_id = urlMatch[1];
            }
          }

          if (listing.address || listing.mls_id || listing.listing_url) {
            listings.push(listing);
          }
        } catch(e) {
          // Skip this card on error
        }
      });

      return listings;
    })()
    """
  end

  defp check_next_page_js do
    """
    (() => {
      const selectors = [
        '[class*="paginationNext"]:not(.disabled):not([disabled])',
        '[class*="lnkNextResultsPage"]:not(.disabled):not([disabled])',
        'a.nextBtn:not(.disabled):not([disabled])',
        'button[aria-label*="Next"]:not(:disabled)',
        'a[title*="Next"]:not(.disabled)'
      ];
      for (const sel of selectors) {
        const el = document.querySelector(sel);
        if (el) return true;
      }
      return false;
    })()
    """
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
